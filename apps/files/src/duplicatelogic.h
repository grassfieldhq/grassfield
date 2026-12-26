#pragma once

#include <QByteArray>
#include <QList>
#include <QString>

#include <atomic>
#include <functional>

// The files that hold the same (docs/specs/files.md, "Finding duplicates"): the walk, the reading, and which of each group is kept. Blocking: it
// runs on a worker and touches nothing.
namespace DuplicateLogic
{
// A file as it was when it was found. A file that has several names (hard links) is one file, under the first of them.
struct File {
    QString path;
    qint64 size = 0;
    qint64 modified = 0; // nanoseconds
    quint64 device = 0;
    quint64 inode = 0;
};

// Files that hold the same, at least two, by path.
struct Group {
    qint64 size = 0; // of each
    QList<File> files;
};

struct Progress {
    std::atomic_bool stop = false;
    // The application is ending.
    bool (*quitting)() = nullptr;
    bool stopped() const { return stop || (quitting != nullptr && quitting()); }
    std::atomic<qint64> found = 0;
    // Bytes, once it is known what has to be read whole.
    std::atomic<qint64> toRead = 0;
    std::atomic<qint64> read = 0;
};

struct Found {
    QList<File> files;
    // Folders and files that couldn't be read, or aren't on a disk of this computer.
    int leftOut = 0;
    bool tooMany = false;
};

// Nothing is looked for past this many files.
constexpr int kMostFiles = 500000;

// The files of these folders and of all they hold. Not the empty ones, not the hidden ones or what a hidden folder holds (a program's own, that it
// looks for where it put it), not through links. `onDisk` says whether a folder on another file system is on a disk of this computer.
Found walk(const QStringList &folders, Progress &progress, const std::function<bool(const QByteArray &folder)> &onDisk, int most = kMostFiles);

// Those that hold the same, the heaviest copies first: of the same size, then of the same beginning, then read whole. What changes while it is read,
// or can't be read, is in no group and counts in `leftOut`.
QList<Group> same(QList<File> files, Progress &progress, int &leftOut);

enum class Keep { Every, Oldest, Newest };
// The one of the group that is kept (0-based; the shortest path among those of the same date), -1 for Every.
int kept(const Group &group, Keep keep);

// Whether the file is still the one that was read: its place, size and date.
bool unchanged(const File &file);
} // namespace DuplicateLogic
