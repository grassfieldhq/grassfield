#pragma once

#include "folderstylestore.h"

#include <QFileSystemWatcher>
#include <QList>
#include <QObject>
#include <QString>

#include <optional>

// The person's templates: the files of their Templates folder (XDG_TEMPLATES_DIR), which New File copies (docs/specs/files.md, "New
// files"). The folder is read off the GUI thread, only when its path stays on local disks (ImageSize's rule), and again when it
// changes.
class Templates : public QObject
{
    Q_OBJECT

public:
    struct Template {
        QString file; // its name in the folder: the new file's
        QString path; // what is copied: the file itself, no link in it
        QString name; // as the menu shows it: without its extension, unless another one has the same name
        bool operator==(const Template &o) const { return file == o.file && path == o.path && name == o.name; }
    };

    static constexpr int kMax = 100;

    // An empty folder: no templates.
    explicit Templates(const QString &folder, QObject *parent = nullptr);

    // The Templates folder of the session; empty when it is not set to a folder of its own (xdg-user-dirs gives the home folder then).
    static QString userFolder();
    // Blocking: the templates of `folder`, by name; hidden and backup files, desktop entries and folders are left out.
    static QList<Template> read(const QString &folder, const FolderStyleStore::Mounts &mounts);

    const QString &folder() const { return m_folder; }
    const QList<Template> &list() const { return m_list; }
    // Reads the folder; changed() follows when the list is another one.
    void refresh();

    // Tests: the mount table used instead of the system's.
    void setMountsForTests(const FolderStyleStore::Mounts &mounts) { m_mounts = mounts; }

signals:
    void changed();

private:
    QString m_folder;
    QList<Template> m_list;
    QFileSystemWatcher m_watcher;
    bool m_reading = false;
    bool m_again = false;
    std::optional<FolderStyleStore::Mounts> m_mounts;
};
