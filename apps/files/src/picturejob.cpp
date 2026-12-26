#include "picturejob.h"

#include "batchops.h"
#include "confine.h"
#include "filelogic.h"
#include "workers.h"

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QMutex>
#include <QMutexLocker>
#include <QProcess>
#include <QProcessEnvironment>
#include <QRandomGenerator>

#include <algorithm>
#include <cerrno>
#include <csignal>
#include <fcntl.h>
#include <limits>
#include <sys/stat.h>
#include <unistd.h>
#include <utility>

using PictureCopy::Trouble;

namespace
{
constexpr int kLookMs = 100;

QMutex g_mutex;
QString g_program;
QStringList g_arguments;
int g_deadlineMs = 0;
std::atomic_bool g_named{false};

bool taken(const QString &path)
{
    struct stat st = {};
    return ::lstat(QFile::encodeName(path).constData(), &st) == 0;
}

// A file being made in `folder`, without a name until give().
class Unnamed
{
public:
    explicit Unnamed(const QString &folder)
        : m_folder(folder)
    {
        if (!g_named)
            m_fd = ::open(QFile::encodeName(folder).constData(), O_TMPFILE | O_WRONLY | O_CLOEXEC, 0666);
        // FAT, exFAT, most file systems of a network.
        for (int attempt = 0; m_fd < 0 && attempt < 10; ++attempt) {
            m_hidden = folder + QStringLiteral("/.grassfield-picture-%1").arg(QRandomGenerator::global()->generate(), 8, 16, QLatin1Char('0'));
            m_fd = ::open(QFile::encodeName(m_hidden).constData(), O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC | O_NOFOLLOW, 0666);
            if (m_fd < 0 && errno != EEXIST)
                break;
        }
        m_error = m_fd < 0 ? errno : 0;
        if (m_fd < 0)
            m_hidden.clear();
    }
    ~Unnamed()
    {
        if (m_fd >= 0)
            ::close(m_fd);
        if (!m_hidden.isEmpty())
            ::unlink(QFile::encodeName(m_hidden).constData());
    }
    Unnamed(const Unnamed &) = delete;
    Unnamed &operator=(const Unnamed &) = delete;

    int fd() const { return m_fd; }
    int error() const { return m_error; }

    // Gives it the first name free; the path, "" when none could be given.
    QString give(const std::function<QString(const std::function<bool(const QString &)> &)> &name, struct stat *st)
    {
        for (int attempt = 0; attempt < 100; ++attempt) {
            const QString path = m_folder + QLatin1Char('/') + name([this](const QString &candidate) { return taken(m_folder + QLatin1Char('/') + candidate); });
            bool given = false;
            if (m_hidden.isEmpty()) {
                const QByteArray self = "/proc/self/fd/" + QByteArray::number(m_fd);
                given = ::linkat(AT_FDCWD, self.constData(), AT_FDCWD, QFile::encodeName(path).constData(), AT_SYMLINK_FOLLOW) == 0;
                m_error = given ? 0 : errno;
            } else {
                BatchOps::Failure failure;
                given = BatchOps::apply({{BatchOps::Step::Kind::Rename, m_hidden, path}}, &failure);
                m_error = given ? 0 : failure.error;
                if (given)
                    m_hidden.clear();
            }
            if (given)
                return ::fstat(m_fd, st) == 0 ? path : QString();
            if (m_error != EEXIST)
                break;
        }
        return {};
    }

private:
    QString m_folder;
    QString m_hidden;
    int m_fd = -1;
    int m_error = 0;
};

Trouble troubleOf(int error)
{
    return error == ENOSPC || error == EDQUOT ? Trouble::Full : Trouble::Unwritable;
}

qint64 changedAt(const struct stat &st)
{
    return qint64(st.st_ctim.tv_sec) * 1000000000 + st.st_ctim.tv_nsec;
}
} // namespace

struct PictureJob::State {
    QStringList pictures;
    PictureCopy::Order order;
    QString title;
    std::atomic_bool stop{false};
    std::atomic_int done{0};
    // Written by the thread, read once it has ended.
    QList<Made> made;
    QList<QPair<QString, Trouble>> troubles;

    bool stopped() const { return stop || Workers::stopping(); }
    Trouble make(const QStringList &sources, int out, QString *picture);
};

PictureJob::PictureJob(const QStringList &pictures, const PictureCopy::Order &order, const QString &title, QObject *parent)
    : KJob(parent)
    , m_state(std::make_shared<State>())
{
    m_state->pictures = pictures;
    m_state->order = order;
    m_state->title = title;
    setCapabilities(Killable);
    m_look.setInterval(kLookMs);
    connect(&m_look, &QTimer::timeout, this, [this] { setPercent(100UL * qulonglong(m_state->done) / qulonglong(std::max<qsizetype>(1, m_state->pictures.size()))); });
}

PictureJob::~PictureJob()
{
    m_state->stop = true;
}

void PictureJob::start()
{
    m_look.start();
    Workers::run(this, [state = m_state] { work(state); }, [this] { ended(); });
}

QList<PictureJob::Made> PictureJob::made() const
{
    return m_state->made;
}

bool PictureJob::doKill()
{
    m_state->stop = true;
    return false;
}

// Runs the child over `sources` and waits for it. `picture`: the one that was being read when something went wrong.
Trouble PictureJob::State::make(const QStringList &sources, int out, QString *picture)
{
    QString program;
    QStringList arguments;
    int deadline = 0;
    {
        QMutexLocker lock(&g_mutex);
        program = g_program.isEmpty() ? QCoreApplication::applicationFilePath() : g_program;
        arguments = g_program.isEmpty() ? PictureCopy::arguments(order, out, title, sources) : g_arguments;
        deadline = g_deadlineMs > 0 ? g_deadlineMs : PictureCopy::kDeadlineMs;
    }
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.remove(QStringLiteral("WAYLAND_DISPLAY"));
    env.remove(QStringLiteral("DISPLAY"));
    env.insert(QStringLiteral("QT_QPA_PLATFORM"), QStringLiteral("offscreen"));
    env.insert(QStringLiteral("QT_QPA_PLATFORMTHEME"), QStringLiteral("none"));
    QProcess child;
    child.setProcessEnvironment(env);
    child.setStandardInputFile(QProcess::nullDevice());
    child.setStandardErrorFile(QProcess::nullDevice()); // what is wrong with a picture received is not worth a line in the journal
    child.setChildProcessModifier([out, count = quint64(sources.size())] {
#ifdef __SANITIZE_ADDRESS__ // a test build that maps terabytes of shadow memory
        const quint64 data = std::numeric_limits<quint64>::max();
#else
        const quint64 data = PictureCopy::kDataBytes;
#endif
        grassfield::apps::confine::caller({data, PictureCopy::kCpuSecondsEach * count}, {out, -1, -1});
    });
    *picture = sources.constFirst();
    child.start(program, arguments, QIODevice::ReadOnly);
    if (!child.waitForStarted(5000))
        return Trouble::Unreadable;
    Trouble trouble = Trouble::None;
    const int before = done;
    int read = 0;
    const auto listen = [&] {
        while (child.canReadLine()) {
            const QByteArray line = child.readLine(64).trimmed();
            if (line.startsWith("trouble "))
                trouble = Trouble(std::clamp(line.mid(8).toInt(), int(Trouble::Unreadable), int(Trouble::TimedOut)));
            else
                read = std::clamp(line.toInt(), read, int(sources.size()));
        }
        done = before + read;
    };
    QElapsedTimer since;
    since.start();
    while (child.state() != QProcess::NotRunning) {
        const int had = read;
        child.waitForFinished(50);
        listen();
        if (read > had)
            since.start();
        if (stopped() || since.elapsed() > deadline) {
            if (!stopped())
                trouble = Trouble::TimedOut;
            child.kill();
            child.waitForFinished(5000);
            break;
        }
    }
    listen();
    if (read < sources.size())
        *picture = sources.at(read);
    if (trouble == Trouble::None && (child.exitStatus() != QProcess::NormalExit || child.exitCode() != 0))
        trouble = Trouble::Unreadable;
    return trouble;
}

void PictureJob::work(const std::shared_ptr<State> &state)
{
    using PictureCopy::Format;
    const bool pdf = state->order.format == Format::Pdf;
    QList<QStringList> batches;
    if (pdf) {
        batches.append(state->pictures);
    } else {
        for (const QString &picture : std::as_const(state->pictures))
            batches.append({picture});
    }
    int before = 0;
    for (const QStringList &sources : std::as_const(batches)) {
        if (state->stopped())
            return;
        const QFileInfo first(sources.constFirst());
        QString picture = sources.constFirst();
        Unnamed file(first.absolutePath());
        Trouble trouble = file.fd() < 0 ? troubleOf(file.error()) : state->make(sources, file.fd(), &picture);
        if (state->stopped())
            return;
        if (trouble == Trouble::None) {
            const QString base = pdf ? state->title + QStringLiteral(".pdf") : first.fileName();
            struct stat st = {};
            const QString path = file.give([&](const std::function<bool(const QString &)> &exists) { return PictureCopy::copyName(base, state->order.format, exists); }, &st);
            if (path.isEmpty())
                trouble = troubleOf(file.error());
            else
                state->made.append({path, sources.size() == 1 ? sources.constFirst() : QString(), st.st_dev, st.st_ino, changedAt(st)});
        }
        if (trouble != Trouble::None)
            state->troubles.append({picture, trouble});
        before += int(sources.size());
        state->done = before;
    }
}

void PictureJob::ended()
{
    m_look.stop();
    const auto why = [](Trouble trouble) {
        switch (trouble) {
        case Trouble::TooLarge:
            return tr("it has too many pixels");
        case Trouble::Full:
            return tr("the disk is full");
        case Trouble::Unwritable:
            return tr("nothing can be written in its folder");
        case Trouble::TimedOut:
            return tr("it took too long to read");
        case Trouble::None:
        case Trouble::Unreadable:
            break;
        }
        return tr("it can’t be read as a picture");
    };
    if (m_state->stopped()) {
        setError(KilledJobError);
    } else if (!m_state->troubles.isEmpty()) {
        const auto &[picture, trouble] = m_state->troubles.constFirst();
        const QString name = FileLogic::displayName(QFileInfo(picture).fileName());
        const int others = int(m_state->troubles.size()) - 1;
        setError(UserDefinedError);
        if (m_state->order.format == PictureCopy::Format::Pdf)
            setErrorText(tr("The PDF wasn’t created. “%1”: %2.").arg(name, why(trouble)));
        else if (others == 0)
            setErrorText(tr("No copy of “%1” was created: %2.").arg(name, why(trouble)));
        else
            setErrorText(tr("%n pictures have no copy. “%1”: %2.", "", others + 1).arg(name, why(trouble)));
    }
    emitResult();
}

bool PictureJob::unchanged(const Made &made)
{
    struct stat st = {};
    return ::lstat(QFile::encodeName(made.path).constData(), &st) == 0 && st.st_dev == made.device && st.st_ino == made.inode && changedAt(st) == made.changed;
}

void PictureJob::setMakerForTests(const QString &program, const QStringList &arguments, int deadlineMs)
{
    QMutexLocker lock(&g_mutex);
    g_program = program;
    g_arguments = arguments;
    g_deadlineMs = deadlineMs;
}

void PictureJob::forceNamedForTests(bool on)
{
    g_named = on;
}
