#pragma once

#include "comparelogic.h"
#include "foldersync.h"

#include <QAbstractListModel>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>

#include <atomic>
#include <memory>

namespace KIO
{
class ListJob;
}

// Two folders, on this computer or on servers, and what differs in all they hold (qml/CompareWindow.qml; docs/specs/files.md, "Comparing two
// folders"). Both are listed by KIO, then compared on a worker. It also holds what is decided of each row to bring them together ("Synchronising
// two folders"); it changes nothing itself: FilesApp::synchronize does, with steps().
class FolderCompare : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QUrl left READ left CONSTANT)
    Q_PROPERTY(QUrl right READ right CONSTANT)
    // What they are called, told apart.
    Q_PROPERTY(QString leftName READ leftName CONSTANT)
    Q_PROPERTY(QString rightName READ rightName CONSTANT)
    // "listing", "comparing" (and reading files), "done", or "failed", for the reason in `error`.
    Q_PROPERTY(QString phase READ phase NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    // The items found so far; how much of what has to be read was, in percent (-1: nothing to read).
    Q_PROPERTY(int found READ found NOTIFY changed)
    Q_PROPERTY(int percent READ percent NOTIFY changed)
    // Whether files of the same size are read and compared too, whatever their dates: on this computer only.
    Q_PROPERTY(bool contents READ contents WRITE setContents NOTIFY changed)
    Q_PROPERTY(bool canReadContents READ canReadContents CONSTANT)
    // The rows shown: "differences", "all", or one kind: "onlyLeft", "onlyRight", "newerLeft", "newerRight", "other" (different, or not known).
    Q_PROPERTY(QString shown READ shown WRITE setShown NOTIFY changed)
    // How many rows of each of these.
    Q_PROPERTY(QVariantMap counts READ counts NOTIFY changed)

    // What is wanted: "compare" (nothing is changed), "both", "likeLeft" or "likeRight"; and whether what only the folder that changes has goes.
    // Another choice forgets what was decided row by row.
    Q_PROPERTY(QString aim READ aim WRITE setAim NOTIFY changed)
    Q_PROPERTY(bool removes READ removes WRITE setRemoves NOTIFY changed)
    // What is about to be done: {left, right: {added, replaced, removed, newer, server}, bytes, items}. "server": there is no Trash there.
    Q_PROPERTY(QVariantMap plan READ plan NOTIFY planChanged)
    // It is being done (FilesApp::synchronize).
    Q_PROPERTY(bool busy READ busy NOTIFY changed)

public:
    enum Role { PathRole = Qt::UserRole + 1, FolderRole, StateRole, SaysRole, LeftTextRole, RightTextRole, LeftUrlRole, RightUrlRole, TakeRole, TakeTextRole };

    // Nothing is compared past this many items in one of the folders: the rest would be said to be missing.
    static constexpr int kMostItems = 200000;

    // Why these two can't be compared, "" when they can. By their addresses alone.
    static QString refusal(const QUrl &left, const QUrl &right);

    FolderCompare(const QUrl &left, const QUrl &right, QObject *parent = nullptr);
    ~FolderCompare() override;

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QUrl left() const { return m_left; }
    QUrl right() const { return m_right; }
    QString leftName() const { return m_leftName; }
    QString rightName() const { return m_rightName; }
    QString phase() const;
    QString error() const { return m_error; }
    int found() const;
    int percent() const;
    bool contents() const { return m_contents; }
    void setContents(bool on);
    bool canReadContents() const { return m_left.isLocalFile() && m_right.isLocalFile(); }
    QString shown() const { return m_shown; }
    void setShown(const QString &shown);
    QVariantMap counts() const { return m_counts; }
    const QList<CompareLogic::Row> &rows() const { return m_rows; }

    QString aim() const;
    void setAim(const QString &aim);
    bool removes() const { return m_removes; }
    void setRemoves(bool on);
    QVariantMap plan() const { return m_planSaid; }
    bool busy() const { return m_busy; }
    // The row takes one step to the left or to the right (-1, 1): "the left folder gets what the right one has", nothing, "the right folder gets
    // what the left one has". 0: the next of the three.
    Q_INVOKABLE void turn(int row, int step);
    // The plan as the copies and removals to run. Nothing when it is empty.
    QList<FolderSync::Step> steps() const;
    // Said by FilesApp when they start, and when they have ended: both are compared again.
    void begin();
    void end();

    // Both are listed and compared again.
    Q_INVOKABLE void again();
    Q_INVOKABLE void stop();
    // The item of `row` in the folders that have it, for Glance (FilesApp::glance).
    Q_INVOKABLE QVariantMap glanceList(int row) const;

signals:
    void changed();
    void planChanged();

private:
    struct Side {
        QUrl url;
        KIO::ListJob *job = nullptr;
        std::shared_ptr<CompareLogic::Tree> tree;
        std::shared_ptr<QSet<QString>> unread;
        bool done = false;
    };
    // What the worker says of how far it is.
    struct Progress {
        std::atomic_bool stop = false;
        std::atomic<qint64> read = 0;
        std::atomic<qint64> toRead = 0;
    };
    enum class Phase { Listing, Comparing, Done, Failed };

    void list(Side &side);
    void compare();
    void fail(const QString &error);
    void setRows(QList<CompareLogic::Row> rows);
    void filter();
    QUrl placeOf(const CompareLogic::Row &row, bool left) const;
    QString cell(const CompareLogic::Row &row, bool left) const;
    QString says(const CompareLogic::Row &row) const;
    static QString kindOf(CompareLogic::State state);
    QString takeText(int row) const;
    void propose();
    void tellPlan();
    void decide();

    const QUrl m_left;
    const QUrl m_right;
    QString m_leftName;
    QString m_rightName;
    Side m_sides[2];
    std::shared_ptr<Progress> m_progress;
    Phase m_phase = Phase::Listing;
    QString m_error;
    bool m_contents = false;
    QString m_shown = QStringLiteral("differences");
    QVariantMap m_counts;
    QList<CompareLogic::Row> m_rows;
    QList<int> m_visible;
    CompareLogic::Aim m_aim = CompareLogic::Aim::Compare;
    bool m_removes = false;
    // One for each of m_rows.
    QList<CompareLogic::Take> m_takes;
    CompareLogic::Plan m_plan;
    QVariantMap m_planSaid;
    bool m_busy = false;
    QTimer m_tell;
};
