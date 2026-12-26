#include "documentindex.h"

#include "runmode.h"

#include <QDebug>
#include <QProcess>
#include <QStandardPaths>
#include <QUuid>

namespace
{
const QString kPackage = QStringLiteral("localsearch");
}

void DocumentIndex::turnOn()
{
    if (m_busy)
        return;
    m_problem.clear();
    if (grassfield::apps::runmode::dev()) {
        qInfo("dev guard: install the document index suppressed");
        emit changed();
        return;
    }
    // Installed already (by another window, by hand): only its indexer is to start.
    if (!QStandardPaths::findExecutable(kPackage).isEmpty()) {
        ended(0, false);
        return;
    }
    m_busy = true;
    emit changed();
    auto *process = new QProcess(this);
    process->setStandardInputFile(QProcess::nullDevice());
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        process->deleteLater();
        ended(-1, false);
    });
    // No time limit: pacman runs in a system unit of its own and ends by itself.
    connect(process, &QProcess::finished, this, [this, process](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        ended(code, status != QProcess::NormalExit);
    });
    // The operation's name: 32 lowercase hexadecimal digits, made for this run (the helper refuses one used before).
    process->start(QStringLiteral("/usr/bin/pkexec"),
                   {QStringLiteral("/usr/lib/grassfield/grassfield-store-helper"), QStringLiteral("install"), QUuid::createUuid().toString(QUuid::Id128), kPackage},
                   QIODevice::ReadOnly);
}

QString DocumentIndex::sentence(int exitCode)
{
    switch (exitCode) {
    case 0:
    case 126: // the password question was dismissed: the person knows
        return QString();
    case 127:
        return tr("The password was not accepted.");
    case 3:
        return tr("Another installation is still in progress. Try again in a moment.");
    case 4:
    case 5:
        return tr("The system needs its updates first: in Settings, open Updates and install them, then try again.");
    default:
        return tr("The search index could not be downloaded or installed. Look at your internet connection, then try again.");
    }
}

void DocumentIndex::ended(int exitCode, bool crashed)
{
    m_busy = false;
    m_problem = sentence(crashed ? -1 : exitCode);
    if (exitCode != 0 || crashed)
        qWarning("grassfield-files: the document index was not installed (exit status %d)", exitCode);
    if (exitCode == 0 && !crashed) {
        m_reading = true;
        // Started now; at the next logins the first search starts it (its D-Bus name; XDG_SESSION_CLASS=user, packaging/uwsm/env-grassfield).
        QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("--user"), QStringLiteral("--no-block"), QStringLiteral("start"), QStringLiteral("localsearch-3.service")});
    }
    emit changed();
}
