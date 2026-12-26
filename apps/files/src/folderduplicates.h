#pragma once

#include "duplicatelogic.h"

#include <QAbstractListModel>
#include <QTimer>
#include <QUrl>

#include <memory>

// The files that hold the same in one or several folders of this computer, group after group (docs/specs/files.md, "Finding duplicates"). Found on
// a worker. It holds which ones are to go to the Trash, one of each group always staying; it moves nothing itself: FilesApp::trashDuplicates does.
class FolderDuplicates : public QAbstractListModel
{
    Q_OBJECT
    // What was looked through: the folder's name, "" when there are several.
    Q_PROPERTY(QString name READ name CONSTANT)
    // "looking", "reading", "done", or "failed", for the reason in `error`.
    Q_PROPERTY(QString phase READ phase NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    // The files found so far; how much of what has to be read was, in percent (-1: not known).
    Q_PROPERTY(int found READ found NOTIFY changed)
    Q_PROPERTY(int percent READ percent NOTIFY changed)
    // Which one of each group stays: "every", "oldest" or "newest". Another choice forgets what was marked one by one.
    Q_PROPERTY(QString keep READ keep WRITE setKeep NOTIFY changed)
    // The files beyond the first of each group, and their weight; those marked, and theirs.
    Q_PROPERTY(int copies READ copies NOTIFY changed)
    Q_PROPERTY(QString copiesSize READ copiesSize NOTIFY changed)
    Q_PROPERTY(int marked READ marked NOTIFY changed)
    Q_PROPERTY(QString markedSize READ markedSize NOTIFY changed)
    // Folders and files that couldn't be read.
    Q_PROPERTY(int leftOut READ leftOut NOTIFY changed)
    // They are being moved to the Trash; how many of them were not, because they or the ones kept are no longer what was read.
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(int spared READ spared NOTIFY changed)

public:
    // "group": the group's own name, for the view's sections (groupText says what it is).
    enum Role { PathRole = Qt::UserRole + 1, UrlRole, GroupRole, DateRole, MarkedRole, LastRole };

    // Why there is nothing to look for there, "" when there is.
    static QString refusal(const QList<QUrl> &folders);

    explicit FolderDuplicates(const QList<QUrl> &folders, QObject *parent = nullptr);
    ~FolderDuplicates() override;

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString name() const { return m_name; }
    QString phase() const;
    QString error() const { return m_error; }
    int found() const { return int(m_progress->found); }
    int percent() const;
    QString keep() const;
    void setKeep(const QString &keep);
    int copies() const { return m_copies; }
    QString copiesSize() const;
    int marked() const { return m_marked; }
    QString markedSize() const;
    int leftOut() const { return m_leftOut; }
    bool busy() const { return m_busy; }
    int spared() const { return m_spared; }

    Q_INVOKABLE void again();
    Q_INVOKABLE void stop();
    // Marks the file of this row for the Trash, or no longer. False when it is the last of its group that stays.
    Q_INVOKABLE bool mark(int row);
    // The group of `row` for Glance (FilesApp::glance), at this row's file.
    Q_INVOKABLE QVariantMap glanceList(int row) const;
    // "3 files of 2.4 MB".
    Q_INVOKABLE QString groupText(const QString &group) const;

    // Those marked, with those that stay in their group.
    struct Removal {
        QList<DuplicateLogic::File> go;
        QList<DuplicateLogic::File> stay;
    };
    QList<Removal> removals() const;
    // Of these, the files that can go now: as they were when they were read, one that stays being so too. Blocking.
    static QList<QUrl> ready(const QList<Removal> &removals, int &spared);
    // FilesApp moves them, then says what became of them.
    void begin();
    void end(int spared);

Q_SIGNALS:
    void changed();

private:
    enum class Phase { Looking, Reading, Done, Failed };
    struct Row {
        int group = 0;
        int file = 0;
        bool marked = false;
    };
    void setGroups(QList<DuplicateLogic::Group> groups);
    void propose();
    void count();
    const DuplicateLogic::File &fileOf(const Row &row) const { return m_groups.at(row.group).files.at(row.file); }
    int staying(int row) const;

    QStringList m_folders;
    QString m_name;
    Phase m_phase = Phase::Looking;
    QString m_error;
    std::shared_ptr<DuplicateLogic::Progress> m_progress;
    QTimer m_tell;
    QList<DuplicateLogic::Group> m_groups;
    QList<Row> m_rows;
    DuplicateLogic::Keep m_keep = DuplicateLogic::Keep::Every;
    int m_copies = 0;
    qint64 m_copiesBytes = 0;
    int m_marked = 0;
    qint64 m_markedBytes = 0;
    int m_leftOut = 0;
    bool m_busy = false;
    int m_spared = 0;
};
