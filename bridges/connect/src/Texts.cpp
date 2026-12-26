#include "Texts.h"

#include "Log.h"
#include "Timers.h"

#include <QDBusArgument>
#include <QDBusMetaType>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QUuid>

#include <algorithm>
#include <utility>

namespace gf::connect {

    namespace {
        const QString kInterface = QStringLiteral("org.kde.kdeconnect.device.conversations");
        const QString kMessages  = QStringLiteral("messages");

        constexpr int kMaxAddresses = 50;
        constexpr int kMaxParts     = 20;
        constexpr int kPreview      = 200;
        constexpr int kLines        = 400;
        constexpr int kMaxThumbnail = 200 * 1024;

        qint64 now() { return QDeadlineTimer::current().deadline(); }
        bool   failed(const QDBusMessage& reply) { return reply.type() == QDBusMessage::ErrorMessage; }

        bool playable(const QString& mime) { return mime.startsWith(QLatin1String("image/")) || mime.startsWith(QLatin1String("video/")) || mime.startsWith(QLatin1String("audio/")); }

    }

    QJsonObject jsonOf(const Text& text) {
        static const QStringList states{QStringLiteral("received"), QStringLiteral("sent"), QStringLiteral("sending"), QStringLiteral("failed")};
        QJsonArray               parts;
        for (const TextPart& part : text.parts)
            parts.append(QJsonObject{{QStringLiteral("part"), part.part}, {QStringLiteral("file"), part.file}, {QStringLiteral("mime"), part.mime}, {QStringLiteral("thumbnail"), part.thumbnail}});
        return {{QStringLiteral("number"), text.number}, {QStringLiteral("date"), text.date}, {QStringLiteral("text"), text.body}, {QStringLiteral("state"), states.at(int(text.state))}, {QStringLiteral("parts"), parts}};
    }

    QJsonObject lastOf(const Text& text, const QJsonArray& people) {
        QJsonObject one = jsonOf(text);
        one.remove(QStringLiteral("parts"));
        one.insert(QStringLiteral("text"), cleanText(text.body, kPreview));
        one.insert(QStringLiteral("files"), text.parts.size());
        one.insert(QStringLiteral("thread"), text.thread);
        one.insert(QStringLiteral("read"), text.read || text.state != Text::State::Received);
        one.insert(QStringLiteral("people"), people);
        return one;
    }

    QDBusArgument& operator<<(QDBusArgument& argument, const TextAddress& address) {
        argument.beginStructure();
        argument << address.address;
        argument.endStructure();
        return argument;
    }

    const QDBusArgument& operator>>(const QDBusArgument& argument, TextAddress& address) {
        argument.beginStructure();
        argument >> address.address;
        argument.endStructure();
        return argument;
    }

    std::optional<Text> textOf(const QVariant& message) {
        if (!message.canConvert<QDBusArgument>())
            return {};
        const QDBusArgument argument = message.value<QDBusArgument>();
        // event, body, addresses, date, type, read, thread, number, SIM card, attachments (kdeconnect 26.12.0, ConversationMessage).
        if (argument.currentSignature() != QLatin1String("(isa(s)xiixixa(xsss))"))
            return {};
        Text   text;
        int    event = 0, type = 0, read = 0, number = 0;
        qint64 card  = 0;
        argument.beginStructure();
        argument >> event >> text.body;
        argument.beginArray();
        while (!argument.atEnd()) {
            TextAddress one;
            argument >> one;
            if (const QString address = cleanText(one.address, 80); !address.isEmpty() && text.addresses.size() < kMaxAddresses)
                text.addresses.append(address);
        }
        argument.endArray();
        argument >> text.date >> type >> read >> text.thread >> number >> card;
        text.number = number;
        argument.beginArray();
        while (!argument.atEnd()) {
            TextPart part;
            argument.beginStructure();
            argument >> part.part >> part.mime >> part.thumbnail >> part.file;
            argument.endStructure();
            part.mime = cleanText(part.mime, 80);
            if (part.thumbnail.size() > kMaxThumbnail)
                part.thumbnail.clear();
            if (text.parts.size() < kMaxParts && part.file.size() <= 200)
                text.parts.append(part);
        }
        argument.endArray();
        argument.endStructure();
        text.body = cleanLines(text.body, Texts::kMaxBody, kLines);
        text.read = read != 0;
        switch (type) {
            case 1: text.state = Text::State::Received; break;
            case 2: text.state = Text::State::Sent; break;
            case 4:
            case 6: text.state = Text::State::Sending; break;
            case 5: text.state = Text::State::Failed; break;
            default: return {}; // a draft is the phone's own business
        }
        if (text.addresses.isEmpty() || (text.body.isEmpty() && text.parts.isEmpty()))
            return {};
        return text;
    }

    QString writable(const QString& number) {
        QString out;
        int     digits = 0;
        for (const QChar c : number) {
            if (c >= QLatin1Char('0') && c <= QLatin1Char('9')) {
                out += c;
                ++digits;
            } else if ((c == QLatin1Char('+') && out.isEmpty()) || c == QLatin1Char('*') || c == QLatin1Char('#')) {
                out += c;
            } else if (!c.isSpace() && c != QLatin1Char('-') && c != QLatin1Char('.') && c != QLatin1Char('(') && c != QLatin1Char(')') && c != QLatin1Char('/')) {
                return {};
            }
        }
        return digits >= 2 && digits <= 20 ? out : QString();
    }

    Texts::Texts(Engine& engine, People& people, const QString& runtime, QObject* parent) : QObject(parent), m_engine(engine), m_people(people), m_runtime(runtime) {
        qDBusRegisterMetaType<TextAddress>();
        for (const char* signal : {"conversationCreated", "conversationUpdated"})
            m_engine.hear(kInterface, QLatin1String(signal), this, SLOT(onMessage(QDBusMessage)));
        m_engine.hear(kInterface, QStringLiteral("conversationLoaded"), this, SLOT(onLoaded(QDBusMessage)));
        m_engine.hear(kInterface, QStringLiteral("attachmentReceived"), this, SLOT(onFile(QDBusMessage)));
        QDir(m_runtime).removeRecursively();
        connect(&m_engine, &Engine::changed, this, [this] {
            const QStringList ids = m_phones.keys();
            for (const QString& id : ids) {
                if (!m_engine.may(id, kMessages))
                    clear(id);
            }
        });
        connect(&m_engine, &Engine::permitted, this, [this](const QString& id, const QString& permission, bool on) {
            if (permission == kMessages && !on)
                m_people.forget(id);
        });
        connect(&m_engine, &Engine::parted, this, [this](const QString& id) { m_people.forget(id); });
    }

    void Texts::clear(const QString& id) {
        if (m_phones.remove(id) > 0)
            emit changed(id, -1);
    }

    QJsonArray Texts::peopleOf(const QString& id, const QStringList& addresses) {
        QJsonArray out;
        for (const QString& address : addresses)
            out.append(QJsonObject{{QStringLiteral("number"), address}, {QStringLiteral("name"), m_people.nameOf(id, address)}});
        return out;
    }

    QJsonObject Texts::conversations(const QString& id) {
        if (!m_engine.may(id, kMessages))
            return {{QStringLiteral("state"), QStringLiteral("off")}, {QStringLiteral("threads"), QJsonArray()}};
        Phone& phone = m_phones[id];
        if (phone.askedAt == 0 || (!phone.ready && now() - phone.askedAt > kAskAgainMs)) {
            phone.askedAt = now();
            // What the engine already knows, then what the phone says: it answers with the last message of each conversation.
            m_engine.ask(id, {}, kInterface, QStringLiteral("activeConversations"), {}, [this, id](const QDBusMessage& reply) {
                if (failed(reply) || !m_phones.contains(id))
                    return;
                const QDBusArgument list = reply.arguments().value(0).value<QDBusArgument>();
                list.beginArray();
                while (!list.atEnd()) {
                    QDBusVariant one;
                    list >> one;
                    if (const auto text = textOf(one.variant())) {
                        m_phones[id].threads[text->thread].texts.insert({text->date, text->number}, *text);
                        m_phones[id].ready = true;
                    }
                }
                list.endArray();
                if (m_phones[id].ready)
                    emit changed(id, -1);
            });
            m_engine.ask(id, {}, kInterface, QStringLiteral("requestAllConversationThreads"), {}, [](const QDBusMessage&) {});
        }
        QList<const Text*> last;
        for (const Thread& thread : std::as_const(phone.threads)) {
            if (!thread.texts.isEmpty())
                last.append(&thread.texts.last());
        }
        std::sort(last.begin(), last.end(), [](const Text* a, const Text* b) { return a->date > b->date; });
        QJsonArray threads;
        for (const Text* text : std::as_const(last))
            threads.append(lastOf(*text, peopleOf(id, text->addresses)));
        return {{QStringLiteral("state"), phone.ready ? QStringLiteral("ready") : QStringLiteral("waiting")}, {QStringLiteral("threads"), threads}};
    }

    QJsonObject Texts::conversation(const QString& id, qint64 number, int count) {
        if (!m_engine.may(id, kMessages) || !m_phones.value(id).threads.contains(number))
            return {};
        Thread& thread = m_phones[id].threads[number];
        thread.opened  = true;
        count          = std::clamp(count, 1, kMaxMessages);
        // The engine keeps a thread of its own waiting for the phone at each request: one at a time.
        const bool waiting = thread.askedAt != 0 && now() - thread.askedAt < kAskAgainMs;
        if (!thread.whole && !waiting && (thread.texts.size() < count || thread.asked == 0)) {
            thread.asked   = count;
            thread.before  = int(thread.texts.size());
            thread.askedAt = now();
            m_engine.ask(id, {}, kInterface, QStringLiteral("requestConversation"), {QVariant::fromValue(number), 0, count}, [](const QDBusMessage&) {});
        }
        // In a group the phone names the one who wrote first (kdeconnect 26.12.0, ConversationModel).
        const auto withSender = [this, &id](QJsonObject one, const Text& text) {
            if (text.addresses.size() > 1 && text.state == Text::State::Received) {
                const QString name = m_people.nameOf(id, text.addresses.first());
                one.insert(QStringLiteral("from"), name.isEmpty() ? text.addresses.first() : name);
            }
            return one;
        };
        QJsonArray  messages;
        QStringList addresses;
        qsizetype   skip = std::max<qsizetype>(0, thread.texts.size() - count);
        for (const Text& text : std::as_const(thread.texts)) {
            addresses = text.addresses;
            if (skip-- <= 0)
                messages.append(withSender(jsonOf(text), text));
        }
        return {{QStringLiteral("thread"), number},
                {QStringLiteral("people"), peopleOf(id, addresses)},
                {QStringLiteral("messages"), messages},
                // A company that writes under a name has no number to write to.
                {QStringLiteral("answers"), addresses.size() > 1 || !writable(addresses.value(0)).isEmpty()},
                {QStringLiteral("more"), !thread.whole || thread.texts.size() > count}};
    }

    QJsonArray Texts::people(const QString& id) {
        QJsonArray out;
        if (!m_engine.may(id, kMessages))
            return out;
        for (const Person& person : m_people.of(id)) {
            for (const QString& number : person.numbers) {
                if (!writable(number).isEmpty())
                    out.append(QJsonObject{{QStringLiteral("name"), person.name}, {QStringLiteral("number"), number}});
            }
        }
        return out;
    }

    void Texts::onMessage(const QDBusMessage& message) {
        const QString id = m_engine.deviceOf(message);
        if (id.isEmpty() || !m_engine.may(id, kMessages))
            return;
        // A window asks for them; until then nothing is kept.
        const auto phone = m_phones.find(id);
        const auto text  = textOf(message.arguments().value(0).value<QDBusVariant>().variant());
        if (phone == m_phones.end() || !text || (!phone->threads.contains(text->thread) && phone->threads.size() >= kMaxThreads))
            return;
        Thread& thread = phone->threads[text->thread];
        thread.texts.insert({text->date, text->number}, *text);
        while (thread.texts.size() > (thread.opened ? kMaxMessages : 1))
            thread.texts.erase(thread.texts.begin());
        // Answered from what the engine had, without a word from the phone.
        if (thread.texts.size() >= thread.asked)
            thread.askedAt = 0;
        phone->ready = true;
        emit changed(id, text->thread);
    }

    // A round of answers ended: `conversationLoaded` comes after the signals of its messages.
    void Texts::onLoaded(const QDBusMessage& message) {
        const QString id    = m_engine.deviceOf(message);
        const qint64  which = message.arguments().value(0).toLongLong();
        const auto    phone = m_phones.find(id);
        if (phone == m_phones.end() || !phone->threads.contains(which))
            return;
        Thread& thread = phone->threads[which];
        if (thread.askedAt == 0)
            return;
        thread.askedAt = 0;
        // The engine's own count: what the phone gave in all. It did not grow: there is nothing older.
        const auto total = message.arguments().value(1).toULongLong();
        if (qulonglong(thread.before) >= total || thread.texts.size() >= kMaxMessages)
            thread.whole = true;
        thread.before = int(total);
        emit changed(id, which);
    }

    void Texts::answer(const QString& id, qint64 thread, const QString& body, Engine::Done done) {
        if (!m_engine.may(id, kMessages) || !m_phones.value(id).threads.contains(thread))
            return done(QStringLiteral("unknown"));
        if (body.trimmed().isEmpty() || body.size() > kMaxBody)
            return done(QStringLiteral("invalid"));
        m_engine.ask(id, {}, kInterface, QStringLiteral("replyToConversation"), {QVariant::fromValue(thread), body, QVariantList()},
                     [done](const QDBusMessage& reply) { done(failed(reply) ? QStringLiteral("failed") : QString()); });
    }

    void Texts::write(const QString& id, const QStringList& numbers, const QString& body, Engine::Done done) {
        if (!m_engine.may(id, kMessages))
            return done(QStringLiteral("unknown"));
        QVariantList to;
        for (const QString& number : numbers) {
            const QString one = writable(number);
            if (one.isEmpty())
                return done(QStringLiteral("invalid"));
            to.append(QVariant::fromValue(TextAddress{one}));
        }
        if (to.isEmpty() || to.size() > kMaxTo || body.trimmed().isEmpty() || body.size() > kMaxBody)
            return done(QStringLiteral("invalid"));
        m_engine.ask(id, {}, kInterface, QStringLiteral("sendWithoutConversation"), {QVariant(to), body, QVariantList()},
                     [done](const QDBusMessage& reply) { done(failed(reply) ? QStringLiteral("failed") : QString()); });
    }

    void Texts::file(const QString& id, qint64 part, const QString& name, Got got) {
        // Only what a message of this phone has, and that a viewer or a player opens.
        bool        known = false;
        const Phone phone = m_engine.may(id, kMessages) ? m_phones.value(id) : Phone();
        for (const Thread& thread : phone.threads) {
            for (const Text& text : thread.texts)
                known = known || std::any_of(text.parts.cbegin(), text.parts.cend(), [part, &name](const TextPart& p) { return p.part == part && p.file == name && playable(p.mime); });
        }
        if (!known || m_wanted.size() >= kMaxParts)
            return got(QStringLiteral("unknown"), {});
        auto* patience = new QTimer(this);
        patience->setSingleShot(true);
        connect(patience, &QTimer::timeout, this, [this, patience] {
            const auto late = std::find_if(m_wanted.begin(), m_wanted.end(), [patience](const Wanted& w) { return w.patience == patience; });
            if (late == m_wanted.end())
                return;
            const Wanted gone = *late;
            m_wanted.erase(late);
            retire(patience);
            gone.got(QStringLiteral("failed"), {});
        });
        patience->start(kFileMs);
        m_wanted.append({id, name, std::move(got), patience});
        m_engine.ask(id, {}, kInterface, QStringLiteral("requestAttachmentFile"), {QVariant::fromValue(part), name}, [](const QDBusMessage&) {});
    }

    // The engine leaves it in its cache folder, for good: it is taken from there to the session's own, which goes with the session.
    void Texts::onFile(const QDBusMessage& message) {
        const QString id   = m_engine.deviceOf(message);
        const QString path = message.arguments().value(0).toString();
        const QString name = message.arguments().value(1).toString();
        QString       kept;
        const auto    mine = [&id, &name](const Wanted& w) { return w.id == id && w.name == name; };
        if (std::none_of(m_wanted.cbegin(), m_wanted.cend(), mine))
            return;
        const QFileInfo info(path);
        if (info.isFile() && !info.isSymLink() && info.isAbsolute() && info.size() <= kMaxFile) {
            const QString folder = m_runtime + QLatin1Char('/') + QUuid::createUuid().toString(QUuid::Id128);
            const QString into   = folder + QLatin1Char('/') + info.fileName();
            if (QDir().mkpath(folder) && QFile::copy(path, into))
                kept = into;
            QFile::remove(path);
        }
        for (qsizetype i = m_wanted.size() - 1; i >= 0; --i) {
            if (!mine(m_wanted.at(i)))
                continue;
            const Wanted one = m_wanted.takeAt(i);
            retire(one.patience);
            one.got(kept.isEmpty() ? QStringLiteral("failed") : QString(), kept);
        }
    }

} // namespace gf::connect
