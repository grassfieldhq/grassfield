#include "TrayWatcher.h"

#include "DBusObjects.h"
#include "Protocol.h"

#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusServiceWatcher>
#include <QDBusVariant>

namespace gf::menubridge::tray {

    namespace {
        constexpr int kConfirmTimeoutMs = 2000;
        const QString kInvalidArgs      = QStringLiteral("org.freedesktop.DBus.Error.InvalidArgs");
        const QString kProperties       = QStringLiteral("org.freedesktop.DBus.Properties");

        QVariant property(const Items& items, const QString& name) {
            if (name == QLatin1String("RegisteredStatusNotifierItems"))
                return items.items();
            // Always true, as Quickshell's: an application that starts before the bar still registers its item.
            if (name == QLatin1String("IsStatusNotifierHostRegistered"))
                return true;
            if (name == QLatin1String("ProtocolVersion"))
                return 0;
            return {};
        }
    } // namespace

    QString Items::qualified(const QString& argument, const QString& sender) {
        const qsizetype slash   = argument.indexOf(QLatin1Char('/'));
        const QString   service = slash == 0 ? sender : slash < 0 ? argument : argument.first(slash);
        const QString   path    = slash < 0 ? QStringLiteral("/StatusNotifierItem") : argument.sliced(slash);
        return isValidBusName(service) && isValidObjectPath(path) ? service + path : QString();
    }

    bool Items::add(const QString& item) {
        if (item.isEmpty() || m_items.contains(item) || m_items.size() >= kMaxItems)
            return false;
        m_items.append(item);
        return true;
    }

    bool Items::addHost(const QString& host) {
        if (m_hosts.contains(host) || m_hosts.size() >= kMaxHosts)
            return false;
        m_hosts.append(host);
        return true;
    }

    QStringList Items::serviceGone(const QString& service) {
        QStringList gone;
        m_items.removeIf([&](const QString& item) {
            if (serviceOf(item) != service)
                return false;
            gone.append(item);
            return true;
        });
        return gone;
    }

    bool Items::hostGone(const QString& service) {
        return m_hosts.removeAll(service) > 0;
    }

    Answer handle(Items& items, const QString& interface, const QString& member, const QString& signature, const QVariantList& args, const QString& sender) {
        Answer a;
        if (interface == kProperties) {
            const QString of = args.isEmpty() ? QString() : args.at(0).toString();
            if (member == QLatin1String("GetAll") && signature == QLatin1String("s") && of == QLatin1String(kInterface)) {
                QVariantMap all;
                for (const char* name : {"RegisteredStatusNotifierItems", "IsStatusNotifierHostRegistered", "ProtocolVersion"})
                    all.insert(QLatin1String(name), property(items, QLatin1String(name)));
                a.reply  = true;
                a.values = {all};
                return a;
            }
            if (member == QLatin1String("Get") && signature == QLatin1String("ss") && of == QLatin1String(kInterface)) {
                if (const QVariant value = property(items, args.at(1).toString()); value.isValid()) {
                    a.reply  = true;
                    a.values = {QVariant::fromValue(QDBusVariant(value))};
                    return a;
                }
            }
            a.error   = member == QLatin1String("Set") ? QStringLiteral("org.freedesktop.DBus.Error.PropertyReadOnly") : QStringLiteral("org.freedesktop.DBus.Error.UnknownProperty");
            a.message = QStringLiteral("no such property to read or write");
            return a;
        }
        const bool item = member == QLatin1String("RegisterStatusNotifierItem");
        if (!item && member != QLatin1String("RegisterStatusNotifierHost")) {
            a.error   = QStringLiteral("org.freedesktop.DBus.Error.UnknownMethod");
            a.message = QStringLiteral("org.kde.StatusNotifierWatcher has no such method");
            return a;
        }
        if (signature != QLatin1String("s") || args.size() != 1) {
            a.error   = kInvalidArgs;
            a.message = QStringLiteral("%1 takes (s service)").arg(member);
            return a;
        }
        const QString argument = args.at(0).toString();
        const QString name     = item ? Items::qualified(argument, sender) : argument;
        if (name.isEmpty() || (!item && !isValidBusName(name))) {
            a.error   = kInvalidArgs;
            a.message = QStringLiteral("not a bus name or an object path");
            return a;
        }
        a.reply = true;
        if (item && items.add(name))
            a.item = name;
        else if (!item && items.addHost(name))
            a.host = name;
        return a;
    }

    QString interfaceXml() {
        return QStringLiteral(R"XML(  <interface name="org.kde.StatusNotifierWatcher">
    <method name="RegisterStatusNotifierItem"><arg name="service" type="s" direction="in"/></method>
    <method name="RegisterStatusNotifierHost"><arg name="service" type="s" direction="in"/></method>
    <property name="RegisteredStatusNotifierItems" type="as" access="read"/>
    <property name="IsStatusNotifierHostRegistered" type="b" access="read"/>
    <property name="ProtocolVersion" type="i" access="read"/>
    <signal name="StatusNotifierItemRegistered"><arg name="service" type="s"/></signal>
    <signal name="StatusNotifierItemUnregistered"><arg name="service" type="s"/></signal>
    <signal name="StatusNotifierHostRegistered"/>
    <signal name="StatusNotifierHostUnregistered"/>
  </interface>
)XML");
    }

    WatcherObject::WatcherObject(Changed changed) : m_bus(QString()), m_changed(std::move(changed)) {}

    void WatcherObject::setConnection(const QDBusConnection& connection) {
        if (m_watcher)
            return;
        m_bus     = connection;
        m_watcher = new QDBusServiceWatcher(this);
        m_watcher->setConnection(connection);
        m_watcher->setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
        QObject::connect(m_watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this](const QString& name) { gone(name); });
    }

    void WatcherObject::clear() {
        if (m_watcher)
            m_watcher->setWatchedServices({});
        m_items.clear();
    }

    QString WatcherObject::introspect(const QString& /*path*/) const {
        return interfaceXml();
    }

    bool WatcherObject::handleMessage(const QDBusMessage& message, const QDBusConnection& connection) {
        if (message.type() != QDBusMessage::MethodCallMessage)
            return true;
        const QString interface = message.interface();
        if (interface != kProperties) {
            if (answersByDefault(interface))
                return false;
            if (answerForeignCall(message, connection, QLatin1String(kInterface)))
                return true;
        }
        const Answer a = handle(m_items, interface, message.member(), message.signature(), message.arguments(), message.service());
        if (a.reply)
            sendReply(message, connection, a.values);
        else
            sendError(message, connection, a.error, a.message);
        if (!a.item.isEmpty()) {
            follow(Items::serviceOf(a.item));
            announce("StatusNotifierItemRegistered", {a.item});
            m_changed(m_items.items());
        }
        if (!a.host.isEmpty()) {
            follow(a.host);
            announce("StatusNotifierHostRegistered", {});
        }
        return true;
    }

    // Watches `service`, THEN asks the bus whether it is still there (ScreenSaver.cpp, handleMessage: a name that left before its
    // watch was made is never announced).
    void WatcherObject::follow(const QString& service) {
        if (!m_watcher || m_watcher->watchedServices().contains(service))
            return;
        m_watcher->addWatchedService(service);
        QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"),
                                                           QStringLiteral("NameHasOwner"));
        call << service;
        auto* w = new QDBusPendingCallWatcher(m_bus.asyncCall(call, kConfirmTimeoutMs), this);
        QObject::connect(w, &QDBusPendingCallWatcher::finished, this, [this, service](QDBusPendingCallWatcher* reply) {
            reply->deleteLater();
            const QDBusMessage m = reply->reply();
            if (m.type() == QDBusMessage::ReplyMessage && !m.arguments().isEmpty() && !m.arguments().at(0).toBool())
                gone(service);
        });
    }

    void WatcherObject::gone(const QString& service) {
        if (m_watcher)
            m_watcher->removeWatchedService(service);
        const QStringList items = m_items.serviceGone(service);
        for (const QString& item : items)
            announce("StatusNotifierItemUnregistered", {item});
        if (m_items.hostGone(service))
            announce("StatusNotifierHostUnregistered", {});
        if (!items.isEmpty())
            m_changed(m_items.items());
    }

    void WatcherObject::announce(const char* signal, const QVariantList& args) {
        QDBusMessage m = QDBusMessage::createSignal(QLatin1String(kPath), QLatin1String(kInterface), QLatin1String(signal));
        m.setArguments(args);
        if (m_bus.isConnected())
            m_bus.send(m);
    }

} // namespace gf::menubridge::tray
