#include "foldercount.h"
#include "imagesize.h"
#include "workers.h"

#include <QFile>

#include <cstring>
#include <memory>

#include <dirent.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace FolderCount
{
Count count(const QString &path, const FolderStyleStore::Mounts &mounts)
{
    QString resolved;
    if (ImageSize::check(path, mounts, nullptr, &resolved, S_IFDIR) != ImageSize::Refusal::None)
        return {};
    const int fd = ::open(QFile::encodeName(resolved).constData(), O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0)
        return {};
    DIR *dir = ::fdopendir(fd);
    if (!dir) {
        ::close(fd);
        return {};
    }
    Count found{0, 0};
    while (const struct dirent *entry = ::readdir(dir)) {
        if (std::strcmp(entry->d_name, ".") == 0 || std::strcmp(entry->d_name, "..") == 0)
            continue;
        found.all++;
        if (entry->d_name[0] != '.')
            found.shown++;
        // One past the limit tells "over" it, hidden or not.
        if (found.all > kMaxItems) {
            found.shown = found.all;
            break;
        }
        if (Workers::stopping())
            break;
    }
    ::closedir(dir);
    return found;
}
} // namespace FolderCount

FolderCounts::FolderCounts(QObject *parent)
    : QObject(parent)
{
    m_recount.setSingleShot(true);
    m_recount.setInterval(kRecountMs);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this](const QString &path) {
        if (!m_changed.contains(path))
            m_changed.append(path);
        // Not started again by the next change: a long copy into a folder shows its number grow.
        if (!m_recount.isActive())
            m_recount.start();
    });
    connect(&m_recount, &QTimer::timeout, this, [this] {
        for (const QString &path : std::as_const(m_changed)) {
            if (m_counts.contains(path) && !m_queue.contains(path))
                m_queue.append(path);
        }
        m_changed.clear();
        startNext();
    });
}

FolderCount::Count FolderCounts::of(const QString &path)
{
    const auto known = m_counts.constFind(path);
    if (known != m_counts.cend())
        return *known;
    if (m_counts.size() >= kMaxKept)
        clear();
    m_counts.insert(path, {});
    m_queue.append(path);
    startNext();
    return {};
}

void FolderCounts::clear()
{
    ++m_generation;
    m_counts.clear();
    m_queue.clear();
    m_changed.clear();
    m_recount.stop();
    if (!m_watched.isEmpty())
        m_watcher.removePaths(m_watched);
    m_watched.clear();
}

void FolderCounts::setMountsForTests(const FolderStyleStore::Mounts &mounts)
{
    m_mounts = mounts;
}

void FolderCounts::startNext()
{
    if (m_running || m_queue.isEmpty())
        return;
    m_running = true;
    // The last asked first: what the view shows now, before what a fast scroll went past.
    QStringList batch;
    while (!m_queue.isEmpty() && batch.size() < kBatch)
        batch.append(m_queue.takeLast());
    auto found = std::make_shared<QHash<QString, FolderCount::Count>>();
    Workers::run(
        this,
        [batch, found, mounts = m_mounts] {
            const FolderStyleStore::Mounts table = mounts ? *mounts : FolderStyleStore::Mounts::system();
            for (const QString &path : batch) {
                if (Workers::stopping())
                    return;
                found->insert(path, FolderCount::count(path, table));
            }
        },
        [this, found, generation = m_generation] {
            m_running = false;
            if (generation == m_generation)
                take(*found);
            startNext();
        });
}

void FolderCounts::take(const QHash<QString, FolderCount::Count> &found)
{
    bool changed = false;
    for (auto it = found.cbegin(); it != found.cend(); ++it) {
        const auto known = m_counts.find(it.key());
        if (known == m_counts.end())
            continue;
        if (it->all >= 0)
            watch(it.key());
        if (*known == *it)
            continue;
        *known = *it;
        changed = true;
    }
    if (changed)
        emit counted();
}

void FolderCounts::watch(const QString &path)
{
    if (m_watched.contains(path))
        return;
    while (m_watched.size() >= kMaxWatched)
        m_watcher.removePath(m_watched.takeFirst());
    if (m_watcher.addPath(path))
        m_watched.append(path);
}
