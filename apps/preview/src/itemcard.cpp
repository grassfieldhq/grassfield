#include "itemcard.h"

#include "archivelogic.h"
#include "filelogic.h"
#include "launchguard.h"

#include <QCollator>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QLocale>
#include <QMimeDatabase>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QUrl>

#include <algorithm>

#include <dirent.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace preview {

bool inTrash(const QString &path)
{
    const QString home = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash/files/");
    static const QRegularExpression volume(QStringLiteral("/\\.Trash(-\\d+|/\\d+)/files/"));
    return path.startsWith(home) || volume.match(path).hasMatch();
}

Opener openerOf(const QString &path)
{
    const QFileInfo info(path);
    if (!info.exists() && !info.isSymLink())
        return {};
    const bool trashed = inTrash(path);
    // A trashed folder is looked at in Files' Trash, and nothing is expanded there.
    const Opener show{trashed ? QString() : QStringLiteral("show"), {}};
    if (info.isDir())
        return trashed ? Opener{} : Opener{QStringLiteral("folder"), {}};
    const LaunchGuard::Facts facts = LaunchGuard::inspect(QUrl::fromLocalFile(path));
    const LaunchGuard::Verdict verdict = LaunchGuard::verdict(facts);
    if (!facts.regularFile)
        return show;
    if (verdict == LaunchGuard::Verdict::OpenScript)
        return {QStringLiteral("open"), QStringLiteral("text/plain")};
    if (verdict != LaunchGuard::Verdict::Open)
        return show; // a program, a launcher, a disguise: seen in Files, where opening it asks what it has to ask
    if (ArchiveLogic::isArchive(info.fileName()))
        return trashed ? Opener{} : Opener{QStringLiteral("open"), {}};
    return {QStringLiteral("open"), facts.mimeType};
}

QStringList iconNamesOfType(const QString &mimeType)
{
    const QMimeType type = QMimeDatabase().mimeTypeForName(mimeType);
    return type.isValid() ? QStringList{type.iconName(), type.genericIconName(), QStringLiteral("text-x-generic")} : QStringList{QStringLiteral("text-x-generic")};
}

QStringList iconNames(const QString &path)
{
    const QFileInfo info(path);
    if (!info.isDir())
        return iconNamesOfType(QMimeDatabase().mimeTypeForFile(path, QMimeDatabase::MatchDefault).name());
    static const QList<QPair<QStandardPaths::StandardLocation, QString>> roles = {
        {QStandardPaths::DesktopLocation, QStringLiteral("user-desktop")},      {QStandardPaths::DocumentsLocation, QStringLiteral("folder-documents")},
        {QStandardPaths::DownloadLocation, QStringLiteral("folder-download")},  {QStandardPaths::MusicLocation, QStringLiteral("folder-music")},
        {QStandardPaths::PicturesLocation, QStringLiteral("folder-pictures")},  {QStandardPaths::MoviesLocation, QStringLiteral("folder-videos")},
        {QStandardPaths::TemplatesLocation, QStringLiteral("folder-templates")}, {QStandardPaths::PublicShareLocation, QStringLiteral("folder-publicshare")}};
    const QString clean = info.absoluteFilePath();
    if (clean == QDir::homePath())
        return {QStringLiteral("user-home"), QStringLiteral("folder")};
    for (const auto &[location, name] : roles) {
        if (clean == QStandardPaths::writableLocation(location))
            return {name, QStringLiteral("folder")};
    }
    return {QStringLiteral("folder")};
}

QImage cachedThumbnail(const QString &path, int side)
{
    const QFileInfo file(path);
    if (!file.isFile())
        return {};
    const QByteArray url = QUrl::fromLocalFile(file.absoluteFilePath()).toEncoded(QUrl::FullyEncoded);
    const QString name = QString::fromLatin1(QCryptographicHash::hash(url, QCryptographicHash::Md5).toHex()) + QStringLiteral(".png");
    const QString root = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/thumbnails/");
    QImage found;
    for (const auto &[folder, pixels] : {std::pair{"xx-large", 1024}, {"x-large", 512}, {"large", 256}, {"normal", 128}}) {
        const QString candidate = root + QLatin1String(folder) + QLatin1Char('/') + name;
        if (!found.isNull() && pixels < side)
            break;
        if (!QFileInfo(candidate).isFile())
            continue;
        const QImage image = QImageReader(candidate, "png").read();
        if (!image.isNull() && image.text(QStringLiteral("Thumb::MTime")).toLongLong() == file.lastModified().toSecsSinceEpoch())
            found = image;
    }
    return found;
}

FolderItems folderItems(const QString &path, const SortSpec &sort, bool hidden, int max)
{
    // As in browseFolder: past these the folder is counted, and its first items are those of what was read.
    constexpr int kMaxSorted = 20000;
    struct Item {
        QString path;
        FileLogic::SortEntry entry;
    };
    FolderItems out;
    QList<Item> items;
    const QMimeDatabase db;
    const auto key = FileLogic::SortKey(qBound(0, sort.key, 3));
    QDirIterator it(path, QDir::AllEntries | QDir::System | QDir::NoDotAndDotDot | QDir::Hidden);
    while (it.hasNext()) {
        it.next();
        if (!hidden && it.fileName().startsWith(QLatin1Char('.')))
            continue;
        ++out.count;
        if (items.size() >= kMaxSorted)
            continue;
        const QFileInfo info = it.fileInfo();
        FileLogic::SortEntry e;
        e.name = info.fileName();
        e.isDir = info.isDir();
        if (key == FileLogic::SortKey::Kind)
            e.kind = db.mimeTypeForFile(info, QMimeDatabase::MatchExtension).comment();
        if (key == FileLogic::SortKey::Date)
            e.modified = info.lastModified();
        e.size = e.isDir ? -1 : info.size();
        items.append({info.absoluteFilePath(), e});
    }
    QLocale locale;
    if (locale.language() == QLocale::C)
        locale = QLocale(QLocale::English, QLocale::UnitedStates);
    QCollator collator(locale);
    collator.setNumericMode(true);
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    const auto last = items.begin() + std::min<qsizetype>(max, items.size());
    std::partial_sort(items.begin(), last, items.end(), [&](const Item &a, const Item &b) {
        return FileLogic::compareEntries(a.entry, b.entry, key, sort.descending, sort.foldersFirst, collator) < 0;
    });
    for (auto i = items.begin(); i != last; ++i)
        out.first << i->path;
    return out;
}

FolderWeight folderWeight(const QString &path, const std::function<bool()> &cancel, int limitMs)
{
    FolderWeight out;
    QElapsedTimer clock;
    clock.start();
    struct stat top;
    if (::stat(QFile::encodeName(path).constData(), &top) != 0 || !S_ISDIR(top.st_mode))
        return out;
    QSet<quint64> seen; // the files with several names
    QList<QByteArray> folders{QFile::encodeName(path)};
    int follow = 0; // the folder asked for may be a link; the ones under it are never followed
    while (!folders.isEmpty()) {
        const QByteArray folder = folders.takeLast();
        const int fd = ::open(folder.constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NONBLOCK | follow);
        follow = O_NOFOLLOW;
        DIR *dir = fd < 0 ? nullptr : ::fdopendir(fd);
        if (!dir) {
            if (fd >= 0)
                ::close(fd);
            continue; // not readable: what it holds is not known, as in Files' own sum
        }
        while (const dirent *entry = ::readdir(dir)) {
            const QByteArrayView name(entry->d_name);
            if (name == "." || name == "..")
                continue;
            if ((cancel && cancel()) || clock.elapsed() > limitMs) {
                ::closedir(dir);
                return out;
            }
            struct stat st;
            if (::fstatat(::dirfd(dir), entry->d_name, &st, AT_SYMLINK_NOFOLLOW) != 0 || st.st_dev != top.st_dev)
                continue;
            if (S_ISDIR(st.st_mode)) {
                folders.append(folder + '/' + entry->d_name);
            } else if (S_ISREG(st.st_mode)) {
                if (st.st_nlink > 1) {
                    if (seen.contains(st.st_ino))
                        continue;
                    seen.insert(st.st_ino);
                }
                out.bytes += st.st_size;
            }
        }
        ::closedir(dir);
    }
    out.complete = true;
    return out;
}

} // namespace preview
