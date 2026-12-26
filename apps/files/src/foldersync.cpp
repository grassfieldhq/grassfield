#include "foldersync.h"

#include "filelogic.h"

#include <KIO/CopyJob>
#include <KIO/DeleteJob>
#include <KIO/RestoreJob>

#include <QSet>
#include <QTimer>

FolderSync::FolderSync(const QList<Step> &steps, qint64 bytes, QObject *parent)
    : KCompositeJob(parent)
    , m_steps(steps)
{
    setCapabilities(Killable | Suspendable);
    setTotalAmount(Bytes, qulonglong(qMax<qint64>(0, bytes)));
}

void FolderSync::start()
{
    m_started = true;
    QTimer::singleShot(0, this, &FolderSync::next);
}

void FolderSync::next()
{
    if (error())
        return;
    // Paused between two of them, or before the first: it goes on from here.
    m_waiting = isSuspended();
    if (m_waiting || hasSubjobs())
        return;
    if (m_at >= m_steps.size()) {
        if (!m_lost.isEmpty()) {
            setError(UserDefinedError);
            setErrorText(m_lost.size() == 1 ? tr("“%1” couldn’t be put back: it is no longer in the Trash, or its place is taken.").arg(FileLogic::displayName(m_lost.constFirst()))
                                            : tr("%n items couldn’t be put back: they are no longer in the Trash, or their places are taken.", "", int(m_lost.size())));
        }
        emitResult();
        return;
    }
    const Step &step = m_steps.at(m_at);
    KJob *job = nullptr;
    switch (step.kind) {
    case Step::Kind::Trash:
        job = KIO::trash(step.urls, KIO::HideProgressInfo);
        break;
    case Step::Kind::Delete:
        job = KIO::del(step.urls, KIO::HideProgressInfo);
        break;
    case Step::Kind::Copy:
    case Step::Kind::Replace: {
        KIO::CopyJob *copy = KIO::copy(step.urls, step.into, step.kind == Step::Kind::Replace ? KIO::HideProgressInfo | KIO::Overwrite : KIO::HideProgressInfo);
        const QSet<QUrl> asked(step.urls.cbegin(), step.urls.cend());
        connect(copy, &KIO::CopyJob::copyingDone, this, [this, asked](KIO::Job *, const QUrl &from, const QUrl &to) {
            if (asked.contains(from))
                m_made << to;
        });
        connect(copy, &KIO::CopyJob::copyingLinkDone, this, [this, asked](KIO::Job *, const QUrl &from, const QString &, const QUrl &to) {
            if (asked.contains(from))
                m_made << to;
        });
        connect(copy, &KJob::processedAmountChanged, this, [this](KJob *, KJob::Unit unit, qulonglong amount) {
            if (unit == Bytes)
                setProcessedAmount(Bytes, m_before + amount);
        });
        connect(copy, &KJob::speed, this, [this](KJob *, unsigned long speed) { emitSpeed(speed); });
        job = copy;
        break;
    }
    case Step::Kind::PutBack:
        job = KIO::restoreFromTrash({step.urls.at(m_putBack)}, KIO::HideProgressInfo);
        break;
    }
    addSubjob(job);
    emit running(job, step.kind == Step::Kind::Copy || step.kind == Step::Kind::Replace ? qobject_cast<KIO::CopyJob *>(job) : nullptr);
}

void FolderSync::finishStep(KJob *job)
{
    const Step &step = m_steps.at(m_at);
    if (step.kind == Step::Kind::Trash) {
        // Where each went (KIO tells it this way only); also of a job that was stopped half-way.
        const auto *kio = qobject_cast<KIO::Job *>(job);
        const KIO::MetaData said = kio ? kio->metaData() : KIO::MetaData();
        for (const QUrl &url : step.urls) {
            if (const QString to = said.value(QStringLiteral("trashURL-") + url.path()); !to.isEmpty())
                m_trashed.append({url, QUrl(to)});
        }
    }
    m_before += job->processedAmount(Bytes);
}

void FolderSync::slotResult(KJob *job)
{
    const Step &step = m_steps.at(m_at);
    finishStep(job);
    removeSubjob(job);
    if (step.kind == Step::Kind::PutBack) {
        if (job->error() == KJob::KilledJobError) {
            setError(job->error());
            emitResult();
            return;
        }
        // The place of an item in the Trash is not its name: "0-name".
        if (job->error())
            m_lost << step.urls.at(m_putBack).fileName().section(QLatin1Char('-'), 1);
        if (++m_putBack < step.urls.size()) {
            next();
            return;
        }
        m_putBack = 0;
    } else if (job->error()) {
        setError(job->error());
        setErrorText(job->errorString());
        emitResult();
        return;
    }
    ++m_at;
    if (totalAmount(Bytes) == 0)
        emitPercent(qulonglong(m_at), qulonglong(m_steps.size()));
    next();
}

bool FolderSync::doKill()
{
    const QList<KJob *> running = subjobs();
    for (KJob *job : running) {
        job->disconnect(this);
        job->kill(KJob::Quietly);
        finishStep(job);
    }
    clearSubjobs();
    return true;
}

bool FolderSync::doSuspend()
{
    const QList<KJob *> running = subjobs();
    for (KJob *job : running)
        job->suspend();
    return true;
}

bool FolderSync::doResume()
{
    const QList<KJob *> running = subjobs();
    for (KJob *job : running)
        job->resume();
    // KJob says it runs again after this returns.
    if (m_started && running.isEmpty() && m_waiting)
        QTimer::singleShot(0, this, &FolderSync::next);
    return true;
}
