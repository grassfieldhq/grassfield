// The Trash after 30 days (E2.5; files.md, "Settings"; cahier R-6.13.7): while Files runs and the person asked for it, what has been in the
// Trash for longer is deleted for good, on every volume that has a trash, once a day. An item whose day of deletion is not known, or is still to
// come, is never taken. KIO has a limit of its own (ktrashrc), which only looks when something is trashed.
#pragma once

#include <QDate>
#include <QDateTime>
#include <QList>
#include <QObject>
#include <QTimer>
#include <QUrl>

#include <functional>
#include <optional>

class TrashAge : public QObject
{
    Q_OBJECT

public:
    static constexpr int kDays = 30;

    struct Options {
        int firstMs = 20 * 1000; // after Files starts: its windows come first
        int tickMs = 60 * 60 * 1000; // the day may change while Files runs, or while the computer sleeps
        std::function<bool(const QUrl &item)> only; // tests: the items of the scratch home's trash
        std::function<QDateTime()> now = [] { return QDateTime::currentDateTime(); };
    };

    explicit TrashAge(QObject *parent = nullptr);
    TrashAge(const Options &options, QObject *parent);

    // Whether an item trashed at `deleted` has had its 30 days.
    static bool due(const QDateTime &deleted, const QDateTime &now);

    // Looks a moment after Files starts, then once a day; `last` is the last day it ended its work (empty: never).
    void start(const QDate &last);
    void stop();
    // The items that have had their 30 days; nothing when the Trash cannot be read.
    void look(std::function<void(const std::optional<QList<QUrl>> &items)> then);
    // Deletes them now.
    void run();

signals:
    // `deleted` items are gone, `kept` could not be deleted (`why`: KIO's words for the first one).
    void done(int deleted, int kept, const QString &why);

private:
    void next();

    Options m_options;
    QTimer m_first;
    QTimer m_tick;
    QDate m_last;
    bool m_running = false;
    bool m_on = false;
    QList<QUrl> m_items;
    int m_deleted = 0;
    int m_kept = 0;
    QString m_why;
};
