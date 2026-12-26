#include "connectdevices.h"

#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>

#include <algorithm>

namespace
{
const QString kService = QStringLiteral("org.grassfield.Connect1");
const QString kPath = QStringLiteral("/org/grassfield/Connect1");
constexpr int kStateMs = 3000;
constexpr int kSendMs = 30000;
// A few dozen devices of a few hundred bytes: more than this is not the service's answer.
constexpr qsizetype kMaxState = 256 * 1024;
constexpr qsizetype kMaxDevices = 16;
constexpr qsizetype kMaxName = 128;

QDBusMessage message(const QString &method)
{
    QDBusMessage m = QDBusMessage::createMethodCall(kService, kPath, kService, method);
    m.setAutoStartService(false);
    return m;
}
}

ConnectDevices::ConnectDevices(const QDBusConnection &bus, QObject *parent)
    : QObject(parent)
    , m_bus(bus)
    , m_watcher(kService, bus, QDBusServiceWatcher::WatchForOwnerChange)
{
    connect(&m_watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, &ConnectDevices::refresh);
    m_bus.connect(kService, kPath, kService, QStringLiteral("Changed"), this, SLOT(refresh()));
    refresh();
}

QVariantList ConnectDevices::parse(const QByteArray &state)
{
    static const QRegularExpression id(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_-]{32,38}")));
    static const QRegularExpression control(QStringLiteral("[\\p{Cc}\\p{Cf}]"));
    const QJsonObject root = state.size() <= kMaxState ? QJsonDocument::fromJson(state).object() : QJsonObject();
    QVariantList out;
    if (root.value(QLatin1String("version")).toInt() != 1)
        return out;
    const QJsonArray devices = root.value(QLatin1String("devices")).toArray();
    for (const QJsonValue &value : devices) {
        const QJsonObject d = value.toObject();
        const QString device = d.value(QLatin1String("id")).toString();
        const QString name = d.value(QLatin1String("name")).toString().remove(control).simplified().left(kMaxName);
        if (!id.match(device).hasMatch() || name.isEmpty() || d.value(QLatin1String("pairing")).toString() != QLatin1String("paired")
            || !d.value(QLatin1String("reachable")).toBool() || !d.value(QLatin1String("allowed")).toObject().value(QLatin1String("files")).toBool()
            || !d.value(QLatin1String("usable")).toArray().contains(QLatin1String("files")))
            continue;
        out.append(QVariantMap{{QStringLiteral("id"), device}, {QStringLiteral("name"), name}});
        if (out.size() == kMaxDevices)
            break;
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        const int order = a.toMap().value(QStringLiteral("name")).toString().localeAwareCompare(b.toMap().value(QStringLiteral("name")).toString());
        return order != 0 ? order < 0 : a.toMap().value(QStringLiteral("id")).toString() < b.toMap().value(QStringLiteral("id")).toString();
    });
    return out;
}

void ConnectDevices::refresh()
{
    const int asked = ++m_asked;
    auto *watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message(QStringLiteral("State")), kStateMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, asked](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QString> reply = *w;
        // Nobody answers while Connect is off: no device.
        if (asked == m_asked)
            set(reply.isError() ? QVariantList() : parse(reply.value().toUtf8()));
    });
}

void ConnectDevices::set(const QVariantList &devices)
{
    if (devices == m_devices)
        return;
    m_devices = devices;
    emit changed();
}

void ConnectDevices::send(const QString &id, const QStringList &paths)
{
    const auto to = std::find_if(m_devices.cbegin(), m_devices.cend(), [&](const QVariant &d) {
        return d.toMap().value(QStringLiteral("id")).toString() == id;
    });
    if (to == m_devices.cend()) {
        emit failed(tr("Nothing was sent: the device isn’t connected any more."));
        return;
    }
    const QString name = to->toMap().value(QStringLiteral("name")).toString();
    QDBusMessage call = message(QStringLiteral("SendFiles"));
    call.setArguments({id, paths});
    auto *watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(call, kSendMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, name](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusError error = w->error();
        if (!error.isValid())
            return;
        if (error.name().endsWith(QLatin1String("Error.Invalid")))
            emit failed(tr("Nothing was sent to “%1”: at most 500 files and folders that you can read can be sent at once.").arg(name));
        else if (error.name().endsWith(QLatin1String("Error.Unknown")) || error.type() == QDBusError::ServiceUnknown)
            emit failed(tr("Nothing was sent to “%1”: it isn’t connected any more.").arg(name));
        else
            emit failed(tr("Nothing was sent to “%1”. Try again.").arg(name));
    });
}
