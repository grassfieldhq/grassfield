// The system's update the Store runs before an install that needs it ("Update, Then Install", ADR-0080 s3): it starts
// Software Update's own runner, /usr/lib/grassfield/grassfield-update-run (ADR-0033: the update the person knows, its
// password request, its snapshot, its limits), detached and with no argument, and reads the state that runner writes,
// $XDG_RUNTIME_DIR/grassfield/software-update-run.json. The Store runs no part of an update itself and gives the runner
// nothing: a quit of the Store stops nothing, and Settings follows the same run.
#pragma once

#include <QByteArray>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QTimer>

namespace grassfield::store {

// The runner's state, as far as the Store reads it (docs/specs/updates.md U24-U30, U46): fixed tokens only; a value out of
// its list is "" (and a broken file gives an empty op).
struct UpdateRun {
    QString op;     // 32 lowercase hexadecimal digits
    QString phase;  // authorizing, installing, configuring, done
    QString result; // up-to-date, done, failed-partial, busy, terminal, cancelled...
    qint64 pid = 0;
    QString startTime; // field 22 of /proc/<pid>/stat: the process that wrote it
};
UpdateRun parseUpdateRun(const QByteArray &json);

class SystemUpdate : public QObject
{
    Q_OBJECT

public:
    struct Config {
        QStringList runner; // its argument vector ("" list: none, start() refuses)
        QString stateFile;
        int startMs = 15 * 1000; // the runner writes its state at once: none by then, it did not start
        int pollMs = 500;
    };
    explicit SystemUpdate(Config config, QObject *parent = nullptr);

    bool available() const { return !m_config.runner.isEmpty(); }
    // Starts the runner; false when one is followed already or it cannot be started.
    bool start();
    bool running() const { return m_poll.isActive(); }
    // starting, authorizing, installing, configuring; "" when none runs.
    QString phase() const { return m_phase; }

signals:
    void phaseChanged();
    // The run ended: the runner's result, or "failed" when it never wrote one (it did not start, or it was killed).
    void finished(const QString &result);

private:
    void poll();
    void end(const QString &result);
    Config m_config;
    QTimer m_poll;
    QString m_before; // the op of the state that was there before this run
    QString m_phase;
    int m_waited = 0;
};

} // namespace grassfield::store
