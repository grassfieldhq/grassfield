#pragma once

// The notifications of an iPhone, which gives them over Bluetooth by itself, without an app (cahier R-6.14.1, CN-16): each under its own
// app's name with the phone it comes from, its two actions under the phone's own words, gone here when gone there. This service of the
// phone takes no answer: an SMS or an iMessage is answered through its messages (PhoneTexts.h, CN-22), where the one who wrote is found.

#include "Advertisement.h"
#include "AlertSession.h"
#include "Bluetooth.h"
#include "Calls.h"
#include "Grants.h"
#include "Notices.h"
#include "PhoneTexts.h"

#include <QDateTime>

namespace gf::connect {

    class PhoneAlerts : public QObject {
        Q_OBJECT

      public:
        struct Phone {
            enum class State { Away, Waiting, Live }; // Waiting: connected, and silent until its owner allows it there

            QString address;
            QString name;
            bool    allowed = false;
            State   state   = State::Away;
            bool    connected = false;
        };

        PhoneAlerts(Bluetooth& bluetooth, Calls& calls, Notices& notices, Grants& grants, PhoneTexts& texts, QObject* parent = nullptr);

        // The paired phones that have the service or that say they are iPhones, and those the person added, by name.
        QList<Phone> phones() const;
        // This computer's Bluetooth is on and can be found by a phone.
        bool    available() const { return !m_bluetooth.adapter().isEmpty(); }
        QString here() const { return m_bluetooth.adapterName(); } // the name a phone shows for this computer
        bool    inviting() const { return m_invitation.isActive(); }

        // While it is on, this computer can be found by the phones around, and a phone paired from its own settings that comes with the
        // service is added.
        void invite(bool on);
        // "" when it was done, "unknown" for a phone that is not in phones(), "failed" when it could not be written.
        QString setAllowed(const QString& address, bool on);
        // Its messages, which PhoneTexts reads: the same answers.
        QString setTexts(const QString& address, bool on);

        static constexpr int kInviteMs = 5 * 60 * 1000;
        static constexpr int kMaxNotes = 64;
        // What a phone that came back has not told again by then is no longer on it.
        static constexpr int kReturnMs = 10000;
        // A message is shown without its answer field when the one who wrote was not found by then; the field can still come.
        static constexpr int kFindMs   = 1500;
        static constexpr int kMaxReply = 2000;

      signals:
        void changed(); // phones(), available(), here(), inviting()

      private:
        struct Note {
            QString                address;
            std::optional<quint32> id; // the phone's, while it is connected
            QString                key;
            uint                   shown = 0; // ours, 0 while it is being sent
            Post                   post  = {};
            bool                   held  = false; // not sent yet: the one who wrote is looked for
            QString                to    = {};    // whom an answer goes to
        };

        void  review();
        void  begin(const Bluetooth::Phone& phone);
        void  end(const QString& path);
        void  came(const QString& path, const alerts::Event& event, const alerts::Texts& texts, const QString& app);
        void  gone(const QString& address, quint32 id);
        void  show(Note& note);
        void  askAnswer(Post& post) const; // puts the field in it
        void  answered(uint shown, const QString& text);
        bool  known(const QString& address) const;
        void  act(const QString& address, const QString& key, bool positive);
        void  drop(const QString& address); // every notification of a phone that may no longer show any
        Note* byKey(const QString& address, const QString& key);

        Bluetooth&                    m_bluetooth;
        Calls&                        m_calls;
        Notices&                      m_notices;
        Grants&                       m_grants;
        PhoneTexts&                   m_texts;
        Advertisement                 m_advertisement;
        QTimer                        m_invitation;
        QStringList                   m_known; // the phones that had the service when the invitation began
        QHash<QString, AlertSession*> m_sessions; // by the phone's path
        QHash<QString, QDateTime>     m_since; // by address: what is older was seen on the phone
        QList<Note>                   m_notes; // oldest first
    };

} // namespace gf::connect
