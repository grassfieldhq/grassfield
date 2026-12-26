#pragma once

#include <QDBusConnection>
#include <QHash>
#include <QList>
#include <QObject>
#include <QSet>
#include <QString>
#include <QVariant>

// A notification of Files, for what happens while the person works elsewhere (ADR-0074 P2: a failure an app wants to say keeps its
// notification): a copy that waits for an answer, an operation that failed, a document a server didn't take. One notification per `key`:
// the next one of the same key takes its place, and withdraw() takes it away once it no longer holds.
class DesktopNotice : public QObject
{
    Q_OBJECT

public:
    explicit DesktopNotice(QObject *parent = nullptr);
    // Tests: the bus where a stand-in owns org.freedesktop.Notifications.
    DesktopNotice(const QDBusConnection &bus, QObject *parent = nullptr);

    struct Button {
        QString id;
        QString label;
    };
    void show(const QString &key, const QString &title, const QString &text, const QList<Button> &buttons = {});
    void withdraw(const QString &key);

signals:
    // A button, or the notification itself ("default").
    void pressed(const QString &key, const QString &button);

private slots:
    void onAction(uint id, const QString &action);
    void onClosed(uint id, uint reason);

private:
    QDBusConnection m_bus;
    QHash<QString, uint> m_ids;
    QSet<QString> m_withdrawn; // withdrawn before the server had given the number
};
