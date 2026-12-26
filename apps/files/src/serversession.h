#pragma once

#include <QCoreApplication>
#include <QString>

#include <KDirLister>
#include <KIO/Job>
#include <KIO/ListJob>

// One question per server for a whole session of Files. KIO keeps the password it was given for a job without a window ten seconds, and
// fifteen minutes after its last use for one with a window (docs/specs/system-dialogs.md, the prompter's cache): each folder, copy and new
// folder asked again. Files has no window number a worker could know (Wayland), and any number that is Files' own does: its process number,
// the same for every job of this Files and gone with it.
namespace ServerSession
{
inline void join(KIO::Job *job)
{
    job->addMetaData(QStringLiteral("window-id"), QString::number(QCoreApplication::applicationPid()));
}

// A lister whose jobs belong to the session too.
class Lister : public KDirLister
{
public:
    using KDirLister::KDirLister;

protected:
    void jobStarted(KIO::ListJob *job) override
    {
        KDirLister::jobStarted(job);
        join(job);
    }
};
} // namespace ServerSession
