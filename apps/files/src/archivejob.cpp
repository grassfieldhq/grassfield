#include "archivejob.h"

#include "archivelogic.h"
#include "filelogic.h"
#include "launchguard.h"
#include "runmode.h"
#include "workers.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRandomGenerator>
#include <QStorageInfo>
#include <QThread>

#include <fcntl.h>
#include <functional>
#include <sys/file.h>
#include <unistd.h>

namespace
{
QString hiddenName(const QString &folder, const QString &prefix, const QString &suffix)
{
    for (int attempt = 0; attempt < 100; ++attempt) {
        const QString name = QStringLiteral(".grassfield-%1-%2%3").arg(prefix).arg(QRandomGenerator::global()->generate(), 8, 16, QLatin1Char('0')).arg(suffix);
        if (!QFileInfo::exists(folder + QLatin1Char('/') + name))
            return folder + QLatin1Char('/') + name;
    }
    return {};
}

qint64 freeSpace(const QString &folder)
{
    QStorageInfo info(folder);
    info.refresh();
    return info.isValid() ? info.bytesAvailable() : -1;
}

// The staging registry (ArchiveJob::stagingRegistry): who holds a staging name. A holder is this boot, a process id and that
// process's start time (field 22 of /proc/<pid>/stat), so that a process id used again by another program is no holder.
// The registry is read whole, or not at all: a file larger than this (only a same-user process could make it) is left as it
// is, and nothing is added to it, swept from it or rewritten (third counter-review of fd5823de, m-d: the lines past 1 MiB were
// dropped on the rewrite, and their staging folders never swept).
constexpr qint64 kMaxRegistry = qint64(64) * 1024 * 1024;

QByteArray bootId()
{
    QFile f(QStringLiteral("/proc/sys/kernel/random/boot_id"));
    return f.open(QIODevice::ReadOnly) ? f.read(64).trimmed() : QByteArray();
}

QByteArray startTime(qint64 pid)
{
    QFile f(QStringLiteral("/proc/%1/stat").arg(pid));
    if (!f.open(QIODevice::ReadOnly))
        return {};
    const QByteArray stat = f.read(4096);
    const qsizetype close = stat.lastIndexOf(')');
    if (close < 0)
        return {};
    // After the command's closing parenthesis and a space: field 3 (the state) first, so field 22 is the 20th.
    const QList<QByteArray> fields = stat.mid(close + 2).split(' ');
    return fields.size() > 19 ? fields.at(19) : QByteArray();
}

QByteArray holderLine(const QString &path)
{
    static const QByteArray self = bootId() + ' ' + QByteArray::number(qint64(::getpid())) + ' ' + startTime(::getpid());
    return self + ' ' + QFile::encodeName(path).toPercentEncoding();
}

// The registry's lines, changed by `edit` under an exclusive lock (flock: Files' processes and threads in turn), written back
// whole. False, with nothing written, when it can't be opened, locked or read whole.
bool editRegistry(const QString &file, const std::function<void(QList<QByteArray> &)> &edit)
{
    if (!QDir().mkpath(QFileInfo(file).absolutePath()))
        return false;
    const int fd = ::open(QFile::encodeName(file).constData(), O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0600);
    if (fd < 0)
        return false;
    if (::flock(fd, LOCK_EX) != 0) {
        ::close(fd);
        return false;
    }
    QByteArray content;
    char buffer[4096];
    ssize_t n = 0;
    while ((n = ::read(fd, buffer, sizeof buffer)) > 0 && content.size() <= kMaxRegistry)
        content.append(buffer, n);
    if (n < 0 || content.size() > kMaxRegistry) {
        ::close(fd);
        return false;
    }
    QList<QByteArray> lines;
    for (const QByteArray &line : content.split('\n')) {
        if (!line.isEmpty())
            lines << line;
    }
    edit(lines);
    QByteArray out;
    for (const QByteArray &line : std::as_const(lines))
        out += line + '\n';
    const bool ok = ::ftruncate(fd, 0) == 0 && ::pwrite(fd, out.constData(), size_t(out.size()), 0) == ssize_t(out.size());
    ::close(fd); // and the lock with it
    return ok;
}

// The staging item `temp` of a job that ended without a result, removed on a worker once the child and the marking worker
// have ended (audit F3). Only the job's own hidden name in its folder; its registry line goes once it is gone.
class StagingReaper : public QObject
{
public:
    StagingReaper(QProcess *process, QThread *marking, const QString &temp, const QString &folder, std::function<void()> beforeRemoval)
        : m_temp(temp)
        , m_folder(folder)
        , m_beforeRemoval(std::move(beforeRemoval))
    {
        if (process) {
            process->setParent(this);
            if (process->state() != QProcess::NotRunning) {
                ++m_pending;
                connect(process, &QProcess::finished, this, &StagingReaper::ended);
                process->kill(); // SIGKILL: reaped by the event loop, never waited for here
            }
        }
        if (marking) {
            marking->setParent(this);
            if (!marking->isFinished() && marking->isRunning()) {
                ++m_pending;
                connect(marking, &QThread::finished, this, &StagingReaper::ended);
            }
        }
        if (m_pending == 0)
            remove();
    }

private:
    void ended()
    {
        if (--m_pending == 0)
            remove();
    }

    void remove()
    {
        if (m_temp.isEmpty()) {
            deleteLater();
            return;
        }
        Workers::run(
            this,
            [temp = m_temp, folder = m_folder, before = m_beforeRemoval] {
                if (before)
                    before();
                const QFileInfo info(temp);
                if (!info.fileName().startsWith(QStringLiteral(".grassfield-")) || QFileInfo(info.absolutePath()) != QFileInfo(folder))
                    return;
                // By descriptor, no link followed, each folder opened up first (an archive's 0100 or 0500 folders), a tree
                // deeper than PATH_MAX too. What stays keeps its line: the next Files to start tries again (sweepStaleStaging).
                if (!LaunchGuard::removeTree(temp)) {
                    qInfo("grassfield-files: a staging item could not be removed entirely");
                    return;
                }
                const QByteArray line = holderLine(temp);
                editRegistry(ArchiveJob::stagingRegistry(), [&line](QList<QByteArray> &lines) { lines.removeAll(line); });
            },
            [this] { deleteLater(); });
    }

    QString m_temp;
    QString m_folder;
    std::function<void()> m_beforeRemoval;
    int m_pending = 0;
};
} // namespace

ArchiveJob::ArchiveJob(Kind kind, const QString &bsdtar, QObject *parent)
    : QObject(parent)
    , m_kind(kind)
    , m_bsdtar(bsdtar)
{
    m_poll.setInterval(kPollMs);
    connect(&m_poll, &QTimer::timeout, this, [this] {
        const qint64 free = freeSpace(m_folder);
        if (free >= 0 && free < kFreeMargin)
            fail(tr("There isn’t enough space on the disk: “%1” was stopped.").arg(FileLogic::displayName(subject())));
    });
}

ArchiveJob *ArchiveJob::compress(const QString &bsdtar, const QString &folder, const QStringList &names, QObject *parent)
{
    return compress(bsdtar, folder, names, parent, Making());
}

ArchiveJob *ArchiveJob::compress(const QString &bsdtar, const QString &folder, const QStringList &names, QObject *parent, const Making &making)
{
    auto *job = new ArchiveJob(Kind::Compress, bsdtar, parent);
    job->m_folder = folder;
    job->m_names = names;
    job->m_making = making;
    job->m_making.format = ArchiveLogic::formatOf(making.format);
    return job;
}

ArchiveJob *ArchiveJob::expand(const QString &bsdtar, const QString &archive, QObject *parent)
{
    auto *job = new ArchiveJob(Kind::Expand, bsdtar, parent);
    job->m_archive = archive;
    job->m_folder = QFileInfo(archive).absolutePath();
    return job;
}

ArchiveJob::~ArchiveJob()
{
    if (!m_done) {
        m_done = true;
        discard();
    } else if (m_marking) {
        // Done, and a marking worker that has not ended yet can only be a stopped one: it ends at its next entry.
        discard();
    }
}

QString ArchiveJob::stagingRegistry()
{
    return grassfield::apps::runmode::stateDir() + QStringLiteral("/files-staging");
}

int ArchiveJob::sweepStaleStaging(const QString &registry)
{
    const QString file = registry.isEmpty() ? stagingRegistry() : registry;
    if (!QFileInfo::exists(file))
        return 0;
    const QByteArray boot = bootId();
    QStringList stale;
    editRegistry(file, [&boot, &stale](QList<QByteArray> &lines) {
        for (auto it = lines.begin(); it != lines.end();) {
            const QList<QByteArray> fields = it->split(' ');
            bool held = false;
            if (fields.size() == 4 && !boot.isEmpty() && fields.at(0) == boot && !fields.at(2).isEmpty()) {
                bool ok = false;
                const qint64 pid = fields.at(1).toLongLong(&ok);
                held = ok && pid > 0 && startTime(pid) == fields.at(2);
            }
            if (held) {
                ++it;
                continue;
            }
            if (fields.size() == 4)
                stale << QFile::decodeName(QByteArray::fromPercentEncoding(fields.at(3)));
            it = lines.erase(it);
        }
    });
    int removed = 0;
    for (const QString &path : std::as_const(stale)) {
        if (!QDir::isAbsolutePath(path) || !LaunchGuard::insideStaging(QFileInfo(path).fileName()))
            continue;
        if (LaunchGuard::removeTree(path))
            ++removed;
        else
            qInfo("grassfield-files: a staging item left by an earlier Files could not be removed entirely");
    }
    return removed;
}

bool ArchiveJob::setTemp(const QString &path)
{
    // Never a staging name that a killed Files would leave unswept: not recorded (the registry can't be written, or already
    // holds kMaxStagingLines lines), no Compress or Expand. Lines of live Files processes are never dropped to make room.
    const QByteArray line = holderLine(path);
    bool added = false;
    const bool written = editRegistry(stagingRegistry(), [&line, &added](QList<QByteArray> &lines) {
        if (lines.size() >= kMaxStagingLines)
            return;
        lines << line;
        added = true;
    });
    if (!written || !added)
        return false;
    m_temp = path;
    return true;
}

void ArchiveJob::forgetTemp()
{
    if (m_temp.isEmpty())
        return;
    const QByteArray line = holderLine(m_temp);
    editRegistry(stagingRegistry(), [&line](QList<QByteArray> &lines) {
        lines.removeAll(line);
    });
    m_temp.clear();
}

QString ArchiveJob::subject() const
{
    if (m_kind == Kind::Expand)
        return QFileInfo(m_archive).fileName();
    return ArchiveLogic::compressName(m_names, [](const QString &) { return false; }, m_making.format, m_making.stem);
}

void ArchiveJob::start()
{
    if (m_bsdtar.isEmpty()) {
        fail(tr("Compress and Expand need bsdtar (libarchive), which isn’t installed."));
        return;
    }
    if (m_kind == Kind::Compress) {
        // Never an archive without the password that was asked for.
        if (!m_making.password.isEmpty() && !(ArchiveLogic::takesPassword(m_making.format) && ArchiveLogic::passwordFits(m_making.password))) {
            fail(tr("“%1” can’t be protected by this password.").arg(FileLogic::displayName(subject())));
            return;
        }
        const QString temp = hiddenName(m_folder, QStringLiteral("compress"), QStringLiteral(".zip"));
        if (temp.isEmpty() || !setTemp(temp)) {
            fail(tr("“%1” can’t be created here.").arg(FileLogic::displayName(subject())));
            return;
        }
        m_poll.start();
        run(ArchiveLogic::compressArgs(m_temp, m_folder, m_names, m_making.format, !m_making.password.isEmpty()));
        return;
    }
    m_listing = true;
    m_tally = ArchiveLogic::ListingTally();
    run(ArchiveLogic::listArgs(m_archive));
}

void ArchiveJob::run(const QStringList &args)
{
    m_errors.clear();
    m_asked = false;
    m_given = 0;
    m_process = new QProcess(this);
    m_process->setProgram(m_bsdtar);
    m_process->setArguments(args);
    m_process->setWorkingDirectory(m_folder);
    // Away from any terminal Files was started from: bsdtar would ask there for a password, which nobody would see. Without one it reads it from
    // its standard input, which is open only while there may be a password to give.
    m_process->setUnixProcessParameters(QProcess::UnixProcessFlag::CreateNewSession);
    if (m_listing || (m_kind == Kind::Compress && m_making.password.isEmpty()))
        m_process->setStandardInputFile(QProcess::nullDevice());
    connect(m_process, &QProcess::readyReadStandardOutput, this, [this] {
        // The listing is counted as it comes, never kept; nothing else bsdtar prints on its output is of use.
        const QByteArray chunk = m_process->readAllStandardOutput();
        if (m_listing)
            m_tally.feed(chunk);
    });
    connect(m_process, &QProcess::readyReadStandardError, this, [this] {
        // Only the start matters (the failure's reason), and the end while it runs (its question).
        const QByteArray said = m_process->readAllStandardError();
        m_end = (m_end + said).right(64);
        if (m_errors.size() < 64 * 1024)
            m_errors += said;
        if (m_done || m_asked || m_process->state() != QProcess::Running || !ArchiveLogic::asksPassword(m_end))
            return;
        // The question is not a reason of a failure.
        if (ArchiveLogic::asksPassword(m_errors))
            m_errors.chop(ArchiveLogic::kPasswordQuestion.size());
        m_end.clear();
        m_asked = true;
        if (m_kind == Kind::Expand)
            emit passwordNeeded(m_given > 0);
        else if (m_given == 0)
            givePassword(m_making.password);
        else
            fail(tr("“%1” can’t be protected by this password.").arg(FileLogic::displayName(subject())));
    });
    connect(m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            fail(tr("Compress and Expand need bsdtar (libarchive), which can’t be started."));
    });
    connect(m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        if (m_done)
            return;
        const QByteArray rest = m_process->readAllStandardOutput();
        if (m_listing) {
            m_tally.feed(rest);
            m_tally.finish();
        }
        if (status != QProcess::NormalExit || code != 0) {
            fail(failureText(m_kind == Kind::Compress ? tr("“%1” couldn’t be created.").arg(FileLogic::displayName(subject()))
                                                      : tr("“%1” couldn’t be expanded.").arg(FileLogic::displayName(subject()))));
            return;
        }
        m_process->deleteLater();
        m_process = nullptr;
        if (m_kind == Kind::Compress)
            compressed();
        else if (m_listing)
            listed();
        else
            extracted();
    });
    m_process->start();
}

void ArchiveJob::givePassword(const QString &password)
{
    if (m_done || !m_asked || !m_process)
        return;
    m_asked = false;
    ++m_given;
    // What it can't be given as typed (too long, a line break) can't be the one: bsdtar asks again.
    QByteArray line = ArchiveLogic::passwordFits(password) ? password.toUtf8() : QByteArray();
    line += '\n';
    m_making.password.clear();
    m_process->write(line);
}

QString ArchiveJob::failureText(const QString &fallback) const
{
    const QString errors = QString::fromLocal8Bit(m_errors).trimmed();
    const ArchiveLogic::Failure failure = m_kind == Kind::Expand ? ArchiveLogic::failureOf(errors) : ArchiveLogic::Failure::Other;
    if (failure == ArchiveLogic::Failure::Encrypted)
        return tr("“%1” is protected by a password in a way Files can’t undo.").arg(FileLogic::displayName(subject()));
    // A wrong password can pass for the right one until its content is read.
    if (m_given > 0 || failure == ArchiveLogic::Failure::Password)
        return tr("“%1” couldn’t be expanded: this may not be its password, or the archive is damaged.").arg(FileLogic::displayName(subject()));
    if (failure == ArchiveLogic::Failure::Damaged)
        return tr("“%1” couldn’t be expanded: the archive is damaged, or isn’t one.").arg(FileLogic::displayName(subject()));
    const QString first = errors.section(QLatin1Char('\n'), 0, 0).left(200);
    return first.isEmpty() ? fallback : fallback + QLatin1Char(' ') + first;
}

void ArchiveJob::listed()
{
    m_listing = false;
    const auto size = m_tally.total();
    const qint64 free = freeSpace(m_folder);
    if (size && free >= 0 && *size > free - kFreeMargin) {
        fail(tr("There isn’t enough space on the disk to expand “%1”.").arg(FileLogic::displayName(subject())));
        return;
    }
    const QString temp = hiddenName(m_folder, QStringLiteral("expand"), QString());
    // Recorded before it exists: a Files killed right after the mkdir leaves a line for the next sweep.
    if (temp.isEmpty() || !setTemp(temp) || !QDir().mkdir(m_temp)) {
        forgetTemp();
        fail(tr("“%1” can’t be expanded here.").arg(FileLogic::displayName(subject())));
        return;
    }
    m_poll.start();
    run(ArchiveLogic::expandArgs(m_archive, m_temp));
}

void ArchiveJob::extracted()
{
    m_poll.stop();
    const QStringList top = QDir(m_temp).entryList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot, QDir::Name);
    if (top.isEmpty()) {
        fail(tr("“%1” holds nothing to expand.").arg(FileLogic::displayName(subject())));
        return;
    }
    // The Archive Utility model: what came from the Internet inside an archive still did. bsdtar drops the archive's
    // extended attributes (--no-xattrs) but keeps its members' execute bits, so the archive's download marks are copied onto
    // every extracted regular file in the private staging folder, before anything gets a real name, on a worker thread (a
    // large tree takes seconds). Fail closed: one file left without them and nothing is kept (finishExpand).
    const LaunchGuard::DownloadMarks marks = LaunchGuard::downloadMarks(m_archive);
    if (!marks.any()) {
        finishExpand(top);
        return;
    }
    const QString temp = m_temp;
    const qint64 cap = s_markCap;
    const std::shared_ptr<std::atomic_bool> stop = m_stop;
    const auto result = std::make_shared<LaunchGuard::TreeMarks>();
    m_marking = QThread::create([temp, marks, cap, stop, result] {
        *result = LaunchGuard::markTree(temp, marks, cap, [stop](qint64) { return !stop->load(); });
    });
    m_marking->setParent(this); // destroyed with the job once ended; a cancel hands it to the StagingReaper (discard)
    connect(m_marking, &QThread::finished, this, [this, top, result] {
        m_marking->deleteLater();
        m_marking = nullptr;
        if (m_done)
            return; // canceled meanwhile (discard() took the worker and the staging item)
        if (!result->complete) {
            qInfo("grassfield-files: expand refused: the download marks could not be copied onto every file (%lld marked, %lld entries)",
                  static_cast<long long>(result->files), static_cast<long long>(result->entries));
            m_unsafe = true;
            fail(tr("“%1” couldn’t be expanded safely.").arg(FileLogic::displayName(subject())));
            return;
        }
        finishExpand(top);
    });
    m_marking->start();
}

void ArchiveJob::finishExpand(const QStringList &top)
{
    const auto exists = [this](const QString &name) { return QFileInfo::exists(m_folder + QLatin1Char('/') + name) || QFileInfo(m_folder + QLatin1Char('/') + name).isSymLink(); };
    const QString name = ArchiveLogic::expandName(QFileInfo(m_archive).fileName(), top, exists);
    const QString target = m_folder + QLatin1Char('/') + name;
    bool ok;
    if (top.size() == 1) {
        ok = QDir().rename(m_temp + QLatin1Char('/') + top.first(), target);
        if (ok)
            QDir().rmdir(m_temp);
    } else {
        ok = QDir().rename(m_temp, target);
    }
    if (!ok) {
        fail(tr("“%1” couldn’t be expanded.").arg(FileLogic::displayName(subject())));
        return;
    }
    forgetTemp();
    m_done = true;
    emit finished(true, QString(), target);
}

void ArchiveJob::compressed()
{
    m_poll.stop();
    const QString name = ArchiveLogic::compressName(m_names, [this](const QString &n) { return QFileInfo::exists(m_folder + QLatin1Char('/') + n); }, m_making.format, m_making.stem);
    const QString target = m_folder + QLatin1Char('/') + name;
    if (!QDir().rename(m_temp, target)) {
        fail(tr("“%1” couldn’t be created.").arg(FileLogic::displayName(name)));
        return;
    }
    forgetTemp();
    m_done = true;
    emit finished(true, QString(), target);
}

void ArchiveJob::cancel()
{
    if (m_done)
        return;
    fail(QString());
}

void ArchiveJob::fail(const QString &error)
{
    if (m_done)
        return;
    m_done = true;
    m_poll.stop();
    discard();
    emit finished(false, error, QString());
}

void ArchiveJob::discard()
{
    QProcess *process = m_process;
    m_process = nullptr;
    if (process)
        process->disconnect(this);
    QThread *marking = m_marking;
    m_marking = nullptr;
    if (marking) {
        m_stop->store(true); // the marking stops at its next entry
        marking->disconnect(this);
    }
    const QString temp = m_temp;
    m_temp.clear();
    if (!process && !marking && temp.isEmpty())
        return;
    // Lives on its own (no parent): the job may be deleted right after this returns.
    new StagingReaper(process, marking, temp, m_folder, s_beforeRemoval);
}
