#include "BluetoothNames.h"

#include "Device.h"

#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>

namespace gf::connect {

    namespace {
        using Interfaces              = QMap<QString, QVariantMap>;
        using Objects                 = QMap<QDBusObjectPath, Interfaces>;
        constexpr int kMaxNameLength = 64;
    }

    BluetoothNames::BluetoothNames(const QDBusConnection& systemBus, QObject* parent) : QObject(parent), m_bus(systemBus) {
        qDBusRegisterMetaType<Interfaces>();
        qDBusRegisterMetaType<Objects>();
    }

    void BluetoothNames::ask(const QString& address) {
        QDBusMessage message = QDBusMessage::createMethodCall(QStringLiteral("org.bluez"), QStringLiteral("/"), QStringLiteral("org.freedesktop.DBus.ObjectManager"),
                                                              QStringLiteral("GetManagedObjects"));
        message.setAutoStartService(false);
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, address] {
            watcher->deleteLater();
            const QDBusPendingReply<Objects> reply = *watcher;
            if (reply.isError())
                return;
            for (const Interfaces& interfaces : reply.value()) {
                const QVariantMap device = interfaces.value(QStringLiteral("org.bluez.Device1"));
                if (device.value(QStringLiteral("Address")).toString().compare(address, Qt::CaseInsensitive) != 0)
                    continue;
                const QString name = cleanText(device.value(QStringLiteral("Alias")).toString(), kMaxNameLength);
                if (name.isEmpty() || name == m_names.value(address))
                    return;
                m_names.insert(address, name);
                emit known(address);
                return;
            }
        });
    }

} // namespace gf::connect
