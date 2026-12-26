#include "PhoneAlerts.h"

#include "Device.h"

#include <QPointer>

#include <algorithm>
#include <utility>

namespace gf::connect {

    namespace {
        constexpr int kAppLength    = 64;
        constexpr int kTitleLength  = 160;
        constexpr int kBodyLength   = 2000;
        constexpr int kBodyLines    = 24;
        constexpr int kActionLength = 40;
        // Two clocks are never the same.
        constexpr int kClockSeconds = 10;
        // The app of the SMS and iMessages.
        const QString kMessages = QStringLiteral("com.apple.MobileSMS");
        // Two that the phone gives no way to answer from here, and whose makers have a page of the web for it (Q-79).
        const QStringList kWhatsApp{QStringLiteral("net.whatsapp.WhatsApp"), QStringLiteral("net.whatsapp.WhatsAppSMB")};
        const QString     kMessenger = QStringLiteral("com.facebook.Messenger");

        // "net.example.Chat": its last word, when the phone does not give the name of the app.
        QString appOf(const QString& name, const QString& id) {
            const QString clean = cleanText(name, kAppLength);
            return !clean.isEmpty() ? clean : cleanText(id.section(QLatin1Char('.'), -1), kAppLength);
        }
    }

    PhoneAlerts::PhoneAlerts(Bluetooth& bluetooth, Calls& calls, Notices& notices, Grants& grants, PhoneTexts& texts, QObject* parent)
        : QObject(parent), m_bluetooth(bluetooth), m_calls(calls), m_notices(notices), m_grants(grants), m_texts(texts), m_advertisement(bluetooth.bus()) {
        m_invitation.setSingleShot(true);
        m_invitation.setInterval(kInviteMs);
        connect(&m_invitation, &QTimer::timeout, this, [this] { invite(false); });
        connect(&m_bluetooth, &Bluetooth::changed, this, [this] {
            review();
            emit changed();
        });
        connect(&m_texts, &PhoneTexts::stateChanged, this, &PhoneAlerts::changed);
        connect(&m_notices, &Notices::replied, this, &PhoneAlerts::answered);
        connect(&m_notices, &Notices::closed, this, [this](uint number, uint) { m_notes.removeIf([number](const Note& n) { return n.shown != 0 && n.shown == number; }); });
    }

    QList<PhoneAlerts::Phone> PhoneAlerts::phones() const {
        QList<Phone> out;
        for (const Bluetooth::Phone& known : m_bluetooth.phones()) {
            const bool allowed = m_grants.alerts().contains(known.address);
            if (!known.paired || !(known.iphone() || allowed || m_texts.allowed(known.address)))
                continue;
            const AlertSession* session = m_sessions.value(known.path);
            out.append({known.address, known.name.isEmpty() ? tr("iPhone") : known.name, allowed,
                        !session ? Phone::State::Away : session->live() ? Phone::State::Live : Phone::State::Waiting, known.connected});
        }
        std::sort(out.begin(), out.end(), [](const Phone& a, const Phone& b) { return std::pair(a.name, a.address) < std::pair(b.name, b.address); });
        return out;
    }

    void PhoneAlerts::invite(bool on) {
        if (on) {
            if (!inviting()) {
                m_known.clear();
                for (const Phone& phone : phones())
                    m_known.append(phone.address);
            }
            m_invitation.start();
        } else {
            m_invitation.stop();
        }
        m_bluetooth.beFound(on);
        m_texts.invite(on);
        for (AlertSession* session : std::as_const(m_sessions))
            session->hurry(on);
        review();
        emit changed();
    }

    bool PhoneAlerts::known(const QString& address) const {
        const QList<Phone> known = phones();
        return std::any_of(known.cbegin(), known.cend(), [&address](const Phone& p) { return p.address == address; });
    }

    QString PhoneAlerts::setAllowed(const QString& address, bool on) {
        if (!known(address))
            return QStringLiteral("unknown");
        if (!m_grants.setAlerts(address, on))
            return QStringLiteral("failed");
        review();
        emit changed();
        return {};
    }

    QString PhoneAlerts::setTexts(const QString& address, bool on) {
        if (!known(address))
            return QStringLiteral("unknown");
        return m_texts.setAllowed(address, on) ? QString() : QStringLiteral("failed");
    }

    void PhoneAlerts::review() {
        const QList<Bluetooth::Phone> phones = m_bluetooth.phones();
        // Somebody is adding a phone: the one that comes with the service, paired, is the one.
        if (inviting()) {
            for (const Bluetooth::Phone& phone : phones) {
                if (phone.ready() && !m_known.contains(phone.address) && !m_grants.alerts().contains(phone.address))
                    m_grants.setAlerts(phone.address, true);
            }
        }
        for (const QString& path : m_sessions.keys()) {
            const auto now = std::find_if(phones.cbegin(), phones.cend(), [&path](const Bluetooth::Phone& p) { return p.path == path; });
            // Its objects are others after it left and came back.
            const Bluetooth::Phone& then = m_sessions.value(path)->phone();
            if (now == phones.cend() || !now->ready() || !m_grants.alerts().contains(now->address) || now->source != then.source || now->control != then.control || now->data != then.data)
                end(path);
        }
        // This computer says that it takes notifications only once a phone is there that was paired: said before, an iPhone pairs with
        // that alone, and has two entries for this computer after (ADR-0093 lot C7).
        bool missing = false;
        for (const Bluetooth::Phone& phone : phones) {
            const bool allowed = m_grants.alerts().contains(phone.address);
            if (!allowed)
                drop(phone.address);
            else if (phone.ready() && !m_sessions.contains(phone.path))
                begin(phone);
            const bool awaited = allowed || (inviting() && phone.connected && !m_known.contains(phone.address));
            missing            = missing || (awaited && phone.paired && !(m_sessions.contains(phone.path) && m_sessions.value(phone.path)->live()));
        }
        m_advertisement.set({m_bluetooth.owner(), missing ? m_bluetooth.adapter() : QString(), inviting()});
    }

    void PhoneAlerts::begin(const Bluetooth::Phone& phone) {
        auto* session = new AlertSession(m_bluetooth.bus(), m_bluetooth.owner(), phone, this);
        m_sessions.insert(phone.path, session);
        session->hurry(inviting());
        connect(session, &AlertSession::heard, this, [this, session, address = phone.address] {
            if (!m_since.contains(address))
                m_since.insert(address, QDateTime::currentDateTime());
            // What it does not tell again has left it while it was away. Said by this session only: it may leave before that.
            QTimer::singleShot(kReturnMs, session, [this, address] {
                m_notes.removeIf([this, &address](const Note& n) {
                    if (n.address != address || n.id)
                        return false;
                    if (n.shown)
                        m_notices.close(n.shown);
                    return true;
                });
            });
            review();
            emit changed();
        });
        connect(session, &AlertSession::came, this, [this, path = phone.path](const alerts::Event& event, const alerts::Texts& texts, const QString& app) { came(path, event, texts, app); });
        connect(session, &AlertSession::gone, this, [this, address = phone.address](quint32 id) { gone(address, id); });
    }

    void PhoneAlerts::end(const QString& path) {
        AlertSession* session = m_sessions.take(path);
        const QString address = session->phone().address;
        if (session->live())
            m_since.insert(address, QDateTime::currentDateTime());
        // The phone's numbers are worth nothing after this.
        for (Note& note : m_notes) {
            if (note.address == address)
                note.id.reset();
        }
        // It may be the one that is speaking.
        session->disconnect(this);
        session->deleteLater();
    }

    PhoneAlerts::Note* PhoneAlerts::byKey(const QString& address, const QString& key) {
        const auto found = std::find_if(m_notes.begin(), m_notes.end(), [&](const Note& n) { return n.address == address && n.key == key; });
        return found == m_notes.end() ? nullptr : &*found;
    }

    void PhoneAlerts::came(const QString& path, const alerts::Event& event, const alerts::Texts& texts, const QString& app) {
        const AlertSession* session = m_sessions.value(path);
        if (!session)
            return;
        const QString address = session->phone().address;
        // Its call is in the menu bar already, with its sound.
        if (event.ringing && m_calls.showsFrom(address))
            return;
        const QString name  = appOf(app, texts.app);
        QString       title = cleanText(texts.title, kTitleLength);
        const QString body  = cleanLines(texts.subtitle + QLatin1Char('\n') + texts.message, kBodyLength, kBodyLines);
        if (name.isEmpty() || (title.isEmpty() && body.isEmpty()))
            return;
        if (title.isEmpty())
            title = name;
        const QString key  = QStringList{texts.app, texts.date, title, body}.join(QChar(0x1f));
        Note*         note = byKey(address, key);
        if (note) {
            // Told again after it came back: the same, under another number.
            note->id = event.id;
            if (event.kind == alerts::Event::Kind::Added)
                return;
        } else if (const auto same = std::find_if(m_notes.begin(), m_notes.end(), [&](const Note& n) { return n.address == address && n.id == event.id; }); same != m_notes.end()) {
            note      = &*same;
            note->key = key;
        } else if (event.kind == alerts::Event::Kind::Changed) {
            return; // dismissed here, or old: it stays so
        } else {
            const QDateTime date = QDateTime::fromString(texts.date, QStringLiteral("yyyyMMdd'T'HHmmss"));
            if (event.earlier && (!date.isValid() || date.addSecs(kClockSeconds) < m_since.value(address)))
                return;
            if (m_notes.size() >= kMaxNotes)
                m_notes.removeFirst();
            m_notes.append({address, event.id, key});
            note = &m_notes.last();
        }

        Post post;
        post.app      = name;
        post.title    = title;
        post.body     = body;
        post.replaces = note->shown;
        // The phone it comes from, and the mark that keeps it from being sent to any device.
        const QString from = session->phone().name.isEmpty() ? tr("iPhone") : session->phone().name;
        post.hints         = {{QStringLiteral("x-kde-origin-name"), from}, {QStringLiteral("x-kdeconnect-source-device"), from}};
        if (event.silent)
            post.hints.insert(QStringLiteral("suppress-sound"), true);
        if (event.ringing)
            post.timeoutMs = 0; // as long as it rings
        // The phone's own words: what they do is its app's to know.
        for (const auto& [has, action, label] : {std::tuple(event.positive, QStringLiteral("positive"), texts.positive), std::tuple(event.negative, QStringLiteral("negative"), texts.negative)}) {
            if (const QString words = cleanText(label, kActionLength); has && !words.isEmpty())
                post.actions << action << words;
        }
        const bool whatsApp = kWhatsApp.contains(texts.app);
        if (!event.ringing && (whatsApp || texts.app == kMessenger))
            post.actions << QStringLiteral("web") << (whatsApp ? tr("Reply in WhatsApp Web") : tr("Reply in Messenger"));
        post.click = [this, address, key, whatsApp, who = cleanText(texts.subtitle, kTitleLength).isEmpty() ? title : QString()](const QString& action) {
            if (action == QLatin1String("web")) {
                // The conversation itself, when the contacts say without a doubt whose it is; else the page, where the person finds it.
                const QString number = whatsApp ? m_texts.worldNumberOf(address, who) : QString();
                m_notices.open(!whatsApp ? QStringLiteral("https://www.facebook.com/messages")
                                         : number.isEmpty() ? QStringLiteral("https://web.whatsapp.com/") : QStringLiteral("https://web.whatsapp.com/send?phone=") + number);
            }
            if (action == QLatin1String("positive") || action == QLatin1String("negative"))
                act(address, key, action == QLatin1String("positive"));
        };
        note->post = post;
        // It changed there: the same message, and the same one who wrote it.
        if (!note->to.isEmpty())
            askAnswer(note->post);
        // Under a name and another line, it is a message of a group, which the phone gives no way to answer.
        if (texts.app != kMessages || event.kind != alerts::Event::Kind::Added || !cleanText(texts.subtitle, kTitleLength).isEmpty() || !m_texts.allowed(address)
            || m_texts.state(address) != PhoneTexts::State::Ready)
            return show(*note);
        note->held = true;
        QTimer::singleShot(kFindMs, this, [this, address, key] {
            if (Note* waiting = byKey(address, key); waiting && std::exchange(waiting->held, false))
                show(*waiting);
        });
        const mail::Heard heard{title, texts.message, QDateTime::fromString(texts.date, QStringLiteral("yyyyMMdd'T'HHmmss"))};
        m_texts.find(address, heard, [this, address, key](const QString& to) {
            Note* found = byKey(address, key);
            if (!found)
                return;
            const bool first = std::exchange(found->held, false);
            if (to.isEmpty()) {
                if (first)
                    show(*found);
                return;
            }
            found->to = to;
            askAnswer(found->post);
            if (!first)
                found->post.hints.insert(QStringLiteral("suppress-sound"), true); // it was heard when it came
            show(*found);
        });
    }

    void PhoneAlerts::askAnswer(Post& post) const {
        post.actions = QStringList{QStringLiteral("inline-reply"), tr("Reply")} + post.actions;
        post.hints.insert(QStringLiteral("x-kde-reply-placeholder-text"), tr("Reply to %1").arg(post.title));
        // It stays until the phone has taken the answer: a failure leaves it there, with what was typed.
        post.hints.insert(QStringLiteral("resident"), true);
    }

    void PhoneAlerts::show(Note& note) {
        note.held          = false;
        note.post.replaces = note.shown;
        m_notices.post(note.post, [this, address = note.address, key = note.key](uint shown) {
            if (Note* sent = byKey(address, key))
                sent->shown = shown;
            else
                m_notices.close(shown); // it left the phone meanwhile
        });
    }

    void PhoneAlerts::answered(uint shown, const QString& text) {
        const auto found = std::find_if(m_notes.cbegin(), m_notes.cend(), [shown](const Note& n) { return shown != 0 && n.shown == shown; });
        if (found == m_notes.cend() || found->to.isEmpty())
            return;
        QString answer = text.trimmed().left(kMaxReply);
        if (!answer.isEmpty() && answer.back().isHighSurrogate())
            answer.chop(1);
        if (answer.isEmpty())
            return;
        m_texts.send(found->address, found->to, answer, [self = QPointer(this), address = found->address, key = found->key, title = found->post.title](TextSession::End end) {
            if (!self)
                return;
            const QString name = self->m_bluetooth.name(address).isEmpty() ? tr("iPhone") : self->m_bluetooth.name(address);
            if (end == TextSession::End::Failed)
                return self->m_notices.say(tr("Your reply to %1 was not sent").arg(title),
                                           self->m_texts.state(address) == PhoneTexts::State::Away ? tr("“%1” is not connected.").arg(name) : tr("The phone did not take it."));
            // It may have left: said again without looking, it would be there twice.
            if (end == TextSession::End::Unknown)
                self->m_notices.say(tr("Your reply to %1 may not have been sent").arg(title), tr("“%1” did not confirm it. Look there before you send it again.").arg(name));
            const Note* note = self->byKey(address, key);
            if (note && note->shown)
                self->m_notices.close(note->shown);
        });
    }

    void PhoneAlerts::gone(const QString& address, quint32 id) {
        m_notes.removeIf([&](const Note& n) {
            if (n.address != address || n.id != id)
                return false;
            if (n.shown)
                m_notices.close(n.shown);
            return true;
        });
    }

    void PhoneAlerts::act(const QString& address, const QString& key, bool positive) {
        const auto said = [this, address](const QString& error) {
            if (error.isEmpty())
                return;
            const QString name = m_bluetooth.name(address);
            m_notices.say(tr("“%1” did not do it").arg(name.isEmpty() ? tr("iPhone") : name), tr("The notification may have left it. Use the iPhone."));
        };
        const Note* note    = byKey(address, key);
        const auto  session = std::find_if(m_sessions.cbegin(), m_sessions.cend(), [&address](const AlertSession* s) { return s->phone().address == address; });
        if (!note || !note->id || session == m_sessions.cend())
            return said(QStringLiteral("gone"));
        (*session)->act(*note->id, positive, said);
    }

    void PhoneAlerts::drop(const QString& address) {
        m_since.remove(address);
        m_notes.removeIf([&](const Note& n) {
            if (n.address != address)
                return false;
            if (n.shown)
                m_notices.close(n.shown);
            return true;
        });
    }

} // namespace gf::connect
