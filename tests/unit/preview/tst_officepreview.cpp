// Unit tests for apps/preview/src/officesandbox.{h,cpp} and officepreview.{h,cpp} (gtest): how an office document is read (ADR-0085,
// R-6.13.6). The list of refused calls runs for real in a child; the whole sandbox too where bubblewrap and LibreOffice are there (skipped
// where they are not); the rest with a stand-in for the command.
#include "confine.h"
#include "officepreview.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QEventLoop>
#include <QFileInfo>
#include <QProcess>
#include <QTemporaryDir>

#include <cerrno>
#include <csignal>
#include <fcntl.h>
#include <linux/filter.h>
#include <linux/keyctl.h>
#include <linux/perf_event.h>
#include <linux/seccomp.h>
#include <pthread.h>
#include <sched.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/ptrace.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <unistd.h>

#include <gtest/gtest.h>

using namespace preview::office;

namespace
{
const QString kDocx = QStringLiteral("application/vnd.openxmlformats-officedocument.wordprocessingml.document");

struct Answer {
    int request = 0;
    QString pages;
    QString error;
    int count = 0;
};

class OfficePreviewTest : public testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(QCoreApplication::instance());
        ASSERT_TRUE(m_dir.isValid());
    }

    // A document by its first bytes: a real one starts so.
    static inline const QByteArray kZip = QByteArrayLiteral("PK\x03\x04");

    QString file(const QString &name, const QByteArray &bytes = kZip)
    {
        QFile f(m_dir.filePath(name));
        if (f.open(QIODevice::WriteOnly))
            f.write(bytes);
        return f.fileName();
    }

    static OfficePreview::Means means(const QString &script)
    {
        OfficePreview::Means m;
        m.command = [script](const Format &format, const Descriptors &fds) {
            return QStringList{QStringLiteral("/bin/sh"), QStringLiteral("-c"), script, QStringLiteral("office"), QString::number(fds.document), format.suffix};
        };
        m.settleMs = 0;
        return m;
    }

    static void listen(OfficePreview &office, Answer *answer)
    {
        QObject::connect(&office, &OfficePreview::done, &office, [answer](int request, const QString &pages, const QString &error) {
            *answer = {request, pages, error, answer->count + 1};
        });
    }

    static bool waitFor(const std::function<bool()> &done, int ms = 10000)
    {
        for (QDeadlineTimer until(ms); !done() && !until.hasExpired();)
            QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        return done();
    }

    static QByteArray bytesOf(const QString &path)
    {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    }

    QTemporaryDir m_dir;
};

QStringList options(const QStringList &command, const QString &option)
{
    QStringList out;
    for (qsizetype i = 0; i + 1 < command.size(); ++i) {
        if (command.at(i) == option)
            out.append(command.at(i + 1));
    }
    return out;
}
} // namespace

TEST_F(OfficePreviewTest, TheDocumentsOfTheThreeFamilies)
{
    ASSERT_TRUE(formatOf(kDocx));
    EXPECT_EQ(formatOf(kDocx)->suffix, QStringLiteral("docx"));
    EXPECT_EQ(formatOf(kDocx)->filter, QStringLiteral("writer_pdf_Export"));
    EXPECT_EQ(formatOf(QStringLiteral("application/vnd.ms-excel"))->filter, QStringLiteral("calc_pdf_Export"));
    EXPECT_EQ(formatOf(QStringLiteral("application/vnd.oasis.opendocument.presentation"))->filter, QStringLiteral("impress_pdf_Export"));
    // What Preview shows by itself, or not at all.
    for (const char *other : {"application/pdf", "text/plain", "text/html", "text/csv", "application/zip", "application/x-executable", ""})
        EXPECT_FALSE(formatOf(QString::fromLatin1(other))) << other;
}

// LibreOffice never chooses what reads a document from its content: it is what its name says, or it does not show.
TEST_F(OfficePreviewTest, ADocumentIsWhatItsNameSays)
{
    const QString doc = QStringLiteral("application/msword");
    const QByteArray compound = QByteArrayLiteral("\xD0\xCF\x11\xE0\xA1\xB1\x1A\xE1");
    EXPECT_EQ(formatOf(kDocx, kZip)->reader, QStringLiteral("MS Word 2007 XML"));
    EXPECT_FALSE(formatOf(kDocx, compound)) << "with a password";
    EXPECT_FALSE(formatOf(kDocx, "anything"));
    EXPECT_FALSE(formatOf(kDocx, {}));
    EXPECT_EQ(formatOf(doc, compound)->reader, QStringLiteral("MS Word 97"));
    EXPECT_EQ(formatOf(doc, "{\\rtf1\\an")->reader, QStringLiteral("Rich Text Format"));
    EXPECT_FALSE(formatOf(doc, "<html>")) << "a web page under the name of a document";
    EXPECT_FALSE(formatOf(QStringLiteral("application/vnd.ms-excel"), "{\\rtf1\\an"));
    EXPECT_EQ(formatOf(QStringLiteral("application/vnd.oasis.opendocument.text-flat-xml"), "<?xml ve")->suffix, QStringLiteral("fodt"));
    EXPECT_FALSE(formatOf(QStringLiteral("text/plain"), "hello"));
}

TEST_F(OfficePreviewTest, TheSandboxHidesEverythingButTheDocument)
{
    const QStringList c = command(*formatOf(kDocx), {11, 12, 13}, false, QStringLiteral("/home/someone/.local/share/fonts"), QStringLiteral("fr_FR.UTF-8"));
    EXPECT_EQ(c.constFirst(), QStringLiteral("/usr/bin/bwrap"));
    for (const char *needed : {"--unshare-user", "--unshare-net", "--unshare-pid", "--unshare-ipc", "--unshare-uts", "--unshare-cgroup", "--disable-userns", "--die-with-parent",
                               "--new-session", "--clearenv"})
        EXPECT_TRUE(c.contains(QLatin1String(needed))) << needed;
    // Never the forms that go on without what they ask.
    for (const char *weak : {"--unshare-all", "--share-net", "--unshare-user-try", "--unshare-cgroup-try", "--bind", "--dev-bind", "--bind-try", "--bind-fd"})
        EXPECT_FALSE(c.contains(QLatin1String(weak))) << weak;
    EXPECT_EQ(options(c, QStringLiteral("--cap-drop")), QStringList{QStringLiteral("ALL")});
    EXPECT_EQ(options(c, QStringLiteral("--seccomp")), QStringList{QStringLiteral("13")});
    EXPECT_EQ(options(c, QStringLiteral("--ro-bind-fd")), QStringList{QStringLiteral("11")});
    EXPECT_EQ(options(c, QStringLiteral("--file")), QStringList{QStringLiteral("12")});
    EXPECT_EQ(options(c, QStringLiteral("--tmpfs")), QStringList{QStringLiteral("/tmp")});
    EXPECT_EQ(options(c, QStringLiteral("--size")), QStringList{QString::number(kFolderBytes)});
    EXPECT_EQ(options(c, QStringLiteral("--remount-ro")), (QStringList{QStringLiteral("/dev"), QStringLiteral("/")}));
    // Of the user's files, the fonts alone; of the machine's, no configuration but the fonts' and LibreOffice's.
    EXPECT_EQ(options(c, QStringLiteral("--ro-bind")), QStringList{QStringLiteral("/usr")});
    EXPECT_EQ(options(c, QStringLiteral("--ro-bind-try")), (QStringList{QStringLiteral("/etc/ld.so.cache"), QStringLiteral("/etc/fonts"), QStringLiteral("/etc/libreoffice"),
                                                                       QStringLiteral("/var/cache/fontconfig"), QStringLiteral("/home/someone/.local/share/fonts")}));
    EXPECT_TRUE(c.contains(QStringLiteral("MS Word 2007 XML")));
    EXPECT_TRUE(c.contains(QStringLiteral("pdf:writer_pdf_Export:{\"PageRange\":{\"type\":\"string\",\"value\":\"1-50\"}}")));
    EXPECT_EQ(c.constLast(), QStringLiteral("/tmp/document.docx"));
}

TEST_F(OfficePreviewTest, AScopeBoundsTheWhole)
{
    const QStringList c = command(*formatOf(kDocx), {3, 4, 5}, true, {}, {});
    EXPECT_EQ(c.constFirst(), QStringLiteral("/usr/bin/systemd-run"));
    EXPECT_TRUE(c.contains(QStringLiteral("--scope")) && c.contains(QStringLiteral("--user")));
    EXPECT_TRUE(c.contains(QStringLiteral("--property=MemoryMax=%1").arg(kScopeMemoryBytes)));
    EXPECT_TRUE(c.contains(QStringLiteral("--property=MemorySwapMax=0")));
    EXPECT_TRUE(c.contains(QStringLiteral("--property=TasksMax=%1").arg(kScopeTasks)));
    EXPECT_EQ(c.at(c.indexOf(QStringLiteral("--")) + 1), QStringLiteral("/usr/bin/bwrap"));
    EXPECT_FALSE(c.contains(QString())) << "an argument without a word";
}

TEST_F(OfficePreviewTest, TheLanguageIsALocaleOrNothing)
{
    const auto language = [](const QString &value) {
        const QStringList c = command(*formatOf(kDocx), {3, 4, 5}, false, {}, value);
        return c.value(c.indexOf(QStringLiteral("LANG")) + 1);
    };
    EXPECT_EQ(language(QStringLiteral("fr_FR.UTF-8")), QStringLiteral("fr_FR.UTF-8"));
    EXPECT_EQ(language(QStringLiteral("ca_ES.UTF-8@valencia")), QStringLiteral("ca_ES.UTF-8@valencia"));
    for (const char *odd : {"", "../../tmp/x", "en US", "/tmp/x", "a\nb"})
        EXPECT_EQ(language(QString::fromLatin1(odd)), QStringLiteral("C.UTF-8")) << odd;
}

TEST_F(OfficePreviewTest, NothingInTheDocumentRuns)
{
    const QByteArray s = settings();
    for (const char *name : {"DisableMacrosExecution", "DisablePythonRuntime", "DisableActiveContent", "BlockUntrustedRefererLinks", "DisableOLEAutomation"})
        EXPECT_TRUE(s.contains(QByteArray("oor:name=\"") + name + "\" oor:op=\"fuse\"><value>true</value>")) << name;
    EXPECT_TRUE(s.contains("oor:name=\"MacroSecurityLevel\" oor:op=\"fuse\"><value>3</value>"));
    EXPECT_EQ(s.count("oor:name=\"Link\" oor:op=\"fuse\"><value>1</value>"), 2);
}

// The filter as the kernel takes it: a child installs it, then tries each kind of call. Bit n of its status: case n went wrong.
TEST_F(OfficePreviewTest, TheKernelRefusesWhatNoDocumentNeeds)
{
    const QByteArray list = grassfield::apps::confine::refusedCalls();
#if !defined(__x86_64__) && !defined(__aarch64__)
    EXPECT_TRUE(list.isEmpty());
    GTEST_SKIP() << "no list for this processor: no document is read";
#endif
    ASSERT_EQ(list.size() % qsizetype(sizeof(sock_filter)), 0);
    const pid_t child = ::fork();
    ASSERT_GE(child, 0);
    if (child == 0) {
        ::alarm(20);
        sock_fprog program{static_cast<unsigned short>(list.size() / qsizetype(sizeof(sock_filter))), const_cast<sock_filter *>(reinterpret_cast<const sock_filter *>(list.constData()))};
        if (::prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) != 0 || ::prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &program) != 0)
            ::_exit(100);
        const auto refused = [](long result) { return result == -1 && errno == EPERM; };
        int step = 0;
        const auto check = [&step](bool good) {
            ++step;
            if (!good)
                ::_exit(step);
        };
        check(refused(::syscall(SYS_ptrace, PTRACE_TRACEME, 0, 0, 0)));                                 // 1
        check(refused(::syscall(SYS_unshare, CLONE_NEWUSER)));                                          // 2
        check(refused(::syscall(SYS_clone, long(CLONE_NEWUSER | SIGCHLD), 0L, 0L, 0L, 0L)));            // 3
        check(::syscall(SYS_clone3, nullptr, 0) == -1 && errno == ENOSYS);                              // 4
        check(refused(::syscall(SYS_mount, nullptr, "/", nullptr, 0, nullptr)));                        // 5
        check(refused(::syscall(SYS_keyctl, KEYCTL_GET_KEYRING_ID, KEY_SPEC_SESSION_KEYRING, 0, 0, 0))); // 6
        check(refused(::syscall(SYS_bpf, 0, nullptr, 0)));                                              // 7
        check(refused(::syscall(SYS_perf_event_open, nullptr, 0, -1, -1, 0)));                          // 8
        check(refused(::syscall(SYS_userfaultfd, 0)));                                                  // 9
        check(refused(::syscall(SYS_io_uring_setup, 1, nullptr)));                                      // 10
        check(refused(::socket(AF_INET, SOCK_STREAM, 0)));                                              // 11
        check(refused(::socket(AF_NETLINK, SOCK_RAW, 0)));                                              // 12
        check(refused(::ioctl(0, TIOCSTI, "x")));                                                       // 13
        check(refused(::ioctl(0, TIOCLINUX, "x")));                                                     // 14
        // What a program needs still answers: a local socket, a process, a thread, memory, another ioctl.
        check(::socket(AF_UNIX, SOCK_STREAM, 0) >= 0);                                                  // 15
        const pid_t other = ::fork();
        if (other == 0)
            ::_exit(7);
        int status = 0;
        check(other > 0 && ::waitpid(other, &status, 0) == other && WIFEXITED(status) && WEXITSTATUS(status) == 7); // 16
        pthread_t thread{};
        check(::pthread_create(&thread, nullptr, [](void *p) -> void * { return p; }, nullptr) == 0 && ::pthread_join(thread, nullptr) == 0); // 17
        check(::mmap(nullptr, 1 << 20, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0) != MAP_FAILED); // 18
        errno = 0;
        int waiting = 0;
        check(!refused(::ioctl(0, FIONREAD, &waiting)));                                                // 19
        ::_exit(0);
    }
    int status = 0;
    ASSERT_EQ(::waitpid(child, &status, 0), child);
    ASSERT_TRUE(WIFEXITED(status)) << "signal " << (WIFSIGNALED(status) ? WTERMSIG(status) : 0);
    if (WEXITSTATUS(status) == 100)
        GTEST_SKIP() << "this kernel takes no filter here";
    EXPECT_EQ(WEXITSTATUS(status), 0) << "the check of this number";
}

TEST_F(OfficePreviewTest, ThePagesComeFromTheDocumentsDescriptor)
{
    OfficePreview office(means(QStringLiteral("printf '%%PDF-1.7 %s ' \"$2\"; cat <&$1")));
    Answer answer;
    listen(office, &answer);
    const int request = office.request(file(QStringLiteral("lettre.docx"), kZip + "what it holds"));
    ASSERT_TRUE(waitFor([&answer] { return answer.count > 0; }));
    EXPECT_EQ(answer.request, request);
    EXPECT_EQ(answer.error, QString());
    EXPECT_EQ(bytesOf(answer.pages), "%PDF-1.7 docx " + kZip + "what it holds");
    // Nobody else reads them, and they go with the process that made them.
    EXPECT_EQ(QFileInfo(answer.pages).permissions() & (QFileDevice::ReadGroup | QFileDevice::ReadOther), QFileDevice::Permissions());
    EXPECT_EQ(QFileInfo(QFileInfo(answer.pages).path()).permissions() & (QFileDevice::ExeGroup | QFileDevice::ExeOther), QFileDevice::Permissions());
}

TEST_F(OfficePreviewTest, ItsPagesGoWithIt)
{
    Answer answer;
    {
        OfficePreview office(means(QStringLiteral("printf '%%PDF-1.7'")));
        listen(office, &answer);
        office.request(file(QStringLiteral("a.odt")));
        ASSERT_TRUE(waitFor([&answer] { return answer.count > 0; }));
        ASSERT_TRUE(QFileInfo::exists(answer.pages));
    }
    EXPECT_FALSE(QFileInfo::exists(answer.pages));
    EXPECT_FALSE(QFileInfo::exists(QFileInfo(answer.pages).path()));
}

TEST_F(OfficePreviewTest, TheWayBackMakesNothingAgain)
{
    OfficePreview office(means(QStringLiteral("printf '%%PDF-'; echo made >>'") + m_dir.filePath(QStringLiteral("log")) + QStringLiteral("'")));
    Answer answer;
    listen(office, &answer);
    const QString a = file(QStringLiteral("a.odt"));
    const QString b = file(QStringLiteral("b.odt"));
    for (const QString &path : {a, b, a}) {
        const int before = answer.count;
        office.request(path);
        ASSERT_TRUE(waitFor([&answer, before] { return answer.count > before; }));
        ASSERT_NE(answer.pages, QString());
    }
    EXPECT_EQ(bytesOf(m_dir.filePath(QStringLiteral("log"))).count("made"), 2);
    // Written since: read again.
    file(QStringLiteral("a.odt"), kZip + "longer");
    const int before = answer.count;
    office.request(a);
    ASSERT_TRUE(waitFor([&answer, before] { return answer.count > before; }));
    EXPECT_EQ(bytesOf(m_dir.filePath(QStringLiteral("log"))).count("made"), 3);
}

TEST_F(OfficePreviewTest, OnlyTheLastOneAskedAnswers)
{
    auto slow = means(QStringLiteral("printf '%%PDF-'"));
    slow.settleMs = 100;
    OfficePreview office(slow);
    Answer answer;
    listen(office, &answer);
    office.request(file(QStringLiteral("a.odt")));
    office.request(file(QStringLiteral("b.odt")));
    const int last = office.request(file(QStringLiteral("c.odt")));
    ASSERT_TRUE(waitFor([&answer] { return answer.count > 0; }));
    waitFor([] { return false; }, 300);
    EXPECT_EQ(answer.count, 1);
    EXPECT_EQ(answer.request, last);
}

TEST_F(OfficePreviewTest, ADocumentThatNeverEndsIsStopped)
{
    auto stuck = means(QStringLiteral("echo $$ >'") + m_dir.filePath(QStringLiteral("pid")) + QStringLiteral("'; exec sleep 60"));
    stuck.deadlineMs = 400;
    OfficePreview office(stuck);
    Answer answer;
    listen(office, &answer);
    office.request(file(QStringLiteral("a.odt")));
    ASSERT_TRUE(waitFor([&answer] { return answer.count > 0; }));
    EXPECT_EQ(answer.pages, QString());
    EXPECT_FALSE(answer.error.isEmpty());
    const pid_t pid = bytesOf(m_dir.filePath(QStringLiteral("pid"))).trimmed().toInt();
    ASSERT_GT(pid, 0);
    EXPECT_TRUE(waitFor([pid] { return ::kill(pid, 0) != 0; }));
}

TEST_F(OfficePreviewTest, MorePagesThanTheBoundAreNotKept)
{
    auto large = means(QStringLiteral("printf '%%PDF-'; head -c 300000 /dev/zero"));
    large.maxBytes = 100000;
    OfficePreview office(large);
    Answer answer;
    listen(office, &answer);
    office.request(file(QStringLiteral("a.odt")));
    ASSERT_TRUE(waitFor([&answer] { return answer.count > 0; }));
    EXPECT_EQ(answer.pages, QString());
    EXPECT_FALSE(answer.error.isEmpty());
}

TEST_F(OfficePreviewTest, WhatIsNotPagesIsSaid)
{
    // Another end than 0, something else than a PDF, nothing at all, a program that is not there.
    for (const char *script : {"printf '%%PDF-'; exit 1", "echo hello", "true", "exec /nowhere/at/all"}) {
        OfficePreview office(means(QString::fromLatin1(script)));
        Answer answer;
        listen(office, &answer);
        office.request(file(QStringLiteral("a.odt")));
        ASSERT_TRUE(waitFor([&answer] { return answer.count > 0; })) << script;
        EXPECT_EQ(answer.pages, QString()) << script;
        EXPECT_FALSE(answer.error.isEmpty()) << script;
        EXPECT_EQ(answer.count, 1) << script;
    }
    // A pipe that took the document's name since it was looked at: never waited for.
    const QString pipe = m_dir.filePath(QStringLiteral("p.odt"));
    ASSERT_EQ(::mkfifo(QFile::encodeName(pipe).constData(), 0600), 0);
    OfficePreview office(means(QStringLiteral("printf '%%PDF-'")));
    Answer answer;
    listen(office, &answer);
    office.request(pipe);
    ASSERT_TRUE(waitFor([&answer] { return answer.count > 0; }, 3000));
    EXPECT_EQ(answer.pages, QString());
}

// The program gets the descriptors meant for it and none of Preview's, and its bounds.
TEST_F(OfficePreviewTest, TheCommandInheritsNothingElse)
{
    const int leak = ::open("/dev/null", O_RDONLY); // no close-on-exec, as a library may leave one
    ASSERT_GE(leak, 0);
    OfficePreview office(means(QStringLiteral("printf '%%PDF-\\n'; for f in /proc/self/fd/*; do readlink $f; done; echo \"data $(ulimit -d) cpu $(ulimit -t) core $(ulimit -c)\"; cat /proc/self/oom_score_adj")));
    Answer answer;
    listen(office, &answer);
    office.request(file(QStringLiteral("a.odt")));
    ASSERT_TRUE(waitFor([&answer] { return answer.count > 0; }));
    const QByteArray said = bytesOf(answer.pages);
    EXPECT_TRUE(said.contains("/a.odt")) << said.constData();
    EXPECT_EQ(said.count("/dev/null"), 1) << "its standard input alone: " << said.constData();
    EXPECT_EQ(said.count("socket:"), 0) << said.constData();
    EXPECT_TRUE(said.contains("data 1048576 cpu 20 core 0")) << said.constData();
    EXPECT_TRUE(said.contains("\n1000")) << said.constData();
    ::close(leak);
}

namespace
{
// Why bubblewrap can't make a sandbox here; "" when it can.
QString noSandbox()
{
    if (!QFileInfo(QStringLiteral("/usr/bin/bwrap")).isExecutable())
        return QStringLiteral("no bubblewrap here");
    QProcess probe;
    probe.start(QStringLiteral("/usr/bin/bwrap"), {QStringLiteral("--unshare-user"), QStringLiteral("--unshare-net"), QStringLiteral("--unshare-pid"), QStringLiteral("--unshare-cgroup"),
                                                   QStringLiteral("--ro-bind"), QStringLiteral("/"), QStringLiteral("/"), QStringLiteral("--proc"), QStringLiteral("/proc"), QStringLiteral("/usr/bin/true")});
    return probe.waitForFinished() && probe.exitCode() == 0 ? QString() : QStringLiteral("the kernel refuses the namespaces here");
}
} // namespace

// The sandbox as it is given to LibreOffice, with a script that tries its walls in LibreOffice's place.
TEST_F(OfficePreviewTest, TheWallsHold)
{
    if (const QString why = noSandbox(); !why.isEmpty())
        GTEST_SKIP() << qPrintable(why);
    const QString secret = file(QStringLiteral("secret.txt"), "KEEPTHIS");
    qputenv("GF_TEST_SECRET", "KEEPTHIS");
    OfficePreview::Means probe;
    probe.command = [secret](const Format &format, const Descriptors &fds) {
        QStringList c = command(format, fds, false, {}, {});
        c[c.indexOf(QStringLiteral("-c")) + 1] = QStringLiteral("exec 2>&1; printf '%%PDF-\\n'; cat '%1' \"/proc/1/root%1\"; env; echo doc: $(cat \"$4\"); echo root: $(ls -A /); echo home: $(ls -A /tmp/home);"
            " for f in /x /usr/x /etc/x /dev/x /dev/shm/x \"$4\"; do (echo x >\"$f\") 2>/dev/null && echo WROTE $f; done;"
            " head -c 400M /dev/zero >/tmp/big; echo big: $(stat -c %s /tmp/big); echo net: $(tail -n +3 /proc/net/dev | cut -d: -f1);"
            " unshare -U true && echo NAMESPACE; unshare -n true && echo NAMESPACE; echo procs: $(ls -d /proc/[0-9]* | wc -l);"
            " grep -E '^(CapEff|CapBnd|NoNewPrivs|Seccomp):' /proc/self/status").arg(secret);
        return c;
    };
    probe.settleMs = 0;
    OfficePreview office(probe);
    Answer answer;
    listen(office, &answer);
    office.request(file(QStringLiteral("a.odt"), kZip + "what it holds"));
    ASSERT_TRUE(waitFor([&answer] { return answer.count > 0; }, 30000));
    qunsetenv("GF_TEST_SECRET");
    const QByteArray said = bytesOf(answer.pages);
    SCOPED_TRACE(said.constData());
    EXPECT_TRUE(said.contains("doc: " + kZip + "what it holds"));
    EXPECT_FALSE(said.contains("KEEPTHIS")) << "a file, or a variable, of the user's";
    EXPECT_FALSE(said.contains("WROTE"));
    EXPECT_FALSE(said.contains("NAMESPACE"));
    EXPECT_TRUE(said.contains("root: bin dev etc lib lib64 proc tmp usr var\n"));
    EXPECT_TRUE(said.contains("home: \n") || said.contains("home:\n"));
    EXPECT_TRUE(said.contains("net: lo\n"));
    const qsizetype at = said.indexOf("big: ") + 5;
    EXPECT_GT(said.mid(at, said.indexOf('\n', at) - at).toLongLong(), 0);
    EXPECT_LE(said.mid(at, said.indexOf('\n', at) - at).toLongLong(), kFolderBytes);
    EXPECT_TRUE(said.contains("CapEff:\t0000000000000000") && said.contains("CapBnd:\t0000000000000000"));
    EXPECT_TRUE(said.contains("NoNewPrivs:\t1") && said.contains("Seccomp:\t2"));
}

TEST_F(OfficePreviewTest, LibreOfficeMakesThePages)
{
    if (!QFileInfo(QStringLiteral("/usr/bin/soffice")).isExecutable())
        GTEST_SKIP() << "no LibreOffice here";
    if (const QString why = noSandbox(); !why.isEmpty())
        GTEST_SKIP() << qPrintable(why);
    OfficePreview::Means real;
    real.command = [](const Format &format, const Descriptors &fds) { return command(format, fds, false, {}, QStringLiteral("en_US.UTF-8")); };
    real.settleMs = 0;
    OfficePreview office(real);
    Answer answer;
    listen(office, &answer);
    office.request(file(QStringLiteral("a.fodt"), "<?xml version=\"1.0\" encoding=\"UTF-8\"?><office:document xmlns:office=\"urn:oasis:names:tc:opendocument:xmlns:office:1.0\" "
        "xmlns:text=\"urn:oasis:names:tc:opendocument:xmlns:text:1.0\" office:version=\"1.3\" office:mimetype=\"application/vnd.oasis.opendocument.text\">"
        "<office:body><office:text><text:p>Bonjour</text:p></office:text></office:body></office:document>"));
    ASSERT_TRUE(waitFor([&answer] { return answer.count > 0; }, 40000));
    EXPECT_EQ(answer.error, QString());
    EXPECT_TRUE(bytesOf(answer.pages).startsWith("%PDF-"));
    // A document that is not one, and one that only starts as one.
    office.request(file(QStringLiteral("b.fodt"), "<?xml version=\"1.0\"?><office:document xmlns:office=\"urn:oasis:names:tc:opendocument:xmlns:office:1.0\" office:mimetype=\"application/vnd.oasis.opendocument.text\"><"));
    ASSERT_TRUE(waitFor([&answer] { return answer.count > 1; }, 40000));
    office.request(file(QStringLiteral("c.docx"), kZip + QByteArray(5000, 'x')));
    ASSERT_TRUE(waitFor([&answer] { return answer.count > 2; }, 40000));
    EXPECT_EQ(answer.pages, QString());
    EXPECT_FALSE(answer.error.isEmpty());
}
