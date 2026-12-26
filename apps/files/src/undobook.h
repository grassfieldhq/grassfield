#pragma once

#include <QHash>
#include <QList>
#include <QObject>
#include <QPointer>
#include <QSet>
#include <QString>
#include <QUrl>

#include <functional>

class KJob;

// What Files knows of KIO's undo history that KIO does not (docs/specs/files.md, "Undo"): what each command did, in words, so that the menu
// says what Undo takes back ("Undo Copy of “x”") and the window says where it did; and the items a command replaced, kept in the
// Trash, so that undoing it gives them back instead of leaving neither the old nor the new. KIO's commands are known by their
// serial number (KIO::FileUndoManager), given when the job is recorded.
class UndoBook : public QObject
{
    Q_OBJECT

public:
    explicit UndoBook(QObject *parent = nullptr);

    enum class Kind { Copy, Move, Trash, Rename, NewFolder, Link, Duplicate, Compress, Expand, Rotate };
    // The words for a command, after "Undo", "Redo" or "Undone": "Copy of “x”", "Copy of 3 Items".
    static QString words(Kind kind, const QList<QUrl> &items);

    // Right after KIO::FileUndoManager was told to record `job` (recordJob, recordCopyJob, or KIO::PasteJob::copyJobStarted):
    // that command did this. `folders` are the folders it changed.
    void describe(KJob *job, Kind kind, const QList<QUrl> &items, const QList<QUrl> &folders);

    // The words of the command `serial`; "" when Files did not make it (another program's, over the bus).
    QString wordsOf(quint64 serial) const;
    QList<QUrl> foldersOf(quint64 serial) const;
    // The items the command replaced for good, where there is no Trash to keep them (their names).
    QStringList lostBy(quint64 serial) const;
    // Said once more, the command may be undone all the same.
    void forgetLost(quint64 serial);

    // Whether the item at `url` can be kept when something takes its name: on this computer, and with room beside it for `size` bytes.
    static bool canKeep(const QUrl &url, qint64 size);
    // `job` is about to replace the item at `url`: it goes to the Trash first, then `then(true)`. `then(false)`: it could not, and nothing
    // was touched. When the job ends without having put anything there, the item comes back.
    void keep(KJob *job, const QUrl &url, const std::function<void(bool kept)> &then);
    // `job` replaces the item at `url` for good.
    void lose(KJob *job, const QUrl &url);

    // The undo of the command `serial` has ended: what it had replaced goes back to its place. `then` runs with the names of those
    // that could not (something is in their place): they stay in the Trash.
    void giveBack(quint64 serial, const std::function<void(const QStringList &stayed)> &then);
    // Before the command `serial` is done again: what it replaces goes to the Trash again. then(false): it could not.
    void takeAgain(quint64 serial, const std::function<void(bool taken)> &then);

private:
    struct Kept {
        QUrl place;
        QUrl inTrash;
    };
    struct Command {
        QString words;
        QList<QUrl> folders;
        QList<Kept> kept;
        QStringList lost;
    };
    void trashNow(const QList<QUrl> &urls, const std::function<void(const QList<Kept> &)> &then);
    void putBack(const QList<Kept> &kept, const std::function<void(const QStringList &stayed)> &then);
    Command &commandOf(KJob *job);

    quint64 m_started = 0; // the command KIO has just begun to record
    QHash<quint64, Command> m_commands;
    QHash<KJob *, quint64> m_jobs;
    quint64 m_unrecorded = 0; // counts down from the top: jobs KIO records nothing for
};
