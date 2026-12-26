#pragma once

#include "gitlogic.h"

#include <QElapsedTimer>
#include <QFileSystemWatcher>
#include <QObject>
#include <QPointer>
#include <QTimer>

#include <functional>
#include <memory>

class QProcess;

// What Git says of one repository, kept for every folder of it that is shown (ADR-0091): asked again when its .git folder changes (a
// commit, a file added to the next one), when a listing in it does, and when the person comes back to Files. Never on the GUI thread, one
// question at a time, and never more than a fifth of the time for a project that is long to read. What was known stays until the next answer.
// Tests: tests/unit/files/tst_gitwatch.cpp.
class GitWatch : public QObject
{
    Q_OBJECT

public:
    // What runs Git; tests give their own command and delays.
    struct Means {
        std::function<QStringList(const GitLogic::Repository &repository, int calls)> command; // none: GitLogic::command
        int soonMs = 400; // changes come in bursts
        int deadlineMs = GitLogic::kDeadlineMs;
    };
    // The one of `repository`, as long as somebody holds it.
    static std::shared_ptr<GitWatch> of(const GitLogic::Repository &repository);

    explicit GitWatch(const GitLogic::Repository &repository);
    GitWatch(const GitLogic::Repository &repository, Means means);
    ~GitWatch() override;

    const GitLogic::Repository &repository() const { return m_repository; }
    const GitLogic::Report &report() const { return m_report; }
    // Git was asked and gave no answer in time, or none that can be read.
    bool failed() const { return m_failed; }

    // Something changed: Git is asked again soon.
    void ask();

    // Tests: what runs in Git's place for the repositories asked for from now on; none: Git again.
    static void answerForTests(std::function<QStringList(const GitLogic::Repository &repository, int calls)> command);

    // Whether Git and its sandbox are there at all.
    static bool available();

signals:
    void changed();

private:
    void start();
    void end(const GitLogic::Report &report);

    const GitLogic::Repository m_repository;
    Means m_means;
    GitLogic::Report m_report;
    bool m_failed = false;
    bool m_again = false;
    QPointer<QProcess> m_process;
    QByteArray m_answer;
    QElapsedTimer m_since;
    qint64 m_lastMs = 0;
    QTimer m_soon;
    QTimer m_deadline;
    QFileSystemWatcher m_watcher;
};
