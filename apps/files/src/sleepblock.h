#pragma once

#include <QDBusConnection>
#include <QDBusUnixFileDescriptor>
#include <QObject>
#include <QString>

// Holds back the automatic sleep while a long operation runs: logind's inhibitor lock "sleep" in the mode "block", which the
// session's idle module asks for before it suspends (docs/specs/files.md, "Long operations"). The lock is a file descriptor: closed, or
// the process gone, and logind lets it sleep again. A question that waits for the person must not hold it. Never in a
// development session: the lock would hold back the real computer.
class SleepBlock : public QObject
{
    Q_OBJECT

public:
    explicit SleepBlock(QObject *parent = nullptr);
    // Tests: the bus and the service that stand in for logind.
    SleepBlock(const QDBusConnection &bus, const QString &service, QObject *parent = nullptr);

    // Asks for the lock, or lets it go. `why` is what logind shows for it (`systemd-inhibit --list`, Activity).
    void hold(bool on, const QString &why = QString());
    bool held() const { return m_lock.isValid(); }

signals:
    void heldChanged();

private:
    QDBusConnection m_bus;
    QString m_service;
    QDBusUnixFileDescriptor m_lock;
    bool m_wanted = false;
    bool m_asking = false;
};
