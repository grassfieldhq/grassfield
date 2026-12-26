#pragma once

#include <QByteArray>
#include <QHash>
#include <QSet>
#include <QString>
#include <QStringList>

// What Git says of the items of a folder (ADR-0091; docs/specs/files.md, "Git"): where its repository is, the command that asks, its
// answer, and what an item is called. Only the command is run elsewhere (gitwatch.h), in the sandbox of apps/confine.h: a repository
// received can name programs that `git status` runs.
namespace GitLogic
{
// From the least to the most pressing: a folder shows the most pressing of what it holds.
enum class State {
    None, // as committed, ignored, or not known
    Ready, // changed, and what changed is in the next commit
    New, // Git does not follow it yet
    Modified,
    Conflict,
};

struct Repository {
    QString top; // the folder that holds the project, canonical
    QString dir; // its .git folder; elsewhere for a linked working tree or a submodule
    QString common; // where its branches and objects are; `dir` but for a linked working tree
    bool isValid() const { return !top.isEmpty(); }
    bool operator==(const Repository &o) const { return top == o.top && dir == o.dir && common == o.common; }
};

// The repository `folder` (a canonical path) is in, none when there is none, or when a part of it is not on a local disk. Blocking: on a worker.
Repository find(const QString &folder);

struct Report {
    bool read = false; // Git answered, whole
    QString branch; // "" when no branch is out
    int changes = 0; // files, or whole folders Git does not follow
    QHash<QString, State> items; // by their path from the top
    QHash<QString, State> folders; // those with a change somewhere inside
    QSet<QString> newFolders; // everything inside them is new
    bool operator==(const Report &o) const
    {
        return read == o.read && branch == o.branch && changes == o.changes && items == o.items && folders == o.folders && newFolders == o.newFolders;
    }
};

// The answer of `git status --porcelain=v2 --branch -z`; not `read` when it is not one.
Report parse(const QByteArray &answer);

// What is said of the item at `path`, from the top.
State of(const Report &report, const QString &path);

// Whether the change is inside: a folder Git follows, with something changed in it.
bool inside(const Report &report, const QString &path);

// The sign of a state, a symbol of Grassfield's set, and its name; "" for None.
QString sign(State state);
QString name(State state, bool inside);
// A project in a few words: its branch and how many changes; "" when it was not read.
QString summary(const Report &report);

// What an answer can weigh, how long it can take, and what the program can use.
constexpr qint64 kAnswerBytes = 8 * 1024 * 1024;
constexpr int kDeadlineMs = 15000;
constexpr quint64 kDataBytes = 1024ULL * 1024 * 1024;
constexpr quint64 kCpuSeconds = 20;
constexpr int kProcesses = 64; // and threads: Git reads the dates of a large project with several

extern const char *const kProgram;

// The whole command, sandbox included. `calls`: the descriptor of confine::refusedCalls(); `ignored`: the person's own list of what Git
// ignores ("" none).
QStringList command(const Repository &repository, int calls, const QString &ignored);
} // namespace GitLogic
