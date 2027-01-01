#pragma once

// The SMS and iMessages of an iPhone (ADR-0103 lot C7, CN-21): what Texts.h is to an Android phone, over Bluetooth and without an app. The
// phone gives a list of messages, not of conversations: they are put together by who is at the other end. Kept in memory while the phone
// is connected and the permission is on; nothing of a message is left on this computer.

#include "Bluetooth.h"
#include "Grants.h"
#include "People.h"
#include "PhoneBooks.h"
#include "TextSession.h"
#include "Texts.h"
#include "Units.h"

#include <QDBusServiceWatcher>
#include <QJsonArray>
#include <QJsonObject>
#include <QMap>
#include <QSet>
#include <QTimer>

#include <functional>

namespace gf::connect {

    class PhoneTexts : public QObject {
        Q_OBJECT

      public:
        // Refused: connected, and it does not give them; its owner has something to allow there.
        enum class State { Away, Waiting, Refused, Ready };

        // `folder`: of the session, for this service alone.
        PhoneTexts(Bluetooth& bluetooth, Grants& grants, Obex& obex, PhoneBooks& books, const QDBusConnection& sessionBus, const QString& folder, const Units& units,
                   QObject* parent = nullptr);
        ~PhoneTexts() override;

        // "AA:BB:CC:DD:EE:0F": a phone of these; the others have the engine's identifiers.
        static bool isOne(const QString& id);

        bool  allowed(const QString& address) const { return m_grants.texts().contains(address); }
        State state(const QString& address) const;
        // Those that can be written from now, by their address, with their names.
        QMap<QString, QString> phones() const;
        // False when it could not be written.
        bool setAllowed(const QString& address, bool on);
        // Somebody is adding a phone: it has to see at once what it gives its messages to.
        void invite(bool on);

        // As Texts.h, by the phone's address; the state can also be "refused".
        QJsonObject conversations(const QString& address);
        QJsonObject conversation(const QString& address, qint64 thread, int count);
        QJsonArray  people(const QString& address);
        // `done`: "" (the phone took it), "unknown", "invalid", "failed", or kUnconfirmed: the phone did not say what became of it, and it may have left.
        inline static const QString kUnconfirmed = QStringLiteral("unconfirmed");
        void answer(const QString& address, qint64 thread, const QString& text, const std::function<void(const QString& error)>& done);
        void write(const QString& address, const QStringList& numbers, const QString& text, const std::function<void(const QString& error)>& done);

        // Who wrote the message of a notification, as an address that can be answered; "" when it is not certain, at once or within kFindMs.
        void find(const QString& address, const mail::Heard& heard, const std::function<void(const QString& to)>& found);
        void send(const QString& address, const QString& to, const QString& text, const std::function<void(TextSession::End end)>& done);
        // The digits of the only number, written for the whole world, of the only one with this name in its contacts; "" otherwise.
        QString worldNumberOf(const QString& address, const QString& name) const;

        static constexpr int kFindMs     = 8000;
        static constexpr int kLookMs     = 700;
        static constexpr int kPollMs     = 15000; // while Messages is open
        static constexpr int kSettleMs   = 2000;  // the phone has put a message among those it sent
        static constexpr int kSameMs     = 180000;
        static constexpr int kMaxFetched = 12; // whole texts asked for at a time

      signals:
        void changed(const QString& address, qint64 thread); // `thread`: -1 for the list itself
        void stateChanged();

      private:
        struct Search {
            mail::Heard                         heard;
            std::function<void(const QString&)> found;
            qint64                              until = 0;
        };
        using Key = std::pair<qint64, qint64>; // the date, then the number
        struct Phone {
            TextSession*            session = nullptr;
            QMap<Key, mail::Entry>  entries;
            QHash<qint64, qint64>   dates; // number -> date, to find an entry
            QSet<qint64>            asked; // whose whole text was asked for
            QSet<qint64>            claimed; // each message has one notification
            Contacts                contacts;
            QList<Search>           searches;
            QTimer*                 look = nullptr;
        };

        void        review();
        void        drop(const QString& address);
        void        listed(const QString& address, const QList<mail::Entry>& entries, bool whole);
        void        search(const QString& address);
        QStringList namesOf(const Phone& phone, const mail::Entry& entry, const QString& address) const;
        QJsonArray  peopleOf(const Phone& phone, const mail::Entry& entry) const;
        Text        textOf(const mail::Entry& entry) const;
        void        sent(const QString& address, const QString& to, const QString& text);

        Bluetooth&            m_bluetooth;
        Grants&               m_grants;
        Obex&                 m_obex;
        PhoneBooks&           m_books;
        QDBusConnection       m_bus;
        QString               m_folder;
        HandsFree             m_handsFree;
        QHash<QString, Phone> m_phones; // by address: those allowed and connected
        QDBusServiceWatcher   m_window; // Messages
        QTimer                m_poll;
        QString               m_owner; // the obexd they were opened with
        qint64                m_mine     = 0; // the last number given to a message sent from here, below 0
        bool                  m_inviting = false;
    };

} // namespace gf::connect
