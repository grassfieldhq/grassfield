#pragma once

// The RemoteDesktop portal's backend, for the engine alone (ADR-0093, lot C6): xdg-desktop-portal passes here what the engine asks before it
// may move a pointer, and Hyprland's own backend does not offer it. The person's answer is a switch in Settings > Connect, given once for a
// device: until one has it, this program does not run. Any other application is refused, as it is without Grassfield.

#include "InputServer.h"

#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusObjectPath>
#include <QDBusUnixFileDescriptor>
#include <QHash>
#include <QVariantMap>

namespace gf::connect {

    inline constexpr const char* kInputService = "org.freedesktop.impl.portal.desktop.grassfield_connect";

    // The program that owns a session of the portal, from the session's path: ".../session/1_42/token" is ":1.42".
    QString senderOf(const QString& sessionPath);

    // org.freedesktop.impl.portal.Session, one for each.
    class PortalSession : public QObject {
        Q_OBJECT
        Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Session")
        Q_PROPERTY(uint version READ version)

      public:
        using QObject::QObject;
        uint version() const { return 1; }

      public slots:
        Q_SCRIPTABLE void Close() { emit closing(); }

      signals:
        void closing();
    };

    class RemoteDesktop : public QObject, protected QDBusContext {
        Q_OBJECT
        Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.RemoteDesktop")
        Q_PROPERTY(uint AvailableDeviceTypes READ deviceTypes)
        Q_PROPERTY(uint version READ version)

      public:
        // `engine`: the bus name whose owner may ask.
        RemoteDesktop(const QDBusConnection& bus, const QString& engine, InputServer& server, VirtualInput& input, Typist& typist, QObject* parent = nullptr);

        // Registers the object, then the name.
        bool serve();
        uint deviceTypes() const { return 3; } // a keyboard and a pointer
        uint version() const { return 2; }

        static constexpr int kMaxSessions = 8;

      public slots:
        Q_SCRIPTABLE uint CreateSession(const QDBusObjectPath& handle, const QDBusObjectPath& session, const QString& app, const QVariantMap& options, QVariantMap& results);
        Q_SCRIPTABLE uint SelectDevices(const QDBusObjectPath& handle, const QDBusObjectPath& session, const QString& app, const QVariantMap& options, QVariantMap& results);
        Q_SCRIPTABLE uint Start(const QDBusObjectPath& handle, const QDBusObjectPath& session, const QString& app, const QString& window, const QVariantMap& options, QVariantMap& results);
        Q_SCRIPTABLE QDBusUnixFileDescriptor ConnectToEIS(const QDBusObjectPath& session, const QString& app, const QVariantMap& options);
        // What the engine sends in the moment before it is connected.
        Q_SCRIPTABLE void NotifyPointerMotion(const QDBusObjectPath& session, const QVariantMap& options, double dx, double dy);
        Q_SCRIPTABLE void NotifyPointerButton(const QDBusObjectPath& session, const QVariantMap& options, int button, uint state);
        Q_SCRIPTABLE void NotifyPointerAxis(const QDBusObjectPath& session, const QVariantMap& options, double dx, double dy);
        Q_SCRIPTABLE void NotifyKeyboardKeycode(const QDBusObjectPath& session, const QVariantMap& options, int keycode, uint state);

      private:
        struct Session {
            PortalSession* object  = nullptr;
            bool           started = false;
        };
        bool mayAsk(const QString& session) const;
        bool started(const QDBusObjectPath& session) const { return m_sessions.value(session.path()).started; }
        bool acts(const QDBusObjectPath& session) const { return m_server.isOpen() && started(session); }
        void forget(const QString& session);

        QDBusConnection         m_bus;
        QString                 m_engine;
        InputServer&            m_server;
        VirtualInput&           m_input;
        Typist&                 m_typist;
        QHash<QString, Session> m_sessions;
    };

} // namespace gf::connect
