#include "windowsstore.h"

#include "navlogic.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QUrl>

namespace
{
constexpr int kVersion = 1;
constexpr int kMaxSide = 32767; // of a window; more is not a size
constexpr int kMaxViewLength = 32;

int side(const QVariant &value)
{
    const int px = value.toInt();
    return px > 0 && px <= kMaxSide ? px : 0; // 0: the usual size
}
} // namespace

WindowsStore::WindowsStore(const QString &file)
    : m_file(file)
{
}

QVariantList WindowsStore::clean(const QVariantList &windows)
{
    QVariantList out;
    qsizetype size = 0;
    for (const QVariant &entry : windows) {
        if (out.size() >= kMaxWindows)
            break;
        const QVariantMap window = entry.toMap();
        const int current = window.value(QStringLiteral("current")).toInt();
        const QVariantList asked = window.value(QStringLiteral("tabs")).toList();
        QVariantList tabs;
        // The folder beside the one shown (docs/specs/files.md, "Two folders"); nothing is written with one folder.
        const int facing = window.contains(QStringLiteral("facing")) ? window.value(QStringLiteral("facing")).toInt() : -1;
        int shown = 0;
        int beside = -1;
        for (int i = 0; i < asked.size() && tabs.size() < kMaxTabs; ++i) {
            const QVariantMap tab = asked.at(i).toMap();
            const QString address = tab.value(QStringLiteral("url")).toString();
            const QUrl url = address.size() <= kMaxAddressLength ? QUrl(address, QUrl::StrictMode) : QUrl();
            if (!url.isValid() || url.isRelative() || (url.isLocalFile() && !url.toLocalFile().startsWith(QLatin1Char('/'))))
                continue;
            if (i == current)
                shown = int(tabs.size());
            else if (i == facing)
                beside = int(tabs.size());
            const QString kept = NavLogic::canonicalUrl(url).adjusted(QUrl::RemovePassword).toString(QUrl::FullyEncoded);
            size += kept.size();
            tabs.append(QVariantMap{{QStringLiteral("url"), kept}, {QStringLiteral("view"), tab.value(QStringLiteral("view")).toString().left(kMaxViewLength)}});
        }
        if (tabs.isEmpty())
            continue;
        if (size > kMaxFileSize / 2) // the file it makes would not be read
            break;
        QVariantMap kept{{QStringLiteral("width"), side(window.value(QStringLiteral("width")))},
                         {QStringLiteral("height"), side(window.value(QStringLiteral("height")))},
                         {QStringLiteral("current"), shown},
                         {QStringLiteral("tabs"), tabs}};
        if (beside >= 0 && beside != shown)
            kept.insert(QStringLiteral("facing"), beside);
        out.append(kept);
    }
    return out;
}

QVariantList WindowsStore::windows() const
{
    const QFileInfo info(m_file);
    if (!info.isFile() || info.size() > kMaxFileSize)
        return {};
    QFile f(m_file);
    if (!f.open(QIODevice::ReadOnly))
        return {};
    const QJsonObject root = QJsonDocument::fromJson(f.read(kMaxFileSize + 1)).object();
    if (root.value(QLatin1String("version")).toInt() != kVersion || root.value(QLatin1String("opening")).toBool())
        return {};
    return clean(root.value(QLatin1String("windows")).toArray().toVariantList());
}

QVariantList WindowsStore::open()
{
    const QVariantList kept = windows();
    if (!kept.isEmpty() && !write(kept, true))
        return {}; // without the mark, a window that stops Files would do it at every start
    return kept;
}

bool WindowsStore::save(const QVariantList &windows)
{
    return write(clean(windows), false);
}

bool WindowsStore::write(const QVariantList &windows, bool opening) const
{
    QDir().mkpath(QFileInfo(m_file).absolutePath());
    QSaveFile f(m_file);
    if (!f.open(QIODevice::WriteOnly))
        return false;
    f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    f.write(QJsonDocument(QJsonObject{{QStringLiteral("version"), kVersion}, {QStringLiteral("opening"), opening}, {QStringLiteral("windows"), QJsonArray::fromVariantList(windows)}})
                .toJson(QJsonDocument::Compact));
    return f.commit();
}
