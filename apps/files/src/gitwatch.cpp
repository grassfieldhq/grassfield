#include "gitwatch.h"

#include "confine.h"

#include <QCoreApplication>
#include <QFileInfo>
#include <QHash>
#include <QProcess>
#include <QStandardPaths>

#include <utility>

#include <unistd.h>

namespace confine = grassfield::apps::confine;

namespace
{
// A project that took this long is asked again after four times as long, at most this.
constexpr int kMostRestMs = 60000;

std::function<QStringList(const GitLogic::Repository &, int)> &standIn()
{
    static std::function<QStringList(const GitLogic::Repository &, int)> command;
    return command;
}
} // namespace

std::shared_ptr<GitWatch> GitWatch::of(const GitLogic::Repository &repository)
{
    static QHash<QString, std::weak_ptr<GitWatch>> known;
    if (!repository.isValid())
        return {};
    std::weak_ptr<GitWatch> &kept = known[repository.top];
    std::shared_ptr<GitWatch> watch = kept.lock();
    if (!watch || !(watch->repository() == repository)) {
        Means means;
        means.command = standIn();
        watch = std::make_shared<GitWatch>(repository, means);
        kept = watch;
        known.removeIf([](const auto &it) { return it.value().expired(); });
    }
    return watch;
}

void GitWatch::answerForTests(std::function<QStringList(const GitLogic::Repository &, int)> command)
{
    standIn() = std::move(command);
}

bool GitWatch::available()
{
    if (standIn())
        return true;
    return QFileInfo(QString::fromLatin1(GitLogic::kProgram)).isExecutable() && QFileInfo(QStringLiteral("/usr/bin/bwrap")).isExecutable() && !confine::refusedCalls().isEmpty();
}

GitWatch::GitWatch(const GitLogic::Repository &repository)
    : GitWatch(repository, Means())
{
}

GitWatch::GitWatch(const GitLogic::Repository &repository, Means means)
    : m_repository(repository)
    , m_means(std::move(means))
{
    m_soon.setSingleShot(true);
    connect(&m_soon, &QTimer::timeout, this, &GitWatch::start);
    m_deadline.setSingleShot(true);
    connect(&m_deadline, &QTimer::timeout, this, [this] { end({}); });
    // Git replaces its files in these folders: a commit, an addition, another branch.
    m_watcher.addPath(m_repository.dir);
    if (m_repository.common != m_repository.dir)
        m_watcher.addPath(m_repository.common);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &GitWatch::ask);
    m_soon.start(0);
}

GitWatch::~GitWatch()
{
    if (m_process) {
        m_process->disconnect(this);
        m_process->kill(); // bubblewrap ends what it holds with it
        m_process->waitForFinished(1000);
    }
}

void GitWatch::ask()
{
    if (m_process) {
        m_again = true;
        return;
    }
    if (!m_soon.isActive())
        m_soon.start(qMax(m_means.soonMs, int(qMin<qint64>(4 * m_lastMs, kMostRestMs))));
}

void GitWatch::start()
{
    if (m_process)
        return;
    m_again = false;
    m_answer.clear();
    m_since.start();
    const int calls = confine::inMemory("calls", confine::refusedCalls());
    const QString ignored = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/git/ignore");
    const QStringList command = m_means.command ? m_means.command(m_repository, calls) : GitLogic::command(m_repository, calls, QFileInfo(ignored).isFile() ? ignored : QString());
    // Git is never run outside the sandbox.
    if (calls < 0 || confine::refusedCalls().isEmpty() || !QFileInfo(command.value(0)).isExecutable()) {
        if (calls >= 0)
            ::close(calls);
        end({});
        return;
    }
    auto *process = new QProcess(this);
    m_process = process;
    process->setStandardInputFile(QProcess::nullDevice());
    process->setStandardErrorFile(QProcess::nullDevice()); // what is wrong with a project received is not worth a line in the journal
    process->setChildProcessModifier([calls] { confine::caller({GitLogic::kDataBytes, GitLogic::kCpuSeconds}, {calls, -1, -1}); });
    const auto read = [this, process] {
        m_answer += process->readAllStandardOutput();
        return m_answer.size() <= GitLogic::kAnswerBytes;
    };
    connect(process, &QProcess::readyReadStandardOutput, this, [this, read] {
        if (!read())
            end({});
    });
    connect(process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            end({});
    });
    connect(process, &QProcess::finished, this, [this, read](int code, QProcess::ExitStatus status) {
        end(read() && status == QProcess::NormalExit && code == 0 ? GitLogic::parse(m_answer) : GitLogic::Report());
    });
    m_deadline.start(m_means.deadlineMs);
    process->start(command.constFirst(), command.mid(1));
    ::close(calls); // the child has its own
}

void GitWatch::end(const GitLogic::Report &report)
{
    m_deadline.stop();
    m_answer.clear();
    m_lastMs = m_since.elapsed();
    if (QProcess *process = m_process.data()) {
        m_process.clear();
        process->disconnect(this);
        if (process->state() == QProcess::NotRunning) {
            process->deleteLater();
        } else {
            connect(process, &QProcess::finished, process, &QObject::deleteLater);
            process->kill();
        }
    }
    const bool failed = !report.read;
    if (failed != m_failed || !(report == m_report)) {
        m_failed = failed;
        m_report = report;
        emit changed();
    }
    if (m_again)
        ask();
}
