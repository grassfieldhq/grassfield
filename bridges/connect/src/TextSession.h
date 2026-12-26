#pragma once

// One iPhone's messages and contacts while it is connected, through obexd (org.bluez.obex on the session bus): its list, a whole text, an
// answer handed to it, and once a connection its contacts. The phone gives one of these sessions at a time, and none before its owner
// allowed this computer there: it is tried again, less and less often. What obexd writes for us is read and removed at once.

#include "People.h"
#include "TextProtocol.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QHash>
#include <QObject>
#include <QSet>
#include <QTimer>

#include <functional>

class QDBusPendingCallWatcher;

namespace gf::connect {

    class TextSession : public QObject {
        Q_OBJECT

      public:
        enum class State { Waiting, Refused, Ready };
        // How what was handed over ended: nothing was heard of it in time, it may have left.
        enum class End { Done, Failed, Unknown };

        // `owner`: obexd's own name on this bus. `folder`: of the session, for this person alone.
        TextSession(const QDBusConnection& bus, const QString& owner, const QString& address, const QString& folder, QObject* parent = nullptr);
        ~TextSession() override;

        State state() const { return m_state; }
        // Somebody looks at it: it is tried again now, if it was not just before.
        void hurry();
        // The list is read again; listed() follows. `whole`: all of it, else what may be new.
        void list(bool whole = false);
        // `then` is always told, also when this session goes meanwhile.
        void send(const QByteArray& letter, const std::function<void(End end)>& then);
        // The whole text of a message; nothing when the phone does not give it.
        void text(const QString& path, const std::function<void(const QString& text)>& got);
        void markRead(const QString& path);

        static constexpr int kFirstRetryMs = 5000;
        static constexpr int kLastRetryMs  = 120000;
        static constexpr int kHurryMs      = 15000;
        static constexpr int kConnectMs    = 60000;
        static constexpr int kAskMs        = 30000;
        static constexpr int kSendMs       = 20000;
        static constexpr int kTogetherMs   = 250; // several messages at once are one reading
        static constexpr int kMany         = 500;
        static constexpr int kFew          = 40;
        static constexpr int kMaxSeen      = 4096;
        static constexpr int kBookTries    = 3;
        static constexpr qint64 kMaxBook   = 32LL << 20;

      signals:
        void changed(); // state()
        // `whole`: these are all the phone gives.
        void listed(const QList<mail::Entry>& entries, bool whole);
        void contacts(const Contacts& contacts);

      private slots:
        void onAdded(const QDBusMessage& message);
        void onRemoved(const QDBusMessage& message);
        void onProperties(const QDBusMessage& message);

      private:
        using Answered = std::function<void(const QDBusMessage& reply)>;

        void ask(const QString& path, const QString& interface, const QString& method, const QVariantList& arguments, int timeout, const Answered& answered);
        void open();
        void close(const QString& session);
        void failed();
        void become(State state);
        void read(bool whole);
        void readBook();
        // Follows the transfer that `reply` begins, to its end.
        void follow(const QDBusMessage& reply, int timeout, const std::function<void(End end)>& then);
        void ended(const QString& transfer, End end);
        QString file() const; // a new name in our folder

        QDBusConnection m_bus;
        QString         m_owner;
        QString         m_address;
        QString         m_folder;
        QString         m_session; // obexd's object for the messages
        QString         m_book;    // and for the contacts
        State           m_state   = State::Waiting;
        bool            m_opening = false;
        bool            m_reading = false;
        bool            m_again   = false; // read once more after this reading
        bool            m_wholeNext = true;
        bool            m_booked  = false;
        int             m_bookTries = 0;
        int             m_retryMs = kFirstRetryMs;
        qint64          m_triedAt = 0;
        QTimer          m_retry;
        QTimer          m_soon;
        QTimer          m_bookRetry;
        QSet<QString>   m_seen; // the messages obexd has told of
        QSet<QString>   m_fresh; // of these, those that came while the list was read
        struct Followed {
            std::function<void(End end)> then;
            QTimer*                      patience = nullptr;
        };
        QHash<QString, Followed> m_followed;
        QHash<QString, End>      m_ends; // of transfers that ended before obexd's answer was read
    };

} // namespace gf::connect
