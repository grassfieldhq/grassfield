#pragma once

#include "renamelogic.h"

#include <QAbstractListModel>
#include <QSet>
#include <QUrl>
#include <QVariantMap>

#include <atomic>
#include <memory>

// The items of the renaming sheet (qml/RenameSheet.qml, docs/specs/files.md "Renaming several items"): each one's name now and the one it would
// get, told again at every change of the options. It renames nothing: FilesApp::renameTo does, with `names`.
class RenameBatch : public QAbstractListModel
{
    Q_OBJECT
    // {mode, find, replaceWith, expression, matchCase, part, addText, where, format, customFormat, startAt, letters} (RenameLogic::Options).
    Q_PROPERTY(QVariantMap options READ options WRITE setOptions NOTIFY namesChanged)
    Q_PROPERTY(QList<QUrl> urls READ urls CONSTANT)
    Q_PROPERTY(int count READ count CONSTANT)
    Q_PROPERTY(QStringList names READ names NOTIFY namesChanged)
    // How many names change, how many extensions among them, and how many dates are the file's for want of a picture's.
    Q_PROPERTY(int changes READ changes NOTIFY namesChanged)
    Q_PROPERTY(int extensions READ extensions NOTIFY namesChanged)
    Q_PROPERTY(int modified READ modified NOTIFY namesChanged)
    // Why these names can't be given, "" when they can.
    Q_PROPERTY(QString problem READ problem NOTIFY namesChanged)
    // False while the dates of the pictures are read.
    Q_PROPERTY(bool ready READ ready NOTIFY namesChanged)

public:
    // An item as the window lists it: its date is the one of its last change.
    struct Item {
        QUrl url;
        bool folder = false;
        QDateTime modified;
    };
    enum Role { FromRole = Qt::UserRole + 1, ToRole, ChangesRole, ProblemRole };

    explicit RenameBatch(const QList<Item> &items, QObject *parent = nullptr);
    ~RenameBatch() override;

    static RenameLogic::Options optionsOf(const QVariantMap &map);
    // Reads the names of the items' folders, on a worker: a new name that is taken there is marked. Before that, and for items on a server, only
    // the renaming itself knows.
    void lookAround();
    // What a person is told of `problem`, for the name it is about.
    static QString textOf(RenameLogic::Problem problem, const QString &name);
    // When the picture at `path` was taken, by its camera's clock; invalid for another file, or one that doesn't say. Never on the GUI thread.
    static QDateTime takenAt(const QString &path);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QVariantMap options() const { return m_options; }
    void setOptions(const QVariantMap &options);
    QList<QUrl> urls() const;
    int count() const { return int(m_items.size()); }
    QStringList names() const { return m_names; }
    int changes() const { return m_changes; }
    int extensions() const { return m_extensions; }
    int modified() const;
    QString problem() const { return m_problem; }
    bool ready() const { return !needsDates() || m_dated; }

signals:
    void namesChanged();

private:
    bool needsDates() const;
    void readDates();
    void compute();

    QList<Item> m_items;
    QStringList m_from;
    QStringList m_folders;
    QList<bool> m_isFolder;
    QVariantMap m_options;
    QStringList m_names;
    QList<RenameLogic::Problem> m_problems;
    int m_changes = 0;
    int m_extensions = 0;
    QString m_problem;
    // Read once, when Name and Date Taken is chosen.
    bool m_reading = false;
    bool m_dated = false;
    QList<QDateTime> m_dates;
    QList<bool> m_fromPicture;
    QSet<QString> m_present; // folder/name
    std::shared_ptr<std::atomic_bool> m_stop = std::make_shared<std::atomic_bool>(false);
};
