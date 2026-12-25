#pragma once

#include <QHash>
#include <QObject>
#include <QString>
#include <QUrl>

#include <atomic>
#include <functional>
#include <memory>

// An archive opened as a folder (ADR-0089, docs/specs/files.md "Archives as folders"): KIO's archive worker (kio-extras) lists it under an address of
// its own (zip:, tar:, sevenz:), and nothing of it is written on the disk. It writes nothing either: an archive is read, never changed.
namespace ArchiveFolder
{
// Whether `url` is in an archive, its first folder included.
bool isInside(const QUrl &url);
// The first folder of the archive at `path`; an empty address for a file Files does not expand.
QUrl urlOf(const QString &path);
// The archive `url` is in: the first name of its path that is an archive's. A folder can have such a name: when several do, the first that is a file.
QString archiveOf(const QUrl &url);

// Why an archive is not opened as a folder.
enum class Trouble {
    None,
    Gone, // no file, or one that can't be read
    Damaged, // it can't be read to its end
    Locked, // a zip with items under a password: KIO's worker has no way to ask for it
    TooLarge, // it holds more than kMostUnpacked
    NoRoom, // … or than there is room for
};
// KIO's worker first writes a compressed tar, unpacked, in the temporary folder, whatever its size: that size is counted before (`bsdcat`, its output
// thrown away), to its last byte, which the archive's own table does not tell. A zip or a 7z is read in place. Slow for a large one: never on the
// interface's thread. `stopped`: asked now and then. `most` and `room`: a test's own.
constexpr qint64 kMostUnpacked = qint64(2) * 1024 * 1024 * 1024;
Trouble look(const QString &path, const std::function<bool()> &stopped = {}, qint64 most = kMostUnpacked, qint64 room = -1);
QString sentence(Trouble trouble);
}

// The answers of ArchiveFolder::look, one for the whole application: an archive looked at once is known as long as it does not change.
class ArchiveGate : public QObject
{
    Q_OBJECT

public:
    static ArchiveGate *instance();
    // Looks at the archive `url` is in, on a worker, then calls `answer` (never before this returns; not at all when `context` has gone, or once the
    // flag it gives is raised).
    std::shared_ptr<std::atomic_bool> ask(const QUrl &url, QObject *context, std::function<void(ArchiveFolder::Trouble)> answer);

private:
    using QObject::QObject;
    // The archives that can be opened, and what they were then: inode, size, date.
    QHash<QString, QString> m_known;
};
