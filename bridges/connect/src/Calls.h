#pragma once

// Calls of a phone on this computer (R-6.16.1, CN-12 and CN-13): each call of a phone that may, as an activity the shell draws, with what can
// be done with it. The sound comes to this computer only when the person answers here or asks for it: until then the phone is refused it, since
// a phone sends the sound of every call to a hands-free computer by itself, and the microphone with it.

#include "Activities.h"
#include "Bluetooth.h"
#include "CallLink.h"
#include "Grants.h"
#include "MediaPause.h"
#include "Notices.h"
#include "PhoneBooks.h"
#include "Telephony.h"

#include <QHash>
#include <QJsonArray>
#include <QObject>
#include <QSet>
#include <QTimer>

#include <optional>

namespace gf::connect {

    // Whether two numbers are the same person's: "+237 6 99 12 34 56" and "699123456".
    bool sameNumber(const QString& a, const QString& b);
    // The number to call in what was typed or is in a contact: "+237699123456" for "+237 (6) 99-12.34 56". "" for anything else, the codes that
    // change a line's settings among it ("*21*…#"): a call is all that is placed from here.
    QString dialable(const QString& typed);
    // Whether what was typed goes with a contact: the start of each of its words, in any order and without its accents, or three digits of the number at least.
    bool goesWith(const QString& typed, const QString& name, const QString& number);
    // Whether each word typed is one of its own, whole.
    bool isNamed(const QString& typed, const QString& name);

    class Calls : public QObject {
        Q_OBJECT

      public:
        struct Phone {
            QString address;
            QString name;
            bool    allowed = true;
            CallLink::State link = CallLink::State::Open; // its calls come here now, or why not
            bool    names   = true; // false: it does not give its contacts, and its calls show a number
            int     contacts = 0; // how many people it told of
        };

        Calls(Telephony& telephony, Activities& activities, Notices& notices, Grants& grants, Bluetooth& bluetooth, MediaPause& media, CallLink& link, PhoneBooks& books, QObject* parent = nullptr);
        // Each phone may bring the sound here again as before Connect.
        ~Calls() override;

        // Somebody who can be called from here, with the phone that has their number.
        struct Callee {
            QString name;
            QString number; // dialable()
            QString address;
        };
        // The phones a call can be placed with now, by name: theirs come here.
        QList<Phone> callers() const;
        // Their contacts whose name has each of these words at the start of one of its own, or whose number has these digits.
        QList<Callee> callees(const QString& words);
        // The same, as Search and Phone read them: [{name, number, phone: the address}].
        QJsonArray calleesFor(const QString& words);
        // The phone calls this number, and the sound comes here. `done`: "" once it took it, "unknown" for no such phone or number, "busy" during
        // another call, on any phone; the person is told of what does not work, a number that is none apart.
        void place(const QString& address, const QString& number, Telephony::Done done);

        // The calls of this phone show here.
        bool showsFrom(const QString& address) const;
        // One of them rings now.
        bool ringing(const QString& address) const;
        // The phones that have calls to give, by name.
        QList<Phone> phones() const;
        // "" when it was done, "unknown" when there is no such phone, "failed" when it could not be written.
        QString setAllowed(const QString& address, bool on);

        // What the person asked of the activity `key`; false when it is not a call's.
        bool act(const QString& key, const QString& action);

        // A paired phone says over the network who is calling: the name in its contacts, which Bluetooth does not carry. When the call
        // is not here over Bluetooth, a notification says it.
        void announced(const QString& device, const QString& number, const QString& name);

        // An iPhone notifies a call: who it is, as its owner knows them, and the app it comes by ("" for the phone's own). Its calls over
        // Bluetooth say a number at most, and nothing at all for an app's.
        void notified(const QString& address, quint32 id, const QString& who, const QString& app);
        // That notification left the phone; without a number, all of them: the phone itself left.
        void unnotified(const QString& address, std::optional<quint32> id = {});
        // The person answers in that notification, since the call was not in the menu bar: its sound comes here as soon as the phone's
        // calls do.
        void answers(const QString& address);
        // It did not: the phone refused, or the call was gone.
        void answerFailed(const QString& address);

        static constexpr int kAnswerMs   = 12000;  // after that, the person is told that the sound stayed there
        static constexpr int kSoundMs    = 1500;   // the phone brings the sound by itself after an answer here; later it is asked
        static constexpr int kAloneMs    = 800;    // a call can be announced over the network before it rings over Bluetooth
        static constexpr int kKnownMs    = 120000; // how long a name is kept for the call to come; a call keeps its own to its end
        static constexpr int kMaxKnown   = 10;
        static constexpr int kResumeMs   = 700;
        static constexpr int kPlacedMs   = 12000; // the call that was asked for is there by then
        static constexpr int kMaxCallees = 5;

        // Tests only.
        void setTimes(int placed) { m_placedMs = placed; }

      signals:
        void changed(); // phones()
        void shown(const QString& address); // one more call of this phone is in the menu bar

      private:
        struct Sound {
            bool    wanted  = false; // asked here, during the calls that are going on
            QTimer* placing = nullptr; // a call asked for here has not come yet
            QTimer* waiting = nullptr;
            int     dial    = 0; // which Dial it has not answered yet; its call may have been given up meanwhile
            QString to; // the number of the call asked for here
            Telephony::Done say; // tells the person that this call could not be placed
        };
        struct Ring {
            QString who;
            QString app;
            quint32 id = 0; // the notification's, on the phone
            qint64  at = 0;
        };
        // Answered in the phone's notification, and the sound not asked yet.
        struct Answer {
            QTimer*       timer = nullptr;
            QSet<QString> before; // the calls that were there and did not ring: another one was answered
        };
        struct Known {
            QString number;
            QString name;
            qint64  at = 0;
        };
        // Somebody in a phone's contacts, as callees() looks for them.
        struct Entry {
            QString     name;
            QStringList words;
            QStringList numbers; // dialable(), each once
        };

        const QList<Entry>& entries(const QString& address);
        void    arrived(const QString& gateway);
        void    unasked(const QString& gateway); // its sound came
        void    meet(); // asks the phones whose calls show here for their contacts
        void    came(const Call& call); // seen for the first time, or changed
        void    bring(const QString& gateway); // answered in the phone's notification
        QString addressOf(const QString& gateway) const;
        void    show(const Call& call);
        void    showAll(const QString& gateway);
        void    ended(const QString& call, const QString& gateway);
        void    want(const QString& gateway);
        void    unwant(const QString& gateway);
        void    await(const QString& gateway, int ms, bool asked); // its sound: then it is asked, then its absence is said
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
        CallLink&               m_link;
        PhoneBooks&             m_books;
        QHash<QString, Sound>   m_sound; // by gateway
        QHash<QString, qint64>  m_since; // by call: when it was answered (Unix ms)
        QHash<QString, QString> m_callers; // by call: the name found for it, kept as long as the call
        QHash<QString, Ring>    m_ringing; // by address: notified, and its call not seen yet
        QHash<QString, Ring>    m_rings;   // by call: what the phone's notification said of it
        QSet<QString>           m_seen;    // the calls
        QSet<QString>           m_nameless; // of these, those whose number was looked for once more
        QSet<QString>           m_met;     // by address: the phones whose contacts are needed
        QHash<QString, Answer>  m_answers; // by address
        QHash<QString, QList<Entry>> m_entries; // by address, from the first words typed until the contacts change
        QList<Known>            m_known;
        QTimer                  m_forget;
        QTimer                  m_resume;
        int                     m_placedMs = kPlacedMs;
        int                     m_dials    = 0;
        qint64                  m_shownAt = 0; // when a call was last shown
    };

} // namespace gf::connect
