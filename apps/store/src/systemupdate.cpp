#include "systemupdate.h"

#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>

namespace grassfield::store {

namespace {

QByteArray readState(const QString &path)
{
    QFile f(path);
    return f.size() <= 64 * 1024 && f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

// The process that wrote the state still runs (its pid, with the start time it wrote).
bool alive(const UpdateRun &run)
{
    QFile f(QStringLiteral("/proc/%1/stat").arg(run.pid));
    if (run.pid <= 0 || !f.open(QIODevice::ReadOnly))
        return false;
    const QByteArray stat = f.readAll();
    const QList<QByteArray> fields = stat.mid(stat.lastIndexOf(')') + 2).split(' ');
    return fields.size() > 19 && QString::fromLatin1(fields.at(19)) == run.startTime;
}

} // namespace

UpdateRun parseUpdateRun(const QByteArray &json)
{
    static const QRegularExpression op(QStringLiteral(R"(\A[0-9a-f]{32}\z)"));
    static const QRegularExpression token(QStringLiteral(R"(\A[a-z-]{1,32}\z)"));
    static const QStringList phases{QStringLiteral("authorizing"), QStringLiteral("installing"), QStringLiteral("configuring"), QStringLiteral("done")};
    const QJsonObject o = QJsonDocument::fromJson(json).object();
    UpdateRun run;
    run.op = o.value(QStringLiteral("op")).toString();
    if (o.value(QStringLiteral("version")).toInt() != 1 || !op.match(run.op).hasMatch())
        return {};
    run.phase = o.value(QStringLiteral("phase")).toString();
    if (!phases.contains(run.phase))
        return {};
    run.result = o.value(QStringLiteral("result")).toString();
    if (!token.match(run.result).hasMatch())
        run.result.clear();
    run.pid = o.value(QStringLiteral("pid")).toInteger();
    run.startTime = o.value(QStringLiteral("startTime")).toString();
    return run;
}

SystemUpdate::SystemUpdate(Config config, QObject *parent)
    : QObject(parent), m_config(std::move(config))
{
    m_poll.setInterval(m_config.pollMs);
    connect(&m_poll, &QTimer::timeout, this, &SystemUpdate::poll);
}

bool SystemUpdate::start()
{
    if (!available() || running())
        return false;
    m_before = parseUpdateRun(readState(m_config.stateFile)).op;
    QProcess p;
    p.setProgram(m_config.runner.constFirst());
    p.setArguments(m_config.runner.mid(1));
    p.setStandardInputFile(QProcess::nullDevice());
    p.setStandardOutputFile(QProcess::nullDevice());
    p.setStandardErrorFile(QProcess::nullDevice());
    if (!p.startDetached())
        return false;
    m_waited = 0;
    m_phase = QStringLiteral("starting");
    m_poll.start();
    emit phaseChanged();
    return true;
}

void SystemUpdate::poll()
{
    const UpdateRun run = parseUpdateRun(readState(m_config.stateFile));
    if (run.op.isEmpty() || run.op == m_before) {
        m_waited += m_config.pollMs;
        if (m_waited >= m_config.startMs)
            end(QStringLiteral("failed"));
        return;
    }
    if (run.phase == QLatin1String("done")) {
        end(run.result.isEmpty() ? QStringLiteral("failed") : run.result);
        return;
    }
    if (!alive(run)) {
        // Read once more: it may have written its end and gone between the two reads.
        const UpdateRun last = parseUpdateRun(readState(m_config.stateFile));
        end(last.phase == QLatin1String("done") && !last.result.isEmpty() ? last.result : QStringLiteral("failed"));
        return;
    }
    if (m_phase != run.phase) {
        m_phase = run.phase;
        emit phaseChanged();
    }
}

void SystemUpdate::end(const QString &result)
{
    m_poll.stop();
    m_phase.clear();
    emit phaseChanged();
    emit finished(result);
}

} // namespace grassfield::store
