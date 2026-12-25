// Programs on a pseudo-terminal (docs/specs/terminal.md, "The program in the pane"), with real processes.
#include "print.h"
#include "pty.h"

#include <QDir>
#include <QElapsedTimer>
#include <QTemporaryDir>
#include <cerrno>
#include <csignal>
#include <fcntl.h>
#include <poll.h>
#include <unistd.h>

#include <gtest/gtest.h>

using namespace terminal;

namespace {

ShellCommand command(const QList<QByteArray> &arguments)
{
    ShellCommand c;
    c.arguments = arguments;
    c.program = arguments.constFirst();
    c.environment = processEnvironment();
    return c;
}

// Everything the program prints until it ends (10 s at most).
QByteArray readAll(PtyProcess &p, PtyEnd *end)
{
    QByteArray out;
    QElapsedTimer t;
    t.start();
    bool over = false;
    while (t.elapsed() < 10000) {
        pollfd f[2] = {{p.master, POLLIN, 0}, {p.process, POLLIN, 0}};
        ::poll(f, 2, 100);
        char buffer[4096];
        ssize_t n = 0;
        while ((n = ::read(p.master, buffer, sizeof buffer)) > 0)
            out.append(buffer, n);
        if (over)
            break;
        over = f[1].revents != 0;
    }
    *end = endOf(p);
    ::close(p.master);
    return out;
}

} // namespace

TEST(Pty, TheProgramHasATerminalOfItsOwn)
{
    PtySize size;
    size.columns = 91;
    size.rows = 17;
    PtyProcess p = startOnPty(command({"sh", "-c", "tty; stty size; test -t 0 -a -t 1 -a -t 2 && echo three; ps -o pgid=,sid=,tpgid= -p $$ | tr -s ' '; echo $$"}), "/tmp", size, false);
    ASSERT_TRUE(p.started());
    PtyEnd end;
    const QByteArray out = readAll(p, &end);
    EXPECT_TRUE(out.contains("/dev/pts/")) << out.constData();
    EXPECT_TRUE(out.contains("17 91")) << out.constData();
    EXPECT_TRUE(out.contains("three")) << out.constData();
    EXPECT_EQ(end.exitCode, 0);
    EXPECT_EQ(end.startError, 0);
}

TEST(Pty, NothingOfOursLeaksIntoIt)
{
    const int secret = ::open("/dev/null", O_RDONLY); // no close-on-exec on purpose
    ASSERT_GE(secret, 0);
    struct sigaction ignore = {}, old = {};
    ignore.sa_handler = SIG_IGN;
    ::sigaction(SIGUSR1, &ignore, &old);
    PtyProcess p = startOnPty(command({"sh", "-c", "ls /proc/self/fd | wc -l; grep SigIgn /proc/self/status; grep SigBlk /proc/self/status"}), "/tmp", PtySize(), false);
    ::sigaction(SIGUSR1, &old, nullptr);
    ::close(secret);
    ASSERT_TRUE(p.started());
    PtyEnd end;
    const QByteArray out = readAll(p, &end);
    EXPECT_TRUE(out.startsWith("4")) << out.constData(); // 0, 1, 2 and the one ls reads the folder with
    EXPECT_TRUE(out.contains("SigIgn:\t0000000000000000")) << out.constData();
    EXPECT_TRUE(out.contains("SigBlk:\t0000000000000000")) << out.constData();
}

TEST(Pty, ItStartsInTheFolderOrAtHome)
{
    QTemporaryDir there;
    PtyEnd end;
    PtyProcess p = startOnPty(command({"pwd"}), there.path().toLocal8Bit(), PtySize(), false);
    EXPECT_TRUE(readAll(p, &end).startsWith(QDir(there.path()).canonicalPath().toLocal8Bit()));
    p = startOnPty(command({"pwd"}), "/no/such/folder", PtySize(), false);
    EXPECT_TRUE(readAll(p, &end).startsWith(QDir(QDir::homePath()).canonicalPath().toLocal8Bit()));
}

TEST(Pty, ItsEndIsTold)
{
    PtyEnd end;
    PtyProcess p = startOnPty(command({"sh", "-c", "exit 3"}), "/", PtySize(), false);
    readAll(p, &end);
    EXPECT_EQ(end.exitCode, 3);
    EXPECT_EQ(end.signal, 0);
    p = startOnPty(command({"sh", "-c", "kill -SEGV $$"}), "/", PtySize(), false);
    readAll(p, &end);
    EXPECT_EQ(end.signal, SIGSEGV);
    EXPECT_EQ(end.exitCode, 128 + SIGSEGV);
}

TEST(Pty, WhatCannotRunSaysWhy)
{
    PtyEnd end;
    PtyProcess p = startOnPty(command({"grassfield-no-such-program"}), "/", PtySize(), false);
    ASSERT_TRUE(p.started());
    readAll(p, &end);
    EXPECT_EQ(end.startError, ENOENT);
    QTemporaryDir dir;
    const QByteArray plain = dir.path().toLocal8Bit() + "/plain";
    const int fd = ::open(plain.constData(), O_CREAT | O_WRONLY | O_CLOEXEC, 0644);
    ::close(fd);
    p = startOnPty(command({plain}), "/", PtySize(), false);
    readAll(p, &end);
    EXPECT_EQ(end.startError, EACCES);
}

TEST(Pty, AWaitingProgramStartsWhenLetGoOrAfterASecond)
{
    PtyEnd end;
    QElapsedTimer t;
    t.start();
    PtyProcess p = startOnPty(command({"true"}), "/", PtySize(), true);
    pollfd f = {p.process, POLLIN, 0};
    EXPECT_EQ(::poll(&f, 1, 150), 0) << "it did not wait";
    letGo(p);
    EXPECT_EQ(::poll(&f, 1, 5000), 1);
    readAll(p, &end);
    EXPECT_LT(t.elapsed(), 900);
    p = startOnPty(command({"true"}), "/", PtySize(), true);
    f.fd = p.process;
    EXPECT_EQ(::poll(&f, 1, 5000), 1) << "nobody let it go, and it never started";
    readAll(p, &end);
    EXPECT_EQ(end.exitCode, 0);
}

TEST(Pty, TheForegroundProgramIsNamed)
{
    PtyEnd end;
    PtyProcess p = startOnPty(command({"sh", "-ic", "sleep 5"}), "/tmp", PtySize(), false);
    ASSERT_TRUE(p.started());
    QString name;
    for (int i = 0; i < 100 && name != QLatin1String("sleep"); ++i) {
        ::usleep(20000);
        name = processName(foregroundGroup(p.master));
    }
    EXPECT_EQ(name, QStringLiteral("sleep"));
    EXPECT_EQ(processDirectory(p.pid), QDir(QStringLiteral("/tmp")).canonicalPath());
    ::kill(-foregroundGroup(p.master), SIGKILL);
    ::kill(p.pid, SIGKILL);
    readAll(p, &end);
    EXPECT_TRUE(processName(-1).isEmpty());
    EXPECT_EQ(foregroundGroup(-1), 0);
}
