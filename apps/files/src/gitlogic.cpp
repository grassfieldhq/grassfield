#include "gitlogic.h"

#include "confine.h"
#include "filelogic.h"
#include "fskind.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>

#include <algorithm>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace GitLogic
{
const char *const kProgram = "/usr/bin/git";

namespace
{
QString tr(const char *text, const char *comment = nullptr, int n = -1)
{
    return QCoreApplication::translate("GitLogic", text, comment, n);
}

// One line of a small regular file, never waiting for it (a pipe, a device): what `.git` and `commondir` hold.
QString lineOf(const QString &path)
{
    const int fd = ::open(QFile::encodeName(path).constData(), O_RDONLY | O_NONBLOCK | O_NOCTTY | O_CLOEXEC);
    if (fd < 0)
        return {};
    struct stat st;
    char text[4096];
    ssize_t n = -1;
    if (::fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_size < qint64(sizeof text))
        n = ::read(fd, text, sizeof text);
    ::close(fd);
    if (n <= 0)
        return {};
    QByteArray line(text, n);
    while (line.endsWith('\n') || line.endsWith('\r'))
        line.chop(1);
    return line.contains('\n') || line.contains('\0') ? QString() : QFile::decodeName(line);
}

bool isGitDir(const QString &dir)
{
    return !dir.isEmpty() && QFileInfo::exists(dir + QStringLiteral("/HEAD"));
}

QString canonicalFrom(const QString &base, const QString &path)
{
    return QFileInfo(QDir(base).absoluteFilePath(path)).canonicalFilePath();
}
} // namespace

Repository find(const QString &folder)
{
    QString top = folder;
    while (!top.isEmpty() && top != QLatin1String("/")) {
        const QFileInfo git(top + QStringLiteral("/.git"));
        QString dir;
        if (git.isDir())
            dir = git.canonicalFilePath();
        else if (const QString line = git.exists() ? lineOf(git.filePath()) : QString(); line.startsWith(QLatin1String("gitdir: ")))
            dir = canonicalFrom(top, line.mid(8));
        if (isGitDir(dir)) {
            const QString other = lineOf(dir + QStringLiteral("/commondir"));
            const Repository found{top, dir, other.isEmpty() ? dir : canonicalFrom(dir, other)};
            if (found.common.isEmpty())
                return {};
            for (const QString &part : {found.top, found.dir, found.common}) {
                if (FsKind::probe(part).kind != FsKind::Kind::Disk)
                    return {};
            }
            return found;
        }
        // Inside a .git folder, there is nothing to say of what is around.
        if (top.endsWith(QLatin1String("/.git")))
            return {};
        top.truncate(top.lastIndexOf(QLatin1Char('/')));
    }
    return {};
}

Report parse(const QByteArray &answer)
{
    Report report;
    if (!answer.startsWith("# branch.") || !answer.endsWith('\0'))
        return report;
    const auto put = [&report](const QByteArray &raw, State state) {
        QString path = QFile::decodeName(raw);
        if (path.endsWith(QLatin1Char('/'))) {
            path.chop(1);
            report.newFolders.insert(path);
        }
        if (path.isEmpty())
            return;
        report.items.insert(path, state);
        ++report.changes;
        // The folders above: one that Git follows is changed, or ready when all that changed in it is, or has a conflict in it.
        const State above = state == State::New ? State::Modified : state;
        for (qsizetype slash = path.lastIndexOf(QLatin1Char('/')); slash > 0; slash = path.lastIndexOf(QLatin1Char('/'), slash - 1)) {
            State &folder = report.folders[path.left(slash)];
            if (folder >= above)
                break; // and those above it know already
            folder = above;
        }
    };
    // After `fields` words, the path: it can have spaces.
    const auto pathOf = [](const QByteArray &line, int fields) {
        qsizetype at = 0;
        for (int i = 0; i < fields; ++i) {
            at = line.indexOf(' ', at) + 1;
            if (at == 0)
                return QByteArray();
        }
        return line.mid(at);
    };
    const QList<QByteArray> lines = answer.chopped(1).split('\0');
    for (qsizetype i = 0; i < lines.size(); ++i) {
        const QByteArray &line = lines.at(i);
        if (line.startsWith("# branch.head ")) {
            const QString name = QString::fromUtf8(line.mid(14));
            report.branch = name == QLatin1String("(detached)") ? QString() : name;
        } else if (line.startsWith("1 ") || line.startsWith("2 ")) {
            const bool renamed = line.startsWith("2 ");
            const char next = line.size() > 3 ? line.at(3) : '.';
            const QByteArray path = pathOf(line, renamed ? 9 : 8);
            if (path.isEmpty())
                return {};
            // "A" there: only announced (git add -N), nothing of it is in the next commit.
            put(path, next == '.' ? State::Ready : next == 'A' ? State::New : State::Modified);
            if (renamed)
                ++i; // the name it had
        } else if (line.startsWith("u ")) {
            const QByteArray path = pathOf(line, 10);
            if (path.isEmpty())
                return {};
            put(path, State::Conflict);
        } else if (line.startsWith("? ")) {
            put(line.mid(2), State::New);
        }
    }
    report.read = true;
    return report;
}

State of(const Report &report, const QString &path)
{
    if (const auto item = report.items.constFind(path); item != report.items.cend())
        return *item;
    if (const auto folder = report.folders.constFind(path); folder != report.folders.cend())
        return *folder;
    if (!report.newFolders.isEmpty()) {
        for (qsizetype slash = path.lastIndexOf(QLatin1Char('/')); slash > 0; slash = path.lastIndexOf(QLatin1Char('/'), slash - 1)) {
            if (report.newFolders.contains(path.left(slash)))
                return State::New;
        }
    }
    return State::None;
}

bool inside(const Report &report, const QString &path)
{
    return !report.items.contains(path) && report.folders.contains(path);
}

QString sign(State state)
{
    switch (state) {
    case State::None:
        break;
    case State::Ready:
        return QStringLiteral("checkmark");
    case State::New:
        return QStringLiteral("plus");
    case State::Modified:
        return QStringLiteral("pencil");
    case State::Conflict:
        return QStringLiteral("exclamationmark-triangle");
    }
    return {};
}

QString name(State state, bool inside)
{
    switch (state) {
    case State::None:
        break;
    case State::Ready:
        return tr("Ready to Commit");
    case State::New:
        return tr("New");
    case State::Modified:
        return inside ? tr("Changes Inside") : tr("Modified");
    case State::Conflict:
        return inside ? tr("Conflict Inside") : tr("In Conflict");
    }
    return {};
}

QString summary(const Report &report)
{
    if (!report.read)
        return {};
    const QString branch = report.branch.isEmpty() ? tr("No branch") : tr("Branch %1").arg(FileLogic::displayName(report.branch));
    const QString changes = report.changes == 0 ? tr("no change") : report.changes == 1 ? tr("1 change") : tr("%Ln changes", "", report.changes);
    return tr("%1, %2").arg(branch, changes);
}

QStringList command(const Repository &repository, int calls, const QString &ignored)
{
    QStringList out = grassfield::apps::confine::bubblewrap(calls);
    // Nothing of the person's settings, nor of the system's: a filter or a monitor named there would only fail here.
    for (const auto &[name, value] : {std::pair{"LANG", "C.UTF-8"}, {"GIT_CONFIG_NOSYSTEM", "1"}, {"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_OPTIONAL_LOCKS", "0"}})
        out << QStringLiteral("--setenv") << QLatin1String(name) << QLatin1String(value);
    QStringList parts{repository.top};
    for (const QString &part : {repository.common, repository.dir}) {
        if (!std::any_of(parts.cbegin(), parts.cend(), [&part](const QString &p) { return part == p || part.startsWith(p + QLatin1Char('/')); }))
            parts << part;
    }
    for (const QString &part : std::as_const(parts))
        out << QStringLiteral("--ro-bind") << part << part;
    if (!ignored.isEmpty())
        out << QStringLiteral("--ro-bind-try") << ignored << QStringLiteral("/ignored");
    // Nowhere to write.
    out << QStringLiteral("--remount-ro") << QStringLiteral("/dev") << QStringLiteral("--remount-ro") << QStringLiteral("/") << QStringLiteral("--chdir") << QStringLiteral("/");
    out << QStringLiteral("/usr/bin/sh") << QStringLiteral("-c") << QStringLiteral("ulimit -u \"$1\" && shift && exec \"$@\"") << QStringLiteral("git") << QString::number(kProcesses);
    out << QLatin1String(kProgram);
    // What the repository's own settings could have it run or wait for.
    for (const char *setting : {"core.fsmonitor=false", "core.hooksPath=/dev/null", "core.untrackedCache=false", "core.excludesFile=/ignored", "core.quotePath=false"})
        out << QStringLiteral("-c") << QLatin1String(setting);
    return out << QStringLiteral("-C") << repository.top << QStringLiteral("status") << QStringLiteral("--porcelain=v2") << QStringLiteral("--branch") << QStringLiteral("-z")
               << QStringLiteral("--untracked-files=normal") << QStringLiteral("--ignored=no") << QStringLiteral("--no-renames") << QStringLiteral("--ignore-submodules=dirty");
}
} // namespace GitLogic
