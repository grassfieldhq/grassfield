#pragma once

#include "folderstylestore.h"

#include <QFileSystemWatcher>
#include <QHash>
#include <QObject>
#include <QStringList>
#include <QTimer>

#include <optional>

// How many items the folders of a listing hold: what the list view's Size column says of a folder (docs/specs/files.md F4),
// counted off the GUI thread, for the rows a view shows only. A folder is opened only when its path stays on local disks,
// decided from the mount table before anything is looked at (ImageSize's rule): a share that does not answer is never asked.
namespace FolderCount
{
// Where a count stops: a folder with more items than this says "more than" it.
constexpr int kMaxItems = 100000;

struct Count {
    int shown = -1; // without the hidden items (a name that starts with a dot); -1 when unknown or refused
    int all = -1;
    bool operator==(const Count &o) const { return shown == o.shown && all == o.all; }
};

// Blocking: reads the names of `path`, a folder or a link to one. Never on the GUI thread.
Count count(const QString &path, const FolderStyleStore::Mounts &mounts);
} // namespace FolderCount

// The counts of one listing (a FolderModel), kept while the folder is shown. Counted again when a folder changes: the last
// kMaxWatched ones are watched.
class FolderCounts : public QObject
{
    Q_OBJECT

public:
    static constexpr int kMaxKept = 4096;
    static constexpr int kMaxWatched = 256;
    // Folders counted by one worker, one worker at a time: the first rows get their number before the last ones are read.
    static constexpr int kBatch = 16;
    static constexpr int kRecountMs = 500;

    explicit FolderCounts(QObject *parent = nullptr);

    // The count known for the local folder `path` (-1 none yet); asks for it once when missing. counted() follows.
    FolderCount::Count of(const QString &path);
    void clear();

    // Tests: the mount table used instead of the system's.
    void setMountsForTests(const FolderStyleStore::Mounts &mounts);

signals:
    // One or more folders got a new count.
    void counted();

private:
    void startNext();
    void take(const QHash<QString, FolderCount::Count> &found);
    void watch(const QString &path);

    QHash<QString, FolderCount::Count> m_counts;
    QStringList m_queue;
    bool m_running = false;
    // Answers of a worker started before clear() are of another listing.
    int m_generation = 0;
    QFileSystemWatcher m_watcher;
    QStringList m_watched; // the oldest first
    QStringList m_changed;
    QTimer m_recount;
    std::optional<FolderStyleStore::Mounts> m_mounts;
};
