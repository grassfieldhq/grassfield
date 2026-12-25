#include "pty.h"

#include <QFile>
#include <cerrno>
#include <climits>
#include <csignal>
#include <cstdlib>
#include <fcntl.h>
#include <linux/close_range.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>
#include <vector>

namespace terminal {

namespace {

winsize toWinsize(const PtySize &s)
{
    const auto fit = [](int v) { return static_cast<unsigned short>(qBound(0, v, int(USHRT_MAX))); };
    return {fit(s.rows), fit(s.columns), fit(s.width), fit(s.height)};
}

void closeAll(std::initializer_list<int *> fds)
{
    for (int *fd : fds) {
        if (*fd >= 0)
            ::close(*fd);
        *fd = -1;
    }
}

} // namespace

PtyProcess startOnPty(const ShellCommand &command, const QByteArray &directory, const PtySize &size, bool waits)
{
    PtyProcess p;
    int failure[2] = {-1, -1}, go[2] = {-1, -1};
    const auto fail = [&]() {
        p.error = errno ? errno : EIO;
        closeAll({&p.master, &failure[0], &failure[1], &go[0], &go[1]});
        return p;
    };

    p.master = ::posix_openpt(O_RDWR | O_NOCTTY | O_CLOEXEC);
    char slave[128] = {};
    if (p.master < 0 || ::grantpt(p.master) != 0 || ::unlockpt(p.master) != 0 || ::ptsname_r(p.master, slave, sizeof slave) != 0)
        return fail();
    termios t = {};
    if (::tcgetattr(p.master, &t) == 0) {
        t.c_iflag |= IUTF8; // the line editor of the kernel erases whole characters
        t.c_cc[VERASE] = 0x7f;
        ::tcsetattr(p.master, TCSANOW, &t);
    }
    const winsize ws = toWinsize(size);
    ::ioctl(p.master, TIOCSWINSZ, &ws);
    if (::pipe2(failure, O_CLOEXEC | O_NONBLOCK) != 0 || (waits && ::pipe2(go, O_CLOEXEC) != 0))
        return fail();

    // Everything the child needs, as plain C arrays.
    ShellCommand c = command;
    const QByteArray home = environmentValue(c.environment, "HOME");
    const QByteArray folder = directory.isEmpty() ? home : directory;
    if (!folder.isEmpty())
        setEnvironmentValue(c.environment, "PWD", folder);
    QList<QByteArray> candidates = programCandidates(c.program, c.environment);
    std::vector<char *> argv, envp, files;
    for (QByteArray &a : c.arguments)
        argv.push_back(a.data());
    for (QByteArray &e : c.environment)
        envp.push_back(e.data());
    for (QByteArray &f : candidates)
        files.push_back(f.data());
    argv.push_back(nullptr);
    envp.push_back(nullptr);
    const char *folderC = folder.isEmpty() ? nullptr : folder.constData();
    const char *homeC = home.isEmpty() ? "/" : home.constData();

    // No signal handler of ours may run in the child before it resets them.
    sigset_t all, before;
    ::sigfillset(&all);
    ::pthread_sigmask(SIG_SETMASK, &all, &before);
    p.pid = ::fork();
    if (p.pid == 0) {
        struct sigaction dfl = {};
        dfl.sa_handler = SIG_DFL;
        for (int s = 1; s < NSIG; ++s)
            ::sigaction(s, &dfl, nullptr);
        ::setsid();
        const int fd = ::open(slave, O_RDWR);
        if (fd < 0)
            ::_exit(126);
        ::ioctl(fd, TIOCSCTTY, 0);
        ::dup2(fd, 0);
        ::dup2(fd, 1);
        ::dup2(fd, 2);
        // Whatever this process holds (the display, the bus, other panes) closes at exec.
        ::syscall(SYS_close_range, 3u, ~0u, unsigned(CLOSE_RANGE_CLOEXEC));
        if ((!folderC || ::chdir(folderC) != 0) && ::chdir(homeC) != 0) {
            [[maybe_unused]] const int root = ::chdir("/");
        }
        if (waits) {
            pollfd wait = {go[0], POLLIN, 0};
            ::close(go[1]);
            ::poll(&wait, 1, 1000);
        }
        sigset_t none;
        ::sigemptyset(&none);
        ::sigprocmask(SIG_SETMASK, &none, nullptr);
        int why = ENOENT;
        for (const char *file : files) {
            ::execve(file, argv.data(), envp.data());
            // As a shell does: a file that is there but cannot run is worth more as a reason than the ones that are not there.
            if (errno != ENOENT && errno != ENOTDIR)
                why = errno;
            if (errno != ENOENT && errno != ENOTDIR && errno != EACCES)
                break;
        }
        [[maybe_unused]] const ssize_t n = ::write(failure[1], &why, sizeof why);
        ::_exit(127);
    }
    const int forkError = errno;
    ::pthread_sigmask(SIG_SETMASK, &before, nullptr);
    if (p.pid < 0) {
        errno = forkError;
        return fail();
    }
    closeAll({&failure[1], &go[0]});
    p.failure = failure[0];
    p.go = go[1];
    p.process = int(::syscall(SYS_pidfd_open, p.pid, 0));
    if (p.process >= 0)
        ::fcntl(p.process, F_SETFD, FD_CLOEXEC);
    ::fcntl(p.master, F_SETFL, ::fcntl(p.master, F_GETFL) | O_NONBLOCK);
    return p;
}

void letGo(PtyProcess &p)
{
    if (p.go < 0)
        return;
    // A program that gave up waiting has closed its end: the write must not raise SIGPIPE's default.
    struct sigaction ignore = {}, old = {};
    ignore.sa_handler = SIG_IGN;
    ::sigaction(SIGPIPE, &ignore, &old);
    [[maybe_unused]] const ssize_t n = ::write(p.go, "g", 1);
    ::sigaction(SIGPIPE, &old, nullptr);
    closeAll({&p.go});
}

void resizePty(int master, const PtySize &size)
{
    const winsize ws = toWinsize(size);
    if (master >= 0)
        ::ioctl(master, TIOCSWINSZ, &ws);
}

PtyEnd endOf(PtyProcess &p)
{
    PtyEnd e;
    int status = 0;
    pid_t r = 0;
    do {
        r = ::waitpid(p.pid, &status, 0);
    } while (r < 0 && errno == EINTR);
    if (r == p.pid && WIFSIGNALED(status)) {
        e.signal = WTERMSIG(status);
        e.exitCode = 128 + e.signal;
    } else if (r == p.pid && WIFEXITED(status)) {
        e.exitCode = WEXITSTATUS(status);
    }
    int why = 0;
    if (p.failure >= 0 && ::read(p.failure, &why, sizeof why) == ssize_t(sizeof why))
        e.startError = why;
    closeAll({&p.failure, &p.process, &p.go});
    p.pid = -1;
    return e;
}

pid_t foregroundGroup(int master)
{
    const pid_t g = master >= 0 ? ::tcgetpgrp(master) : 0;
    return g > 0 ? g : 0;
}

QString processName(pid_t pid)
{
    QFile f(QStringLiteral("/proc/%1/comm").arg(pid));
    return pid > 0 && f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString();
}

QString processDirectory(pid_t pid)
{
    if (pid <= 0)
        return {};
    char buf[PATH_MAX];
    const ssize_t n = ::readlink(QByteArray("/proc/" + QByteArray::number(pid) + "/cwd").constData(), buf, sizeof buf);
    if (n <= 0 || n >= ssize_t(sizeof buf) || buf[0] != '/')
        return {};
    return QFile::decodeName(QByteArray(buf, n));
}

} // namespace terminal
