#pragma once

// org.grassfield.Connect1 (dbus/org.grassfield.Connect1.xml): what Settings and Files see of Connect.

#include "Engine.h"
#include "Notices.h"

#include <QDBusContext>
#include <QTimer>

namespace gf::connect {

    inline constexpr const char* kConnectService = "org.grassfield.Connect1";
    inline constexpr const char* kConnectPath    = "/org/grassfield/Connect1";

    // An address the person typed (R-6.14, "Connect by Address…"): an IPv4 or IPv6 address, or a host name.
    bool isAddress(const QString& address);

    class Service : public QObject, protected QDBusContext {
        Q_OBJECT
        Q_CLASSINFO("D-Bus Interface", "org.grassfield.Connect1")

      public:
        Service(Engine& engine, Notices& notices, QObject* parent = nullptr);

        static constexpr int kMaxAddresses = 16;
        // Several changes at once (a device that connects sends six signals) are one Changed.
        static constexpr int kChangedMs = 100;

      public slots:
        Q_SCRIPTABLE QString State() const;
        Q_SCRIPTABLE void    Refresh();
        Q_SCRIPTABLE void    RequestPairing(const QString& device);
        Q_SCRIPTABLE void    AnswerPairing(const QString& device, bool accept);
        Q_SCRIPTABLE void    Unpair(const QString& device);
        Q_SCRIPTABLE void    SetPermission(const QString& device, const QString& permission, bool on);
        Q_SCRIPTABLE void    Ring(const QString& device);
        Q_SCRIPTABLE void    AddAddress(const QString& address);
        Q_SCRIPTABLE void    RemoveAddress(const QString& address);

      signals:
        Q_SCRIPTABLE void Changed();

      private:
        // The answer to the call being served, given once the engine has answered.
        Engine::Done answer();
        void         refuse(const char* error);

        Engine&  m_engine;
        Notices& m_notices;
        QTimer   m_changed;
    };

} // namespace gf::connect
