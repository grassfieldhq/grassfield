#pragma once

#include <KJob>

#include <QList>
#include <QStringList>
#include <QTimer>

#include <memory>

#include "batchops.h"
#include "imageconvert.h"

// Convert Images… of a selection: each picture through ImageConvert::run (a child process), one after the other, on a worker
// thread. A new file stands beside its original, under the original's name with the new extension, or the first free name after
// it ("photo 2.jpg"): nothing is ever replaced. It is written under a hidden name and takes its own only when it is whole; it
// gets the original's permissions. A picture that can't be converted is left out and named in the error, the others are made.
// Stop (KJob::kill) ends the child under way and keeps the pictures already made.
class ConvertJob : public KJob
{
    Q_OBJECT

public:
    ConvertJob(const QStringList &paths, const ImageConvert::Options &options, QObject *parent = nullptr);
    void start() override;
    // The pictures made, read when result() comes (after a Stop too): one undo step.
    QList<BatchOps::Made> made() const;

protected:
    bool doKill() override;

private:
    struct Shared;
    static void work(const std::shared_ptr<Shared> &shared);
    std::shared_ptr<Shared> m_shared;
    // Tells how many are done (the worker never touches this object).
    QTimer m_progress;
};
