#pragma once

// Two parts of an iPhone's messages that this service does not run itself (ADR-0093 lot C7): each is a unit of the user's systemd, bound to
// this one's, started only while it is needed.

#include "Bluetooth.h"

#include <QDBusConnection>
#include <QObject>
#include <QTimer>

#include <functional>

namespace gf::connect {

    // Says to systemd: `verb` is "StartUnit", "StopUnit" or "RestartUnit".
    using Units = std::function<void(const QString& unit, const QString& verb)>;

    // BlueZ's obexd, which carries messages and contacts. One that the person runs already is used as it is.
    class Obex : public QObject {
        Q_OBJECT

      public:
        Obex(const QDBusConnection& sessionBus, Units units, QObject* parent = nullptr);

        void    want(bool on);
        QString owner() const { return m_owner; } // "" while there is none

        static inline const QString kUnit = QStringLiteral("grassfield-connect-messages.service");

      signals:
        void changed();

      private slots:
        void onOwner(const QString& name, const QString& before, const QString& now);

      private:
        Units   m_units;
        QString m_owner;
        bool    m_known  = false; // whether there is one was answered
        bool    m_wanted = false;
        bool    m_ours   = false;
    };

    // An iPhone gives its messages to what says that it is hands-free equipment, as a car's, and to nothing else: while one is added or
    // allowed, this computer's Bluetooth says so. bluetoothd puts the computer's own kind back when it starts, or an adapter comes: it is
    // said again then.
    class HandsFree : public QObject {
        Q_OBJECT

      public:
        HandsFree(Bluetooth& bluetooth, Units units, QObject* parent = nullptr);

        void want(bool on);

        // Major class audio, minor class hands-free; the bits above say the services, which are bluetoothd's.
        static constexpr quint32 kClass    = 0x0408;
        static constexpr quint32 kClassMask = 0x1fff;
        static constexpr int     kAgainMs  = 10000;
        static constexpr int     kTries    = 5; // one after the other, for a bluetoothd that does not keep it
        static constexpr int     kHeldMs   = 60000; // the kind stayed: the next loss of it is a new one
        static inline const QString kUnit = QStringLiteral("grassfield-connect-class.service");

        // Tests only.
        void setTimes(int again, int held) {
            m_wait.setInterval(again);
            m_heldMs = held;
        }

      private:
        void review();

        Bluetooth& m_bluetooth;
        Units      m_units;
        QTimer     m_wait;
        QString    m_owner; // the bluetoothd it was tried with
        int        m_tried  = 0;
        int        m_heldMs = kHeldMs;
        qint64     m_since  = 0; // it says our kind, 0 when it does not
        bool       m_wanted = false;
        bool       m_ours   = false;
    };

} // namespace gf::connect
