#include "TextSession.h"

#include "Log.h"
#include "Timers.h"

#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusVariant>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QUuid>

#include <algorithm>
#include <memory>
#include <utility>

using Listing = QMap<QDBusObjectPath, QVariantMap>;

namespace gf::connect {

    namespace {
        const QString kClient     = QStringLiteral("org.bluez.obex.Client1");
        const QString kSession    = QStringLiteral("org.bluez.obex.Session1");
        const QString kTransfer   = QStringLiteral("org.bluez.obex.Transfer1");
        const QString kMessage    = QStringLiteral("org.bluez.obex.Message1");
        const QString kMessages   = QStringLiteral("org.bluez.obex.MessageAccess1");
        const QString kBook       = QStringLiteral("org.bluez.obex.PhonebookAccess1");
        const QString kRoot       = QStringLiteral("/org/bluez/obex");
        const QString kObjects    = QStringLiteral("org.freedesktop.DBus.ObjectManager");
        const QString kProperties = QStringLiteral("org.freedesktop.DBus.Properties");
        // A list and a letter name a folder in the one the session is in (BlueZ's org.bluez.obex.MessageAccess): the session goes there first.
        const QString kFolder     = QStringLiteral("telecom/msg");
        const QString kInbox      = QStringLiteral("inbox");
        const QString kSent       = QStringLiteral("sent");
        const QString kOutbox     = QStringLiteral("outbox");

        qint64  now() { return QDeadlineTimer::current().deadline(); }
        bool    isError(const QDBusMessage& reply) { return reply.type() == QDBusMessage::ErrorMessage; }
        QString pathIn(const QVariant& value) { return value.value<QDBusObjectPath>().path(); }

        // Read once and gone: a message is not left on this computer.
        QByteArray taken(const QString& path, qint64 most) {
            QFile            file(path);
            const QByteArray bytes = file.size() <= most && file.open(QIODevice::ReadOnly) ? file.read(most) : QByteArray();
            file.close();
            file.remove();
            return bytes;
        }

        // Says how a letter ended, once: a session that goes takes with it what nobody will hear of.
        struct Told {
            std::function<void(TextSession::End end)> then;
            QString                                   path;

            Told(std::function<void(TextSession::End end)> then, const QString& path) : then(std::move(then)), path(path) {}
            Told(const Told&) = delete;
            ~Told() { say(TextSession::End::Unknown); }
            void say(TextSession::End end) {
                if (!then)
                    return;
                QFile::remove(path);
                std::exchange(then, nullptr)(end);
            }
        };
    }

    TextSession::TextSession(const QDBusConnection& bus, const QString& owner, const QString& address, const QString& folder, QObject* parent)
        : QObject(parent), m_bus(bus), m_owner(owner), m_address(address), m_folder(folder) {
        qDBusRegisterMetaType<Listing>();
        m_bus.connect(m_owner, QStringLiteral("/"), kObjects, QStringLiteral("InterfacesAdded"), this, SLOT(onAdded(QDBusMessage)));
        m_bus.connect(m_owner, QStringLiteral("/"), kObjects, QStringLiteral("InterfacesRemoved"), this, SLOT(onRemoved(QDBusMessage)));
        m_bus.connect(m_owner, QString(), kProperties, QStringLiteral("PropertiesChanged"), {kTransfer}, QString(), this, SLOT(onProperties(QDBusMessage)));
        for (QTimer* timer : {&m_retry, &m_soon, &m_bookRetry})
            timer->setSingleShot(true);
        m_soon.setInterval(kTogetherMs);
        m_bookRetry.setInterval(kAskMs);
        connect(&m_retry, &QTimer::timeout, this, &TextSession::open);
        connect(&m_soon, &QTimer::timeout, this, [this] { read(std::exchange(m_wholeNext, false)); });
        connect(&m_bookRetry, &QTimer::timeout, this, &TextSession::readBook);
        open();
    }

    TextSession::~TextSession() {
        close(m_session);
        close(m_book);
    }

    void TextSession::ask(const QString& path, const QString& interface, const QString& method, const QVariantList& arguments, int timeout, const Answered& answered) {
        QDBusMessage message = QDBusMessage::createMethodCall(m_owner, path, interface, method);
        message.setArguments(arguments);
        message.setAutoStartService(false);
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message, timeout), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [watcher, answered] {
            watcher->deleteLater();
            answered(watcher->reply());
        });
    }

    void TextSession::become(State state) {
        if (state == m_state)
            return;
        m_state = state;
        emit changed();
    }

    void TextSession::open() {
        if (m_opening || !m_session.isEmpty())
            return;
        m_opening = true;
        m_triedAt = now();
        ask(kRoot, kClient, QStringLiteral("CreateSession"), {m_address, QVariantMap{{QStringLiteral("Target"), QStringLiteral("map")}}}, kConnectMs, [this](const QDBusMessage& reply) {
            m_opening = false;
            if (isError(reply))
                return failed();
            m_session = pathIn(reply.arguments().value(0));
            m_seen.clear();
            ask(m_session, kMessages, QStringLiteral("SetFolder"), {kFolder}, kAskMs, [this, session = m_session](const QDBusMessage& there) {
                if (session != m_session)
                    return;
                if (isError(there))
                    return failed();
                read(true);
            });
        });
    }

    void TextSession::close(const QString& session) {
        if (session.isEmpty())
            return;
        QDBusMessage message = QDBusMessage::createMethodCall(m_owner, kRoot, kClient, QStringLiteral("RemoveSession"));
        message.setArguments({QVariant::fromValue(QDBusObjectPath(session))});
        message.setAutoStartService(false);
        m_bus.send(message);
    }

    // The phone's owner has not allowed it, another computer has its messages, or it is leaving: it does not say which.
    void TextSession::failed() {
        close(std::exchange(m_session, QString()));
        m_reading = m_again = false;
        m_wholeNext         = true;
        m_soon.stop();
        const QStringList transfers = m_followed.keys();
        for (const QString& transfer : transfers)
            ended(transfer, End::Unknown);
        m_retry.start(m_retryMs);
        m_retryMs = std::min(2 * m_retryMs, kLastRetryMs);
        become(State::Refused);
    }

    void TextSession::hurry() {
        if (m_state == State::Ready || m_opening || !m_retry.isActive() || now() - m_triedAt < kHurryMs)
            return;
        m_retryMs = kFirstRetryMs;
        m_retry.stop();
        open();
    }

    void TextSession::list(bool whole) {
        m_wholeNext = m_wholeNext || whole;
        if (m_state != State::Ready)
            return;
        if (m_reading)
            m_again = true;
        else if (!m_soon.isActive())
            m_soon.start();
    }

    void TextSession::read(bool whole) {
        if (m_session.isEmpty() || m_reading)
            return;
        m_reading = true;
        m_again   = false;
        m_fresh.clear();
        const auto entries = [this](const QDBusMessage& reply, bool sent) {
            QList<mail::Entry> out;
            const Listing      listing = qdbus_cast<Listing>(reply.arguments().value(0));
            for (auto it = listing.cbegin(); it != listing.cend(); ++it) {
                if (!it.key().path().startsWith(m_session + QLatin1Char('/')))
                    continue;
                m_seen.insert(it.key().path());
                m_fresh.remove(it.key().path());
                if (const auto entry = mail::entryOf(it.key().path(), it.value(), sent))
                    out.append(*entry);
            }
            return out;
        };
        // The byte and the two are what obexd's filter wants, no other width.
        const QVariantMap filter{{QStringLiteral("MaxCount"), QVariant::fromValue(ushort(whole ? kMany : kFew))}, {QStringLiteral("SubjectLength"), QVariant::fromValue(uchar(mail::kListed))}};
        ask(m_session, kMessages, QStringLiteral("ListMessages"), {kInbox, filter}, kAskMs, [this, entries, filter, whole, session = m_session](const QDBusMessage& inbox) {
            if (session != m_session)
                return;
            if (isError(inbox))
                return failed();
            const QList<mail::Entry> received = entries(inbox, false);
            ask(m_session, kMessages, QStringLiteral("ListMessages"), {kSent, filter}, kAskMs, [this, entries, whole, received, session](const QDBusMessage& sent) {
                if (session != m_session)
                    return;
                // What was sent from the phone is more than an answer needs: without it the rest is good.
                const QList<mail::Entry> all = received + (isError(sent) ? QList<mail::Entry>() : entries(sent, true));
                m_reading                    = false;
                m_retryMs                    = kFirstRetryMs;
                const bool first             = m_state != State::Ready;
                if (m_seen.size() > kMaxSeen)
                    m_seen.clear();
                emit listed(all, whole);
                become(State::Ready);
                if (std::exchange(m_again, false) || !m_fresh.isEmpty())
                    list();
                if (first && !m_booked)
                    readBook();
            });
        });
    }

    // The contacts, once for each time it comes: the phone gives them in one file.
    void TextSession::readBook() {
        if (m_booked || !m_book.isEmpty() || m_session.isEmpty() || ++m_bookTries > kBookTries)
            return;
        const auto over = [this](bool done) {
            close(std::exchange(m_book, QString()));
            m_booked = done;
            if (!done)
                m_bookRetry.start();
        };
        ask(kRoot, kClient, QStringLiteral("CreateSession"), {m_address, QVariantMap{{QStringLiteral("Target"), QStringLiteral("pbap")}}}, kConnectMs, [this, over](const QDBusMessage& reply) {
            if (isError(reply))
                return over(false);
            m_book = pathIn(reply.arguments().value(0));
            ask(m_book, kBook, QStringLiteral("Select"), {QStringLiteral("int"), QStringLiteral("pb")}, kAskMs, [this, over](const QDBusMessage& selected) {
                if (isError(selected))
                    return over(false);
                const QString     path = file();
                const QVariantMap filter{{QStringLiteral("Format"), QStringLiteral("vcard30")},
                                         {QStringLiteral("Fields"), QStringList{QStringLiteral("FN"), QStringLiteral("N"), QStringLiteral("NICKNAME"), QStringLiteral("TEL"), QStringLiteral("EMAIL")}},
                                         {QStringLiteral("MaxCount"), QVariant::fromValue(ushort(People::kMaxPeople))}};
                ask(m_book, kBook, QStringLiteral("PullAll"), {path, filter}, kAskMs, [this, over, path](const QDBusMessage& pulled) {
                    follow(pulled, 4 * kAskMs, [this, over, path](End end) {
                        const QByteArray cards = taken(path, kMaxBook);
                        over(end == End::Done);
                        if (end == End::Done)
                            emit contacts(contactsOf(cards));
                    });
                });
            });
        });
    }

    QString TextSession::file() const {
        QDir().mkpath(m_folder);
        QFile::setPermissions(m_folder, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        return m_folder + QLatin1Char('/') + QUuid::createUuid().toString(QUuid::Id128);
    }

    void TextSession::send(const QByteArray& letter, const std::function<void(End end)>& then) {
        const QString path = file();
        QFile         out(path);
        if (m_state != State::Ready || letter.isEmpty() || !out.open(QIODevice::WriteOnly | QIODevice::NewOnly, QFile::ReadOwner | QFile::WriteOwner) || out.write(letter) != letter.size() || !out.flush()) {
            out.remove();
            return then(End::Failed);
        }
        out.close();
        const auto told = std::make_shared<Told>(then, path);
        ask(m_session, kMessages, QStringLiteral("PushMessage"), {path, kOutbox, QVariantMap{{QStringLiteral("Charset"), QStringLiteral("utf8")}}}, kSendMs,
            [this, told](const QDBusMessage& reply) { follow(reply, kSendMs, [told](End end) { told->say(end); }); });
    }

    void TextSession::text(const QString& path, const std::function<void(const QString& text)>& got) {
        if (m_state != State::Ready || !path.startsWith(m_session + QLatin1Char('/')))
            return got({});
        const QString into = file();
        ask(path, kMessage, QStringLiteral("Get"), {into, false}, kAskMs, [this, into, got](const QDBusMessage& reply) {
            follow(reply, kAskMs, [into, got](End end) {
                const QByteArray letter = taken(into, mail::kMaxBytes);
                got(end == End::Done ? mail::textIn(letter).value_or(QString()) : QString());
            });
        });
    }

    void TextSession::markRead(const QString& path) {
        if (m_state != State::Ready || !path.startsWith(m_session + QLatin1Char('/')))
            return;
        ask(path, kProperties, QStringLiteral("Set"), {kMessage, QStringLiteral("Read"), QVariant::fromValue(QDBusVariant(true))}, kAskMs, [](const QDBusMessage&) {});
    }

    void TextSession::follow(const QDBusMessage& reply, int timeout, const std::function<void(End end)>& then) {
        if (isError(reply)) {
            // No answer in time is not a refusal.
            const QString name = reply.errorName();
            return then(name == QLatin1String("org.freedesktop.DBus.Error.NoReply") || name == QLatin1String("org.freedesktop.DBus.Error.Timeout") ? End::Unknown : End::Failed);
        }
        const QString transfer = pathIn(reply.arguments().value(0));
        if (m_ends.contains(transfer))
            return then(m_ends.take(transfer));
        auto* patience = new QTimer(this);
        patience->setSingleShot(true);
        connect(patience, &QTimer::timeout, this, [this, transfer] { ended(transfer, End::Unknown); });
        patience->start(timeout);
        m_followed.insert(transfer, {then, patience});
    }

    void TextSession::ended(const QString& transfer, End end) {
        const auto found = m_followed.constFind(transfer);
        if (found == m_followed.cend()) {
            if (m_ends.size() >= 64)
                m_ends.clear();
            m_ends.insert(transfer, end);
            return;
        }
        const Followed over = *found;
        m_followed.erase(found);
        retire(over.patience);
        over.then(end);
    }

    void TextSession::onProperties(const QDBusMessage& message) {
        const QString path = message.path();
        if ((m_session.isEmpty() || !path.startsWith(m_session + QLatin1Char('/'))) && (m_book.isEmpty() || !path.startsWith(m_book + QLatin1Char('/'))))
            return;
        const QString status = qdbus_cast<QVariantMap>(message.arguments().value(1)).value(QStringLiteral("Status")).toString();
        if (status == QLatin1String("complete"))
            ended(path, End::Done);
        else if (status == QLatin1String("error"))
            ended(path, End::Failed);
    }

    // A message came: obexd has its number, and the list has the rest.
    void TextSession::onAdded(const QDBusMessage& message) {
        const QString path = pathIn(message.arguments().value(0));
        if (m_session.isEmpty() || !path.startsWith(m_session + QStringLiteral("/message")) || m_seen.contains(path))
            return;
        m_seen.insert(path);
        if (m_reading)
            m_fresh.insert(path);
        else
            list();
    }

    void TextSession::onRemoved(const QDBusMessage& message) {
        if (!message.arguments().value(1).toStringList().contains(kSession))
            return;
        const QString path = pathIn(message.arguments().value(0));
        if (path == m_book) {
            m_book.clear();
        } else if (path == m_session && !m_session.isEmpty()) {
            log(QStringLiteral("a phone ended its messages' session"));
            m_session.clear(); // nothing to close any more
            failed();
        }
    }

} // namespace gf::connect
