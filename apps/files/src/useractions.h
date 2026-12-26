#pragma once

#include "folderstylestore.h"
#include "launchguard.h"

#include <QFileSystemWatcher>
#include <QHash>
#include <QList>
#include <QObject>
#include <QSet>
#include <QString>
#include <QStringList>

#include <optional>

// The person's own actions (ADR-0088, docs/specs/files.md "Actions of your own"): the programs and scripts of one folder, which Quick Actions lists
// for the items they take. The folder is read off the GUI thread, only when its path stays on local disks, and again when it changes. Nothing
// here runs anything: FilesApp::runUserAction asks, then ActionJob does.
class UserActions : public QObject
{
    Q_OBJECT

public:
    struct Action {
        QString file; // its name in the folder
        QString path; // the program itself, no link in it
        QString name; // as the menu shows it: the one it declares, else its file's without the extension
        QStringList types; // of the items it takes: "image/*", "application/pdf", "inode/directory"; none: any item
        int least = 1;
        int most = 0; // 0: as many as there are
        bool operator==(const Action &o) const
        {
            return file == o.file && path == o.path && name == o.name && types == o.types && least == o.least && most == o.most;
        }
    };

    static constexpr int kMax = 100;
    static constexpr qint64 kHeadBytes = 4096;
    static constexpr int kMaxName = 60;

    // An empty folder: no actions.
    explicit UserActions(const QString &folder, QObject *parent = nullptr);

    // ~/.local/share/grassfield/actions
    static QString userFolder();
    // What a script says of itself in its first comments (`head`: the start of the file), for `language` ("fr_FR"). `file` gives the name when it
    // says none that can be shown.
    static Action declared(const QString &file, const QByteArray &head, const QString &language);
    // Blocking: the actions of `folder`, by name. A file that is neither a program nor a script with its "#!" line is not one.
    static QList<Action> read(const QString &folder, const FolderStyleStore::Mounts &mounts, const QString &language);
    // Whether `action` takes `count` items of these types.
    static bool takes(const Action &action, const QSet<QString> &types, int count);

    // Why the program can't be an action. Unsafe: another user owns it or its folder, or others can write there. Refused: launchguard would not
    // run it.
    enum class Trouble { None, Gone, Unsafe, Refused };
    // Blocking, a few reads: looks at the program as it is now. `facts` gets what launchguard found.
    static Trouble look(const Action &action, const QString &folder, LaunchGuard::Facts *facts);

    const QString &folder() const { return m_folder; }
    const QList<Action> &list() const { return m_list; }
    // It was there the last time it was read, and says by itself when it changes.
    bool watched() const { return !m_watcher.directories().isEmpty(); }
    // Reads the folder; changed() follows when the list is another one.
    void refresh();

    // Tests: the mount table used instead of the system's.
    void setMountsForTests(const FolderStyleStore::Mounts &mounts) { m_mounts = mounts; }

signals:
    void changed();

private:
    QString m_folder;
    QList<Action> m_list;
    QFileSystemWatcher m_watcher;
    bool m_reading = false;
    bool m_again = false;
    std::optional<FolderStyleStore::Mounts> m_mounts;
};
