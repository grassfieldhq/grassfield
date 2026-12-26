#pragma once

// Calls of a phone on this computer (R-6.14.1, CN-12 and CN-13): each call of a phone that may, as an activity the shell draws, with what can
// be done with it. The sound comes to this computer only when the person answers here or asks for it: until then the phone is refused it, since
// a phone sends the sound of every call to a hands-free computer by itself, and the microphone with it.

#include "Activities.h"
#include "Bluetooth.h"
#include "Grants.h"
#include "MediaPause.h"
#include "Notices.h"
#include "Telephony.h"

#include <QHash>
#include <QObject>
#include <QTimer>

namespace gf::connect {

    // Whether two numbers are the same person's: "+237 6 99 12 34 56" and "699123456".
    bool sameNumber(const QString& a, const QString& b);

    class Calls : public QObject {
        Q_OBJECT

      public:
        struct Phone {
            QString address;
            QString name;
            bool    allowed = true;
        };

        Calls(Telephony& telephony, Activities& activities, Notices& notices, Grants& grants, Bluetooth& bluetooth, MediaPause& media, QObject* parent = nullptr);
        // Each phone may bring the sound here again as before Connect.
        ~Calls() override;

        // The calls of this phone show here.
        bool showsFrom(const QString& address) const;
        // The phones connected now, by name.
        QList<Phone> phones() const;
        // "" when it was done, "unknown" when no such phone is connected, "failed" when it could not be written.
        QString setAllowed(const QString& address, bool on);

        // What the person asked of the activity `key`; false when it is not a call's.
        bool act(const QString& key, const QString& action);

        // A paired phone says over the network who is calling: the name in its contacts, which Bluetooth does not carry. When the call
        // is not here over Bluetooth, a notification says it.
        void announced(const QString& device, const QString& number, const QString& name);

        static constexpr int kSoundMs    = 1500;   // the phone brings the sound by itself after an answer here; later it is asked
        static constexpr int kAloneMs    = 800;    // a call can be announced over the network before it rings over Bluetooth
        static constexpr int kKnownMs    = 120000; // how long a name is kept for the call to come; a call keeps its own to its end
        static constexpr int kMaxKnown   = 10;
        static constexpr int kResumeMs   = 700;

      signals:
        void changed(); // phones()

      private:
        struct Sound {
            bool    wanted  = false; // asked here, during the calls that are going on
            QTimer* waiting = nullptr;
        };
        struct Known {
            QString number;
            QString name;
            qint64  at = 0;
        };

        void    arrived(const QString& gateway);
        void    show(const Call& call);
        void    showAll(const QString& gateway);
        void    ended(const QString& call, const QString& gateway);
        void    want(const QString& gateway);
        void    follow(); // pauses and resumes the media
        bool    may(const QString& gateway) const;
        QString phoneName(const QString& gateway) const;
        QString caller(const Call& call);
        void    forget(); // the names of callers, once they are old
        // Tells the person when the phone refused.
        Telephony::Done orSay(const QString& gateway, const QString& title);

        Telephony&              m_telephony;
        Activities&             m_activities;
        Notices&                m_notices;
        Grants&                 m_grants;
        Bluetooth&              m_bluetooth;
        MediaPause&             m_media;
        QHash<QString, Sound>   m_sound; // by gateway
        QHash<QString, qint64>  m_since; // by call: when it was answered (Unix ms)
        QHash<QString, QString> m_callers; // by call: the name found for it, kept as long as the call
        QList<Known>            m_known;
        QTimer                  m_forget;
        QTimer                  m_resume;
        qint64                  m_shownAt = 0; // when a call was last shown
    };

} // namespace gf::connect
