#pragma once

#include "picturecopy.h"

#include <KJob>

#include <QStringList>
#include <QTimer>

#include <atomic>
#include <memory>

#include <sys/types.h>

// Makes copies of pictures, or one PDF of them, beside the first of them (PictureCopy::Order), as a job of the progress window. Each file
// is made without a name, then given one that no other file has: nothing is ever replaced, and nothing half made is ever seen under a
// name (a disk that has no unnamed files gets a hidden one). The work and every wait on the disk are on a thread of its own, the pictures
// are read by a child process (picturecopy.h). A stop keeps the copies already made: `made()` has them, for Undo.
class PictureJob : public KJob
{
    Q_OBJECT

public:
    // A file made, and what it was then: Undo removes it only as long as it is that very file.
    struct Made {
        QString path;
        QString original; // "" for a PDF of several
        dev_t device = 0;
        ino_t inode = 0;
        qint64 changed = 0; // of its content, its tags or its name, in nanoseconds
    };

    // `title`: the PDF's name without its extension.
    PictureJob(const QStringList &pictures, const PictureCopy::Order &order, const QString &title, QObject *parent = nullptr);
    ~PictureJob() override;

    void start() override;
    // Once it has ended.
    QList<Made> made() const;

    // Whether the file `made` names is still the one that was made; false when it is gone, or was changed since.
    static bool unchanged(const Made &made);

    // Tests: another program and its first arguments as the child, a shorter deadline. Empty: this program.
    static void setMakerForTests(const QString &program, const QStringList &arguments, int deadlineMs);
    // Tests: as on a disk without unnamed files.
    static void forceNamedForTests(bool on);

protected:
    // The copy in progress is given up; the job then ends as stopped, once its thread has (it never leaves a thread behind).
    bool doKill() override;

private:
    struct State;
    static void work(const std::shared_ptr<State> &state);
    void ended();
    std::shared_ptr<State> m_state;
    QTimer m_look;
};
