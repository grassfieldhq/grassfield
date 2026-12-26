// Shared by Files and Glance (R5: one copy; ADR-0084): what a Glance that Files opened and Files say to each other, one line of JSON
// at a time, on the Glance's standard input and output. Qt Core only. tests/unit/files/tst_glancelink.cpp, tests/unit/preview/tst_glanceinput.cpp.
#pragma once

#include <QByteArray>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QList>
#include <QString>
#include <QStringList>

namespace grassfield::apps::glancewire {

// The items a Glance goes through, at most (preview::kMaxFiles), and the longest line either side reads: that many paths of any length.
constexpr int kMaxItems = 200;
constexpr qint64 kMaxLine = 2 * 1024 * 1024;

// An item that is not a file of this computer's disks (a server's, a phone's, one inside an archive; R-6.13.5): what Files knows of it.
// `key` stands for it among the paths, never its address, until `path` says where Files put a copy of it.
struct Away {
    struct Inside {
        QString name;
        QString mimeType;
        bool folder = false;
    };

    QString key;
    QString path;
    QString name;
    QString mimeType;
    QString changed; // a date, as Files writes it
    qint64 size = -1; // -1: not known
    bool folder = false;
    // Files is getting it: `progress` from 0 to 1, below 0 when the end is not known.
    bool coming = false;
    double progress = -1;
    QString why; // why it isn't here and won't come by itself
    // A folder: how many items it holds (-1: not known yet) and the first of them.
    int count = -1;
    QList<Inside> first;

    // Its name among the paths.
    QString place() const { return path.isEmpty() ? key : path; }
};

inline bool isKey(const QString &path)
{
    return path.startsWith(QLatin1String("away:"));
}

// Files to Glance: the items its arrows go through, in the order the window shows them.
struct Items {
    QStringList paths;
    // Those of them that are not on this computer.
    QList<Away> away;
    // The one to show; "": the one that is shown stays, only what is around it changes.
    QString look;
    // The items around one in its window, not a selection of several: Glance then counts nothing.
    bool around = false;
    // Which message this is: Glance's reports carry the last one it read, so Files knows a report older than its own word.
    int serial = 0;
};

inline QJsonObject awayObject(const Away &item)
{
    QJsonArray first;
    for (const Away::Inside &one : item.first)
        first.append(QJsonObject{{QStringLiteral("name"), one.name}, {QStringLiteral("type"), one.mimeType}, {QStringLiteral("folder"), one.folder}});
    return {{QStringLiteral("key"), item.key},           {QStringLiteral("path"), item.path},     {QStringLiteral("name"), item.name},
            {QStringLiteral("type"), item.mimeType},     {QStringLiteral("changed"), item.changed}, {QStringLiteral("size"), double(item.size)},
            {QStringLiteral("folder"), item.folder},     {QStringLiteral("coming"), item.coming}, {QStringLiteral("progress"), item.progress},
            {QStringLiteral("why"), item.why},           {QStringLiteral("count"), item.count},   {QStringLiteral("first"), first}};
}

inline QJsonArray awayArray(const QList<Away> &items)
{
    QJsonArray out;
    for (const Away &item : items)
        out.append(awayObject(item));
    return out;
}

inline QList<Away> awayOf(const QJsonArray &array)
{
    constexpr qsizetype kMostInside = 5;
    QList<Away> out;
    for (const QJsonValue &value : array) {
        const QJsonObject object = value.toObject();
        Away item;
        item.key = object.value(QLatin1String("key")).toString();
        if (!isKey(item.key) || out.size() >= kMaxItems)
            continue;
        item.path = object.value(QLatin1String("path")).toString();
        item.name = object.value(QLatin1String("name")).toString();
        item.mimeType = object.value(QLatin1String("type")).toString();
        item.changed = object.value(QLatin1String("changed")).toString();
        item.size = qint64(object.value(QLatin1String("size")).toDouble(-1));
        item.folder = object.value(QLatin1String("folder")).toBool();
        item.coming = object.value(QLatin1String("coming")).toBool();
        item.progress = object.value(QLatin1String("progress")).toDouble(-1);
        item.why = object.value(QLatin1String("why")).toString();
        item.count = object.value(QLatin1String("count")).toInt(-1);
        const QJsonArray first = object.value(QLatin1String("first")).toArray();
        for (const QJsonValue &inside : first) {
            if (item.first.size() < kMostInside)
                item.first.append({inside[QLatin1String("name")].toString(), inside[QLatin1String("type")].toString(), inside[QLatin1String("folder")].toBool()});
        }
        out.append(item);
    }
    return out;
}

// What changed for items of the list there is: one is being got, is there, or can't be.
inline QByteArray awayLine(const QList<Away> &items)
{
    return QJsonDocument(QJsonObject{{QStringLiteral("away"), awayArray(items)}}).toJson(QJsonDocument::Compact) + '\n';
}

inline QList<Away> readAway(const QByteArray &line)
{
    const QJsonObject object = QJsonDocument::fromJson(line).object();
    return object.contains(QLatin1String("items")) ? QList<Away>() : awayOf(object.value(QLatin1String("away")).toArray());
}

inline QByteArray itemsLine(const Items &items)
{
    const QJsonObject line{{QStringLiteral("items"), QJsonArray::fromStringList(items.paths)},
                           {QStringLiteral("away"), awayArray(items.away)},
                           {QStringLiteral("look"), items.look},
                           {QStringLiteral("around"), items.around},
                           {QStringLiteral("serial"), items.serial}};
    return QJsonDocument(line).toJson(QJsonDocument::Compact) + '\n';
}

inline bool readItems(const QByteArray &line, Items *out)
{
    const QJsonObject object = QJsonDocument::fromJson(line).object();
    if (!object.value(QLatin1String("items")).isArray())
        return false;
    Items items;
    const QJsonArray paths = object.value(QLatin1String("items")).toArray();
    for (const QJsonValue &path : paths) {
        if (path.isString() && items.paths.size() < kMaxItems)
            items.paths.append(path.toString());
    }
    items.away = awayOf(object.value(QLatin1String("away")).toArray());
    items.look = object.value(QLatin1String("look")).toString();
    items.around = object.value(QLatin1String("around")).toBool();
    items.serial = object.value(QLatin1String("serial")).toInt();
    *out = items;
    return !items.paths.isEmpty();
}

// Glance to Files: the item it went to, or what it asks for an item that is not on this computer.
struct Report {
    QString path;
    int serial = 0;
    // "": it went there; "get": a copy to show; "open": the item itself, with what opens it; "folder": the folder, in Files; "keep": the copy
    // is opened elsewhere and outlives this Glance.
    QString ask = {};
};

inline QByteArray reportLine(const Report &report)
{
    QJsonObject line{{QStringLiteral("path"), report.path}, {QStringLiteral("serial"), report.serial}};
    if (!report.ask.isEmpty())
        line.insert(QStringLiteral("ask"), report.ask);
    return QJsonDocument(line).toJson(QJsonDocument::Compact) + '\n';
}

inline bool readReport(const QByteArray &line, Report *out)
{
    const QJsonObject object = QJsonDocument::fromJson(line).object();
    out->path = object.value(QLatin1String("path")).toString();
    out->serial = object.value(QLatin1String("serial")).toInt();
    out->ask = object.value(QLatin1String("ask")).toString();
    return !out->path.isEmpty();
}

} // namespace grassfield::apps::glancewire
