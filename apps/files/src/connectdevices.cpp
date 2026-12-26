#include "connectdevices.h"

#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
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
constexpr qsizetype kMaxFolders = 8;
// A phone has 10 s to open its files (grassfield-connect's own patience is a little longer).
constexpr int kOpenMs = 20000;
QList<FileLogic::Segment> s_named;

// A name on one plain line.
QString plain(const QJsonValue &value)
{
    static const QRegularExpression control(QStringLiteral("[\\p{Cc}\\p{Cf}]"));
    return value.toString().remove(control).simplified().left(kMaxName);
}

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

// The paired devices in reach that may, and can, do `permission`: {id, name (one plain line), the device}, by name.
struct Found {
    QString id;
    QString name;
    QJsonObject device;
};
static QList<Found> found(const QByteArray &state, const QString &permission)
{
    static const QRegularExpression id(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_-]{32,38}")));
    const QJsonObject root = state.size() <= kMaxState ? QJsonDocument::fromJson(state).object() : QJsonObject();
    QList<Found> out;
    if (root.value(QLatin1String("version")).toInt() != 1)
        return out;
    const QJsonArray devices = root.value(QLatin1String("devices")).toArray();
    for (const QJsonValue &value : devices) {
        const QJsonObject d = value.toObject();
        const QString device = d.value(QLatin1String("id")).toString();
        const QString name = plain(d.value(QLatin1String("name")));
        if (!id.match(device).hasMatch() || name.isEmpty() || d.value(QLatin1String("pairing")).toString() != QLatin1String("paired")
            || !d.value(QLatin1String("reachable")).toBool() || !d.value(QLatin1String("allowed")).toObject().value(permission).toBool()
            || !d.value(QLatin1String("usable")).toArray().contains(permission))
            continue;
        out.append({device, name, d});
        if (out.size() == kMaxDevices)
            break;
    }
    std::sort(out.begin(), out.end(), [](const Found &a, const Found &b) {
        const int order = a.name.localeAwareCompare(b.name);
        return order != 0 ? order < 0 : a.id < b.id;
    });
    return out;
}

QVariantList ConnectDevices::parse(const QByteArray &state)
{
    QVariantList out;
    const QList<Found> devices = found(state, QStringLiteral("files"));
    for (const Found &d : devices)
        out.append(QVariantMap{{QStringLiteral("id"), d.id}, {QStringLiteral("name"), d.name}});
    return out;
}

QList<ConnectDevices::Phone> ConnectDevices::parsePhones(const QByteArray &state)
{
    QList<Phone> out;
    const QList<Found> devices = found(state, QStringLiteral("browse"));
    for (const Found &d : devices) {
        const QJsonObject files = d.device.value(QLatin1String("files")).toObject();
        const QString how = files.value(QLatin1String("state")).toString();
        Phone phone{d.id, d.name, how == QLatin1String("opening"), {}};
        const QJsonArray folders = how == QLatin1String("open") ? files.value(QLatin1String("folders")).toArray() : QJsonArray();
        for (const QJsonValue &value : folders) {
            const QString path = value.toObject().value(QLatin1String("path")).toString();
            // The folder of the session that carries the phone's id, and nothing outside it.
            if (path == QDir::cleanPath(path) && QStringView(path).startsWith(QLatin1Char('/')) && path.split(QLatin1Char('/')).contains(d.id) && phone.folders.size() < kMaxFolders)
                phone.folders.append({plain(value.toObject().value(QLatin1String("name"))), QUrl::fromLocalFile(path)});
        }
        out.append(phone);
    }
    return out;
}

QList<FileLogic::Segment> ConnectDevices::namedFolders()
{
    return s_named;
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
            set(reply.isError() ? QVariantList() : parse(reply.value().toUtf8()), reply.isError() ? QList<Phone>() : parsePhones(reply.value().toUtf8()));
    });
}

void ConnectDevices::set(const QVariantList &devices, const QList<Phone> &phones)
{
    if (phones != m_phones) {
        m_phones = phones;
        s_named.clear();
        for (const Phone &p : phones) {
            for (qsizetype i = 0; i < p.folders.size(); ++i)
                s_named.append({i == 0 || p.folders[i].label.isEmpty() ? p.name : p.folders[i].label, p.folders[i].url});
            if (!p.folders.isEmpty())
                s_named.append({p.name, QUrl::fromLocalFile(p.folders.first().url.path().section(p.id, 0, 0) + p.id)});
        }
        emit phonesChanged();
        for (const Phone &p : phones) {
            if (!p.folders.isEmpty() && m_toOpen.remove(p.id))
                emit opened(p.id, p.folders.first().url);
        }
    }
    if (devices == m_devices)
        return;
    m_devices = devices;
    emit changed();
}

const ConnectDevices::Phone *ConnectDevices::phone(const QString &id) const
{
    const auto it = std::find_if(m_phones.cbegin(), m_phones.cend(), [&](const Phone &p) { return p.id == id; });
    return it == m_phones.cend() ? nullptr : &*it;
}

void ConnectDevices::openPhone(const QString &id)
{
    const Phone *p = phone(id);
    if (!p)
        return;
    if (!p->folders.isEmpty()) {
        emit opened(id, p->folders.first().url);
        return;
    }
    const QString name = p->name;
    QDBusMessage call = message(QStringLiteral("OpenFiles"));
    call.setArguments({id});
    auto *watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(call, kOpenMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, id, name](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        if (!w->isError()) {
            m_toOpen.insert(id);
            refresh();
            return;
        }
        // Shown as it is (closed) again, whatever the state said meanwhile.
        refresh();
        if (w->error().name().endsWith(QLatin1String("Error.Unknown")) || w->error().type() == QDBusError::ServiceUnknown)
            emit failed(tr("The files of “%1” can’t be opened: it isn’t connected any more.").arg(name));
        else
            emit failed(tr("“%1” didn’t open its files. On it, open KDE Connect, choose this computer, and allow access to the files; then try again.").arg(name));
    });
}

void ConnectDevices::closePhone(const QString &id)
{
    m_toOpen.remove(id);
    QDBusMessage call = message(QStringLiteral("CloseFiles"));
    call.setArguments({id});
    m_bus.asyncCall(call, kStateMs);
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
