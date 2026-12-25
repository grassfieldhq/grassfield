// A systemd scope for each shell (ADR-0078 section 4): when the memory guard ends a job, it ends that shell's jobs and not every
// window of the one process. The scope carries the Terminal's application id, so Activity Monitor and the Dock keep counting it
// with the Terminal (apps/activity/src/units.cpp reads the name).
#pragma once

#include <QDBusConnection>
#include <QDBusObjectPath>
#include <QHash>
#include <QObject>
#include <functional>
#include <sys/types.h>

namespace terminal {

class ShellScopes : public QObject
{
    Q_OBJECT
public:
    explicit ShellScopes(const QDBusConnection &bus, QObject *parent = nullptr);

    // Moves `pid` to a scope of its own, then calls `done`: also when there is no user manager, when it refuses and after
    // kAnswerMs, so a program that waits for this always starts.
    void adopt(pid_t pid, const std::function<void()> &done);

    // The unit's name: "app-<desktop>-org.grassfield.Terminal-<8 hex>.scope", as uwsm names an application's.
    static QString scopeName(const QString &currentDesktop, quint32 random);

    static constexpr int kAnswerMs = 700;

private slots:
    void onJobRemoved(uint id, const QDBusObjectPath &job, const QString &unit, const QString &result);

private:
    void finish(const QString &unit);

    QDBusConnection m_bus;
    bool m_subscribed = false;
    QHash<QString, std::function<void()>> m_waiting; // by unit name
};

} // namespace terminal
