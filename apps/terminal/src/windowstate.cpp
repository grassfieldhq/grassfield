#include "windowstate.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>

namespace terminal {

namespace {

const QString kDirectory = QStringLiteral("directory"), kText = QStringLiteral("text"), kTree = QStringLiteral("tree"), kDirection = QStringLiteral("direction"),
              kRatio = QStringLiteral("ratio"), kFirst = QStringLiteral("first"), kSecond = QStringLiteral("second");

int bounded(const QVariant &value, int least, int most)
{
    return qBound(least, value.toInt(), most);
}

// A tree with only what it may hold; empty when it is not one. `room`: the panes there may still be.
QVariantMap cleanTree(const QVariantMap &tree, int depth, bool texts, int &room)
{
    if (depth > WindowState::kDepth || tree.isEmpty())
        return {};
    if (!tree.contains(kDirection)) {
        if (--room < 0)
            return {};
        QVariantMap pane{{kDirectory, QString()}};
        const QString directory = tree.value(kDirectory).toString();
        if (directory.startsWith(QLatin1Char('/')) && !directory.contains(QChar(0)))
            pane.insert(kDirectory, directory);
        const QString text = tree.value(kText).toString();
        if (texts && !text.isEmpty())
            pane.insert(kText, text.right(WindowState::kTextMax));
        return pane;
    }
    const QVariantMap first = cleanTree(tree.value(kFirst).toMap(), depth + 1, texts, room),
                      second = cleanTree(tree.value(kSecond).toMap(), depth + 1, texts, room);
    if (first.isEmpty() || second.isEmpty())
        return first.isEmpty() ? second : first;
    return {{kDirection, tree.value(kDirection).toString() == QLatin1String("column") ? QStringLiteral("column") : QStringLiteral("row")},
            {kRatio, qBound(0.05, tree.value(kRatio, 0.5).toDouble(), 0.95)},
            {kFirst, first},
            {kSecond, second}};
}

} // namespace

QVariantList WindowState::clean(const QVariantList &windows, bool texts)
{
    QVariantList out;
    int room = kPanes;
    for (const QVariant &w : windows) {
        const QVariantMap window = w.toMap();
        QVariantList tabs;
        const QVariantList given = window.value(QStringLiteral("tabs")).toList();
        for (const QVariant &t : given) {
            const QVariantMap tab = t.toMap();
            const QVariantMap tree = cleanTree(tab.value(kTree).toMap(), 0, texts, room);
            if (!tree.isEmpty() && tabs.size() < kTabs)
                tabs << QVariantMap{{QStringLiteral("name"), tab.value(QStringLiteral("name")).toString().left(128)},
                                    {QStringLiteral("focus"), bounded(tab.value(QStringLiteral("focus")), 0, 1 << kDepth)},
                                    {kTree, tree}};
        }
        if (!tabs.isEmpty() && out.size() < kWindows)
            out << QVariantMap{{QStringLiteral("width"), bounded(window.value(QStringLiteral("width")), 0, 1 << 14)},
                               {QStringLiteral("height"), bounded(window.value(QStringLiteral("height")), 0, 1 << 14)},
                               {QStringLiteral("current"), bounded(window.value(QStringLiteral("current")), 0, int(tabs.size()) - 1)},
                               {QStringLiteral("tabs"), tabs}};
    }
    return out;
}

QVariantList WindowState::load()
{
    QFile file(m_file);
    if (!file.open(QIODevice::ReadOnly) || file.size() > kFileMax)
        return {};
    const QJsonObject root = QJsonDocument::fromJson(file.readAll()).object();
    if (root.value(QStringLiteral("version")).toInt() != 1)
        return {};
    const QVariantList windows = clean(root.value(QStringLiteral("windows")).toArray().toVariantList());
    const int attempts = root.value(QStringLiteral("attempts")).toInt();
    if (windows.isEmpty() || attempts >= kAttempts)
        return {};
    write(windows, attempts + 1);
    return windows;
}

bool WindowState::save(const QVariantList &windows)
{
    return write(clean(windows), 0);
}

bool WindowState::write(const QVariantList &windows, int attempts)
{
    if (windows.isEmpty()) {
        m_written.clear();
        return !QFile::exists(m_file) || QFile::remove(m_file);
    }
    const QByteArray bytes = QJsonDocument(QJsonObject{{QStringLiteral("version"), 1},
                                                       {QStringLiteral("attempts"), attempts},
                                                       {QStringLiteral("windows"), QJsonArray::fromVariantList(windows)}})
                                 .toJson(QJsonDocument::Compact);
    if (bytes.size() > kFileMax)
        return write(clean(windows, false), attempts);
    const QByteArray digest = QCryptographicHash::hash(bytes, QCryptographicHash::Sha256);
    if (digest == m_written)
        return true;
    QDir().mkpath(QFileInfo(m_file).absolutePath());
    QSaveFile file(m_file);
    // Private before a byte is in it, whatever the mode of the file it takes the place of.
    if (!file.open(QIODevice::WriteOnly) || !file.setPermissions(QFile::ReadOwner | QFile::WriteOwner) || file.write(bytes) != bytes.size() || !file.commit())
        return false;
    m_written = digest;
    return true;
}

} // namespace terminal
