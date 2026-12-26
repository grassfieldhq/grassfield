#include "actionjob.h"

#include "appscope.h"
#include "filelogic.h"

#include <QCoreApplication>
#include <QDir>
#include <QProcess>
#include <QRegularExpression>
#include <QTimer>

#include <csignal>

namespace
{
constexpr int kGraceMs = 3000;
}

ActionJob::ActionJob(const QString &program, const QStringList &items, const QString &folder, QObject *parent)
    : KJob(parent)
    , m_program(program)
    , m_items(items)
    , m_folder(folder)
{
    setCapabilities(KJob::Killable);
}

ActionJob::~ActionJob()
{
    // Files goes (the session ends): the program does not stay behind, and QProcess does not wait for it.
    if (m_process && m_process->processId() > 0)
        ::kill(-pid_t(m_process->processId()), SIGKILL);
    delete m_process;
}

void ActionJob::start()
{
    QStringList command = grassfield::apps::scopedCommand(m_program, m_items, grassfield::apps::scopedLaunch());
    // Not a child of the job: a stopped program is waited for after the job has gone.
    m_process = new QProcess;
    m_process->setProgram(command.takeFirst());
    m_process->setArguments(command);
    m_process->setWorkingDirectory(QDir::homePath());
    m_process->setStandardInputFile(QProcess::nullDevice());
    m_process->setProcessChannelMode(QProcess::MergedChannels);
    QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
    environment.insert(QStringLiteral("GRASSFIELD_FOLDER"), m_folder);
    m_process->setProcessEnvironment(environment);
    m_process->setUnixProcessParameters(QProcess::UnixProcessFlag::CreateNewSession | QProcess::UnixProcessFlag::CloseFileDescriptors | QProcess::UnixProcessFlag::ResetSignalHandlers
                                        | QProcess::UnixProcessFlag::ResetIds);
    connect(m_process, &QProcess::readyRead, this, &ActionJob::read);
    connect(m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) { ended(status == QProcess::NormalExit ? code : -1); });
    connect(m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_output = m_process->errorString().toUtf8();
            ended(-1);
        }
    });
    m_process->start(QIODevice::ReadOnly);
}

void ActionJob::read()
{
    m_output += m_process->readAll();
    m_output = m_output.right(kKept);
}

void ActionJob::ended(int code)
{
    if (isFinished())
        return;
    if (m_process->isOpen())
        read();
    m_code = code;
    if (code != 0)
        setError(KJob::UserDefinedError);
    emitResult();
}

QString ActionJob::lastLines() const
{
    static const QRegularExpression escape(QStringLiteral("\\x1b\\[[0-9;?]*[ -/]*[@-~]"));
    QStringList lines;
    // A line drawn over itself (a progress) counts for its last state.
    for (const QString &raw : QString::fromUtf8(m_output).split(QLatin1Char('\n'))) {
        // Without what a terminal would take for a colour, and with no character that draws the others elsewhere.
        QString line = raw.section(QLatin1Char('\r'), -1, -1, QString::SectionSkipEmpty).remove(escape).simplified();
        line.removeIf([](QChar c) { return c.category() == QChar::Other_Control; });
        if (!line.isEmpty())
            lines << FileLogic::displayName(line);
    }
    return lines.mid(qMax<qsizetype>(0, lines.size() - kLines)).join(QLatin1Char('\n'));
}

bool ActionJob::doKill()
{
    if (!m_process || m_process->state() == QProcess::NotRunning)
        return true;
    QProcess *process = m_process;
    m_process = nullptr;
    process->disconnect(this);
    const pid_t group = pid_t(process->processId());
    ::kill(-group, SIGTERM);
    // It is given a moment to clean up after itself; what is left of its group then ends.
    process->setParent(QCoreApplication::instance());
    QTimer::singleShot(kGraceMs, process, [process, group] {
        ::kill(-group, SIGKILL);
        process->deleteLater();
    });
    return true;
}
