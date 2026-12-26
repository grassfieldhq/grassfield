// Unit tests for apps/files/src/gitlogic.{h,cpp} and gitwatch.{h,cpp} (gtest): what Git says of the items of a folder (ADR-0091;
// docs/specs/files.md, "Git"): where a repository is, what each line of the answer means, a program that hangs or says too much, and a
// repository received that names a program to run. Built and run by scripts/dev/test.sh. The files are made only under
// GRASSFIELD_TEST_TMP; those tests skip without it. The last ones also need Git and a kernel that lets bubblewrap work.
#include "confine.h"
#include "gitwatch.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QTemporaryDir>
#include <QThread>

#include <sys/stat.h>

#include <gtest/gtest.h>

using namespace GitLogic;

namespace
{
QCoreApplication &app()
{
    static int argc = 1;
    static char name[] = "tst_gitwatch";
    static char *argv[] = {name, nullptr};
    if (!QCoreApplication::instance())
        new QCoreApplication(argc, argv);
    return *QCoreApplication::instance();
}

bool waitFor(const std::function<bool()> &done, int ms = 15000)
{
    const QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        QThread::msleep(2);
    }
    return done();
}

QByteArray answer(const QList<QByteArray> &lines)
{
    QByteArray out = QByteArray("# branch.oid 1234") + '\0' + "# branch.head main" + '\0';
    for (const QByteArray &line : lines)
        out += line + '\0';
    return out;
}

const QByteArray kIds = "N... 100644 100644 100644 6178079 6178079 ";

void write(const QString &path, const QByteArray &text)
{
    QDir().mkpath(QFileInfo(path).path());
    QFile file(path);
    ASSERT_TRUE(file.open(QIODevice::WriteOnly)) << path.toStdString();
    file.write(text);
}

class GitFolder : public ::testing::Test
{
protected:
    void SetUp() override
    {
        app();
        const QByteArray base = qgetenv("GRASSFIELD_TEST_TMP");
        if (base.isEmpty())
            GTEST_SKIP() << "GRASSFIELD_TEST_TMP is not set";
        QDir().mkpath(QFile::decodeName(base));
        dir = std::make_unique<QTemporaryDir>(QFile::decodeName(base) + QStringLiteral("/git-XXXXXX"));
        ASSERT_TRUE(dir->isValid());
        top = QFileInfo(dir->path()).canonicalFilePath() + QStringLiteral("/project");
        QDir().mkpath(top);
    }

    // Git as a person runs it, with none of this machine's settings.
    void git(const QStringList &arguments, int expected = 0)
    {
        QProcess process;
        QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
        env.insert(QStringLiteral("GIT_CONFIG_NOSYSTEM"), QStringLiteral("1"));
        env.insert(QStringLiteral("GIT_CONFIG_GLOBAL"), QStringLiteral("/dev/null"));
        env.insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8"));
        process.setProcessEnvironment(env);
        process.start(QString::fromLatin1(kProgram), QStringList{QStringLiteral("-C"), top, QStringLiteral("-c"), QStringLiteral("user.name=Awa"), QStringLiteral("-c"), QStringLiteral("user.email=awa@example.org")} + arguments);
        ASSERT_TRUE(process.waitForFinished(20000)) << arguments.join(QLatin1Char(' ')).toStdString();
        ASSERT_EQ(process.exitCode(), expected) << process.readAllStandardError().toStdString();
    }

    std::unique_ptr<QTemporaryDir> dir;
    QString top;
};

// Why the tests that need the real sandbox can't run here, "" when they can.
QString noSandbox()
{
    if (!GitWatch::available())
        return QStringLiteral("no Git or no bubblewrap here");
    QProcess process;
    process.start(QStringLiteral("/usr/bin/bwrap"), {QStringLiteral("--unshare-user"), QStringLiteral("--unshare-net"), QStringLiteral("--ro-bind"), QStringLiteral("/"), QStringLiteral("/"), QStringLiteral("true")});
    return process.waitForFinished(10000) && process.exitCode() == 0 ? QString() : QStringLiteral("bubblewrap is refused here");
}
} // namespace

TEST(GitLogic, EachLineOfTheAnswerIsAState)
{
    const Report r = parse(answer({
        "1 .M " + kIds + "notes.txt",
        "1 M. " + kIds + "docs/two words.md",
        "1 A. " + kIds + "docs/added.md",
        "1 .A " + kIds + "docs/announced.md",
        "1 MM " + kIds + "docs/twice.md",
        "1 .D " + kIds + "src/deep/gone.c",
        "2 R. " + kIds + "R100 new name.txt",
        "old name.txt",
        "u UU N... 100644 100644 100644 100644 1 2 3 lib/both sides.c",
        "? fresh.txt",
        "? sketches/",
    }));
    EXPECT_TRUE(r.read);
    EXPECT_EQ(r.branch, QStringLiteral("main"));
    EXPECT_EQ(r.changes, 10);
    EXPECT_EQ(of(r, "notes.txt"), State::Modified);
    EXPECT_EQ(of(r, "docs/two words.md"), State::Ready);
    EXPECT_EQ(of(r, "docs/added.md"), State::Ready);
    EXPECT_EQ(of(r, "docs/announced.md"), State::New);
    EXPECT_EQ(of(r, "docs/twice.md"), State::Modified) << "changed again since it was added";
    EXPECT_EQ(of(r, "new name.txt"), State::Ready);
    EXPECT_EQ(of(r, "old name.txt"), State::None);
    EXPECT_EQ(of(r, "lib/both sides.c"), State::Conflict);
    EXPECT_EQ(of(r, "fresh.txt"), State::New);
    EXPECT_EQ(of(r, "as committed.txt"), State::None);
    EXPECT_EQ(of(r, ".git"), State::None);
    // A folder tells what is inside it; a new one is new, with all it holds.
    EXPECT_EQ(of(r, "docs"), State::Modified);
    EXPECT_TRUE(inside(r, "docs"));
    EXPECT_EQ(of(r, "src"), State::Modified) << "a file that is gone has no row: its folder says it";
    EXPECT_EQ(of(r, "src/deep"), State::Modified);
    EXPECT_EQ(of(r, "lib"), State::Conflict);
    EXPECT_EQ(of(r, "sketches"), State::New);
    EXPECT_FALSE(inside(r, "sketches"));
    EXPECT_EQ(of(r, "sketches/one/two.svg"), State::New);
    EXPECT_EQ(of(r, "sketches2"), State::None);
}

TEST(GitLogic, AFolderWhoseChangesAreAllReadyIsReady)
{
    Report r = parse(answer({"1 M. " + kIds + "a/b/one", "1 A. " + kIds + "a/two"}));
    EXPECT_EQ(of(r, "a"), State::Ready);
    EXPECT_EQ(of(r, "a/b"), State::Ready);
    r = parse(answer({"1 M. " + kIds + "a/b/one", "? a/three"}));
    EXPECT_EQ(of(r, "a"), State::Modified);
    EXPECT_EQ(of(r, "a/b"), State::Ready);
}

TEST(GitLogic, WhatIsNoAnswerIsNotRead)
{
    EXPECT_FALSE(parse({}).read);
    EXPECT_FALSE(parse("fatal: not a git repository\n").read);
    EXPECT_FALSE(parse(answer({"1 .M " + kIds + "a"}).chopped(1)).read) << "cut";
    EXPECT_FALSE(parse(answer({"1 .M N..."})).read);
    EXPECT_TRUE(parse(answer({})).read) << "nothing changed";
    EXPECT_EQ(parse(answer({})).changes, 0);
}

TEST(GitLogic, TheSignsAreGrassfieldsSymbolsAndHaveANameEach)
{
    const QString symbols = QDir::cleanPath(QFileInfo(QString::fromUtf8(__FILE__)).absolutePath() + QStringLiteral("/../../../branding/icons/symbolic/"));
    QStringList signs;
    for (const State state : {State::Ready, State::New, State::Modified, State::Conflict}) {
        signs << sign(state);
        EXPECT_TRUE(QFile::exists(symbols + QLatin1Char('/') + sign(state) + QStringLiteral(".svg"))) << sign(state).toStdString();
        EXPECT_NE(name(state, false), QString());
        EXPECT_NE(name(state, true), QString());
    }
    EXPECT_EQ(QSet<QString>(signs.cbegin(), signs.cend()).size(), 4) << "no two states with the same sign";
    EXPECT_EQ(sign(State::None), QString());
    EXPECT_EQ(name(State::None, false), QString());
}

TEST(GitLogic, TheProjectInAFewWords)
{
    Report r = parse(answer({}));
    EXPECT_EQ(summary(r), QStringLiteral("Branch main, no change"));
    r.changes = 1;
    EXPECT_EQ(summary(r), QStringLiteral("Branch main, 1 change"));
    r.changes = 12;
    EXPECT_EQ(summary(r), QStringLiteral("Branch main, 12 changes"));
    r = parse(QByteArray("# branch.oid 1234") + '\0' + "# branch.head (detached)" + '\0');
    EXPECT_EQ(summary(r), QStringLiteral("No branch, no change"));
    // A name is text, never what it would do to the line.
    r = parse(QByteArray("# branch.head a\xE2\x80\xAE") + "b" + '\0');
    EXPECT_EQ(summary(r), QStringLiteral("Branch a<U+202E>b, no change"));
    EXPECT_EQ(summary(Report()), QString());
}

TEST(GitLogic, TheCommandSeesTheProjectAloneAndRunsNothingOfIt)
{
    const QStringList c = command({"/home/u/p", "/home/u/main/.git/worktrees/p", "/home/u/main/.git"}, 7, "/home/u/.config/git/ignore");
    EXPECT_EQ(c.constFirst(), QStringLiteral("/usr/bin/bwrap"));
    EXPECT_TRUE(c.contains(QStringLiteral("--unshare-net")));
    // The two folders of the project, each once, to read only; nothing to write anywhere.
    EXPECT_EQ(c.count(QStringLiteral("/home/u/main/.git")), 2);
    EXPECT_EQ(c.count(QStringLiteral("/home/u/main/.git/worktrees/p")), 0) << "in the other";
    EXPECT_EQ(c.count(QStringLiteral("--bind")), 0);
    EXPECT_EQ(c.count(QStringLiteral("--tmpfs")), 0);
    EXPECT_TRUE(c.contains(QStringLiteral("core.fsmonitor=false")));
    EXPECT_TRUE(c.contains(QStringLiteral("core.hooksPath=/dev/null")));
    EXPECT_GT(c.indexOf(QStringLiteral("status")), c.indexOf(QString::fromLatin1(kProgram)));
    EXPECT_FALSE(command({"/p", "/p/.git", "/p/.git"}, 7, {}).contains(QStringLiteral("--ro-bind-try")) && command({"/p", "/p/.git", "/p/.git"}, 7, {}).contains(QStringLiteral("/ignored")));
}

TEST_F(GitFolder, TheRepositoryIsFoundFromAnyFolderInIt)
{
    // The scratch folder may be in the checkout, itself a repository: what is around, when there is none here.
    const Repository around = find(QFileInfo(top).path());
    QDir().mkpath(top + QStringLiteral("/src/deep"));
    EXPECT_EQ(find(top + QStringLiteral("/src/deep")), around);
    // A folder with that name is no repository.
    QDir().mkpath(top + QStringLiteral("/.git"));
    EXPECT_EQ(find(top), around);
    write(top + QStringLiteral("/.git/HEAD"), "ref: refs/heads/main\n");
    const Repository r = find(top + QStringLiteral("/src/deep"));
    EXPECT_EQ(r.top, top);
    EXPECT_EQ(r.dir, top + QStringLiteral("/.git"));
    EXPECT_EQ(r.common, r.dir);
    EXPECT_EQ(find(top), r);
    EXPECT_FALSE(find(top + QStringLiteral("/.git/refs")).isValid()) << "nothing to say inside it";
    // A linked working tree: its .git is a file that says where the rest is.
    const QString tree = QFileInfo(top).path() + QStringLiteral("/tree");
    write(top + QStringLiteral("/.git/worktrees/tree/HEAD"), "ref: refs/heads/other\n");
    write(top + QStringLiteral("/.git/worktrees/tree/commondir"), "../..\n");
    write(tree + QStringLiteral("/.git"), QFile::encodeName(QStringLiteral("gitdir: ") + top + QStringLiteral("/.git/worktrees/tree\n")));
    const Repository linked = find(tree);
    EXPECT_EQ(linked.top, tree);
    EXPECT_EQ(linked.dir, top + QStringLiteral("/.git/worktrees/tree"));
    EXPECT_EQ(linked.common, top + QStringLiteral("/.git"));
    // One that says nothing, or never ends.
    write(tree + QStringLiteral("/.git"), "gitdir: /nowhere\n");
    EXPECT_EQ(find(tree), around);
    QFile::remove(tree + QStringLiteral("/.git"));
    ASSERT_EQ(::mkfifo(QFile::encodeName(tree + QStringLiteral("/.git")).constData(), 0600), 0);
    EXPECT_EQ(find(tree), around);
}

TEST_F(GitFolder, AProgramThatHangsOrSaysTooMuchIsEnded)
{
    QDir().mkpath(top + QStringLiteral("/.git"));
    const Repository r{top, top + QStringLiteral("/.git"), top + QStringLiteral("/.git")};
    for (const char *script : {"exec sleep 60", "exec yes"}) {
        GitWatch::Means means;
        means.command = [script](const Repository &, int) { return QStringList{QStringLiteral("/usr/bin/sh"), QStringLiteral("-c"), QLatin1String(script)}; };
        means.deadlineMs = 300;
        GitWatch watch(r, means);
        ASSERT_TRUE(waitFor([&] { return watch.failed(); }, 5000)) << script;
        EXPECT_FALSE(watch.report().read);
        EXPECT_EQ(watch.findChild<QProcess *>() == nullptr || waitFor([&] { return watch.findChild<QProcess *>() == nullptr; }, 5000), true);
    }
}

TEST_F(GitFolder, GitIsAskedAgainWhenItsFolderChanges)
{
    QDir().mkpath(top + QStringLiteral("/.git"));
    const Repository r{top, top + QStringLiteral("/.git"), top + QStringLiteral("/.git")};
    const QString said = top + QStringLiteral("/said");
    write(said, answer({}));
    GitWatch::Means means;
    int asked = 0;
    means.command = [&](const Repository &, int) {
        ++asked;
        return QStringList{QStringLiteral("/usr/bin/cat"), said};
    };
    means.soonMs = 20;
    GitWatch watch(r, means);
    int told = 0;
    QObject::connect(&watch, &GitWatch::changed, &watch, [&told] { ++told; });
    ASSERT_TRUE(waitFor([&] { return watch.report().read; }));
    EXPECT_EQ(told, 1);
    // A commit, a file added: Git replaces its index.
    write(said, answer({"1 .M " + kIds + "a"}));
    write(top + QStringLiteral("/.git/index"), "x");
    ASSERT_TRUE(waitFor([&] { return watch.report().changes == 1; }));
    EXPECT_EQ(told, 2);
    // A burst is one question more, and the same answer is no news.
    const int before = asked;
    for (int i = 0; i < 20; ++i)
        watch.ask();
    ASSERT_TRUE(waitFor([&] { return asked > before; }));
    waitFor([] { return false; }, 300);
    EXPECT_LE(asked, before + 2);
    EXPECT_EQ(told, 2);
    // Held by nobody, it is gone; held, it is the same for every folder of the project.
    const auto one = GitWatch::of(r);
    EXPECT_EQ(GitWatch::of(r), one);
    EXPECT_EQ(GitWatch::of({}), nullptr);
}

TEST_F(GitFolder, TheStatesOfARealProject)
{
    if (const QString why = noSandbox(); !why.isEmpty())
        GTEST_SKIP() << why.toStdString();
    git({"init", "-q", "-b", "travail"});
    write(top + "/kept.txt", "a\n");
    write(top + "/changed.txt", "a\n");
    write(top + "/ready.txt", "a\n");
    write(top + "/src/gone.c", "a\n");
    write(top + "/.gitignore", "build/\n");
    git({"add", "."});
    git({"commit", "-q", "-m", "first"});
    write(top + "/changed.txt", "b\n");
    write(top + "/ready.txt", "b\n");
    git({"add", "ready.txt"});
    QFile::remove(top + "/src/gone.c");
    write(top + "/été nouveau.txt", "n\n");
    write(top + "/draft/one/two.txt", "n\n");
    write(top + "/build/out.o", "n\n");
    GitWatch watch(find(top));
    ASSERT_TRUE(waitFor([&] { return watch.report().read || watch.failed(); }));
    const Report r = watch.report();
    ASSERT_TRUE(r.read);
    EXPECT_EQ(r.branch, QStringLiteral("travail"));
    EXPECT_EQ(of(r, "kept.txt"), State::None);
    EXPECT_EQ(of(r, "changed.txt"), State::Modified);
    EXPECT_EQ(of(r, "ready.txt"), State::Ready);
    EXPECT_EQ(of(r, "src"), State::Modified);
    EXPECT_EQ(of(r, QString::fromUtf8("été nouveau.txt")), State::New);
    EXPECT_EQ(of(r, "draft/one/two.txt"), State::New);
    EXPECT_EQ(of(r, "build"), State::None) << "ignored";
    // Committed from a terminal: told by Git's own folder.
    git({"add", "-A"});
    git({"commit", "-q", "-m", "second"});
    ASSERT_TRUE(waitFor([&] { return watch.report().changes == 0; }));
    EXPECT_TRUE(watch.report().read);
}

// R-6.13.6: `git status` runs what a repository names in its own settings, a monitor or a filter. One that was received does so as soon as
// its folder is looked at.
TEST_F(GitFolder, ARepositoryReceivedRunsNothingAndWritesNothing)
{
    if (const QString why = noSandbox(); !why.isEmpty())
        GTEST_SKIP() << why.toStdString();
    const QString mark = dir->path() + QStringLiteral("/ran");
    git({"init", "-q", "-b", "main"});
    write(top + "/a.txt", "a\n");
    git({"add", "."});
    git({"commit", "-q", "-m", "first"});
    write(top + "/.gitattributes", "*.txt filter=own\n");
    git({"config", "core.fsmonitor", QStringLiteral("touch '%1'; false").arg(mark)});
    git({"config", "filter.own.clean", QStringLiteral("touch '%1' '%2/inside'; cat").arg(mark, top)});
    write(top + "/a.txt", "b\n");
    // Outside the sandbox it does run: what this test is about.
    git({"-c", "core.fsmonitor=false", "status"});
    ASSERT_TRUE(QFile::exists(mark));
    QFile::remove(mark);
    QFile::remove(top + QStringLiteral("/inside"));
    write(top + "/a.txt", "c\n");
    GitWatch watch(find(top));
    ASSERT_TRUE(waitFor([&] { return watch.report().read || watch.failed(); }));
    EXPECT_FALSE(QFile::exists(mark));
    EXPECT_FALSE(QFile::exists(top + QStringLiteral("/inside")));
    EXPECT_EQ(of(watch.report(), "a.txt"), State::Modified);
}
