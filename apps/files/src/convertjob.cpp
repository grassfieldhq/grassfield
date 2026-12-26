#include "convertjob.h"

#include "filelogic.h"
#include "workers.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QMutex>
#include <QScopeGuard>
#include <QTemporaryFile>

#include <atomic>
#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

struct ConvertJob::Shared {
    QStringList paths;
    ImageConvert::Options options;
    // Held while a new picture takes its name: after stop, none does.
    mutable QMutex mutex;
    bool stop = false;
    QList<BatchOps::Made> made;
    std::atomic_int done{0};
    // Read by the job once the worker has ended.
    int failed = 0;
    QString firstFailure;
    bool stopped() const
    {
        QMutexLocker lock(&mutex);
        return stop || Workers::stopping();
    }
};

namespace
{
QString errnoText(int error)
{
    return QString::fromLocal8Bit(std::strerror(error));
}

QString reasonFor(ImageConvert::Result result)
{
    switch (result) {
    case ImageConvert::Result::TooLarge:
        return ConvertJob::tr("it is too large");
    case ImageConvert::Result::Details:
        return ConvertJob::tr("its location and camera details can’t be kept in this format");
    case ImageConvert::Result::NotWritten:
        return ConvertJob::tr("the new image couldn’t be written: check the space left on the disk");
    case ImageConvert::Result::Failed:
        return ConvertJob::tr("it takes more time or memory than an image may");
    default:
        return ConvertJob::tr("it isn’t an image that can be read");
    }
}

// A regular file, looked at before it is opened: a FIFO or a device named like a picture is never opened.
int openPicture(const QString &path, struct stat *st, QString *why)
{
    const QByteArray name = QFile::encodeName(path);
    if (::stat(name.constData(), st) != 0) {
        *why = errnoText(errno);
        return -1;
    }
    if (!S_ISREG(st->st_mode)) {
        *why = reasonFor(ImageConvert::Result::Unreadable);
        return -1;
    }
    const int fd = ::open(name.constData(), O_RDONLY | O_NONBLOCK | O_NOCTTY | O_CLOEXEC);
    if (fd < 0) {
        *why = errnoText(errno);
        return -1;
    }
    struct stat opened {};
    if (::fstat(fd, &opened) != 0 || opened.st_dev != st->st_dev || opened.st_ino != st->st_ino) {
        ::close(fd);
        *why = reasonFor(ImageConvert::Result::Unreadable);
        return -1;
    }
    return fd;
}
} // namespace

ConvertJob::ConvertJob(const QStringList &paths, const ImageConvert::Options &options, QObject *parent)
    : KJob(parent)
    , m_shared(std::make_shared<Shared>())
{
    setCapabilities(KJob::Killable);
    m_shared->paths = paths;
    m_shared->options = options;
    m_progress.setInterval(200);
    connect(&m_progress, &QTimer::timeout, this, [this] { emitPercent(qulonglong(m_shared->done.load()), qulonglong(m_shared->paths.size())); });
}

QList<BatchOps::Made> ConvertJob::made() const
{
    QMutexLocker lock(&m_shared->mutex);
    return m_shared->made;
}

bool ConvertJob::doKill()
{
    QMutexLocker lock(&m_shared->mutex);
    m_shared->stop = true;
    return true;
}

void ConvertJob::start()
{
    m_progress.start();
    Workers::run(
        this, [shared = m_shared] { work(shared); },
        [this] {
            // A Stop has given its result already (KJob::kill).
            if (isFinished())
                return;
            m_progress.stop();
            const Shared &s = *m_shared;
            if (s.failed > 0) {
                setError(KJob::UserDefinedError);
                setErrorText(s.failed == 1 ? s.firstFailure : tr("%n images couldn’t be converted. %1", "", s.failed).arg(s.firstFailure));
            }
            emitResult();
        });
}

void ConvertJob::work(const std::shared_ptr<Shared> &s)
{
    QHash<QString, FileLogic::NameIndex> folders;
    const QString extension = ImageConvert::extension(s->options.format);
    for (const QString &path : std::as_const(s->paths)) {
        if (s->stopped())
            return;
        const auto counted = qScopeGuard([&] { ++s->done; });
        const auto refuse = [&](const QString &why) {
            if (++s->failed == 1)
                s->firstFailure = tr("“%1” couldn’t be converted: %2.").arg(FileLogic::displayName(QFileInfo(path).fileName()), why);
        };
        QString why;
        struct stat st {};
        const int picture = openPicture(path, &st, &why);
        if (picture < 0) {
            refuse(why);
            continue;
        }
        const QString folder = QFileInfo(path).absolutePath();
        QTemporaryFile staged(folder + QStringLiteral("/.grassfield-convert-XXXXXX"));
        if (!staged.open()) {
            const int error = errno;
            ::close(picture);
            refuse(errnoText(error));
            continue;
        }
        const ImageConvert::Result result = ImageConvert::run(picture, staged.handle(), s->options, [&] { return s->stopped(); });
        ::close(picture);
        if (result == ImageConvert::Result::Stopped)
            return;
        if (result != ImageConvert::Result::Ok) {
            refuse(reasonFor(result));
            continue;
        }
        // Who may read the original may read the new picture, no one else.
        ::fchmod(staged.handle(), st.st_mode & 0666);
        // One listing per folder, and the disk decides: a name taken meanwhile gives way to the next one.
        auto names = folders.find(folder);
        if (names == folders.end())
            names = folders.insert(folder, FileLogic::NameIndex(QDir(folder).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System)));
        const QString original = QFileInfo(path).fileName();
        const QString stem = original.left(FileLogic::baseNameLength(original, false));
        QMutexLocker lock(&s->mutex);
        if (s->stop)
            return;
        BatchOps::Failure failure;
        do {
            const QString name = FileLogic::uniqueName(stem, [&](const QString &n) { return names->taken(n + QLatin1Char('.') + extension); }) + QLatin1Char('.') + extension;
            names->add(name);
            failure = {};
            const QString target = folder + QLatin1Char('/') + name;
            if (BatchOps::apply({{BatchOps::Step::Kind::Rename, staged.fileName(), target}}, &failure)) {
                staged.setAutoRemove(false);
                s->made.append(BatchOps::made(target, path));
            }
        } while (failure.error == EEXIST);
        lock.unlock();
        if (failure.error != 0)
            refuse(errnoText(failure.error));
    }
}
