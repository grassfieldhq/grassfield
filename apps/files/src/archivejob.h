#pragma once

#include <QEventLoopLocker>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QString>
#include <QStringList>
#include <QTimer>

#include "archivelogic.h"

#include <atomic>
#include <functional>
#include <memory>

class QThread;

// One Compress or Expand (ADR-0029): bsdtar in a child process (ArchiveLogic's command lines), into a hidden temporary
// name next to the items, then renamed to the Finder's name. A cancel, a failure or a disk that fills up kills the child
// and removes the temporary file or folder; nothing half-written is ever left under a real name. Expand first lists the
// archive and refuses one larger than the free space less kFreeMargin, then stops the child if the free space falls
// under the margin while it writes (a listing can lie). The listing is counted as it comes (ArchiveLogic::ListingTally:
// any number of members, for as long as it takes; Stop ends it), never kept (audit F4). Messages are translated (FilesApp
// shows them).
//
// Nothing of a cancel or a failure waits on the GUI thread (audit F3): the child is killed and not waited for, the marking
// worker is told to stop, and once both have ended the staging item is removed on a worker (a tree of 100,000 files takes
// seconds); its registry line goes when it is gone, and stays when something could not be removed (the next start sweeps it).
class ArchiveJob : public QObject
{
    Q_OBJECT

public:
    // Free space always kept on the destination's disk.
    static constexpr qint64 kFreeMargin = qint64(64) * 1024 * 1024;
    static constexpr int kPollMs = 500;

    enum class Kind { Compress, Expand };

    // Compress `names` (items of `folder`) into a zip in `folder`; Expand `archive` next to itself. `bsdtar`: the
    // program's path ("" when it is missing: the job fails at once with that message).
    // How the archive is made: its format (ArchiveLogic::formatOf), its name without the extension ("" for the usual one) and, for a zip, a password.
    struct Making {
        QString format = QStringLiteral("zip");
        QString stem = {};
        QString password = {};
    };
    static ArchiveJob *compress(const QString &bsdtar, const QString &folder, const QStringList &names, QObject *parent, const Making &making);
    static ArchiveJob *compress(const QString &bsdtar, const QString &folder, const QStringList &names, QObject *parent = nullptr);
    static ArchiveJob *expand(const QString &bsdtar, const QString &archive, QObject *parent = nullptr);
    ~ArchiveJob() override;

    void start();
    void cancel();
    Kind kind() const { return m_kind; }
    // The item it names in the user's words ("Archive.zip" being made, "photos.zip" being expanded).
    QString subject() const;
    // The Expand failed because the archive's download marks could not be copied onto every extracted file: nothing was kept
    // (the Archive Utility model, fail closed). FilesApp says so in a sheet.
    bool unsafe() const { return m_unsafe; }

    // The answer to passwordNeeded, once for each. A password goes to bsdtar on its standard input, the only way in: never on a command line, which
    // every process of the session can read, never in a file or a message, and nothing keeps it.
    void givePassword(const QString &password);

    // Staging names still in use are recorded, one line each, in stagingRegistry() (<state>/files-staging, ADR-0020): the
    // boot, the Files process and its start time, the percent-encoded path. A Files that was killed during a Compress or an
    // Expand leaves its lines; sweepStaleStaging() (FilesApp, at start, off the GUI thread) removes the items of lines whose
    // process is gone, by descriptor (LaunchGuard::removeTree), and only an absolute path whose last name is a staging name
    // (".grassfield-expand-<8 hex>", ".grassfield-compress-<8 hex>.zip") of the user's own. Returns the items removed. The
    // registry is read whole (up to 64 MiB) or left untouched; the lines of live processes are always kept.
    static QString stagingRegistry();
    // At most this many lines in the registry: a Compress or Expand that would add one more doesn't start ("… can’t be
    // expanded here."); no line of a live Files is ever dropped. A sweep at each start removes the lines of gone processes.
    static constexpr int kMaxStagingLines = 4096;
    static int sweepStaleStaging(const QString &registry = QString());

signals:
    // The Expand waits for the archive's password (givePassword, or cancel). `wrong`: the one given isn't.
    void passwordNeeded(bool wrong);
    // `error` is "" on success and on a cancel; `result` the new archive or the expanded item.
    void finished(bool ok, const QString &error, const QString &result);

private:
    ArchiveJob(Kind kind, const QString &bsdtar, QObject *parent);
    void run(const QStringList &args);
    void listed();
    void extracted();
    void finishExpand(const QStringList &top);
    void compressed();
    void fail(const QString &error);
    // Kills the child, stops the marking worker and hands the staging item to a worker that removes it once both have ended.
    void discard();
    bool setTemp(const QString &path);
    void forgetTemp();
    QString failureText(const QString &fallback) const;

    // Files goes on without a window until the job is over, as it does for a copy (ADR-0086).
    QEventLoopLocker m_keepsFiles;
    Kind m_kind;
    QString m_bsdtar;
    QString m_folder;
    QStringList m_names;
    QString m_archive;
    QString m_temp;
    QProcess *m_process = nullptr;
    QTimer m_poll;
    bool m_listing = false;
    bool m_done = false;
    ArchiveLogic::ListingTally m_tally;
    QByteArray m_errors;
    QByteArray m_end; // the last bytes it wrote there
    Making m_making;
    // bsdtar asked for a password and waits; how many it was given.
    bool m_asked = false;
    int m_given = 0;
    // Expand of a downloaded archive: the worker that copies its marks onto the staging tree, and its stop flag.
    QThread *m_marking = nullptr;
    std::shared_ptr<std::atomic_bool> m_stop = std::make_shared<std::atomic_bool>(false);
    bool m_unsafe = false;
    // Entries the marking may walk (0: no cap); only a test changes it (ArchiveJobTestAccess, tst_fileslaunch.cpp).
    static inline qint64 s_markCap = 0;
    friend class ArchiveJobTestAccess;
    // Called on the removal worker right before a staging item is removed; only a test sets it (tst_archive.cpp).
    static inline std::function<void()> s_beforeRemoval;
    friend class ArchiveRemovalTestAccess;
};
