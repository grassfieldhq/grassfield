#include "Helper.h"

#include "Log.h"

#include <QFileInfo>
#include <QProcess>

#include <utility>

namespace gf::connect {

    Helper::Helper(const QString& program, const QStringList& arguments, QObject* parent) : QObject(parent), m_program(program), m_arguments(arguments) {
        m_again.setSingleShot(true);
        m_again.setInterval(kAgainMs);
        connect(&m_again, &QTimer::timeout, this, &Helper::start);
    }

    Helper::~Helper() {
        if (!m_process)
            return;
        m_process->disconnect(this);
        m_process->closeWriteChannel();
        if (!m_process->waitForFinished(kStopMs))
            m_process->kill();
    }

    void Helper::want(bool on) {
        if (on == m_wanted)
            return;
        m_wanted = on;
        m_falls  = 0;
        if (on)
            return start();
        m_again.stop();
        if (!m_process)
            return;
        // The next one does not wait for this one: it has its own name on the bus, or none.
        QProcess* gone = std::exchange(m_process, nullptr);
        gone->disconnect(this);
        connect(gone, &QProcess::finished, gone, &QObject::deleteLater);
        gone->closeWriteChannel();
        QTimer::singleShot(kStopMs, gone, &QProcess::kill);
        if (std::exchange(m_ready, false))
            emit changed();
    }

    void Helper::start() {
        if (m_process || m_refused || !m_wanted)
            return;
        m_process = new QProcess(this);
        m_process->setProcessChannelMode(QProcess::ForwardedErrorChannel);
        connect(m_process, &QProcess::readyReadStandardOutput, this, [this] {
            if (!m_ready && m_process->readAllStandardOutput().contains("ready")) {
                m_ready = true;
                emit changed();
            }
        });
        connect(m_process, &QProcess::finished, this, [this](int status, QProcess::ExitStatus how) { ended(how == QProcess::NormalExit ? status : -1); });
        connect(m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
            if (error == QProcess::FailedToStart)
                ended(kExitCannot);
        });
        m_process->start(m_program, m_arguments);
    }

    void Helper::ended(int status) {
        if (!m_process)
            return;
        m_process->disconnect(this);
        std::exchange(m_process, nullptr)->deleteLater();
        const bool was = std::exchange(m_ready, false);
        m_refused      = status == kExitCannot || ++m_falls > kMaxFalls;
        log(QStringLiteral("%1 %2 ended with status %3").arg(QFileInfo(m_program).fileName(), m_arguments.value(0)).arg(status));
        if (!m_refused)
            m_again.start();
        if (was)
            emit fell();
        emit changed();
    }

    void Helper::say(const QByteArray& word) {
        if (m_process && m_ready)
            m_process->write(word + '\n');
    }

} // namespace gf::connect
