#pragma once

#include <KCompositeJob>

#include <QHash>
#include <QList>
#include <QUrl>

namespace KIO
{
class CopyJob;
}

// The copies and removals that bring two folders together (docs/specs/files.md, "Synchronising two folders"), or the way back: one job for the
// person, one KIO job after another. It ends at the first that fails, so that nothing goes on without what came before it; what was done until
// then is in made() and trashed(), for Undo.
class FolderSync : public KCompositeJob
{
    Q_OBJECT

public:
    struct Step {
        enum class Kind {
            Trash,
            Delete, // where there is no Trash
            Copy, // into `into`; a name that is taken is asked about
            Replace, // the same, over the files that are there
            PutBack, // out of the Trash, one by one: what can't be is said at the end
        };
        Kind kind = Kind::Copy;
        QList<QUrl> urls = {};
        QUrl into = {};
    };

    // `bytes`: what the copies weigh together, for the progress.
    explicit FolderSync(const QList<Step> &steps, qint64 bytes = 0, QObject *parent = nullptr);

    void start() override;

    // The items it put in the folders, and those it moved to the Trash: where each was, where it is.
    const QList<QUrl> &made() const { return m_made; }
    const QList<std::pair<QUrl, QUrl>> &trashed() const { return m_trashed; }

Q_SIGNALS:
    // A KIO job is about to run: it gets its delegate and its marks there.
    void running(KJob *job, KIO::CopyJob *copy);

protected:
    void slotResult(KJob *job) override;
    bool doKill() override;
    bool doSuspend() override;
    bool doResume() override;

private:
    void next();
    void finishStep(KJob *job);

    QList<Step> m_steps;
    qsizetype m_at = 0;
    qsizetype m_putBack = 0;
    bool m_started = false;
    bool m_waiting = false;
    qulonglong m_before = 0;
    QList<QUrl> m_made;
    QList<std::pair<QUrl, QUrl>> m_trashed;
    QStringList m_lost;
};
