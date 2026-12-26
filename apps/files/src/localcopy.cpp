#include "localcopy.h"

#include "archivefolder.h"
#include "archivejob.h"
#include "filelogic.h"
#include "launchguard.h"
#include "workers.h"

#include <KIO/FileCopyJob>

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QStorageInfo>

#include <cstdlib>

#include <sys/stat.h>

LocalCopy::LocalCopy(const QUrl &source, QObject *parent)
    : KCompositeJob(parent)
    , m_source(source)
{
    setCapabilities(KJob::Killable);
    m_poll.setInterval(ArchiveJob::kPollMs);
    connect(&m_poll, &QTimer::timeout, this, [this] {
        const QStorageInfo disk(m_folder);
        if (!disk.isValid() || disk.bytesAvailable() >= ArchiveJob::kFreeMargin)
            return;
        for (KJob *job : subjobs())
            job->kill();
        failed(tr("There isn’t enough space on the disk to open “%1”.").arg(FileLogic::displayName(m_source.fileName())));
    });
}

void LocalCopy::setMost(qint64 bytes, const QString &sentence)
{
    m_most = bytes;
    m_tooMuch = sentence;
}

QString LocalCopy::root()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/grassfield/files-copies");
}

void LocalCopy::sweep()
{
    Workers::run(nullptr, [] {
        const QDateTime yesterday = QDateTime::currentDateTime().addDays(-1);
        for (const QFileInfo &one : QDir(root()).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks)) {
            if (one.lastModified() < yesterday)
                LaunchGuard::removeTree(one.filePath());
        }
    });
}

void LocalCopy::start()
{
    const QString name = m_source.fileName();
    QByteArray folder = QFile::encodeName(root() + QStringLiteral("/XXXXXX"));
    // A name in an archive is any text: these are no file's.
    if (name.isEmpty() || name == QLatin1String(".") || name == QLatin1String("..") || !QDir().mkpath(root()) || !::mkdtemp(folder.data())) {
        failed(tr("“%1” can’t be opened from here. Copy it to a folder on this computer first.").arg(FileLogic::displayName(name)));
        return;
    }
    m_folder = QFile::decodeName(folder);
    m_path = m_folder + QLatin1Char('/') + name;
    KIO::FileCopyJob *copy = KIO::file_copy(m_source, QUrl::fromLocalFile(m_path), 0600, KIO::HideProgressInfo);
    copy->setUiDelegate(nullptr);
    connect(copy, &KJob::processedAmountChanged, this, [this](KJob *job, KJob::Unit unit, qulonglong amount) {
        if (unit == KJob::Bytes && m_most >= 0 && amount > qulonglong(m_most)) {
            removeSubjob(job);
            job->kill();
            failed(m_tooMuch);
            return;
        }
        setProcessedAmount(unit, amount);
    });
    connect(copy, &KJob::totalAmountChanged, this, [this](KJob *, KJob::Unit unit, qulonglong amount) { setTotalAmount(unit, amount); });
    addSubjob(copy);
    m_poll.start();
}

void LocalCopy::slotResult(KJob *job)
{
    if (isFinished())
        return;
    removeSubjob(job);
    m_poll.stop();
    if (job->error()) {
        failed(job->errorString());
        return;
    }
    const LaunchGuard::DownloadMarks marks = ArchiveFolder::isInside(m_source) ? LaunchGuard::downloadMarks(ArchiveFolder::archiveOf(m_source))
                                                                               : LaunchGuard::DownloadMarks{LaunchGuard::remoteOrigin(m_source), QByteArray()};
    if (marks.any() && !LaunchGuard::markFile(m_path, marks)) {
        failed(tr("“%1” wasn’t opened: Files couldn’t keep the mark that says it came from the Internet.").arg(FileLogic::displayName(m_source.fileName())));
        return;
    }
    // Nothing goes back where it comes from: an application says so when it saves, and offers another place.
    ::chmod(QFile::encodeName(m_path).constData(), 0400);
    emitResult();
}

void LocalCopy::failed(const QString &sentence)
{
    m_poll.stop();
    discard();
    setError(KJob::UserDefinedError);
    setErrorText(sentence);
    emitResult();
}

void LocalCopy::discard()
{
    m_path.clear();
    if (!m_folder.isEmpty())
        LaunchGuard::removeTree(m_folder);
    m_folder.clear();
}

bool LocalCopy::doKill()
{
    m_poll.stop();
    for (KJob *job : subjobs())
        job->kill();
    discard();
    return true;
}
