// The person's own fonts (Settings > General > Fonts; audit 2, A11-41): files added to $XDG_DATA_HOME/fonts, where fontconfig finds
// them for every app of this account, and taken out of it. No administrator, no other folder. Adding copies the file; taking out moves
// it to the Trash, so it can come back. Qt Core only (tests/unit/settings/tst_fontfiles.cpp).
#pragma once

#include <QByteArray>
#include <QCoreApplication>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QString>
#include <QStringList>

namespace grassfield::settings::fontfiles {

constexpr qint64 kMaxSize = 100LL * 1024 * 1024; // the largest CJK collections are near 60 MB

// TrueType, OpenType and collections of them, by their first four bytes: a file renamed .ttf is not a font.
inline bool isFont(const QByteArray &head)
{
    return head.startsWith(QByteArray("\0\1\0\0", 4)) || head.startsWith("OTTO") || head.startsWith("true") || head.startsWith("ttcf");
}

inline bool hasFontSuffix(const QString &name)
{
    static const QStringList suffixes{QStringLiteral("ttf"), QStringLiteral("otf"), QStringLiteral("ttc"), QStringLiteral("otc")};
    return suffixes.contains(QFileInfo(name).suffix().toLower());
}

// The font files in `folder` and its folders, by name, 500 at most (links to files too, never followed into folders).
inline QStringList filesIn(const QString &folder)
{
    QStringList out;
    QDirIterator it(folder, QDir::Files, QDirIterator::Subdirectories);
    while (it.hasNext() && out.size() < 500) {
        const QString path = it.next();
        if (hasFontSuffix(path))
            out << path;
    }
    out.sort();
    return out;
}

// Copies the font at `source` into `folder` (made when it is not there). "" when it is there, else the reason as a clause.
inline QString install(const QString &source, const QString &folder)
{
    const auto reason = [](const char *text) { return QCoreApplication::translate("Fonts", text); };
    const QFileInfo info(source);
    QFile file(source);
    if (!source.startsWith(QLatin1Char('/')) || !info.isFile() || !file.open(QIODevice::ReadOnly))
        return reason(QT_TRANSLATE_NOOP("Fonts", "the file cannot be read"));
    if (info.size() > kMaxSize || !hasFontSuffix(info.fileName()) || !isFont(file.peek(4)))
        return reason(QT_TRANSLATE_NOOP("Fonts", "it is not a TrueType or OpenType font"));
    const QByteArray data = file.readAll();
    if (data.size() != info.size())
        return reason(QT_TRANSLATE_NOOP("Fonts", "the file cannot be read"));
    if (!QDir().mkpath(folder))
        return reason(QT_TRANSLATE_NOOP("Fonts", "your fonts folder cannot be written"));
    // The same font again is already there; another file of the same name keeps both.
    QString target;
    for (int n = 1; n < 100; ++n) {
        target = folder + QLatin1Char('/') + (n == 1 ? info.fileName() : QStringLiteral("%1 (%2).%3").arg(info.completeBaseName()).arg(n).arg(info.suffix()));
        const QFileInfo there(target);
        if (!there.exists() && !there.isSymLink())
            break;
        QFile old(target);
        if (there.isFile() && there.size() == data.size() && old.open(QIODevice::ReadOnly) && old.readAll() == data)
            return QString();
        target.clear();
    }
    QSaveFile out(target);
    if (target.isEmpty() || !out.open(QIODevice::WriteOnly) || out.write(data) != data.size() || !out.commit())
        return reason(QT_TRANSLATE_NOOP("Fonts", "your fonts folder cannot be written"));
    return QString();
}

// Whether `path` is a font of the person's own that may be taken out: a file (or a link, which goes alone) really inside `folder`.
inline bool isOwn(const QString &path, const QString &folder)
{
    const QFileInfo info(path);
    const QString root = QFileInfo(folder).canonicalFilePath();
    const QString parent = QFileInfo(info.path()).canonicalFilePath();
    return path.startsWith(QLatin1Char('/')) && QDir::cleanPath(path) == path && hasFontSuffix(info.fileName()) && !root.isEmpty()
        && (parent == root || parent.startsWith(root + QLatin1Char('/'))) && (info.isSymLink() || info.isFile());
}

// Moves a font of the person's own to the Trash. "" when it is done.
inline QString remove(const QString &path, const QString &folder)
{
    if (!isOwn(path, folder))
        return QCoreApplication::translate("Fonts", "it is not one of your own fonts");
    if (!QFile::moveToTrash(path))
        return QCoreApplication::translate("Fonts", "the Trash did not take it");
    return QString();
}

} // namespace grassfield::settings::fontfiles
