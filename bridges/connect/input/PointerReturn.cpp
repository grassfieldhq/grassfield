#include "PointerReturn.h"

#include <QDBusArgument>
#include <QDBusConnectionInterface>
#include <QPointF>

namespace gf::connect {

    namespace {
        const QString kPath     = QStringLiteral("/org/freedesktop/portal/desktop");
        const QString kBackend  = QStringLiteral("org.freedesktop.impl.portal.InputCapture");
        const QString kMonitor  = QStringLiteral("grassfield-connect-monitor");
        const QString kNumber   = QStringLiteral("activation_id");
        const QString kPosition = QStringLiteral("cursor_position");
        constexpr int kMaxCaptures = 16;
    }

    PointerReturn::PointerReturn(const QString& engine, const QString& backend, QObject* parent) : QObject(parent), m_engine(engine), m_backend(backend) {
        m_ear.heard = [this](const QDBusMessage& message) { onRelease(message); };
    }

    PointerReturn::~PointerReturn() {
        m_ear.heard = nullptr;
        QDBusConnection::disconnectFromBus(kMonitor);
    }

    bool PointerReturn::start() {
        QDBusConnection bus = QDBusConnection::sessionBus();
        bus.connect(m_backend, kPath, kBackend, QStringLiteral("Activated"), this, SLOT(onActivated(QDBusMessage)));
        for (const char* over : {"Deactivated", "Disabled"})
            bus.connect(m_backend, kPath, kBackend, QLatin1String(over), this, SLOT(onOver(QDBusMessage)));

        QDBusConnection ear = QDBusConnection::connectToBus(QDBusConnection::SessionBus, kMonitor);
        if (!ear.isConnected() || !ear.registerVirtualObject(QStringLiteral("/"), &m_ear, QDBusConnection::SubPath))
            return false;
        QDBusMessage become = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus.Monitoring"),
                                                             QStringLiteral("BecomeMonitor"));
        become.setArguments({QStringList{QStringLiteral("type='method_call',path='%1',interface='org.freedesktop.portal.InputCapture',member='Release'").arg(kPath)}, 0u});
        return ear.call(become).type() == QDBusMessage::ReplyMessage;
    }

    void PointerReturn::onActivated(const QDBusMessage& message) {
        const QString     session = message.arguments().value(0).value<QDBusObjectPath>().path();
        const QVariantMap options = qdbus_cast<QVariantMap>(message.arguments().value(1));
        if (m_captures.size() >= kMaxCaptures)
            m_captures.clear();
        if (options.contains(kNumber))
            m_captures.insert(session, options.value(kNumber).toUInt());
    }

    void PointerReturn::onOver(const QDBusMessage& message) { m_captures.remove(message.arguments().value(0).value<QDBusObjectPath>().path()); }

    void PointerReturn::onRelease(const QDBusMessage& message) {
        const auto        session = message.arguments().value(0).value<QDBusObjectPath>();
        const QVariantMap options = qdbus_cast<QVariantMap>(message.arguments().value(1));
        QDBusConnection   bus     = QDBusConnection::sessionBus();
        if (options.contains(kNumber) || !m_captures.contains(session.path()) || message.service() != bus.interface()->serviceOwner(m_engine).value())
            return;
        QVariantMap again{{kNumber, m_captures.value(session.path())}};
        if (const QVariant position = options.value(kPosition); position.canConvert<QDBusArgument>())
            again.insert(kPosition, qdbus_cast<QPointF>(position));
        QDBusMessage call = QDBusMessage::createMethodCall(m_backend, kPath, kBackend, QStringLiteral("Release"));
        call.setArguments({QVariant::fromValue(session), QString(), again});
        call.setAutoStartService(false);
        bus.asyncCall(call);
    }

} // namespace gf::connect
