#pragma once

#include "workers.h"

#include "searchlogic.h"

#include <QByteArray>
#include <QObject>
#include <QPointer>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QThread>

#include <atomic>
#include <functional>
#include <optional>

// The Files search (ADR-0027, amendment 1) on its own thread. The home folder: the file index (localsearch) and plocate's names
// are asked at the same time, each answer checked with one lstat and kept under `root` without a hidden path segment (unless
// `showHidden`), then a bounded walk of `root` completes them: an index is never the whole truth (a day old, folders it skips).
// A folder: the walk alone (breadth first, its filesystem only, never through symbolic links, kMaxVisited entries, kMaxResults
// matches, kMaxDepth levels), the text matched against names. Contents rows need localsearch: without it the search ends at once
// and says so. Matches arrive in batches through found(), each path once; done() says what the answer lacks. cancel() stops it at the next entry or the next poll of an
// external program (which is killed); a cancelled search emits nothing more. Deletes itself (deleteLater) once finished.
class FileSearch : public QThread
{
    Q_OBJECT

public:
    static constexpr int kMaxVisited = 200000;
    static constexpr int kMaxResults = 2000;
    static constexpr int kMaxDepth = 32;
    // An index program that has not answered in this time is killed (the shell's Search waits 2 s as well).
    static constexpr int kProgramMs = 2000;
    // At most this much of a program's output is read.
    static constexpr qint64 kMaxOutput = 8 * 1024 * 1024;

    // What answered first: the file index, plocate's name database, or the walk alone.
    enum Backend { Index = 0, Names = 1, Walk = 2 };
    Q_ENUM(Backend)
    // What the answer lacks, and so what the view says (flags; 0: it is complete).
    enum Lack {
        TooManyResults = 1, // kMaxResults
        TooManyItems = 2, // kMaxVisited, or folders deeper than kMaxDepth
        NoContents = 4, // a Contents row that nothing here can answer
    };

    struct Settings {
        SearchLogic::Query query;
        // The wide scope: the home folder, or GRASSFIELD_SEARCH_ROOT in a dev session.
        QString root;
        bool showHidden = false;
        // The index programs found on PATH ("" when absent) and plocate's database (dev only: SEARCH_PLOCATE_DB).
        QString localsearch;
        QString plocate;
        QString plocateDb;
    };

    FileSearch(quint64 generation, const Settings &settings);

    void cancel() { m_cancel.store(true); }
    // Also when the app quits (Workers::waitAll): the walk ends before Qt's shutdown.
    bool cancelled() const { return m_cancel.load() || Workers::stopping(); }

signals:
    void found(quint64 generation, const QStringList &paths);
    void done(quint64 generation, int backend, int lacks);

protected:
    void run() override;

private:
    // An index program and the paths it prints (localsearch's file:// URIs, plocate's paths).
    struct Program {
        QString path;
        QStringList arguments;
        bool uris = false;
    };
    // Runs them at the same time; `answered(i, paths)` as each ends, nullopt when it could not run, failed or timed out.
    void runPrograms(const QList<Program> &programs, const std::function<void(int, const std::optional<QStringList> &)> &answered);
    Program indexed(const QString &text) const;
    Program named(const QString &text) const;
    // Whether `path` is under `base` without a hidden segment below it (unless showHidden): the index answers for the whole
    // disk.
    bool inScope(const QString &path, const QString &base) const;
    bool facts(const QByteArray &path, SearchLogic::Facts *out) const;
    void walk(const QString &base, const QSet<QString> *contents);
    void keep(const QString &path);
    void flush(bool force);

    const quint64 m_generation;
    const Settings m_settings;
    std::atomic_bool m_cancel{false};
    QStringList m_batch;
    qint64 m_lastFlush = 0;
    QSet<QString> m_kept;
    int m_lacks = 0;
};

// One search at a time for a listing: start() supersedes the running one, stop() drops it; once either has returned
// nothing of the old search reaches found() or done() (generation numbers, as the tag search's runner).
class FileSearchRunner : public QObject
{
    Q_OBJECT

public:
    explicit FileSearchRunner(QObject *parent = nullptr);
    ~FileSearchRunner() override;

    // Both return at once: a superseded or stopped search finishes on its own thread (see stop()).
    void start(const FileSearch::Settings &settings);
    void stop();

signals:
    void found(const QStringList &paths);
    void done(int backend, int lacks);

private:
    // How long the destructor waits for the search it cancelled (shutdown only).
    static constexpr int kShutdownWaitMs = 200;
    QPointer<FileSearch> m_search;
    quint64 m_generation = 0;
};
