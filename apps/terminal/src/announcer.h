// What the Terminal tells the rest of the desktop about its panes (docs/specs/terminal.md TM20, TM21): a notification for a command that
// ended or for what a program says, the progress on the Dock's tile and in In Progress, and the call for attention of a bell. All of
// it comes from what programs print, so it is plain text, bounded in length and in pace, and silent for a pane that is looked at.
#pragma once

#include "ongoing.h"

#include <QDBusConnection>
#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QTimer>

namespace terminal {

class Session;

class Announcer : public QObject
{
    Q_OBJECT
public:
    explicit Announcer(const QDBusConnection &bus, QObject *parent = nullptr);
    void watch(Session *session);
    void forget(QObject *session); // nothing more is said of it
    void setCommands(bool notify) { m_commands = notify; }
    void setSound(bool sound) { m_sound = sound; }

    // "2 min 5 s"
    static QString duration(qint64 milliseconds);

    static constexpr qint64 kLongCommandMs = 10000;
    static constexpr int kPaceMs = 2000;    // between two notifications of a pane
    static constexpr int kProgressMs = 2000; // a shorter one stays on its tab

signals:
    void paneAsked(terminal::Session *session); // from its notification or its activity

private slots:
    void onActionInvoked(uint id, const QString &action);
    void onActivationToken(uint id, const QString &token);
    void onNotificationClosed(uint id, uint reason);

private:
    struct Pane {
        int number = 0;
        QElapsedTimer spoke;
        qint64 progressSince = 0; // Unix ms, 0 without one
        bool calls = false;       // for attention
    };

    void say(Session *session, const QString &title, const QString &body);
    void progress(Session *session);
    void publish();

    QDBusConnection m_bus;
    grassfield::apps::OngoingPublisher m_ongoing;
    QHash<QObject *, Pane> m_panes;
    QHash<uint, QObject *> m_notices; // by the server's number
    QTimer m_publish;
    QElapsedTimer m_rang;
    int m_last = 0;
    bool m_commands = true, m_sound = false;
    double m_shownProgress = -1;
    bool m_shownUrgent = false;
};

} // namespace terminal
