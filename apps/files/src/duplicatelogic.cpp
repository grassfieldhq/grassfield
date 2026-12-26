#include "duplicatelogic.h"

#include <QCryptographicHash>
#include <QFile>
#include <QHash>
#include <QScopeGuard>
#include <QSet>

#include <algorithm>
#include <cerrno>

#include <dirent.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace
{
using DuplicateLogic::File;
using DuplicateLogic::Group;
using DuplicateLogic::Progress;

// Enough to tell most files of the same size apart, in one read.
constexpr qint64 kBeginning = 64 * 1024;
constexpr qint64 kBlock = 1024 * 1024;

qint64 dateOf(const struct stat &st)
{
    return qint64(st.st_mtim.tv_sec) * 1000000000 + st.st_mtim.tv_nsec;
}

bool sameFile(const File &file, const struct stat &st)
{
    return S_ISREG(st.st_mode) && quint64(st.st_dev) == file.device && quint64(st.st_ino) == file.inode && st.st_size == file.size && dateOf(st) == file.modified;
}

// The digest of the file's first `length` bytes; empty when it can't be read, is no longer the same file or changed meanwhile.
QByteArray digest(const File &file, qint64 length, Progress &progress, bool counted, QByteArray &buffer)
{
    // O_NONBLOCK: it may have become a pipe since.
    const int fd = ::open(QFile::encodeName(file.path).constData(), O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0)
        return {};
    const auto close = qScopeGuard([fd] { ::close(fd); });
    struct stat st{};
    if (::fstat(fd, &st) != 0 || !sameFile(file, st))
        return {};
    QCryptographicHash hash(QCryptographicHash::Blake2b_256);
    for (qint64 left = length; left > 0;) {
        if (progress.stopped())
            return {};
        const ssize_t got = ::read(fd, buffer.data(), size_t(qMin<qint64>(left, buffer.size())));
        if (got < 0 && errno == EINTR)
            continue;
        if (got <= 0)
            return {};
        hash.addData(QByteArrayView(buffer.constData(), got));
        left -= got;
        if (counted)
            progress.read += got;
    }
    if (::fstat(fd, &st) != 0 || !sameFile(file, st))
        return {};
    return hash.result();
}

// The files of `group` that have the same digest, two or more.
QList<Group> split(const Group &group, qint64 length, Progress &progress, bool counted, int &leftOut, QByteArray &buffer)
{
    QHash<QByteArray, QList<File>> by;
    for (const File &file : group.files) {
        const QByteArray sum = digest(file, length, progress, counted, buffer);
        if (progress.stopped())
            return {};
        if (sum.isEmpty())
            ++leftOut;
        else
            by[sum] << file;
    }
    QList<Group> out;
    for (auto it = by.cbegin(); it != by.cend(); ++it) {
        if (it->size() > 1)
            out << Group{group.size, *it};
    }
    return out;
}
} // namespace

namespace DuplicateLogic
{
Found walk(const QStringList &folders, Progress &progress, const std::function<bool(const QByteArray &folder)> &onDisk, int most)
{
    Found out;
    QSet<std::pair<quint64, quint64>> seen; // files with several names, and folders: one may be inside another, or mounted twice
    QHash<quint64, bool> disks;
    struct Folder {
        QByteArray path;
        int follow = O_NOFOLLOW;
    };
    QList<Folder> todo;
    // The ones asked for may be links themselves.
    for (auto it = folders.crbegin(); it != folders.crend(); ++it)
        todo << Folder{QFile::encodeName(*it), 0};
    while (!todo.isEmpty() && !progress.stopped()) {
        const auto [folder, follow] = todo.takeLast();
        const int fd = ::open(folder.constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NONBLOCK | follow);
        struct stat st{};
        if (fd < 0 || ::fstat(fd, &st) != 0) {
            if (fd >= 0)
                ::close(fd);
            ++out.leftOut;
            continue;
        }
        if (seen.contains({st.st_dev, st.st_ino})) {
            ::close(fd);
            continue;
        }
        seen.insert({st.st_dev, st.st_ino});
        auto disk = disks.constFind(st.st_dev);
        if (disk == disks.cend())
            disk = disks.insert(st.st_dev, onDisk(folder));
        DIR *dir = *disk ? ::fdopendir(fd) : nullptr;
        if (dir == nullptr) {
            ::close(fd);
            ++out.leftOut;
            continue;
        }
        const auto close = qScopeGuard([dir] { ::closedir(dir); });
        const QByteArray top = folder.endsWith('/') ? folder : folder + '/';
        while (const dirent *entry = ::readdir(dir)) {
            if (progress.stopped())
                return out;
            if (entry->d_name[0] == '.' || (entry->d_type != DT_REG && entry->d_type != DT_DIR && entry->d_type != DT_UNKNOWN))
                continue;
            if (entry->d_type == DT_DIR) {
                todo << Folder{top + entry->d_name};
                continue;
            }
            if (::fstatat(fd, entry->d_name, &st, AT_SYMLINK_NOFOLLOW) != 0) {
                ++out.leftOut;
                continue;
            }
            if (S_ISDIR(st.st_mode)) {
                todo << Folder{top + entry->d_name};
                continue;
            }
            if (!S_ISREG(st.st_mode) || st.st_size <= 0)
                continue;
            if (st.st_nlink > 1) {
                if (seen.contains({st.st_dev, st.st_ino}))
                    continue;
                seen.insert({st.st_dev, st.st_ino});
            }
            if (out.files.size() >= most) {
                out.tooMany = true;
                return out;
            }
            out.files << File{QFile::decodeName(top + entry->d_name), qint64(st.st_size), dateOf(st), quint64(st.st_dev), quint64(st.st_ino)};
            progress.found = out.files.size();
        }
    }
    return out;
}

QList<Group> same(QList<File> files, Progress &progress, int &leftOut)
{
    std::sort(files.begin(), files.end(), [](const File &a, const File &b) { return a.size != b.size ? a.size > b.size : a.path < b.path; });
    QByteArray buffer(kBlock, Qt::Uninitialized);
    QList<Group> alike;
    for (qsizetype i = 0; i < files.size();) {
        qsizetype end = i + 1;
        while (end < files.size() && files.at(end).size == files.at(i).size)
            ++end;
        if (end - i > 1)
            alike << split({files.at(i).size, files.mid(i, end - i)}, qMin(files.at(i).size, kBeginning), progress, false, leftOut, buffer);
        if (progress.stopped())
            return {};
        i = end;
    }
    qint64 bytes = 0;
    for (const Group &group : std::as_const(alike))
        bytes += group.size > kBeginning ? group.size * group.files.size() : 0;
    progress.toRead = bytes;
    QList<Group> out;
    for (const Group &group : std::as_const(alike)) {
        out << (group.size > kBeginning ? split(group, group.size, progress, true, leftOut, buffer) : QList<Group>{group});
        if (progress.stopped())
            return {};
    }
    for (Group &group : out)
        std::sort(group.files.begin(), group.files.end(), [](const File &a, const File &b) { return a.path < b.path; });
    std::sort(out.begin(), out.end(), [](const Group &a, const Group &b) {
        const qint64 x = a.size * (a.files.size() - 1);
        const qint64 y = b.size * (b.files.size() - 1);
        return x != y ? x > y : a.files.constFirst().path < b.files.constFirst().path;
    });
    return out;
}

int kept(const Group &group, Keep keep)
{
    if (keep == Keep::Every)
        return -1;
    int best = 0;
    for (int i = 1; i < group.files.size(); ++i) {
        const File &a = group.files.at(i);
        const File &b = group.files.at(best);
        if (a.modified != b.modified ? (a.modified < b.modified) == (keep == Keep::Oldest) : a.path.size() < b.path.size())
            best = i;
    }
    return best;
}

bool unchanged(const File &file)
{
    struct stat st{};
    return ::lstat(QFile::encodeName(file.path).constData(), &st) == 0 && sameFile(file, st);
}
} // namespace DuplicateLogic
