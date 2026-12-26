#include "Bluetooth.h"

#include "AlertProtocol.h"
#include "Device.h"

#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QRegularExpression>

#include <algorithm>
#include <utility>

using Objects = QMap<QDBusObjectPath, QMap<QString, QVariantMap>>;

namespace gf::connect {

    namespace {
        const QString kBluez          = QStringLiteral("org.bluez");
        const QString kAdapter        = QStringLiteral("org.bluez.Adapter1");
        const QString kAdvertising    = QStringLiteral("org.bluez.LEAdvertisingManager1");
        const QString kDevice         = QStringLiteral("org.bluez.Device1");
        const QString kService        = QStringLiteral("org.bluez.GattService1");
        const QString kCharacteristic = QStringLiteral("org.bluez.GattCharacteristic1");
        const QString kObjects        = QStringLiteral("org.freedesktop.DBus.ObjectManager");
        const QString kProperties     = QStringLiteral("org.freedesktop.DBus.Properties");
        constexpr int kMaxNameLength  = 64;
        constexpr int kMaxServices    = 32;

        bool isPhonePath(const QString& path) {
            static const QRegularExpression pattern(QRegularExpression::anchoredPattern(QStringLiteral("/org/bluez/hci\\d{1,3}/dev(_[0-9A-F]{2}){6}")));
            return pattern.match(path).hasMatch();
        }
        bool isAddress(const QString& address) {
            static const QRegularExpression pattern(QRegularExpression::anchoredPattern(QStringLiteral("([0-9A-F]{2}:){5}[0-9A-F]{2}")));
            return pattern.match(address).hasMatch();
        }
        QString above(const QString& path) { return path.section(QLatin1Char('/'), 0, -2); }
        QString pathIn(const QVariant& value) { return value.value<QDBusObjectPath>().path(); }
    }

    Bluetooth::Bluetooth(const QDBusConnection& systemBus, QObject* parent) : QObject(parent), m_bus(systemBus) {
        qDBusRegisterMetaType<Interfaces>();
        qDBusRegisterMetaType<Objects>();
    }

    void Bluetooth::start() {
        if (!m_bus.isConnected())
            return;
        m_bus.connect(kBluez, QStringLiteral("/"), kObjects, QStringLiteral("InterfacesAdded"), this, SLOT(onAdded(QDBusMessage)));
        m_bus.connect(kBluez, QStringLiteral("/"), kObjects, QStringLiteral("InterfacesRemoved"), this, SLOT(onRemoved(QDBusMessage)));
        // Of these two alone: what a sensor or a headset measures does not wake this service.
        for (const QString& interface : {kAdapter, kDevice})
            m_bus.connect(kBluez, QString(), kProperties, QStringLiteral("PropertiesChanged"), {interface}, QString(), this, SLOT(onProperties(QDBusMessage)));
        m_bus.connect(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"), QStringLiteral("NameOwnerChanged"),
                      {kBluez}, QString(), this, SLOT(onOwner(QString, QString, QString)));
        // Asked without starting it, and without waiting: a computer without Bluetooth has no bluetoothd.
        QDBusMessage ask = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"),
                                                          QStringLiteral("GetNameOwner"));
        ask.setArguments({kBluez});
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(ask), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
            watcher->deleteLater();
            if (const QDBusPendingReply<QString> reply = *watcher; !reply.isError() && reply.value() != m_owner)
                onOwner(kBluez, {}, reply.value());
        });
    }

    QString Bluetooth::name(const QString& address) const {
        const auto found = std::find_if(m_phones.cbegin(), m_phones.cend(), [&address](const Phone& p) { return p.address == address; });
        return found == m_phones.cend() ? QString() : found->name;
    }

    QString Bluetooth::adapter() const {
        for (auto it = m_adapters.cbegin(); it != m_adapters.cend(); ++it) {
            if (it->on && it->advertises)
                return it.key();
        }
        return {};
    }

    void Bluetooth::beFound(bool on) {
        m_open = on;
        show();
    }

    // bluetoothd takes it back after some minutes: it is said again while it is wanted.
    void Bluetooth::show() {
        const auto say = [this](const QString& path, bool on) {
            QDBusMessage message = QDBusMessage::createMethodCall(m_owner, path, kProperties, QStringLiteral("Set"));
            message.setArguments({kAdapter, QStringLiteral("Discoverable"), QVariant::fromValue(QDBusVariant(on))});
            m_bus.asyncCall(message);
        };
        if (m_open && !m_adapters.value(adapter()).found && !adapter().isEmpty()) {
            m_shown                    = adapter();
            m_adapters[m_shown].found = true;
            say(m_shown, true);
        } else if (!m_open && !m_shown.isEmpty()) {
            const QString path = std::exchange(m_shown, QString());
            if (!m_owner.isEmpty() && m_adapters.contains(path))
                say(path, false);
        }
    }

    void Bluetooth::onOwner(const QString&, const QString&, const QString& now) {
        m_shown.clear();
        m_adapters.clear();
        m_phones.clear();
        m_services.clear();
        m_owner = now;
        emit changed();
        if (!now.isEmpty())
            read();
    }

    void Bluetooth::read() {
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(QDBusMessage::createMethodCall(m_owner, QStringLiteral("/"), kObjects, QStringLiteral("GetManagedObjects"))), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, owner = m_owner] {
            watcher->deleteLater();
            const QDBusPendingReply<Objects> reply = *watcher;
            if (reply.isError() || owner != m_owner)
                return;
            bool          news    = false;
            const Objects objects = reply.value();
            // By path: a phone comes before its services, and a service before its characteristics.
            for (auto it = objects.cbegin(); it != objects.cend(); ++it)
                news = take(it.key().path(), it.value()) || news;
            if (news)
                emit changed();
        });
    }

    bool Bluetooth::take(const QString& path, const Interfaces& interfaces) {
        bool news = false;
        if (interfaces.contains(kAdapter) || interfaces.contains(kAdvertising)) {
            Adapter next = m_adapters.value(path);
            if (const QVariant on = interfaces.value(kAdapter).value(QStringLiteral("Powered")); on.isValid())
                next.on = on.toBool();
            if (const QVariant alias = interfaces.value(kAdapter).value(QStringLiteral("Alias")); alias.isValid())
                next.name = cleanText(alias.toString(), kMaxNameLength);
            if (const QVariant found = interfaces.value(kAdapter).value(QStringLiteral("Discoverable")); found.isValid())
                next.found = found.toBool();
            if (const QVariant kind = interfaces.value(kAdapter).value(QStringLiteral("Class")); kind.isValid())
                next.kind = kind.toUInt();
            next.advertises = next.advertises || interfaces.contains(kAdvertising);
            news            = next != m_adapters.value(path);
            m_adapters.insert(path, next);
            if (m_open)
                show();
        }
        if (interfaces.contains(kDevice))
            news = takePhone(path, interfaces.value(kDevice)) || news;
        if (const QVariantMap service = interfaces.value(kService); service.value(QStringLiteral("UUID")).toString().toLower() == alerts::kService) {
            // Its place in the tree says whose it is, and its property says the same.
            if (m_phones.contains(above(path)) && pathIn(service.value(QStringLiteral("Device"))) == above(path) && m_services.size() < kMaxServices)
                m_services.insert(path, above(path));
        }
        if (const QVariantMap own = interfaces.value(kCharacteristic); !own.isEmpty() && m_services.contains(above(path)) && m_phones.contains(m_services.value(above(path)))) {
            Phone&        phone = m_phones[m_services.value(above(path))];
            const Phone   was   = phone;
            const QString uuid  = own.value(QStringLiteral("UUID")).toString().toLower();
            if (uuid == alerts::kSource)
                phone.source = path;
            else if (uuid == alerts::kControl)
                phone.control = path;
            else if (uuid == alerts::kData)
                phone.data = path;
            news = phone != was || news;
        }
        return news;
    }

    bool Bluetooth::takePhone(const QString& path, const QVariantMap& properties) {
        if (!isPhonePath(path) || (!m_phones.contains(path) && m_phones.size() >= kMaxPhones))
            return false;
        Phone next = m_phones.value(path);
        next.path  = path;
        if (const QVariant address = properties.value(QStringLiteral("Address")); address.isValid())
            next.address = address.toString().toUpper();
        if (!isAddress(next.address))
            return false;
        // The name is another machine's text (R12).
        if (const QVariant name = properties.value(QStringLiteral("Alias")); name.isValid())
            next.name = cleanText(name.toString(), kMaxNameLength);
        if (const QVariant paired = properties.value(QStringLiteral("Paired")); paired.isValid())
            next.paired = paired.toBool();
        if (const QVariant connected = properties.value(QStringLiteral("Connected")); connected.isValid())
            next.connected = connected.toBool();
        if (const QVariant uuids = properties.value(QStringLiteral("UUIDs")); uuids.isValid())
            next.offers = uuids.toStringList().contains(alerts::kService, Qt::CaseInsensitive);
        // Its maker, by the number the Bluetooth SIG gave, and that it is a phone, not a pair of earphones.
        if (const QString by = properties.value(QStringLiteral("Modalias")).toString(); !by.isEmpty())
            next.maker = by.startsWith(QLatin1String("bluetooth:v004Cp"), Qt::CaseInsensitive);
        if (const QVariant icon = properties.value(QStringLiteral("Icon")); icon.isValid())
            next.handset = icon.toString() == QLatin1String("phone");
        if (next == m_phones.value(path))
            return false;
        m_phones.insert(path, next);
        return true;
    }

    bool Bluetooth::forget(const QString& path, const QStringList& interfaces) {
        if (interfaces.contains(kAdapter))
            return m_adapters.remove(path) > 0;
        if (interfaces.contains(kAdvertising) && m_adapters.contains(path)) {
            m_adapters[path].advertises = false;
            return true;
        }
        if (interfaces.contains(kDevice)) {
            m_services.removeIf([&path](const std::pair<QString, QString>& service) { return service.second == path; });
            return m_phones.remove(path) > 0;
        }
        const QString service = interfaces.contains(kService) ? path : interfaces.contains(kCharacteristic) ? above(path) : QString();
        if (!m_services.contains(service))
            return false;
        // One piece gone: it cannot be used any more.
        Phone&      phone = m_phones[m_services.value(service)];
        const Phone was   = phone;
        phone.source = phone.control = phone.data = QString();
        if (service == path)
            m_services.remove(service);
        return phone != was;
    }

    void Bluetooth::onAdded(const QDBusMessage& message) {
        if (take(pathIn(message.arguments().value(0)), qdbus_cast<Interfaces>(message.arguments().value(1))))
            emit changed();
    }

    void Bluetooth::onRemoved(const QDBusMessage& message) {
        if (forget(pathIn(message.arguments().value(0)), message.arguments().value(1).toStringList()))
            emit changed();
    }

    void Bluetooth::onProperties(const QDBusMessage& message) {
        const QString path = message.path();
        // A signal can come before the first reading: that has it too.
        if (!m_phones.contains(path) && !m_adapters.contains(path))
            return;
        if (take(path, {{message.arguments().value(0).toString(), qdbus_cast<QVariantMap>(message.arguments().value(1))}}))
            emit changed();
    }

} // namespace gf::connect
