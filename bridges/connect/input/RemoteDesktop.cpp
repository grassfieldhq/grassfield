#include "RemoteDesktop.h"

#include "Log.h"

#include <QDBusConnectionInterface>
#include <QDBusError>

#include <unistd.h>

namespace gf::connect {

    namespace {
        const QString  kPath = QStringLiteral("/org/freedesktop/portal/desktop");
        constexpr uint kDone = 0, kRefused = 2;
    }

    QString senderOf(const QString& sessionPath) {
        const QString start = kPath + QStringLiteral("/session/");
        if (!sessionPath.startsWith(start))
            return {};
        const QString sender = sessionPath.mid(start.size()).section(QLatin1Char('/'), 0, 0);
        return sender.isEmpty() ? QString() : QLatin1Char(':') + QString(sender).replace(QLatin1Char('_'), QLatin1Char('.'));
    }

    RemoteDesktop::RemoteDesktop(const QDBusConnection& bus, const QString& engine, InputServer& server, VirtualInput& input, Typist& typist, QObject* parent)
        : QObject(parent), m_bus(bus), m_engine(engine), m_server(server), m_input(input), m_typist(typist) {}

    bool RemoteDesktop::serve() {
        // The one before this one may still be leaving.
        return m_bus.registerObject(kPath, this, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportAllProperties)
            && m_bus.interface()->registerService(QLatin1String(kInputService), QDBusConnectionInterface::ReplaceExistingService, QDBusConnectionInterface::AllowReplacement).value() == QDBusConnectionInterface::ServiceRegistered;
    }

    bool RemoteDesktop::mayAsk(const QString& session) const {
        const QString sender = senderOf(session);
        return !sender.isEmpty() && sender == m_bus.interface()->serviceOwner(m_engine).value();
    }

    uint RemoteDesktop::CreateSession(const QDBusObjectPath&, const QDBusObjectPath& session, const QString&, const QVariantMap&, QVariantMap&) {
        if (!mayAsk(session.path()) || m_sessions.contains(session.path()) || m_sessions.size() >= kMaxSessions) {
            log(QStringLiteral("input: an application asked to control this computer: refused"));
            return kRefused;
        }
        auto* object = new PortalSession(this);
        connect(object, &PortalSession::closing, this, [this, path = session.path()] { forget(path); });
        m_bus.registerObject(session.path(), object, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals | QDBusConnection::ExportAllProperties);
        m_sessions.insert(session.path(), {object, false});
        return kDone;
    }

    uint RemoteDesktop::SelectDevices(const QDBusObjectPath&, const QDBusObjectPath& session, const QString&, const QVariantMap&, QVariantMap&) {
        return m_sessions.contains(session.path()) ? kDone : kRefused;
    }

    uint RemoteDesktop::Start(const QDBusObjectPath&, const QDBusObjectPath& session, const QString&, const QString&, const QVariantMap&, QVariantMap& results) {
        if (!m_sessions.contains(session.path()))
            return kRefused;
        m_sessions[session.path()].started = true;
        results.insert(QStringLiteral("devices"), deviceTypes());
        log(QStringLiteral("input: a device may move the pointer and type"));
        return kDone;
    }

    QDBusUnixFileDescriptor RemoteDesktop::ConnectToEIS(const QDBusObjectPath& session, const QString&, const QVariantMap&) {
        const int fd = started(session) ? m_server.connectClient() : -1;
        if (fd < 0) {
            sendErrorReply(QDBusError::AccessDenied, QStringLiteral("no such session"));
            return {};
        }
        QDBusUnixFileDescriptor out;
        out.giveFileDescriptor(fd);
        return out;
    }

    void RemoteDesktop::NotifyPointerMotion(const QDBusObjectPath& session, const QVariantMap&, double dx, double dy) {
        if (!acts(session))
            return;
        m_input.move(dx, dy);
        m_input.done();
    }

    void RemoteDesktop::NotifyPointerButton(const QDBusObjectPath& session, const QVariantMap&, int button, uint state) {
        if (!acts(session) || button < 0)
            return;
        m_input.button(uint32_t(button), state != 0);
        m_input.done();
    }

    void RemoteDesktop::NotifyPointerAxis(const QDBusObjectPath& session, const QVariantMap&, double dx, double dy) {
        if (!acts(session))
            return;
        m_input.scroll(dx, dy);
        m_input.done();
    }

    void RemoteDesktop::NotifyKeyboardKeycode(const QDBusObjectPath& session, const QVariantMap&, int keycode, uint state) {
        if (!acts(session) || keycode < 0)
            return;
        m_typist.key(uint32_t(keycode), state != 0);
        m_input.done();
    }

    void RemoteDesktop::forget(const QString& session) {
        const Session gone = m_sessions.take(session);
        if (!gone.object)
            return;
        m_bus.unregisterObject(session);
        gone.object->deleteLater();
        m_server.releaseAll();
    }

} // namespace gf::connect
