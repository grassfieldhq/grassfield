#include "PhoneNotes.h"

#include <QDeadlineTimer>
#include <QFileInfo>

#include <algorithm>

namespace gf::connect {

    namespace {
        constexpr int kAppLength   = 64;
        constexpr int kTitleLength = 160;
        constexpr int kBodyLength  = 2000;
        constexpr int kBodyLines   = 24;
        constexpr int kKeyLength   = 1024;

        qint64 monotonicMs() { return QDeadlineTimer::current().deadline(); }

        QString text(const QVariantMap& properties, const char* name) { return properties.value(QLatin1String(name)).toString(); }
    }

    QString conversationText(const QString& markup) {
        QString out = markup.left(4 * kBodyLength);
        out.replace(QStringLiteral("</b>\n"), QStringLiteral(": ")).remove(QStringLiteral("<b>"));
        out.replace(QStringLiteral("<br/>"), QStringLiteral("\n"));
        // What QString::toHtmlEscaped wrote, the ampersand last.
        for (const auto& [entity, plain] : {std::pair("&lt;", "<"), std::pair("&gt;", ">"), std::pair("&quot;", "\""), std::pair("&amp;", "&")})
            out.replace(QLatin1String(entity), QLatin1String(plain));
        return out;
    }

    std::optional<NoteText> noteText(const QVariantMap& properties) {
        const bool conversation = properties.value(QStringLiteral("isConversation")).toBool();
        NoteText   note;
        note.key   = text(properties, "internalId").left(kKeyLength);
        note.app   = cleanText(text(properties, "appName"), kAppLength);
        note.title = cleanText(text(properties, "title"), kTitleLength);
        note.body  = cleanLines(conversation ? conversationText(text(properties, "text")) : text(properties, "text"), kBodyLength, kBodyLines);
        if (note.title.isEmpty() && note.body.isEmpty())
            note.body = cleanLines(text(properties, "ticker"), kBodyLength, kBodyLines);
        if (note.key.isEmpty() || note.app.isEmpty() || (note.title.isEmpty() && note.body.isEmpty()))
            return std::nullopt;
        if (note.title.isEmpty())
            note.title = note.app;
        const QFileInfo icon(text(properties, "iconPath"));
        if (properties.value(QStringLiteral("hasIcon")).toBool() && icon.isAbsolute() && icon.isFile() && !icon.isSymLink())
            note.icon = icon.filePath();
        note.replyId     = text(properties, "replyId").left(kKeyLength);
        note.silent      = properties.value(QStringLiteral("silent")).toBool();
        note.dismissable = properties.value(QStringLiteral("dismissable")).toBool();
        return note;
    }

    PhoneNotes::PhoneNotes(Engine& engine, Notices& notices, QObject* parent) : QObject(parent), m_engine(engine), m_notices(notices) {
        connect(&m_engine, &Engine::notePosted, this, &PhoneNotes::posted);
        connect(&m_engine, &Engine::noteGone, this, &PhoneNotes::gone);
        connect(&m_engine, &Engine::changed, this, &PhoneNotes::review);
        connect(&m_notices, &Notices::replied, this, &PhoneNotes::answered);
        connect(&m_notices, &Notices::closed, this, &PhoneNotes::closed);
    }

    PhoneNotes::Note* PhoneNotes::byKey(const QString& device, const QString& key) {
        const auto found = std::find_if(m_notes.begin(), m_notes.end(), [&](const Note& n) { return n.device == device && n.text.key == key; });
        return found == m_notes.end() ? nullptr : &*found;
    }

    void PhoneNotes::posted(const QString& device, const QString& number) {
        m_engine.readNote(device, number, [this, device, number](const QVariantMap& properties) {
            const std::optional<NoteText> now = noteText(properties);
            if (!now || !m_engine.device(device))
                return;
            if (Note* known = byKey(device, now->key)) {
                known->number       = number;
                const bool sameText = known->text.title == now->title && known->text.body == now->body;
                const bool ours     = !known->answer.isEmpty() && (monotonicMs() - known->answeredAt < kAfterReplyMs || now->body.endsWith(known->answer));
                known->text         = *now;
                if (!sameText && !ours)
                    show(*known);
                return;
            }
            // What was on the phone before it came: it has been seen there.
            if (now->silent)
                return;
            if (m_notes.size() >= kMaxNotes)
                m_notes.removeFirst();
            m_notes.append({device, number, 0, *now, {}, 0});
            show(m_notes.last());
        });
    }

    void PhoneNotes::show(Note& note) {
        const Device* device = m_engine.device(note.device);
        if (!device)
            return;
        Post post;
        post.app   = note.text.app;
        post.icon  = note.text.icon;
        post.title = note.text.title;
        post.body  = note.text.body;
        post.replaces = note.shown;
        // The device it comes from, and the mark that keeps it from being sent back to any device.
        post.hints = {{QStringLiteral("x-kde-origin-name"), device->name}, {QStringLiteral("x-kdeconnect-source-device"), device->name}};
        if (!note.text.replyId.isEmpty()) {
            post.actions << QStringLiteral("inline-reply") << tr("Reply");
            post.hints.insert(QStringLiteral("x-kde-reply-placeholder-text"), tr("Reply to %1").arg(note.text.title));
            // It stays until the engine has taken the answer: a failure leaves it there, with what was typed.
            post.hints.insert(QStringLiteral("resident"), true);
        }
        m_notices.post(post, [this, device = note.device, key = note.text.key](uint shown) {
            if (Note* sent = byKey(device, key))
                sent->shown = shown;
            else
                m_notices.close(shown); // it left the phone meanwhile
        });
    }

    void PhoneNotes::gone(const QString& device, const QString& number) {
        const auto found = std::find_if(m_notes.begin(), m_notes.end(), [&](const Note& n) { return n.device == device && n.number == number; });
        if (found == m_notes.end())
            return;
        if (found->shown)
            m_notices.close(found->shown);
        m_notes.erase(found);
    }

    void PhoneNotes::answered(uint shown, const QString& text) {
        const auto found = std::find_if(m_notes.begin(), m_notes.end(), [shown](const Note& n) { return shown != 0 && n.shown == shown; });
        if (found == m_notes.end())
            return;
        QString answer = text.trimmed().left(kMaxReply);
        if (!answer.isEmpty() && answer.back().isHighSurrogate())
            answer.chop(1);
        if (answer.isEmpty() || found->text.replyId.isEmpty())
            return;
        const QString id = found->device, key = found->text.key, title = found->text.title;
        m_engine.replyToNote(id, found->text.replyId, answer, [this, id, key, title, answer](const QString& error) {
            if (!error.isEmpty()) {
                const Device* device = m_engine.device(id);
                return m_notices.say(tr("Your reply to %1 was not sent").arg(title), device && !device->reachable ? tr("“%1” is not connected.").arg(device->name) : tr("The phone did not take it."));
            }
            Note* note = byKey(id, key);
            if (!note)
                return;
            note->answer     = answer;
            note->answeredAt = monotonicMs();
            if (note->shown)
                m_notices.close(note->shown);
            note->shown = 0;
        });
    }

    void PhoneNotes::closed(uint shown, uint reason) {
        const auto found = std::find_if(m_notes.begin(), m_notes.end(), [shown](const Note& n) { return shown != 0 && n.shown == shown; });
        if (found == m_notes.end())
            return;
        if (reason == Notices::kDismissed && found->text.dismissable)
            m_engine.dismissNote(found->device, found->number);
        m_notes.erase(found);
    }

    void PhoneNotes::review() {
        for (auto it = m_notes.begin(); it != m_notes.end();) {
            const Device* device = m_engine.device(it->device);
            const bool    may    = device && device->pairing == Pairing::Paired && allowed(device->plugins, *permission(QStringLiteral("notifications")));
            if (!may) {
                if (it->shown)
                    m_notices.close(it->shown);
                it = m_notes.erase(it);
                continue;
            }
            if (!device->reachable) {
                it->number.clear();
                if (!m_away.contains(it->device)) {
                    auto* timer = new QTimer(this);
                    timer->setSingleShot(true);
                    timer->setInterval(kReturnMs);
                    connect(timer, &QTimer::timeout, this, [this, id = it->device] {
                        m_away.take(id)->deleteLater();
                        for (auto note = m_notes.begin(); note != m_notes.end();) {
                            if (note->device != id || !note->number.isEmpty()) {
                                ++note;
                                continue;
                            }
                            if (note->shown)
                                m_notices.close(note->shown);
                            note = m_notes.erase(note);
                        }
                    });
                    m_away.insert(it->device, timer);
                }
            }
            ++it;
        }
        for (auto it = m_away.cbegin(); it != m_away.cend(); ++it) {
            const Device* device = m_engine.device(it.key());
            if (!device || !device->reachable)
                it.value()->stop();
            else if (!it.value()->isActive())
                it.value()->start();
        }
    }

} // namespace gf::connect
