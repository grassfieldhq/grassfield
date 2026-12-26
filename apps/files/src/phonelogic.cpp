#include "phonelogic.h"

#include <QCoreApplication>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

#include <KIO/Global>

namespace PhoneLogic
{
namespace
{
const QString kMtp = QStringLiteral("mtp");
const QString kAfc = QStringLiteral("afc");
const QString kUdi = QStringLiteral("udi=");

// By the address of the device (root), as setNames was told: the GUI thread's.
QHash<QUrl, QString> &names()
{
    static QHash<QUrl, QString> map;
    return map;
}

QUrl made(const QString &scheme, const QString &host, const QString &path)
{
    QUrl url;
    url.setScheme(scheme);
    if (!host.isEmpty())
        url.setHost(host);
    url.setPath(path);
    return url;
}
} // namespace

QUrl address(const QStringList &protocols, const QString &udi, const QString &serial)
{
    if (protocols.contains(kMtp) && !udi.isEmpty())
        return made(kMtp, QString(), kUdi + udi);
    if (protocols.contains(kAfc) && !serial.isEmpty())
        return made(kAfc, serial, QStringLiteral("/"));
    return {};
}

bool isPhone(const QUrl &url)
{
    return url.scheme() == kMtp || url.scheme() == kAfc;
}

QString udiOf(const QUrl &url)
{
    if (url.scheme() != kMtp || !url.path().startsWith(kUdi))
        return {};
    return url.adjusted(QUrl::StripTrailingSlash).path().mid(kUdi.size());
}

QUrl root(const QUrl &url)
{
    if (url.scheme() == kAfc)
        return url.host().isEmpty() ? QUrl() : made(kAfc, url.host(), QStringLiteral("/"));
    if (url.scheme() != kMtp)
        return {};
    if (const QString udi = udiOf(url); !udi.isEmpty())
        return made(kMtp, QString(), kUdi + udi);
    const QString name = url.path().section(QLatin1Char('/'), 1, 1);
    return name.isEmpty() ? QUrl() : made(kMtp, QString(), QLatin1Char('/') + name);
}

void setNames(const QList<Phone> &phones)
{
    names().clear();
    for (const Phone &phone : phones)
        names().insert(root(phone.url), phone.name);
}

QString nameOf(const QUrl &url)
{
    if (url.scheme() == kMtp && udiOf(url).isEmpty()) {
        const QString name = url.path().section(QLatin1Char('/'), 1, 1);
        if (!name.isEmpty())
            return name;
    }
    const QString name = names().value(root(url));
    return name.isEmpty() ? QCoreApplication::translate("PhoneLogic", "Device") : name;
}

QList<FileLogic::Segment> segments(const QUrl &url)
{
    const QUrl device = root(url);
    if (!device.isValid())
        return {};
    QList<FileLogic::Segment> out{{nameOf(url), device}};
    if (!udiOf(url).isEmpty())
        return out;
    const QStringList parts = url.path().split(QLatin1Char('/'), Qt::SkipEmptyParts).mid(url.scheme() == kMtp ? 1 : 0);
    QString path = url.scheme() == kMtp ? device.path() : QString();
    for (const QString &part : parts) {
        path += QLatin1Char('/') + part;
        QUrl folder = device;
        folder.setPath(path);
        out.append({part, folder});
    }
    return out;
}

QString trouble(int kioError, const QUrl &url)
{
    if (!isPhone(url) || kioError == KIO::ERR_USER_CANCELED || kioError == KIO::ERR_ABORTED || kioError == KIO::ERR_IS_FILE)
        return {};
    if (kioError == KIO::ERR_DOES_NOT_EXIST && segments(url).size() > 1 && names().contains(root(url)))
        return {};
    return QCoreApplication::translate("PhoneLogic", "This device can’t be read. Check that it is plugged in and unlocked, and allow access to its files if it asks.");
}

QByteArray write(const QList<Phone> &phones)
{
    QJsonArray list;
    for (const Phone &phone : phones)
        list.append(QJsonObject{{QStringLiteral("udi"), phone.udi}, {QStringLiteral("name"), phone.name}, {QStringLiteral("icon"), phone.icon},
                                {QStringLiteral("url"), phone.url.toString(QUrl::FullyEncoded)}});
    return QJsonDocument(list).toJson(QJsonDocument::Compact);
}

QList<Phone> read(const QByteArray &json)
{
    QList<Phone> out;
    const QJsonArray list = QJsonDocument::fromJson(json).array();
    for (const QJsonValue &value : list) {
        const QJsonObject o = value.toObject();
        Phone phone;
        phone.udi = o.value(QLatin1String("udi")).toString();
        phone.name = o.value(QLatin1String("name")).toString().simplified().left(kLongestName);
        phone.icon = o.value(QLatin1String("icon")).toString();
        phone.url = QUrl(o.value(QLatin1String("url")).toString(), QUrl::StrictMode);
        if (phone.udi.isEmpty() || !root(phone.url).isValid())
            continue;
        if (phone.name.isEmpty())
            phone.name = QCoreApplication::translate("PhoneLogic", "Device");
        out.append(phone);
        if (out.size() == kMostPhones)
            break;
    }
    return out;
}
} // namespace PhoneLogic
