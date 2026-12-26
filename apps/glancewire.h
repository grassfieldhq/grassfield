// Shared by Files and Glance (R5: one copy; ADR-0084): what a Glance that Files opened and Files say to each other, one line of JSON
// at a time, on the Glance's standard input and output. Qt Core only. tests/unit/files/tst_glancelink.cpp, tests/unit/preview/tst_glanceinput.cpp.
#pragma once

#include <QByteArray>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QString>
#include <QStringList>

namespace grassfield::apps::glancewire {

// The items a Glance goes through, at most (preview::kMaxFiles), and the longest line either side reads: that many paths of any length.
constexpr int kMaxItems = 200;
constexpr qint64 kMaxLine = 2 * 1024 * 1024;

// Files to Glance: the items its arrows go through, in the order the window shows them.
struct Items {
    QStringList paths;
    // The one to show; "": the one that is shown stays, only what is around it changes.
    QString look;
    // The items around one in its window, not a selection of several: Glance then counts nothing.
    bool around = false;
    // Which message this is: Glance's reports carry the last one it read, so Files knows a report older than its own word.
    int serial = 0;
};

inline QByteArray itemsLine(const Items &items)
{
    const QJsonObject line{{QStringLiteral("items"), QJsonArray::fromStringList(items.paths)},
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
    items.look = object.value(QLatin1String("look")).toString();
    items.around = object.value(QLatin1String("around")).toBool();
    items.serial = object.value(QLatin1String("serial")).toInt();
    *out = items;
    return !items.paths.isEmpty();
}

// Glance to Files: the item it went to.
struct Report {
    QString path;
    int serial = 0;
};

inline QByteArray reportLine(const Report &report)
{
    return QJsonDocument(QJsonObject{{QStringLiteral("path"), report.path}, {QStringLiteral("serial"), report.serial}}).toJson(QJsonDocument::Compact) + '\n';
}

inline bool readReport(const QByteArray &line, Report *out)
{
    const QJsonObject object = QJsonDocument::fromJson(line).object();
    out->path = object.value(QLatin1String("path")).toString();
    out->serial = object.value(QLatin1String("serial")).toInt();
    return !out->path.isEmpty();
}

} // namespace grassfield::apps::glancewire
