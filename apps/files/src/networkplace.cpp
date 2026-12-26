#include "networkplace.h"

#include <QCryptographicHash>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusVariant>
#include <QFile>
#include <QHostAddress>
#include <QSet>
#include <QThread>
#include <QUdpSocket>
#include <QVariantMap>

#include <algorithm>

namespace
{
constexpr int kCallMs = 1500;
const QString kManager = QStringLiteral("org.freedesktop.NetworkManager");

QVariantMap all(const QDBusConnection &bus, const QString &path, const QString &interface)
{
    if (path.isEmpty() || path == QLatin1String("/"))
        return {};
    QDBusMessage call = QDBusMessage::createMethodCall(kManager, path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
    call << interface;
    const QDBusMessage reply = bus.call(call, QDBus::Block, kCallMs);
    return reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty() ? qdbus_cast<QVariantMap>(reply.arguments().constFirst()) : QVariantMap();
}

QString pathIn(const QVariantMap &properties, const char *name)
{
    return qvariant_cast<QDBusObjectPath>(properties.value(QLatin1String(name))).path();
}

QStringList pathsIn(const QVariantMap &properties, const char *name)
{
    QStringList out;
    const auto paths = qdbus_cast<QList<QDBusObjectPath>>(properties.value(QLatin1String(name)));
    for (const QDBusObjectPath &path : paths)
        out << path.path();
    return out;
}

QByteArray content(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll().trimmed() : QByteArray();
}

// The kernel's table of neighbours (IPv4): "IP address  HW type  Flags  HW address  Mask  Device", 0x2 for an entry that is complete.
QString hardwareNow(const QString &gateway, const QString &device)
{
    const QList<QByteArray> lines = content(QStringLiteral("/proc/net/arp")).split('\n');
    for (const QByteArray &line : lines) {
        const QList<QByteArray> f = line.simplified().split(' ');
        if (f.size() >= 6 && f.at(0) == gateway.toLatin1() && f.at(5) == device.toLatin1() && (f.at(2).toInt(nullptr, 16) & 2) && f.at(3) != "00:00:00:00:00:00")
            return QString::fromLatin1(f.at(3)).toLower();
    }
    return QString();
}

QString hardwareOf(const QString &gateway, const QString &device)
{
    if (gateway.isEmpty())
        return QString();
    QString found = hardwareNow(gateway, device);
    if (!found.isEmpty())
        return found;
    // Nothing went through it for a while: one empty word to the gateway (the port "discard") makes the kernel ask for its address.
    QUdpSocket().writeDatagram(QByteArray(1, '\0'), QHostAddress(gateway), 9);
    for (int i = 0; i < 10 && found.isEmpty(); ++i) {
        QThread::msleep(50);
        found = hardwareNow(gateway, device);
    }
    return found;
}

QString visitOf(const QString &device)
{
    return QString::fromLatin1(content(QStringLiteral("/proc/sys/kernel/random/boot_id")) + ' ' + device.toLatin1() + ' '
                               + content(QStringLiteral("/sys/class/net/%1/carrier_changes").arg(device)));
}

// The default route of a system without NetworkManager: "Iface Destination Gateway Flags …", the addresses in the byte order of the computer.
QList<NetworkPlace::Link> routes()
{
    QList<NetworkPlace::Link> out;
    const QList<QByteArray> lines = content(QStringLiteral("/proc/net/route")).split('\n');
    for (const QByteArray &line : lines) {
        const QList<QByteArray> f = line.simplified().split(' ');
        if (f.size() < 4 || f.at(1) != "00000000")
            continue;
        const quint32 raw = f.at(2).toUInt(nullptr, 16);
        const auto *b = reinterpret_cast<const uchar *>(&raw);
        const QString device = QString::fromLatin1(f.at(0));
        NetworkPlace::Link link;
        link.uuid = QStringLiteral("route");
        if (raw != 0)
            link.gateway = QStringLiteral("%1.%2.%3.%4").arg(b[0]).arg(b[1]).arg(b[2]).arg(b[3]);
        link.hardware = hardwareOf(link.gateway, device);
        link.visit = visitOf(device);
        out.append(link);
    }
    return out;
}
} // namespace

namespace NetworkPlace
{
QString mark(const Link &link)
{
    static const QSet<QString> tunnels = {QStringLiteral("vpn"), QStringLiteral("wireguard"), QStringLiteral("gsm"), QStringLiteral("cdma")};
    static const QSet<QString> cables = {QStringLiteral("802-3-ethernet"), QStringLiteral("bridge"), QStringLiteral("bond"), QStringLiteral("team"), QStringLiteral("vlan"), QStringLiteral("infiniband")};
    if (link.uuid.isEmpty() || (!link.gateway.isEmpty() && link.hardware.isEmpty() && !tunnels.contains(link.type)))
        return QString();
    QStringList says{QStringLiteral("grassfield"), link.uuid};
    if (!tunnels.contains(link.type)) {
        says << link.hardware;
        // Nothing but its gateway tells an open wireless network, and nothing at all a network without one: true until the link goes down.
        if (!link.keyed && (!cables.contains(link.type) || link.hardware.isEmpty())) {
            if (link.visit.isEmpty())
                return QString();
            says << link.visit;
        }
    }
    return QString::fromLatin1(QCryptographicHash::hash(says.join(QLatin1Char('\n')).toUtf8(), QCryptographicHash::Sha256).toHex());
}

QStringList here()
{
    QList<Link> links;
    QStringList out;
    const QDBusConnection bus = QDBusConnection::systemBus();
    const QVariantMap manager = bus.isConnected() ? all(bus, QStringLiteral("/org/freedesktop/NetworkManager"), kManager) : QVariantMap();
    if (manager.isEmpty()) {
        links = routes();
    } else {
        const QStringList active = pathsIn(manager, "ActiveConnections");
        for (const QString &path : active) {
            const QVariantMap connection = all(bus, path, kManager + QStringLiteral(".Connection.Active"));
            Link link;
            link.type = connection.value(QStringLiteral("Type")).toString();
            if (link.type == QLatin1String("loopback"))
                continue;
            const uint state = connection.value(QStringLiteral("State")).toUInt();
            if (state != 2) { // coming or going: not to be told yet
                out << QString();
                continue;
            }
            const QVariantMap ip4 = all(bus, pathIn(connection, "Ip4Config"), kManager + QStringLiteral(".IP4Config"));
            link.gateway = ip4.value(QStringLiteral("Gateway")).toString();
            const bool addressed = !ip4.isEmpty() || pathIn(connection, "Ip6Config").size() > 1;
            // What a virtual machine or a container made for itself (a bridge, a tunnel's end): it leads to no network of its own.
            static const QSet<QString> inner = {QStringLiteral("bridge"), QStringLiteral("tun"), QStringLiteral("veth"), QStringLiteral("dummy"), QStringLiteral("generic"), QStringLiteral("macvlan")};
            if (!addressed || (inner.contains(link.type) && link.gateway.isEmpty() && !connection.value(QStringLiteral("Default")).toBool()))
                continue;
            link.uuid = connection.value(QStringLiteral("Uuid")).toString();
            const QStringList devices = pathsIn(connection, "Devices");
            const QString device = devices.isEmpty() ? QString() : all(bus, devices.constFirst(), kManager + QStringLiteral(".Device")).value(QStringLiteral("Interface")).toString();
            if (link.type == QLatin1String("802-11-wireless")) {
                const QVariantMap point = all(bus, pathIn(connection, "SpecificObject"), kManager + QStringLiteral(".AccessPoint"));
                // A key both sides know (PSK, SAE) or an account (802.1X): the encryption of an open network (OWE) proves nothing.
                link.keyed = ((point.value(QStringLiteral("WpaFlags")).toUInt() | point.value(QStringLiteral("RsnFlags")).toUInt()) & (0x100 | 0x200 | 0x400 | 0x2000)) != 0;
            }
            link.hardware = hardwareOf(link.gateway, device);
            link.visit = visitOf(device);
            links.append(link);
        }
    }
    for (const Link &link : std::as_const(links))
        out << mark(link);
    out.sort();
    return out;
}

bool same(const QStringList &then, const QStringList &now)
{
    return !now.isEmpty() && std::all_of(now.cbegin(), now.cend(), [&then](const QString &mark) { return !mark.isEmpty() && then.contains(mark); });
}

bool proved(const QUrl &url)
{
    static const QSet<QString> keys = {QStringLiteral("sftp"), QStringLiteral("fish"), QStringLiteral("webdavs"), QStringLiteral("https")};
    return url.host().isEmpty() || keys.contains(url.scheme());
}
} // namespace NetworkPlace
