#include "Advertisement.h"

#include "AlertProtocol.h"
#include "Log.h"

#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusVariant>

namespace gf::connect {

    namespace {
        const QString kRoot       = QStringLiteral("/org/grassfield/Connect1/Advertisement");
        const QString kInterface  = QStringLiteral("org.bluez.LEAdvertisement1");
        const QString kManager    = QStringLiteral("org.bluez.LEAdvertisingManager1");
        const QString kProperties = QStringLiteral("org.freedesktop.DBus.Properties");
    }

    Advertisement::Advertisement(const QDBusConnection& systemBus, QObject* parent) : QDBusVirtualObject(parent), m_bus(systemBus) {
        m_bus.registerVirtualObject(kRoot, this, QDBusConnection::SubPath);
        m_retry.setSingleShot(true);
        m_retry.setInterval(kRetryMs);
        connect(&m_retry, &QTimer::timeout, this, &Advertisement::put);
    }

    Advertisement::~Advertisement() {
        set({});
        m_bus.unregisterObject(kRoot, QDBusConnection::UnregisterTree);
    }

    void Advertisement::set(const Wish& wish) {
        if (wish == m_wish)
            return;
        m_wish = wish;
        put();
    }

    QVariantMap Advertisement::properties() const {
        QVariantMap out{{QStringLiteral("Type"), QStringLiteral("peripheral")},
                        {QStringLiteral("SolicitUUIDs"), QStringList{alerts::kService}},
                        {QStringLiteral("Discoverable"), m_there.open}};
        if (m_there.open)
            out.insert(QStringLiteral("Includes"), QStringList{QStringLiteral("local-name")});
        return out;
    }

    // bluetoothd reads an advertisement once, as it takes it: another one is another object.
    void Advertisement::put() {
        m_retry.stop();
        if (m_there == m_wish)
            return;
        // A bluetoothd or an adapter that left took it along.
        if (!m_there.adapter.isEmpty() && m_there.owner == m_wish.owner) {
            QDBusMessage message = QDBusMessage::createMethodCall(m_there.owner, m_there.adapter, kManager, QStringLiteral("UnregisterAdvertisement"));
            message.setArguments({QVariant::fromValue(QDBusObjectPath(m_path))});
            m_bus.asyncCall(message);
        }
        m_there = m_wish;
        m_path.clear();
        if (m_wish.adapter.isEmpty() || m_wish.owner.isEmpty())
            return;
        m_path = kRoot + QLatin1Char('/') + QString::number(++m_number);
        QDBusMessage message = QDBusMessage::createMethodCall(m_wish.owner, m_wish.adapter, kManager, QStringLiteral("RegisterAdvertisement"));
        message.setArguments({QVariant::fromValue(QDBusObjectPath(m_path)), QVariantMap()});
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, path = m_path] {
            watcher->deleteLater();
            if (!watcher->isError() || path != m_path)
                return;
            log(QStringLiteral("this computer cannot be announced over Bluetooth: %1").arg(watcher->error().name()));
            m_there = {};
            m_retry.start();
        });
    }

    QString Advertisement::introspect(const QString&) const {
        return QStringLiteral("<interface name=\"org.bluez.LEAdvertisement1\"><method name=\"Release\"/><property name=\"Type\" type=\"s\" access=\"read\"/>"
                              "<property name=\"SolicitUUIDs\" type=\"as\" access=\"read\"/><property name=\"Discoverable\" type=\"b\" access=\"read\"/>"
                              "<property name=\"Includes\" type=\"as\" access=\"read\"/></interface>");
    }

    bool Advertisement::handleMessage(const QDBusMessage& message, const QDBusConnection& connection) {
        if (message.path() != m_path || message.service() != m_there.owner)
            return false;
        const QString asked = message.arguments().value(0).toString();
        if (message.interface() == kProperties && asked == kInterface) {
            const QVariantMap all = properties();
            if (message.member() == QLatin1String("GetAll"))
                return connection.send(message.createReply(QVariant::fromValue(all)));
            if (const QVariant one = all.value(message.arguments().value(1).toString()); message.member() == QLatin1String("Get") && one.isValid())
                return connection.send(message.createReply(QVariant::fromValue(QDBusVariant(one))));
            return false;
        }
        if (message.interface() == kInterface && message.member() == QLatin1String("Release")) {
            // The adapter was switched off, or another program needed its place: asked again in a while.
            m_there = {};
            m_path.clear();
            m_retry.start();
            return true;
        }
        return false;
    }

} // namespace gf::connect
