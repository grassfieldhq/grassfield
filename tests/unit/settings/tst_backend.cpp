// Backend (apps/settings/src/backend.h): the glue between the pages and their processes (counter-review of PR #6). A request
// gets its own answer unless it opts in to reuse a command still running (Storage's counts); an action that may wait for a
// password runs one per tag. Nothing real runs: PATH holds only a scratch folder of fake commands, each of which records its
// starts, so omarchy-language, wpctl or any other tool of the machine cannot be reached; no test talks to a bus.
#include <gtest/gtest.h>

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QFileInfo>
#include <QMap>
#include <QTemporaryDir>
#include <QThread>
#include <QProcess>
#include <QStandardPaths>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QThreadPool>

#include <algorithm>
#include <cmath>
#include <memory>
#include <thread>

#include <csignal>
#include <fcntl.h>
#include <sys/file.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <unistd.h>

#include "backend.h"

namespace {

// One application object per process: tst_busjobs.cpp, in the same binary, may have made it first.
QCoreApplication &app()
{
    if (QCoreApplication *existing = QCoreApplication::instance())
        return *existing;
    static int argc = 1;
    static char name[] = "tst_backend";
    static char *argv[] = {name, nullptr};
    static QCoreApplication instance(argc, argv);
    return instance;
}

template<typename Predicate>
bool spinUntil(Predicate done, int ms = 5000)
{
    QElapsedTimer t;
    t.start();
    while (!done() && t.elapsed() < ms) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        QThread::msleep(2);
    }
    return done();
}

// What a Backend answered: finished signals per tag (with the last answer and reason), pendingActionsChanged signals,
// suppressed actions. Declared before the Backend, so it outlives it.
struct Answers {
    QMap<QString, int> finished;
    QMap<QString, bool> ok;
    QMap<QString, QString> output;
    QMap<QString, QString> reason;
    QStringList suppressed;
    int pendingChanges = 0;

    void listen(Backend &backend)
    {
        QObject::connect(&backend, &Backend::finished, [this](const QString &tag, bool good, const QString &out) {
            ++finished[tag];
            ok[tag] = good;
            output[tag] = out;
        });
        QObject::connect(&backend, &Backend::failed, [this](const QString &tag, const QString &why) { reason[tag] = why; });
        QObject::connect(&backend, &Backend::pendingActionsChanged, [this] { ++pendingChanges; });
        QObject::connect(&backend, &Backend::suppressed, [this](const QString &what) { suppressed << what; });
    }
};

// Variables a test sets, put back as they were when it ends.
class EnvGuard
{
public:
    explicit EnvGuard(std::initializer_list<const char *> names)
    {
        for (const char *n : names)
            m_saved.append({n, qEnvironmentVariableIsSet(n), qgetenv(n)});
    }
    ~EnvGuard()
    {
        for (const Saved &s : std::as_const(m_saved)) {
            if (s.set)
                qputenv(s.name, s.value);
            else
                qunsetenv(s.name);
        }
    }

private:
    struct Saved {
        const char *name;
        bool set;
        QByteArray value;
    };
    QList<Saved> m_saved;
};

} // namespace

// A real (not dev) session, whose PATH is a scratch folder of fake commands; both restored afterwards.
class BackendTest : public ::testing::Test
{
protected:
    void SetUp() override
    {
        app();
        ASSERT_TRUE(m_dir.isValid());
        m_path = qgetenv("PATH");
        m_hadDev = qEnvironmentVariableIsSet("GRASSFIELD_DEV");
        m_dev = qgetenv("GRASSFIELD_DEV");
        // Only the scratch folder: the machine's own tools are never found, whatever the Backend is asked to run.
        qputenv("PATH", QFile::encodeName(m_dir.path()));
        qunsetenv("GRASSFIELD_DEV"); // a dev session would suppress every action
        for (const char *tool : {"gf-fake-query", "omarchy-language", "wpctl"})
            writeTool(QString::fromLatin1(tool));
    }

    void TearDown() override
    {
        qputenv("PATH", m_path);
        if (m_hadDev)
            qputenv("GRASSFIELD_DEV", m_dev);
        else
            qunsetenv("GRASSFIELD_DEV");
    }

    // How many times the fake `tool` started.
    int runs(const QString &tool) const
    {
        QFile f(m_dir.filePath(tool + QStringLiteral(".runs")));
        return f.open(QIODevice::ReadOnly) ? f.readAll().count('\n') : 0;
    }

    // A fake command that records its arguments, then the values of QS_CONFIG_PATH and XDG_CACHE_HOME, one line per start
    // (`recorded`), and prints `answer`.
    void writeRecorder(const QString &tool, const QByteArray &answer)
    {
        QFile f(m_dir.filePath(tool));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write("#!/bin/sh\necho \"$*|${QS_CONFIG_PATH-unset}|${XDG_CACHE_HOME-unset}\" >> '" + QFile::encodeName(m_dir.filePath(tool + QStringLiteral(".args")))
                + "'\nprintf '%s\\n' '" + answer + "'\n");
        f.close();
        ASSERT_TRUE(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
    }

    // A command that answers with the locale it runs in.
    void writeLocaleRecorder(const QString &tool)
    {
        QFile f(m_dir.filePath(tool));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write("#!/bin/sh\nprintf '%s\\n' \"$LC_ALL\"\n");
        f.close();
        ASSERT_TRUE(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
    }

    QStringList recorded(const QString &tool) const
    {
        QFile f(m_dir.filePath(tool + QStringLiteral(".args")));
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).split(QLatin1Char('\n'), Qt::SkipEmptyParts) : QStringList{};
    }

    QString scratch(const QString &name) const { return m_dir.filePath(name); }

private:
    // A fake command: records its start, answers after a moment (long enough for a second request to find it running).
    void writeTool(const QString &tool)
    {
        QFile f(m_dir.filePath(tool));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write("#!/bin/sh\necho run >> '" + QFile::encodeName(m_dir.filePath(tool + QStringLiteral(".runs"))) + "'\n/usr/bin/sleep 0.3\necho done\n");
        f.close();
        ASSERT_TRUE(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
    }

    QTemporaryDir m_dir;
    QByteArray m_path;
    QByteArray m_dev;
    bool m_hadDev = false;
};

// ---- writeText: all of the text, or the file as it was (stability audit 2026-12-30, ST-F10) ----

namespace {
// No file of this process grows past `bytes` while this lives: a write stops there, as on a disk that is full.
struct SmallFiles {
    explicit SmallFiles(rlim_t bytes)
    {
        ::getrlimit(RLIMIT_FSIZE, &was);
        handler = ::signal(SIGXFSZ, SIG_IGN);
        const rlimit small{bytes, was.rlim_max};
        ::setrlimit(RLIMIT_FSIZE, &small);
    }
    ~SmallFiles()
    {
        ::setrlimit(RLIMIT_FSIZE, &was);
        ::signal(SIGXFSZ, handler);
    }
    rlimit was{};
    void (*handler)(int) = SIG_DFL;
};
} // namespace

// Qt reports no error for a part of a text larger than its buffer (16 KiB), and QSaveFile::commit() then put the cut file in place of
// the whole one: grassfield.json, a list of shortcuts or a login item cut in the middle.
TEST_F(BackendTest, ATextTheDiskTakesOnlyAPartOfLeavesTheFileAsItWas)
{
    Backend backend;
    const QString path = scratch(QStringLiteral("settings/grassfield.json"));
    const auto read = [&path] {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray("(missing)");
    };
    ASSERT_EQ(backend.writeText(path, QStringLiteral("kept\n")), QString());
    const QString large(40000, QLatin1Char('a'));
    QString failure;
    {
        const SmallFiles limit(4096);
        failure = backend.writeText(path, large);
    }
    EXPECT_NE(failure, QString()) << "a text cut at 4096 bytes was reported as written";
    EXPECT_EQ(read(), QByteArray("kept\n")) << "the file was replaced by a part of the new text";
    // A text within Qt's buffer: its own check already refused it.
    {
        const SmallFiles limit(16);
        failure = backend.writeText(path, QString(2000, QLatin1Char('b')));
    }
    EXPECT_NE(failure, QString());
    EXPECT_EQ(read(), QByteArray("kept\n"));
    EXPECT_EQ(QDir(QFileInfo(path).path()).entryList(QDir::Files | QDir::Hidden), QStringList{QStringLiteral("grassfield.json")}) << "no part of it is left beside";
    // With room again the same text is written whole.
    EXPECT_EQ(backend.writeText(path, large), QString());
    EXPECT_EQ(read().size(), 40000);
}

// ---- replaceText: only onto the file that was read (stability audit 2026-12-30, ST-F08) ----

// The shell writes grassfield.json too: a text made from a file that has changed since must not replace it (the shell's change
// would be lost); the caller reads again. The check and the replace are one step under the lock on the file's folder.
TEST_F(BackendTest, ATextMadeFromAFileThatChangedSinceIsNotWritten)
{
    Backend backend;
    const QString path = scratch(QStringLiteral("shared/grassfield.json"));
    const auto read = [&path] {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray("(missing)");
    };
    const QString stale = backend.staleText();
    ASSERT_FALSE(stale.isEmpty());
    // No file yet, and none was read: written (its folder is made).
    EXPECT_EQ(backend.replaceText(path, false, QString(), QStringLiteral("{\"version\":1}\n")), QString());
    EXPECT_EQ(read(), QByteArray("{\"version\":1}\n"));
    // The file is what was read: replaced.
    QVariantMap was = backend.readText(path);
    EXPECT_EQ(backend.replaceText(path, was.value(QStringLiteral("exists")).toBool(), was.value(QStringLiteral("text")).toString(), QStringLiteral("{\"version\":1,\"a\":1}\n")), QString());
    EXPECT_EQ(read(), QByteArray("{\"version\":1,\"a\":1}\n"));
    // The shell wrote meanwhile: nothing is written, and the answer says so.
    was = backend.readText(path);
    ASSERT_EQ(backend.writeText(path, QStringLiteral("{\"version\":1,\"a\":1,\"shell\":true}\n")), QString());
    EXPECT_EQ(backend.replaceText(path, true, was.value(QStringLiteral("text")).toString(), QStringLiteral("{\"version\":1,\"a\":2}\n")), stale);
    EXPECT_EQ(read(), QByteArray("{\"version\":1,\"a\":1,\"shell\":true}\n")) << "the other writer's change was replaced";
    // A file that appeared, and one that went, since the read.
    EXPECT_EQ(backend.replaceText(path, false, QString(), QStringLiteral("{}\n")), stale);
    ASSERT_TRUE(QFile::remove(path));
    EXPECT_EQ(backend.replaceText(path, true, QStringLiteral("{\"version\":1,\"a\":1,\"shell\":true}\n"), QStringLiteral("{}\n")), stale);
    EXPECT_EQ(read(), QByteArray("(missing)"));
    EXPECT_EQ(QDir(QFileInfo(path).path()).entryList(QDir::AllEntries | QDir::Hidden | QDir::NoDotAndDotDot), QStringList()) << "no lock file, no part of a text";
}

// The other writer holds the folder's lock while it looks at the file and renames: the replace waits for it, a moment at most.
TEST_F(BackendTest, AReplaceWaitsForTheLockOnTheFilesFolder)
{
    Backend backend;
    const QString path = scratch(QStringLiteral("locked/grassfield.json"));
    ASSERT_EQ(backend.writeText(path, QStringLiteral("one\n")), QString());
    // flock locks belong to the open file description: another descriptor of this process is another holder.
    const int holder = ::open(QFile::encodeName(QFileInfo(path).path()).constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    ASSERT_GE(holder, 0);
    ASSERT_EQ(::flock(holder, LOCK_EX | LOCK_NB), 0);
    std::thread other([holder] {
        QThread::msleep(300);
        ::close(holder);
    });
    QElapsedTimer waited;
    waited.start();
    const QString failure = backend.replaceText(path, true, QStringLiteral("one\n"), QStringLiteral("two\n"));
    const qint64 ms = waited.elapsed();
    other.join();
    EXPECT_EQ(failure, QString());
    EXPECT_GE(ms, 250) << "the replace did not wait for the lock";
    EXPECT_LT(ms, 1900) << "the replace waited past the lock's release";
    QFile f(path);
    ASSERT_TRUE(f.open(QIODevice::ReadOnly));
    EXPECT_EQ(f.readAll(), QByteArray("two\n"));
    // Through a link, the lock is on the folder of the file itself, as the shell takes it.
    const QString link = scratch(QStringLiteral("link.json"));
    ASSERT_TRUE(QFile::link(path, link));
    const int real = ::open(QFile::encodeName(QFileInfo(path).path()).constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    ASSERT_GE(real, 0);
    ASSERT_EQ(::flock(real, LOCK_EX | LOCK_NB), 0);
    std::thread again([real] {
        QThread::msleep(300);
        ::close(real);
    });
    waited.restart();
    EXPECT_EQ(backend.replaceText(link, true, QStringLiteral("two\n"), QStringLiteral("three\n")), QString());
    EXPECT_GE(waited.elapsed(), 250) << "the lock of the folder the link is in was taken, not the file's";
    again.join();
}

// ---- queries: one answer per request ----

// Keyboard Shortcuts…: main.cpp hands over the compositor's side (shortcutinhibitor.h); without it the field records all the same, and
// is told that the session's shortcuts do not wait.
TEST_F(BackendTest, ShortcutsWaitOnlyThroughTheHolder)
{
    Backend backend;
    EXPECT_FALSE(backend.holdShortcuts(true));
    QList<bool> asked;
    backend.setShortcutHolder([&asked](bool on) {
        asked.append(on);
        return on;
    });
    EXPECT_TRUE(backend.holdShortcuts(true));
    EXPECT_FALSE(backend.holdShortcuts(false));
    EXPECT_EQ(asked, (QList<bool>{true, false}));
}

// The regression of 0a336de: WallpaperPage counts one finished per thumbnail request (thumbBusy, two at a time). A click on a
// tile asks again for a thumbnail still in flight (it updates Recents); when that second request got no answer of its own, the
// count stayed one too high, and after two such clicks no thumbnail loaded until the page was opened again.
TEST_F(BackendTest, EveryRequestOfAThumbnailGetsItsOwnAnswer)
{
    const QString tag = QStringLiteral("wp.thumb:/pictures/a.jpg");
    const QStringList argv{QStringLiteral("gf-fake-query"), QStringLiteral("thumb"), QStringLiteral("--"), QStringLiteral("/pictures/a.jpg")};
    int busy = 0; // WallpaperPage.thumbBusy: up on each request, down (not below 0) on each answer
    Answers seen;
    Backend backend;
    seen.listen(backend);
    QObject::connect(&backend, &Backend::finished, [&busy, tag](const QString &t, bool, const QString &) {
        if (t == tag)
            busy = std::max(0, busy - 1);
    });
    ++busy;
    backend.query(argv, tag, 20000);
    ++busy;
    backend.query(argv, tag, 20000); // the same picture again while its thumbnail is the one in flight
    EXPECT_TRUE(spinUntil([&] { return busy == 0; })) << "the page waits for " << busy << " answer(s) that never come";
    spinUntil([] { return false; }, 200);
    EXPECT_EQ(seen.finished.value(tag), 2);
    EXPECT_EQ(busy, 0);
    EXPECT_EQ(runs(QStringLiteral("gf-fake-query")), 2);
}

// Storage shown again while its counts run (du and pacman -Qi, up to two minutes each) opts in: the command still running under
// the same tag is not started again, and its one answer reaches the new page, which counts one answer per count.
TEST_F(BackendTest, ASharedQueryStillRunningIsReused)
{
    const QString tag = QStringLiteral("storage.du");
    const QStringList argv{QStringLiteral("gf-fake-query"), QStringLiteral("-s"), QStringLiteral("/home/u/Documents")};
    Answers seen;
    Backend backend;
    seen.listen(backend);
    backend.query(argv, tag, 5000, true);
    backend.query(argv, tag, 5000, true); // the page shown again
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; }));
    spinUntil([] { return false; }, 200);
    EXPECT_EQ(seen.finished.value(tag), 1);
    EXPECT_EQ(runs(QStringLiteral("gf-fake-query")), 1);

    // Once it answered, the same query runs again; another command under a running tag is not that command: it runs too.
    backend.query(argv, tag, 5000, true);
    backend.query({QStringLiteral("gf-fake-query"), QStringLiteral("-s"), QStringLiteral("/home/u/Music")}, tag, 5000, true);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 3; }));
    spinUntil([] { return false; }, 200);
    EXPECT_EQ(seen.finished.value(tag), 3);
    EXPECT_EQ(runs(QStringLiteral("gf-fake-query")), 3);
}

// About's lspci and pacman -Q (AboutFacts.qml, AboutPage.qml) are read-only queries (the re-review of c6cf328): held to
// systemguard.h's allow-list in a real session too, where query() alone runs whatever a page asks for, as run() did.
TEST_F(BackendTest, AReadOnlyQueryTakesOnlyTheAllowListInARealSession)
{
    writeRecorder(QStringLiteral("lspci"), "00:02.0 VGA compatible controller: Intel Corporation Device");
    Answers seen;
    Backend backend;
    seen.listen(backend);
    backend.readOnlyQuery({QStringLiteral("gf-fake-query")}, QStringLiteral("stray"));
    EXPECT_EQ(seen.finished.value(QStringLiteral("stray")), 1); // refused at once
    EXPECT_FALSE(seen.ok.value(QStringLiteral("stray")));
    backend.readOnlyQuery({QStringLiteral("lspci"), QStringLiteral("-vv")}, QStringLiteral("stray"));
    EXPECT_EQ(seen.finished.value(QStringLiteral("stray")), 2);
    backend.readOnlyQuery({QStringLiteral("lspci")}, QStringLiteral("facts.lspci"), 5000, true);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(QStringLiteral("facts.lspci")) >= 1; }));
    EXPECT_TRUE(seen.ok.value(QStringLiteral("facts.lspci")));
    EXPECT_TRUE(seen.output.value(QStringLiteral("facts.lspci")).contains(QStringLiteral("VGA")));
    spinUntil([] { return false; }, 400);
    EXPECT_EQ(runs(QStringLiteral("gf-fake-query")), 0);
    EXPECT_EQ(recorded(QStringLiteral("lspci")).size(), 1); // the allowed form only, once

    // query() runs it in a real session: the backstop is readOnlyQuery's own.
    backend.query({QStringLiteral("gf-fake-query")}, QStringLiteral("plain"));
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(QStringLiteral("plain")) >= 1; }));
    EXPECT_EQ(runs(QStringLiteral("gf-fake-query")), 1);
}

// A2a-32: a computer without a printer. lpstat ends with 1 and "No destinations added.": an empty answer that worked, without a
// reason; CUPS that does not run stays a failure with its reason.
TEST_F(BackendTest, NoPrinterYetIsAnEmptyListNotAFailure)
{
    const auto lpstat = [this](const char *says) {
        QFile f(scratch(QStringLiteral("lpstat")));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly | QIODevice::Truncate));
        f.write(QByteArray("#!/bin/sh\necho 'lpstat: ") + says + "' >&2\nexit 1\n");
        f.close();
        ASSERT_TRUE(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
    };
    const QString tag = QStringLiteral("printers.list");
    const QStringList argv{QStringLiteral("lpstat"), QStringLiteral("-l"), QStringLiteral("-p")};
    Answers seen;
    Backend backend;
    seen.listen(backend);
    lpstat("No destinations added.");
    backend.query(argv, tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; }));
    EXPECT_TRUE(seen.ok.value(tag));
    EXPECT_EQ(seen.output.value(tag), QString());
    EXPECT_FALSE(seen.reason.contains(tag));
    lpstat("Scheduler is not running.");
    backend.query(argv, tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 2; }));
    EXPECT_FALSE(seen.ok.value(tag));
    EXPECT_TRUE(seen.reason.contains(tag));
}

// VPN > Add from File… (A2a-09): NetworkManager's own import gets the file, under a name that can name a network interface when the
// file's cannot; the answer is the new profile's uuid; a file that is no configuration starts nothing.
TEST_F(BackendTest, AVpnFileIsHandedToNetworkManagersImport)
{
    EnvGuard env{"XDG_RUNTIME_DIR"};
    qputenv("XDG_RUNTIME_DIR", QFile::encodeName(scratch(QString())));
    writeRecorder(QStringLiteral("nmcli"), "Connection (0f1e2d3c-4b5a-6978-8796-a5b4c3d2e1f0) successfully added.");
    const auto file = [this](const QString &name, const QByteArray &text) {
        QFile f(scratch(name));
        EXPECT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(text);
        return f.fileName();
    };
    const QByteArray wg("[Interface]\nPrivateKey = yAnz5TF+lXXJte14tji3zlMNq+hd2rYUIgJBgB3fBmk=\n");
    const QString tag = QStringLiteral("vpn.import");
    Answers seen;
    Backend backend;
    seen.listen(backend);
    EXPECT_FALSE(backend.importVpn(file(QStringLiteral("photo.conf"), "hello"), tag).isEmpty());
    EXPECT_FALSE(backend.importVpn(scratch(QStringLiteral("missing.conf")), tag).isEmpty());
    EXPECT_TRUE(backend.pendingActions().isEmpty());

    const QString plain = file(QStringLiteral("wg0.conf"), wg);
    EXPECT_EQ(backend.importVpn(plain, tag), QString());
    EXPECT_FALSE(backend.importVpn(plain, tag).isEmpty()) << "one at a time";
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; }));
    EXPECT_TRUE(seen.ok.value(tag));
    EXPECT_EQ(seen.output.value(tag), QStringLiteral("0f1e2d3c-4b5a-6978-8796-a5b4c3d2e1f0"));
    EXPECT_EQ(recorded(QStringLiteral("nmcli")).last().section(QLatin1Char('|'), 0, 0), QStringLiteral("connection import type wireguard file ") + plain);

    EXPECT_EQ(backend.importVpn(file(QStringLiteral("Bureau de Douala.conf"), wg), tag), QString());
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 2; }));
    const QString given = recorded(QStringLiteral("nmcli")).last().section(QLatin1Char('|'), 0, 0).section(QStringLiteral(" file "), 1);
    EXPECT_TRUE(given.endsWith(QStringLiteral("/Bureau-de-Doual.conf"))) << given.toStdString();
    ASSERT_TRUE(spinUntil([&] { return !QFileInfo::exists(given); })) << "the copy, which holds the key, went with the import";

    const QString ovpn = file(QStringLiteral("Office.ovpn"), "client\nremote vpn.example.org 1194\n");
    EXPECT_EQ(backend.importVpn(ovpn, tag), QString());
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 3; }));
    EXPECT_EQ(recorded(QStringLiteral("nmcli")).last().section(QLatin1Char('|'), 0, 0), QStringLiteral("connection import type openvpn file ") + ovpn);
}

// Network > Proxy (A2a-10): the two texts, and none for a value that could end the quote it stands in.
TEST(BackendProxy, TheTwoTexts)
{
    const auto texts = [](const QVariantMap &m) { return Backend::proxyTexts(m); };
    const auto [dconf, env] = texts({{"mode", "manual"}, {"host", "proxy.example.org"}, {"port", 3128}, {"script", ""}, {"exceptions", QVariantList{"localhost", "*.example.org"}}});
    EXPECT_EQ(dconf, QStringLiteral("[/]\nmode='manual'\nignore-hosts=['localhost', '*.example.org']\n\n[http]\nhost='proxy.example.org'\nport=3128\n\n[https]\nhost='proxy.example.org'\nport=3128\n"));
    EXPECT_TRUE(env.contains(QStringLiteral("export https_proxy='http://proxy.example.org:3128/'\n")));
    EXPECT_TRUE(env.contains(QStringLiteral("export no_proxy='localhost,.example.org'\n")));
    const auto none = texts({{"mode", "none"}});
    EXPECT_EQ(none.first, QStringLiteral("[/]\nmode='none'\n"));
    EXPECT_EQ(none.second, QString());
    const auto script = texts({{"mode", "auto"}, {"script", "http://wpad.example.org/proxy.pac"}});
    EXPECT_EQ(script.first, QStringLiteral("[/]\nmode='auto'\nautoconfig-url='http://wpad.example.org/proxy.pac'\n"));
    EXPECT_EQ(script.second, QStringLiteral("export auto_proxy='http://wpad.example.org/proxy.pac'\n"));
    EXPECT_EQ(texts({{"mode", "manual"}, {"host", "a'; id; '"}, {"port", 3128}}).first, QString());
    EXPECT_EQ(texts({{"mode", "manual"}, {"host", "proxy"}, {"port", 0}}).first, QString());
    EXPECT_EQ(texts({{"mode", "manual"}, {"host", "proxy"}, {"port", 1}, {"exceptions", QVariantList{"$(id)"}}}).first, QString());
    EXPECT_EQ(texts({{"mode", "other"}}).first, QString());
}

// Share Network's QR code (ADR-0045 OC-10) encodes the Wi-Fi password: readOnlyQuery runs it in a real session only, a dev
// session (whose Wi-Fi pane reads the owner's real NetworkManager) never (security review of ADR-0045, M-2), and run() never.
TEST_F(BackendTest, TheWifiCodeRunsInARealSessionOnly)
{
    writeRecorder(QStringLiteral("omarchy-network-qr"), "meta");
    const QStringList code{QStringLiteral("omarchy-network-qr"), QStringLiteral("--meta")};
    Answers seen;
    Backend backend;
    seen.listen(backend);
    backend.readOnlyQuery(code, QStringLiteral("wifi.qr"));
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(QStringLiteral("wifi.qr")) >= 1; }));
    EXPECT_TRUE(seen.ok.value(QStringLiteral("wifi.qr")));
    EXPECT_EQ(backend.run(code), QString());
    backend.readOnlyQuery({QStringLiteral("omarchy-network-qr"), QStringLiteral("--meta"), QStringLiteral("wlan0")}, QStringLiteral("stray"));
    EXPECT_EQ(seen.finished.value(QStringLiteral("stray")), 1);
    EXPECT_FALSE(seen.ok.value(QStringLiteral("stray")));
    spinUntil([] { return false; }, 300);
    EXPECT_EQ(recorded(QStringLiteral("omarchy-network-qr")).size(), 1);

    EnvGuard env{"GRASSFIELD_DEV", "GRASSFIELD_SESSION"};
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    Backend dev;
    Answers devSeen;
    devSeen.listen(dev);
    dev.readOnlyQuery(code, QStringLiteral("wifi.qr"));
    EXPECT_EQ(devSeen.finished.value(QStringLiteral("wifi.qr")), 1); // refused at once
    EXPECT_FALSE(devSeen.ok.value(QStringLiteral("wifi.qr")));
    dev.query(code, QStringLiteral("wifi.qr.plain"));
    EXPECT_EQ(devSeen.finished.value(QStringLiteral("wifi.qr.plain")), 1);
    EXPECT_FALSE(devSeen.ok.value(QStringLiteral("wifi.qr.plain")));
    spinUntil([] { return false; }, 300);
    EXPECT_EQ(recorded(QStringLiteral("omarchy-network-qr")).size(), 1) << "nothing more ran in the dev session";
}

// ---- actions: one per tag while it may wait for a password ----

// Language & Region shown again while Omarchy's prompt is up (omarchy-language may wait for pkexec) cannot start a second
// prompt: the waiting state is the Backend's (pendingActions), not the page's, which every visit creates anew.
TEST_F(BackendTest, AnActionThatMayAskForAPasswordIsRefusedWhileOneOfItsTagRuns)
{
    Answers seen;
    Backend backend;
    seen.listen(backend);
    const QString tag = QStringLiteral("language.act");
    const QString what = QStringLiteral("language");
    ASSERT_TRUE(backend.act(what, {QStringLiteral("omarchy-language"), QStringLiteral("fr")}, tag));
    EXPECT_EQ(backend.pendingActions(), (QVariantMap{{tag, what}}));
    EXPECT_EQ(seen.pendingChanges, 1);

    // Refused, whatever it asks: nothing starts, no answer comes for it, the first one stays pending.
    EXPECT_FALSE(backend.act(what, {QStringLiteral("omarchy-language"), QStringLiteral("fr")}, tag));
    EXPECT_FALSE(backend.act(QStringLiteral("other"), {QStringLiteral("omarchy-language"), QStringLiteral("de")}, tag));
    EXPECT_EQ(backend.pendingActions(), (QVariantMap{{tag, what}}));
    EXPECT_EQ(seen.pendingChanges, 1);

    // It ends: the tag is free again, and its one answer came.
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; }));
    EXPECT_TRUE(backend.pendingActions().isEmpty());
    EXPECT_EQ(seen.pendingChanges, 2);
    spinUntil([] { return false; }, 200);
    EXPECT_EQ(seen.finished.value(tag), 1);
    EXPECT_EQ(runs(QStringLiteral("omarchy-language")), 1);

    // The next change of that tag runs.
    EXPECT_TRUE(backend.act(what, {QStringLiteral("omarchy-language"), QStringLiteral("de")}, tag));
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 2; }));
    EXPECT_TRUE(backend.pendingActions().isEmpty());
    EXPECT_EQ(runs(QStringLiteral("omarchy-language")), 2);
}

TEST_F(BackendTest, AnotherTagIsAnotherAction)
{
    Answers seen;
    Backend backend;
    seen.listen(backend);
    EXPECT_TRUE(backend.act(QStringLiteral("language"), {QStringLiteral("omarchy-language"), QStringLiteral("fr")}, QStringLiteral("language.act")));
    EXPECT_TRUE(backend.act(QStringLiteral("language"), {QStringLiteral("omarchy-language"), QStringLiteral("de")}, QStringLiteral("other.act")));
    EXPECT_EQ(backend.pendingActions().size(), 2);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(QStringLiteral("language.act")) == 1 && seen.finished.value(QStringLiteral("other.act")) == 1; }));
    EXPECT_TRUE(backend.pendingActions().isEmpty());
    EXPECT_EQ(runs(QStringLiteral("omarchy-language")), 2);
}

// An action that never asks for a password is not held back (the volume slider sends one wpctl per step) and is never pending.
TEST_F(BackendTest, AnActionWithoutAPasswordIsNotHeldBack)
{
    Answers seen;
    Backend backend;
    seen.listen(backend);
    const QString tag = QStringLiteral("audio.act");
    EXPECT_TRUE(backend.act(QStringLiteral("volume"), {QStringLiteral("wpctl"), QStringLiteral("set-volume"), QStringLiteral("52"), QStringLiteral("0.40")}, tag));
    EXPECT_TRUE(backend.act(QStringLiteral("volume"), {QStringLiteral("wpctl"), QStringLiteral("set-volume"), QStringLiteral("52"), QStringLiteral("0.50")}, tag));
    EXPECT_TRUE(backend.pendingActions().isEmpty());
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) == 2; }));
    EXPECT_EQ(seen.pendingChanges, 0);
    EXPECT_EQ(runs(QStringLiteral("wpctl")), 2);
}

// ---- Software Update (ADR-0033; docs/specs/updates.md U8, U10-U14) ----

// Beta Updates, Set Up…, Repair…, Turn Off…: only the installed grassfield-channel-set with one verb is an action. The allowed
// form is never started here (it would ask the machine's polkit); its one-per-tag latch is the one omarchy-language's tests
// above hold (systemguard asksForPassword names both).
TEST_F(BackendTest, AChannelChangeIsOnlyTheInstalledCommand)
{
    writeRecorder(QStringLiteral("grassfield-channel-set"), "");
    Answers seen;
    Backend backend;
    seen.listen(backend);
    const QString tag = QStringLiteral("update.channel.act");
    EXPECT_FALSE(backend.act(QStringLiteral("beta updates"), {QStringLiteral("grassfield-channel-set"), QStringLiteral("beta")}, tag))
        << "a grassfield-channel-set found on PATH";
    EXPECT_FALSE(backend.act(QStringLiteral("custom"), {QStringLiteral("/usr/lib/grassfield/grassfield-channel-set"), QStringLiteral("custom")}, tag));
    EXPECT_TRUE(backend.pendingActions().isEmpty());
    spinUntil([] { return false; }, 200);
    EXPECT_TRUE(recorded(QStringLiteral("grassfield-channel-set")).isEmpty());
    EXPECT_TRUE(seen.finished.isEmpty());
}

// Update Now: Omarchy's launcher, started and left running (its terminal outlives Settings); only the exact vector.
TEST_F(BackendTest, UpdateNowStartsOmarchysLauncherDetached)
{
    const QString launcher = QStringLiteral("omarchy-launch-floating-terminal-with-presentation");
    writeRecorder(launcher, "");
    Answers seen;
    Backend backend;
    seen.listen(backend);
    EXPECT_FALSE(backend.launch(QStringLiteral("update now"), {launcher, QStringLiteral("omarchy-update"), QStringLiteral("-y")}));
    EXPECT_FALSE(backend.launch(QStringLiteral("update now"), {launcher, QStringLiteral("bash")}));
    EXPECT_TRUE(backend.launch(QStringLiteral("update now"), {launcher, QStringLiteral("omarchy-update")}));
    ASSERT_TRUE(spinUntil([&] { return !recorded(launcher).isEmpty(); }));
    spinUntil([] { return false; }, 200);
    ASSERT_EQ(recorded(launcher).size(), 1);
    EXPECT_TRUE(recorded(launcher).at(0).startsWith(QStringLiteral("omarchy-update|")));
    EXPECT_TRUE(seen.finished.isEmpty()) << "a launch is left running: no answer comes for it";

    // A dev session starts nothing: one suppressed line.
    EnvGuard env{"GRASSFIELD_DEV", "GRASSFIELD_SESSION"};
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    Backend dev;
    Answers devSeen;
    devSeen.listen(dev);
    EXPECT_FALSE(dev.launch(QStringLiteral("update now"), {launcher, QStringLiteral("omarchy-update")}));
    // Nor the runner of the update without a terminal (never started by a test: it would ask for the root helper).
    EXPECT_FALSE(dev.launch(QStringLiteral("update now"), {QStringLiteral("/usr/lib/grassfield/grassfield-update-run")}));
    EXPECT_EQ(devSeen.suppressed, (QStringList{QStringLiteral("update now"), QStringLiteral("update now")}));
    spinUntil([] { return false; }, 300);
    EXPECT_EQ(recorded(launcher).size(), 1);
}

// ADR-0045 OC-0.4: a setup no system service offers opens Omarchy's terminal with Omarchy's command alone; the pane's sheet
// explains first. Any other command in that terminal is refused.
TEST_F(BackendTest, OmarchysSetupsStartInItsTerminalAndNothingElseDoes)
{
    const QString launcher = QStringLiteral("omarchy-launch-floating-terminal-with-presentation");
    writeRecorder(launcher, "");
    writeRecorder(QStringLiteral("omarchy-voxtype-model"), "");
    Backend backend;
    EXPECT_TRUE(backend.launch(QStringLiteral("hibernation setup"), {launcher, QStringLiteral("omarchy-hibernation-setup")}));
    EXPECT_TRUE(backend.launch(QStringLiteral("dictation model"), {QStringLiteral("omarchy-voxtype-model")}));
    EXPECT_FALSE(backend.launch(QStringLiteral("hibernation setup"), {launcher, QStringLiteral("omarchy-hibernation-setup"), QStringLiteral("--force")}));
    EXPECT_FALSE(backend.launch(QStringLiteral("remote login"), {launcher, QStringLiteral("omarchy-remove-security-sshd")}));
    ASSERT_TRUE(spinUntil([&] { return !recorded(launcher).isEmpty() && !recorded(QStringLiteral("omarchy-voxtype-model")).isEmpty(); }));
    spinUntil([] { return false; }, 200);
    ASSERT_EQ(recorded(launcher).size(), 1);
    EXPECT_TRUE(recorded(launcher).at(0).startsWith(QStringLiteral("omarchy-hibernation-setup|")));
}

// ADR-0045 OC-0.3: a pane asks whether a plain command is on PATH (nothing runs); a path, a relative name or an option is no
// command name.
TEST_F(BackendTest, ACommandIsLookedUpByItsPlainNameOnly)
{
    writeRecorder(QStringLiteral("voxtype"), "");
    Backend backend;
    EXPECT_TRUE(backend.hasCommand(QStringLiteral("voxtype")));
    EXPECT_FALSE(backend.hasCommand(QStringLiteral("fprintd-enroll")));
    EXPECT_FALSE(backend.hasCommand(scratch(QStringLiteral("voxtype"))));
    EXPECT_FALSE(backend.hasCommand(QStringLiteral("../voxtype")));
    EXPECT_FALSE(backend.hasCommand(QStringLiteral("-voxtype")));
    EXPECT_FALSE(backend.hasCommand(QString()));
    EXPECT_FALSE(backend.hasCommand(QString(65, QLatin1Char('v'))));
    spinUntil([] { return false; }, 100);
    EXPECT_TRUE(recorded(QStringLiteral("voxtype")).isEmpty()) << "a look-up runs nothing";
}

// Update Now's runner keeps its state in the session's runtime folder; without one there is no file to read.
TEST_F(BackendTest, TheRunnersStateIsInTheRuntimeFolder)
{
    EnvGuard env{"XDG_RUNTIME_DIR"};
    qputenv("XDG_RUNTIME_DIR", "/run/user/1000/");
    EXPECT_EQ(Backend().softwareUpdateRunFile(), QStringLiteral("/run/user/1000/grassfield/software-update-run.json"));
    qputenv("XDG_RUNTIME_DIR", "relative");
    EXPECT_EQ(Backend().softwareUpdateRunFile(), QString());
    qunsetenv("XDG_RUNTIME_DIR");
    EXPECT_EQ(Backend().softwareUpdateRunFile(), QString());
}

// U41: Omarchy's update lock is held only while a process holds its flock. Read from /proc/locks on a real lock, never
// by taking it: held while this test holds it, free once released or closed, and never another file's lock.
TEST_F(BackendTest, TheUpdateLockIsHeldOnlyWhileAProcessHoldsIt)
{
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    EnvGuard env{"XDG_RUNTIME_DIR"};
    qputenv("XDG_RUNTIME_DIR", QFile::encodeName(dir.path()));
    const QString lock = dir.path() + QStringLiteral("/omarchy-update.lock");
    EXPECT_FALSE(Backend().updateLockHeld()) << "no lock file: no update";
    const QString other = dir.path() + QStringLiteral("/other.lock");
    const int fd = ::open(QFile::encodeName(lock).constData(), O_RDWR | O_CREAT | O_CLOEXEC, 0600);
    const int otherFd = ::open(QFile::encodeName(other).constData(), O_RDWR | O_CREAT | O_CLOEXEC, 0600);
    ASSERT_GE(fd, 0);
    ASSERT_GE(otherFd, 0);
    EXPECT_FALSE(Backend().updateLockHeld()) << "a lock file nobody holds: no update";
    ASSERT_EQ(::flock(otherFd, LOCK_EX | LOCK_NB), 0);
    EXPECT_FALSE(Backend().updateLockHeld()) << "another file's lock is not Omarchy's";
    ASSERT_EQ(::flock(fd, LOCK_EX | LOCK_NB), 0);
    EXPECT_TRUE(Backend().updateLockHeld()) << "held";
    ::flock(fd, LOCK_UN);
    EXPECT_FALSE(Backend().updateLockHeld()) << "released";
    ASSERT_EQ(::flock(fd, LOCK_EX | LOCK_NB), 0);
    ::close(fd);
    EXPECT_FALSE(Backend().updateLockHeld()) << "its holder closed it (a holder that ended)";
    ::close(otherFd);
    // The parser alone: a waiter's line and a POSIX lock on the same inode do not count.
    struct stat st {};
    ASSERT_EQ(::stat(QFile::encodeName(lock).constData(), &st), 0);
    const QByteArray id = QByteArray::number(major(st.st_dev), 16).rightJustified(2, '0') + ':'
        + QByteArray::number(minor(st.st_dev), 16).rightJustified(2, '0') + ':' + QByteArray::number(quint64(st.st_ino));
    EXPECT_TRUE(Backend::flockHeld(lock, "1: FLOCK  ADVISORY  WRITE 4242 " + id + " 0 EOF\n"));
    EXPECT_FALSE(Backend::flockHeld(lock, "1: -> FLOCK  ADVISORY  WRITE 4242 " + id + " 0 EOF\n"));
    EXPECT_FALSE(Backend::flockHeld(lock, "1: POSIX  ADVISORY  WRITE 4242 " + id + " 0 EOF\n"));
    EXPECT_FALSE(Backend::flockHeld(lock, "1: FLOCK  ADVISORY  WRITE 4242 " + id + "9 0 EOF\n"));
    EXPECT_FALSE(Backend::flockHeld(lock, ""));
    qunsetenv("XDG_RUNTIME_DIR");
    EXPECT_TRUE(Backend().updateLockHeld()) << "no runtime folder: cannot tell, the checker's answer stands";
}

// The capabilities file is in Grassfield's own runtime folder (apps-misc H1): Settings makes that folder private when it
// starts first, watches it and not all of $XDG_RUNTIME_DIR, and announces the file's changes only.
TEST_F(BackendTest, TheCapabilitiesFileIsWatchedInGrassfieldsRuntimeFolder)
{
    EnvGuard env{"XDG_RUNTIME_DIR", "GRASSFIELD_STATE_HOME"};
    QTemporaryDir runtime;
    ASSERT_TRUE(runtime.isValid());
    qunsetenv("GRASSFIELD_STATE_HOME");
    qputenv("XDG_RUNTIME_DIR", QFile::encodeName(runtime.path() + QStringLiteral("/")));
    Backend backend;
    const QString caps = backend.capabilitiesFile();
    EXPECT_EQ(caps, runtime.path() + QStringLiteral("/grassfield/capabilities.json"));
    QStringList changed;
    QObject::connect(&backend, &Backend::fileChanged, &backend, [&changed](const QString &p) { changed.append(p); });
    EXPECT_TRUE(backend.watch(caps));
    const QFileInfo folder(runtime.path() + QStringLiteral("/grassfield"));
    ASSERT_TRUE(folder.isDir());
    EXPECT_EQ(folder.permissions() & (QFileDevice::ReadGroup | QFileDevice::WriteGroup | QFileDevice::ExeGroup | QFileDevice::ReadOther | QFileDevice::WriteOther | QFileDevice::ExeOther), QFileDevice::Permissions());

    // Another program's entry in the runtime dir: nothing.
    QFile other(runtime.path() + QStringLiteral("/pipewire-0.lock"));
    ASSERT_TRUE(other.open(QIODevice::WriteOnly));
    other.close();
    spinUntil([] { return false; }, 200);
    EXPECT_TRUE(changed.isEmpty());

    // The shell's write: announced.
    QFile f(caps);
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write(R"({"v":1,"pluginPresent":true,"features":["minimize"]})");
    f.close();
    EXPECT_TRUE(spinUntil([&changed] { return !changed.isEmpty(); }));
    EXPECT_EQ(changed.value(0), caps);
}

// The shell is asked by its directory (never a configuration found through QS_*): `update check user`; "ok" means it checks.
TEST_F(BackendTest, TheShellIsAskedToCheckByItsDirectory)
{
    EnvGuard env{"QS_CONFIG_PATH", "GRASSFIELD_SHELL_DIR"};
    writeRecorder(QStringLiteral("qs"), "ok");
    qputenv("QS_CONFIG_PATH", "/home/u/.config/quickshell/other");
    qputenv("GRASSFIELD_SHELL_DIR", "/work/shell"); // dev plumbing: inert outside a dev session
    Answers seen;
    Backend backend;
    seen.listen(backend);
    const QString tag = QStringLiteral("update.ask");
    backend.askShellToCheck(tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; }));
    EXPECT_TRUE(seen.ok.value(tag));
    EXPECT_EQ(seen.output.value(tag).trimmed(), QStringLiteral("ok"));
    const QStringList calls = recorded(QStringLiteral("qs"));
    ASSERT_EQ(calls.size(), 1);
    EXPECT_TRUE(calls.at(0).startsWith(QStringLiteral("ipc -p /usr/share/grassfield/shell call update check user|unset|"))) << calls.at(0).toStdString();
    // In the C locale Quickshell writes a warning before the answer, on the same stream, and "ok" is not "ok" any more.
    writeLocaleRecorder(QStringLiteral("qs"));
    backend.askShellToCheck(tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 2; }));
    EXPECT_EQ(seen.output.value(tag).trimmed(), QStringLiteral("C.UTF-8"));
}

// Settings > Search asks it for the models of this computer the same way, and gets its answer as it is.
TEST_F(BackendTest, TheShellIsAskedForTheModels)
{
    EnvGuard env{"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "GRASSFIELD_SHELL_DIR"};
    writeRecorder(QStringLiteral("qs"), R"({"state":"absent","models":[]})");
    Answers seen;
    Backend backend;
    seen.listen(backend);
    const QString tag = QStringLiteral("search.models");
    backend.askShellForModels(tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; }));
    EXPECT_TRUE(seen.ok.value(tag));
    EXPECT_EQ(seen.output.value(tag).trimmed(), QStringLiteral(R"({"state":"absent","models":[]})"));
    ASSERT_EQ(recorded(QStringLiteral("qs")).size(), 1);
    EXPECT_TRUE(recorded(QStringLiteral("qs")).at(0).startsWith(QStringLiteral("ipc -p /usr/share/grassfield/shell call search localModels|")));

    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    qunsetenv("GRASSFIELD_SHELL_DIR");
    backend.askShellForModels(tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 2; }));
    EXPECT_FALSE(seen.ok.value(tag)) << "a dev session without a shell asks none";
    EXPECT_EQ(recorded(QStringLiteral("qs")).size(), 1);
}

// The services Search can send a question to (docs/specs/ask-services.md section 4): asked the same way, by a function that sends none.
TEST_F(BackendTest, TheShellIsAskedForItsServices)
{
    EnvGuard env{"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "GRASSFIELD_SHELL_DIR"};
    writeRecorder(QStringLiteral("qs"), "[]");
    Answers seen;
    Backend backend;
    seen.listen(backend);
    const QString tag = QStringLiteral("search.services");
    backend.askShellForServices(tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; }));
    EXPECT_TRUE(seen.ok.value(tag));
    EXPECT_EQ(seen.output.value(tag).trimmed(), QStringLiteral("[]"));
    ASSERT_EQ(recorded(QStringLiteral("qs")).size(), 1);
    EXPECT_TRUE(recorded(QStringLiteral("qs")).at(0).startsWith(QStringLiteral("ipc -p /usr/share/grassfield/shell call search askServices|")));
}

// José > What José Keeps (ADR-0127 D-5): the list, and one line or all of it forgotten; anything else than a number or "all" is asked of nobody.
TEST_F(BackendTest, TheShellIsAskedForWhatJoseKeeps)
{
    EnvGuard env{"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "GRASSFIELD_SHELL_DIR"};
    writeRecorder(QStringLiteral("qs"), "[]");
    Answers seen;
    Backend backend;
    seen.listen(backend);
    const QString tag = QStringLiteral("jose.kept");
    backend.askShellForKept(tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; }));
    backend.askShellToForget(QStringLiteral("12"), tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 2; }));
    backend.askShellToForget(QStringLiteral("all"), tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 3; }));
    for (const char *no : {"", "0", "-1", "12 all", "all\n", "--help"})
        backend.askShellToForget(QString::fromLatin1(no), tag);
    const QStringList calls = recorded(QStringLiteral("qs"));
    ASSERT_EQ(calls.size(), 3);
    EXPECT_TRUE(calls.at(0).startsWith(QStringLiteral("ipc -p /usr/share/grassfield/shell call jose kept|")));
    EXPECT_TRUE(calls.at(1).startsWith(QStringLiteral("ipc -p /usr/share/grassfield/shell call jose forget 12|")));
    EXPECT_TRUE(calls.at(2).startsWith(QStringLiteral("ipc -p /usr/share/grassfield/shell call jose forget all|")));
}

// Windows › Edit Layouts… asks the same shell to open the Layout Editor (docs/specs/tiling.md TL37).
TEST_F(BackendTest, TheLayoutEditorIsAskedOfTheRunningShell)
{
    writeRecorder(QStringLiteral("qs"), "unavailable");
    Answers seen;
    Backend backend;
    seen.listen(backend);
    const QString tag = QStringLiteral("windows.layouts");
    backend.askShellForLayoutEditor(tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; }));
    EXPECT_EQ(seen.output.value(tag).trimmed(), QStringLiteral("unavailable"));
    const QStringList calls = recorded(QStringLiteral("qs"));
    ASSERT_EQ(calls.size(), 1);
    EXPECT_TRUE(calls.at(0).startsWith(QStringLiteral("ipc -p /usr/share/grassfield/shell call layouts edit|"))) << calls.at(0).toStdString();
}

// Displays › Wireless display asks the same shell for its panel, or to disconnect (docs/specs/wireless-display.md).
TEST_F(BackendTest, AWirelessDisplayIsAskedOfTheRunningShell)
{
    writeRecorder(QStringLiteral("qs"), "ok");
    Answers seen;
    Backend backend;
    seen.listen(backend);
    const QString tag = QStringLiteral("display.wireless");
    backend.askShellForWirelessDisplay(true, tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; }));
    EXPECT_EQ(seen.output.value(tag).trimmed(), QStringLiteral("ok"));
    backend.askShellForWirelessDisplay(false, tag);
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 2; }));
    const QStringList calls = recorded(QStringLiteral("qs"));
    ASSERT_EQ(calls.size(), 2);
    EXPECT_TRUE(calls.at(0).startsWith(QStringLiteral("ipc -p /usr/share/grassfield/shell call wirelessDisplay open|"))) << calls.at(0).toStdString();
    EXPECT_TRUE(calls.at(1).startsWith(QStringLiteral("ipc -p /usr/share/grassfield/shell call wirelessDisplay disconnect|"))) << calls.at(1).toStdString();
}

// A dev session asks the shell GRASSFIELD_SHELL_DIR names, and no shell at all without it (never the installed one).
TEST_F(BackendTest, ADevSessionAsksOnlyItsOwnShell)
{
    EnvGuard env{"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "GRASSFIELD_SHELL_DIR"};
    writeRecorder(QStringLiteral("qs"), "ok");
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    qunsetenv("GRASSFIELD_SHELL_DIR");
    Answers seen;
    Backend backend;
    seen.listen(backend);
    backend.askShellToCheck(QStringLiteral("a"));
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(QStringLiteral("a")) >= 1; }));
    EXPECT_FALSE(seen.ok.value(QStringLiteral("a")));
    EXPECT_FALSE(seen.reason.value(QStringLiteral("a")).isEmpty());
    EXPECT_TRUE(recorded(QStringLiteral("qs")).isEmpty());

    qputenv("GRASSFIELD_SHELL_DIR", "/work/shell");
    backend.askShellToCheck(QStringLiteral("b"));
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(QStringLiteral("b")) >= 1; }));
    EXPECT_TRUE(seen.ok.value(QStringLiteral("b")));
    ASSERT_EQ(recorded(QStringLiteral("qs")).size(), 1);
    EXPECT_TRUE(recorded(QStringLiteral("qs")).at(0).startsWith(QStringLiteral("ipc -p /work/shell call update check user|")));
}

// A refusal comes on a later turn of the event loop, never from inside the call: the Software Update pane asks while it is
// being built, before its connections to finished() exist, and an answer emitted at once was lost (the pane stayed on
// "Checking for updates…" for good in a dev session with no shell).
TEST_F(BackendTest, TheRefusalToAskTheShellIsNeverImmediate)
{
    EnvGuard env{"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "GRASSFIELD_SHELL_DIR"};
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    qunsetenv("GRASSFIELD_SHELL_DIR");
    Answers seen;
    Backend backend;
    seen.listen(backend);
    const QString tag = QStringLiteral("update.ask");
    backend.askShellToCheck(tag);
    EXPECT_EQ(seen.finished.value(tag), 0) << "the answer came from inside askShellToCheck()";
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; }));
    EXPECT_FALSE(seen.ok.value(tag));
    EXPECT_FALSE(seen.reason.value(tag).isEmpty());
}

// The canned battery of a dev session (GRASSFIELD_POWER_FIXTURE, ADR-0019 dev plumbing): `power.state` is answered from the file
// without a bus; outside a dev session (or with GRASSFIELD_DEV=1 leaked into a packaged session) the variable is inert.
TEST_F(BackendTest, PowerFixtureOnlyInADevSession)
{
    EnvGuard env{"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "GRASSFIELD_POWER_FIXTURE"};
    QFile fixture(scratch(QStringLiteral("power.json")));
    ASSERT_TRUE(fixture.open(QIODevice::WriteOnly));
    fixture.write("{\"present\":true,\"onBattery\":false,\"percent\":80,\"state\":1}\n");
    fixture.close();
    qputenv("GRASSFIELD_POWER_FIXTURE", QFile::encodeName(fixture.fileName()));
    for (const char *session : {"", "1"}) {
        if (*session) {
            qputenv("GRASSFIELD_DEV", "1");
            qputenv("GRASSFIELD_SESSION", session);
        } else {
            qunsetenv("GRASSFIELD_DEV");
            qunsetenv("GRASSFIELD_SESSION");
        }
        EXPECT_EQ(Backend::powerFixture(), QString()) << session;
    }
    qunsetenv("GRASSFIELD_SESSION");
    qputenv("GRASSFIELD_DEV", "1");
    EXPECT_EQ(Backend::powerFixture(), fixture.fileName());

    Answers seen;
    Backend backend;
    seen.listen(backend);
    backend.busQuery(QStringLiteral("power.state"), QStringLiteral("power"));
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(QStringLiteral("power")) >= 1; }));
    EXPECT_TRUE(seen.ok.value(QStringLiteral("power")));
    EXPECT_EQ(seen.output.value(QStringLiteral("power")), QStringLiteral("{\"present\":true,\"onBattery\":false,\"percent\":80,\"state\":1}"));

    // A file that cannot be read: a failed answer with its reason, never a battery.
    qputenv("GRASSFIELD_POWER_FIXTURE", QFile::encodeName(scratch(QStringLiteral("missing.json"))));
    backend.busQuery(QStringLiteral("power.state"), QStringLiteral("missing"));
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(QStringLiteral("missing")) >= 1; }));
    EXPECT_FALSE(seen.ok.value(QStringLiteral("missing")));
    EXPECT_EQ(seen.output.value(QStringLiteral("missing")), QString());
    EXPECT_FALSE(seen.reason.value(QStringLiteral("missing")).isEmpty());
}

// Without a shell Settings runs the checker itself (U10). In a dev session: the dev checker, its cache under the dev state, or
// the canned answer; outside one the dev plumbing is inert.
TEST_F(BackendTest, WithoutAShellTheCheckerRunsHere)
{
    EnvGuard env{"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "GRASSFIELD_UPDATE_CHECK_CMD", "GRASSFIELD_UPDATE_FIXTURE", "GRASSFIELD_STATE_HOME"};
    const QByteArray answer = R"({"version":1,"state":"up-to-date"})";
    writeRecorder(QStringLiteral("fake-checker"), answer);
    qputenv("GRASSFIELD_UPDATE_CHECK_CMD", QFile::encodeName(scratch(QStringLiteral("fake-checker"))));
    qputenv("GRASSFIELD_STATE_HOME", QFile::encodeName(scratch(QStringLiteral("state"))));
    qunsetenv("GRASSFIELD_UPDATE_FIXTURE");
    qunsetenv("GRASSFIELD_SESSION");

    // Outside a dev session neither variable counts: the installed checker, no canned answer (checked without running it).
    // A GRASSFIELD_DEV=1 that leaked into a packaged session (GRASSFIELD_SESSION=1) is no dev session either.
    QFile planted(scratch(QStringLiteral("planted.json")));
    ASSERT_TRUE(planted.open(QIODevice::WriteOnly));
    planted.write(R"({"version":1,"state":"up-to-date"})");
    planted.close();
    qputenv("GRASSFIELD_UPDATE_FIXTURE", QFile::encodeName(planted.fileName()));
    for (const char *session : {"", "1"}) {
        if (*session) {
            qputenv("GRASSFIELD_DEV", "1");
            qputenv("GRASSFIELD_SESSION", session);
        } else {
            qunsetenv("GRASSFIELD_DEV");
        }
        EXPECT_EQ(Backend::updateCheckerProgram(), QStringLiteral("/usr/lib/grassfield/grassfield-update-check")) << session;
        EXPECT_EQ(Backend::updateFixture(), QString()) << session;
    }
    qunsetenv("GRASSFIELD_SESSION");
    qunsetenv("GRASSFIELD_UPDATE_FIXTURE");
    qputenv("GRASSFIELD_DEV", "1");
    EXPECT_EQ(Backend::updateCheckerProgram(), scratch(QStringLiteral("fake-checker")));

    Answers seen;
    Backend backend;
    seen.listen(backend);
    backend.runUpdateChecker(QStringLiteral("dev"));
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(QStringLiteral("dev")) >= 1; }));
    EXPECT_TRUE(seen.ok.value(QStringLiteral("dev")));
    EXPECT_EQ(seen.output.value(QStringLiteral("dev")).trimmed(), QString::fromUtf8(answer));
    EXPECT_EQ(recorded(QStringLiteral("fake-checker")), QStringList{QStringLiteral("|unset|") + scratch(QStringLiteral("state")) + QStringLiteral("/cache")});

    QFile fixture(scratch(QStringLiteral("fixture.json")));
    ASSERT_TRUE(fixture.open(QIODevice::WriteOnly));
    fixture.write(R"({"version":1,"state":"available"})");
    fixture.close();
    qputenv("GRASSFIELD_UPDATE_FIXTURE", QFile::encodeName(fixture.fileName()));
    backend.runUpdateChecker(QStringLiteral("fixture"));
    ASSERT_TRUE(spinUntil([&] { return seen.finished.value(QStringLiteral("fixture")) >= 1; }));
    EXPECT_TRUE(seen.ok.value(QStringLiteral("fixture")));
    EXPECT_EQ(seen.output.value(QStringLiteral("fixture")), QStringLiteral(R"({"version":1,"state":"available"})"));
    EXPECT_EQ(recorded(QStringLiteral("fake-checker")).size(), 1) << "the canned answer runs nothing";

    EXPECT_EQ(backend.softwareUpdateFile(), scratch(QStringLiteral("state")) + QStringLiteral("/software-update.json"));
}

// A tool's own words never reach a page as the reason (UI audit 2026-12-09, section 10.6): the reason is a written clause for
// the kind of failure, and what the tool said goes to the journal and to failureDetail (the page's Show Details).
TEST_F(BackendTest, AToolsOwnWordsAreTheDetailNeverTheReason)
{
    EnvGuard env{"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "GRASSFIELD_UPDATE_CHECK_CMD", "GRASSFIELD_UPDATE_FIXTURE", "GRASSFIELD_STATE_HOME"};
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    qunsetenv("GRASSFIELD_UPDATE_FIXTURE");
    qputenv("GRASSFIELD_STATE_HOME", QFile::encodeName(scratch(QStringLiteral("state"))));
    const auto writeFailing = [this](const QString &name, const QByteArray &said) {
        QFile f(scratch(name));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write("#!/bin/sh\nprintf '%s\\n' '" + said + "' >&2\nexit 3\n");
        f.close();
        ASSERT_TRUE(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
    };
    writeFailing(QStringLiteral("gf-failing"), "Failed to connect: org.bluez.Error.Failed br-connection-page-timeout");
    writeFailing(QStringLiteral("gf-refused"), "Error executing command as another user: Not authorized");
    writeFailing(QStringLiteral("gf-dismissed"), "Error executing command as another user: Request dismissed");
    writeFailing(QStringLiteral("gf-cancelled"), "grassfield-channel-set: cancelled: the password request was dismissed");

    Answers seen;
    QMap<QString, QString> detail;
    Backend backend;
    seen.listen(backend);
    QObject::connect(&backend, &Backend::failureDetail, [&detail, &seen](const QString &tag, const QString &text) {
        EXPECT_FALSE(seen.reason.contains(tag)) << "the detail comes before the reason";
        detail[tag] = text;
    });
    const auto run = [&](const QString &program, const QString &tag) {
        qputenv("GRASSFIELD_UPDATE_CHECK_CMD", QFile::encodeName(program));
        backend.runUpdateChecker(tag);
        EXPECT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; })) << tag.toStdString();
        EXPECT_FALSE(seen.ok.value(tag));
    };

    run(scratch(QStringLiteral("gf-failing")), QStringLiteral("failing"));
    EXPECT_EQ(seen.reason.value(QStringLiteral("failing")), QStringLiteral("the system did not complete it"));
    EXPECT_TRUE(detail.value(QStringLiteral("failing")).contains(QStringLiteral("br-connection-page-timeout")));

    run(scratch(QStringLiteral("gf-refused")), QStringLiteral("refused"));
    EXPECT_EQ(seen.reason.value(QStringLiteral("refused")), QStringLiteral("not allowed: the system refused the request"));
    EXPECT_TRUE(detail.value(QStringLiteral("refused")).contains(QStringLiteral("Not authorized")));

    // The person closed the password request: no failure, a mark the pages say nothing about (SystemService.cancelMark).
    for (const QString &tag : {QStringLiteral("dismissed"), QStringLiteral("cancelled")}) {
        run(scratch(QStringLiteral("gf-") + tag), tag);
        EXPECT_EQ(seen.reason.value(tag), QStringLiteral("\u0001cancelled"));
    }

    run(scratch(QStringLiteral("gf-not-there")), QStringLiteral("missing"));
    EXPECT_EQ(seen.reason.value(QStringLiteral("missing")), QStringLiteral("a program it needs is missing"));
    EXPECT_TRUE(detail.value(QStringLiteral("missing")).startsWith(scratch(QStringLiteral("gf-not-there"))));

    for (const QString &tag : {QStringLiteral("failing"), QStringLiteral("refused"), QStringLiteral("missing")})
        EXPECT_FALSE(seen.reason.value(tag).contains(QStringLiteral("org.bluez"))) << tag.toStdString();
}

// grassfield-connect-set answers 6 for a password request that was closed and for one that was refused; pkexec says which, before it.
TEST_F(BackendTest, ConnectIsSilentWhenThePasswordRequestWasClosed)
{
    const QString program = scratch(QStringLiteral("connect-set"));
    const auto turnOn = [&](const QByteArray &pkexec, int code) {
        QFile f(program);
        EXPECT_TRUE(f.open(QIODevice::WriteOnly | QIODevice::Truncate));
        f.write("#!/bin/sh\necho 'Error executing command as another user: " + pkexec
                + "' >&2\necho 'grassfield-connect-set: not allowed: the authentication was cancelled or refused, or no authentication agent answered' >&2\nexit "
                + QByteArray::number(code) + "\n");
        f.close();
        EXPECT_TRUE(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
        Answers seen;
        Backend backend;
        backend.setConnectSet(program);
        seen.listen(backend);
        const QString tag = QStringLiteral("connect.turn.act");
        EXPECT_TRUE(backend.act(QStringLiteral("connect on"), {QStringLiteral("/usr/lib/grassfield/grassfield-connect-set"), QStringLiteral("on")}, tag));
        EXPECT_TRUE(spinUntil([&] { return seen.finished.value(tag) >= 1; }));
        EXPECT_FALSE(seen.ok.value(tag));
        return seen.reason.value(tag);
    };
    EXPECT_EQ(turnOn("Request dismissed", 6), QStringLiteral("\u0001cancelled"));
    EXPECT_EQ(turnOn("Not authorized", 6), QStringLiteral("not allowed: the system refused the request"));
    EXPECT_EQ(turnOn("No authentication agent found.", 6), QStringLiteral("not allowed: the system refused the request"));
    EXPECT_EQ(turnOn("Request dismissed", 3), QStringLiteral("another installation is running")) << "only for the refusal";
}

// Default web browser (ADR-0055 D-6): the two files the row writes, nothing else; a dev session writes only under <worktree>/.dev
// (ADR-0019), never the owner's ~/.config or state folder (review of PR #38, MED-4); a file that is not valid UTF-8 is not read as text.
TEST_F(BackendTest, TheDefaultBrowserRowWritesItsTwoFilesAndNothingElse)
{
    EnvGuard env{"XDG_CONFIG_HOME", "GRASSFIELD_STATE_HOME", "GRASSFIELD_SESSION"};
    qputenv("XDG_CONFIG_HOME", QFile::encodeName(scratch(QStringLiteral("cfg"))));
    qputenv("GRASSFIELD_STATE_HOME", QFile::encodeName(scratch(QStringLiteral("state"))));
    Backend backend;
    const QString list = scratch(QStringLiteral("cfg")) + QStringLiteral("/grassfield-mimeapps.list");
    const QString record = scratch(QStringLiteral("state")) + QStringLiteral("/default-apps.state");
    EXPECT_EQ(backend.xdgConfigDir(), scratch(QStringLiteral("cfg")));
    EXPECT_EQ(backend.grassfieldStateDir(), scratch(QStringLiteral("state")));
    EXPECT_EQ(backend.writeDefaultAppsFile(list, QStringLiteral("[Default Applications]\n")), QString());
    EXPECT_EQ(backend.writeDefaultAppsFile(record, QStringLiteral("web.state=user\n")), QString());
    EXPECT_TRUE(QFileInfo::exists(list) && QFileInfo::exists(record));
    // nothing else: the user's own mimeapps.list, another name, a path out of the folder, a link
    for (const QString &other : {scratch(QStringLiteral("cfg")) + QStringLiteral("/mimeapps.list"), scratch(QStringLiteral("cfg")) + QStringLiteral("/../cfg/grassfield-mimeapps.list"),
                                 scratch(QStringLiteral("elsewhere")) + QStringLiteral("/grassfield-mimeapps.list"), scratch(QStringLiteral("cfg")) + QStringLiteral("/hyprland-mimeapps.list"),
                                 QStringLiteral("relative/default-apps.state")})
        EXPECT_EQ(backend.writeDefaultAppsFile(other, QStringLiteral("x")), QStringLiteral("refused")) << qPrintable(other);
    EXPECT_FALSE(QFileInfo::exists(scratch(QStringLiteral("cfg")) + QStringLiteral("/mimeapps.list")));
    QFile::remove(list);
    ASSERT_TRUE(QFile::link(scratch(QStringLiteral("dotfiles-list")), list));
    EXPECT_EQ(backend.writeDefaultAppsFile(list, QStringLiteral("x")), QStringLiteral("refused")) << "a link is never written through";
}

// Default Apps (owner report 2026-11-22): the kinds and Mail go to the session list through Files' writer, every other line kept
// and any application accepted (one whose desktop file lists none of the types: Other…); the terminal goes to
// grassfield-xdg-terminals.list; nothing malformed is written, nor anything through a link.
TEST_F(BackendTest, DefaultAppsWriteTheSessionListAndTheSessionTerminal)
{
    EnvGuard env{"XDG_CONFIG_HOME", "GRASSFIELD_STATE_HOME", "GRASSFIELD_DEV", "GRASSFIELD_SESSION"};
    qunsetenv("GRASSFIELD_DEV");
    qputenv("XDG_CONFIG_HOME", QFile::encodeName(scratch(QStringLiteral("dacfg"))));
    qputenv("GRASSFIELD_STATE_HOME", QFile::encodeName(scratch(QStringLiteral("dastate"))));
    Backend backend;
    const QString list = backend.xdgConfigDir() + QStringLiteral("/grassfield-mimeapps.list");
    ASSERT_TRUE(QDir().mkpath(backend.xdgConfigDir()));
    {
        QFile f(list);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write("# mine\n[Default Applications]\ntext/html=sanaga.desktop;\n\n[Added Associations]\nimage/png=x.desktop;\n");
    }
    const QStringList docs{QStringLiteral("application/vnd.openxmlformats-officedocument.wordprocessingml.document"), QStringLiteral("application/msword")};
    EXPECT_EQ(backend.setDefaultApps(docs, QStringLiteral("webapp-docs.desktop")), QString());
    QFile f(list);
    ASSERT_TRUE(f.open(QIODevice::ReadOnly));
    const QString text = QString::fromUtf8(f.readAll());
    f.close();
    EXPECT_TRUE(text.contains(QStringLiteral("application/msword=webapp-docs.desktop;"))) << qPrintable(text);
    EXPECT_TRUE(text.contains(QStringLiteral("wordprocessingml.document=webapp-docs.desktop;"))) << qPrintable(text);
    EXPECT_TRUE(text.contains(QStringLiteral("text/html=sanaga.desktop;")) && text.contains(QStringLiteral("# mine"))
                && text.contains(QStringLiteral("[Added Associations]\nimage/png=x.desktop;"))) << qPrintable(text);
    for (const auto &bad : {QPair<QStringList, QString>{docs, QStringLiteral("../evil.desktop")}, {docs, QStringLiteral("evil")},
                            {QStringList{QStringLiteral("not a type")}, QStringLiteral("a.desktop")}, {QStringList{}, QStringLiteral("a.desktop")}})
        EXPECT_NE(backend.setDefaultApps(bad.first, bad.second), QString()) << qPrintable(bad.second);

    EXPECT_EQ(backend.setDefaultTerminal(QStringLiteral("com.mitchellh.ghostty.desktop")), QString());
    const QVariantMap term = backend.readText(backend.xdgConfigDir() + QStringLiteral("/grassfield-xdg-terminals.list"));
    EXPECT_TRUE(term.value(QStringLiteral("text")).toString().endsWith(QStringLiteral("\ncom.mitchellh.ghostty.desktop\n")));
    EXPECT_EQ(backend.setDefaultTerminal(QStringLiteral("../x.desktop")), QStringLiteral("refused"));
    EXPECT_FALSE(QFileInfo::exists(backend.xdgConfigDir() + QStringLiteral("/xdg-terminals.list"))) << "Omarchy's own list is never written";
    QFile::remove(list);
    ASSERT_TRUE(QFile::link(scratch(QStringLiteral("dotfiles-list")), list));
    EXPECT_EQ(backend.setDefaultApps(docs, QStringLiteral("a.desktop")), QStringLiteral("refused")) << "a link is never written through";
}

TEST_F(BackendTest, ADevSessionNeverWritesTheDefaultBrowserFilesOutsideDev)
{
    EnvGuard env{"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "XDG_CONFIG_HOME", "GRASSFIELD_STATE_HOME"};
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    // The owner's real folders (here: scratch ones that are not under the worktree's .dev): refused, nothing created.
    qputenv("XDG_CONFIG_HOME", QFile::encodeName(scratch(QStringLiteral("realcfg"))));
    qputenv("GRASSFIELD_STATE_HOME", QFile::encodeName(scratch(QStringLiteral("realstate"))));
    {
        Backend dev;
        EXPECT_EQ(dev.writeDefaultAppsFile(dev.xdgConfigDir() + QStringLiteral("/grassfield-mimeapps.list"), QStringLiteral("x")), QStringLiteral("refused"));
        EXPECT_EQ(dev.writeDefaultAppsFile(dev.grassfieldStateDir() + QStringLiteral("/default-apps.state"), QStringLiteral("x")), QStringLiteral("refused"));
        EXPECT_FALSE(QFileInfo::exists(scratch(QStringLiteral("realcfg"))));
        EXPECT_FALSE(QFileInfo::exists(scratch(QStringLiteral("realstate"))));
    }
    // The isolated ones, under <worktree>/.dev (the test binary sits in <worktree>/.dev/build): written.
    const QString root = QDir(QCoreApplication::applicationDirPath() + QStringLiteral("/../..")).canonicalPath();
    const QString inside = root + QStringLiteral("/.dev/default-browser-test-") + QString::number(QCoreApplication::applicationPid());
    ASSERT_TRUE(QDir().mkpath(inside));
    qputenv("XDG_CONFIG_HOME", QFile::encodeName(inside + QStringLiteral("/cfg")));
    qputenv("GRASSFIELD_STATE_HOME", QFile::encodeName(inside + QStringLiteral("/state")));
    {
        Backend dev;
        EXPECT_EQ(dev.writeDefaultAppsFile(dev.xdgConfigDir() + QStringLiteral("/grassfield-mimeapps.list"), QStringLiteral("x")), QString());
        EXPECT_EQ(dev.writeDefaultAppsFile(dev.grassfieldStateDir() + QStringLiteral("/default-apps.state"), QStringLiteral("x")), QString());
    }
    QDir(inside).removeRecursively();
}

TEST_F(BackendTest, ATextFileThatIsNotUtf8IsNotReadAsText)
{
    Backend backend;
    const QString good = scratch(QStringLiteral("good.list"));
    const QString bad = scratch(QStringLiteral("bad.list"));
    {
        QFile f(good);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write("# caf\xc3\xa9\n[Default Applications]\n");
    }
    {
        QFile f(bad);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write("# caf\xe9\n[Default Applications]\n");
    }
    const QVariantMap ok = backend.readText(good);
    EXPECT_TRUE(ok.value(QStringLiteral("ok")).toBool());
    EXPECT_EQ(ok.value(QStringLiteral("text")).toString(), QStringLiteral("# café\n[Default Applications]\n"));
    const QVariantMap refused = backend.readText(bad);
    EXPECT_TRUE(refused.value(QStringLiteral("exists")).toBool());
    EXPECT_FALSE(refused.value(QStringLiteral("ok")).toBool()) << "Latin-1 bytes are not decoded into replacement characters and rewritten";
    EXPECT_TRUE(refused.value(QStringLiteral("text")).toString().isEmpty());
}

// Default web browser: a desktop entry whose program is gone is never offered. A program exists as GLib resolves it: an absolute path to an
// executable regular file, or a name found in $PATH (here the scratch folder of fake commands).
TEST_F(BackendTest, AProgramExistsAsGlibResolvesIt)
{
    Backend backend;
    EXPECT_TRUE(backend.programExists(QStringLiteral("gf-fake-query"))) << "a name of $PATH";
    EXPECT_TRUE(backend.programExists(scratch(QStringLiteral("gf-fake-query")))) << "an absolute path to an executable file";
    EXPECT_FALSE(backend.programExists(QStringLiteral("no-such-program-anywhere")));
    EXPECT_FALSE(backend.programExists(QStringLiteral("/nonexistent/bin/gone")));
    EXPECT_FALSE(backend.programExists(scratch(QString()))) << "a directory";
    {
        QFile f(scratch(QStringLiteral("plain-file")));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write("x");
    }
    EXPECT_FALSE(backend.programExists(scratch(QStringLiteral("plain-file")))) << "a file that is not executable";
    EXPECT_FALSE(backend.programExists(QString()));
    EXPECT_FALSE(backend.programExists(QStringLiteral("dir/relative"))) << "a relative path is no program";
    EXPECT_FALSE(backend.programExists(QStringLiteral("a\0b")));
}

// ---- Displays: Keep belongs to the Backend (SP-14) ----

// Keep is taken by the Backend, not the page: displays.conf is written once the shell's state says it kept the trial, whatever
// page is shown then; the shell taking it back first or not answering writes nothing; and a window that closes right after Keep
// still writes it when the shell answers within a moment.
TEST_F(BackendTest, AKeptTrialIsSavedByTheBackendEvenWhenThePageIsGone)
{
    EnvGuard env({"XDG_RUNTIME_DIR", "GRASSFIELD_CONFIG_HOME", "GRASSFIELD_SESSION"});
    qputenv("XDG_RUNTIME_DIR", QFile::encodeName(scratch(QStringLiteral("run"))));
    qputenv("GRASSFIELD_CONFIG_HOME", QFile::encodeName(scratch(QStringLiteral("cfg"))));
    QDir().mkpath(scratch(QStringLiteral("run")));
    const QString state = scratch(QStringLiteral("run/grassfield-displays.json"));
    const QString trialFile = scratch(QStringLiteral("run/grassfield-display-trial.conf"));
    const QString conf = scratch(QStringLiteral("cfg/displays.conf"));
    const QString line = QStringLiteral("v1\tdesc:BOE 0x0BCA\t2880x1800@120.00\t0x0\t2.5\t0");
    const auto publish = [&state](const QString &id, const QString &s) {
        QFile f(state + QStringLiteral(".tmp"));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(QStringLiteral("{\"v\":1,\"monitors\":[],\"backlight\":null,\"trial\":{\"id\":\"%1\",\"state\":\"%2\"}}\n").arg(id, s).toUtf8());
        f.close();
        QFile::remove(state);
        ASSERT_TRUE(QFile::rename(state + QStringLiteral(".tmp"), state));
    };
    const auto read = [](const QString &path) {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
    };
    publish(QStringLiteral("a1b2c3d4"), QStringLiteral("applied"));
    {
        Backend backend;
        QStringList settled;
        QObject::connect(&backend, &Backend::displayKeepSettled, [&settled](const QString &id, const QString &s, const QString &error) {
            settled << id + QLatin1Char(' ') + s + QLatin1Char(' ') + error;
        });
        EXPECT_EQ(backend.keepDisplayTrial(QStringLiteral("a1b2c3d4"), {line}, 5000), QString());
        EXPECT_EQ(read(trialFile), QStringLiteral("kept a1b2c3d4\n"));
        // One Keep at a time.
        EXPECT_FALSE(backend.keepDisplayTrial(QStringLiteral("e5f6a7b8"), {line}, 5000).isEmpty());
        EXPECT_FALSE(QFile::exists(conf)) << "nothing is written before the shell kept it";
        publish(QStringLiteral("a1b2c3d4"), QStringLiteral("kept"));
        ASSERT_TRUE(spinUntil([&] { return !settled.isEmpty(); }));
        EXPECT_EQ(settled, QStringList{QStringLiteral("a1b2c3d4 kept ")});
        EXPECT_TRUE(read(conf).contains(line));

        // Taken back first: nothing written.
        QFile::remove(conf);
        settled.clear();
        publish(QStringLiteral("c1c2c3c4"), QStringLiteral("applied"));
        EXPECT_EQ(backend.keepDisplayTrial(QStringLiteral("c1c2c3c4"), {line}, 5000), QString());
        publish(QStringLiteral("c1c2c3c4"), QStringLiteral("reverted"));
        ASSERT_TRUE(spinUntil([&] { return !settled.isEmpty(); }));
        EXPECT_EQ(settled, QStringList{QStringLiteral("c1c2c3c4 reverted ")});
        EXPECT_FALSE(QFile::exists(conf));

        // No answer: "silent", nothing written.
        settled.clear();
        EXPECT_EQ(backend.keepDisplayTrial(QStringLiteral("d1d2d3d4"), {line}, 50), QString());
        ASSERT_TRUE(spinUntil([&] { return !settled.isEmpty(); }));
        EXPECT_EQ(settled, QStringList{QStringLiteral("d1d2d3d4 silent ")});
        EXPECT_FALSE(QFile::exists(conf));
        // A2a-16: the answer comes after all (a busy computer): the display keeps the change, so displays.conf gets it too.
        publish(QStringLiteral("d1d2d3d4"), QStringLiteral("kept"));
        ASSERT_TRUE(spinUntil([&] { return settled.size() >= 2; }));
        EXPECT_EQ(settled.last(), QStringLiteral("d1d2d3d4 kept "));
        EXPECT_TRUE(read(conf).contains(line));
        QFile::remove(conf);
        // Another change is not refused because an old one never got its answer.
        EXPECT_EQ(backend.keepDisplayTrial(QStringLiteral("e1e2e3e4"), {line}, 50), QString());
        ASSERT_TRUE(spinUntil([&] { return settled.size() >= 3; }));
        EXPECT_EQ(backend.keepDisplayTrial(QStringLiteral("e5e6e7e8"), {line}, 5000), QString());
        publish(QStringLiteral("e5e6e7e8"), QStringLiteral("kept"));
        ASSERT_TRUE(spinUntil([&] { return settled.size() >= 4; }));
        EXPECT_EQ(settled.last(), QStringLiteral("e5e6e7e8 kept "));
        QFile::remove(conf);

        // A malformed line is refused before anything is marked.
        EXPECT_FALSE(backend.keepDisplayTrial(QStringLiteral("f1f2f3f4"), {QStringLiteral("v1\tbad")}, 5000).isEmpty());
        EXPECT_NE(read(trialFile), QStringLiteral("kept f1f2f3f4\n"));
    }
    // The window closes right after Keep (no page, no event loop left): the shell's answer, a moment later, still writes it.
    {
        auto backend = std::make_unique<Backend>();
        publish(QStringLiteral("b1b2b3b4"), QStringLiteral("applied"));
        EXPECT_EQ(backend->keepDisplayTrial(QStringLiteral("b1b2b3b4"), {line}, 5000), QString());
        std::thread shell([&publish] {
            QThread::msleep(200);
            publish(QStringLiteral("b1b2b3b4"), QStringLiteral("kept"));
        });
        backend.reset();
        shell.join();
        EXPECT_TRUE(read(conf).contains(line));
    }
}

// ---- Desktop entries off the GUI thread (SP-05) ----

// The applications folders are read on a worker and answered on this thread, in folder order; with a needle only the names one
// of whose copies holds it come back, every copy of them (a user's copy without the category still hides the system's); a file
// changed since is read again.
TEST_F(BackendTest, DesktopEntriesAreReadOnAWorkerAndAnsweredHere)
{
    const QString user = scratch(QStringLiteral("apps-user"));
    const QString system = scratch(QStringLiteral("apps-system"));
    QDir().mkpath(user);
    QDir().mkpath(system);
    const auto write = [](const QString &path, const QByteArray &text) {
        QFile f(path);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly | QIODevice::Truncate));
        f.write(text);
    };
    write(system + QStringLiteral("/firefox.desktop"), "[Desktop Entry]\nType=Application\nName=Firefox\nCategories=Network;WebBrowser;\n");
    write(system + QStringLiteral("/editor.desktop"), "[Desktop Entry]\nType=Application\nName=Editor\n");
    write(user + QStringLiteral("/firefox.desktop"), "[Desktop Entry]\nHidden=true\n");
    write(user + QStringLiteral("/notes.txt"), "not an entry");

    Backend backend;
    QList<QPair<QString, QVariantList>> answers;
    QObject::connect(&backend, &Backend::desktopEntriesRead, [&answers](const QString &tag, const QVariantList &entries) { answers.append({tag, entries}); });
    const QThread *gui = QThread::currentThread();
    const QThread *answeredOn = nullptr;
    QObject::connect(&backend, &Backend::desktopEntriesRead, [&answeredOn] { answeredOn = QThread::currentThread(); });

    backend.readDesktopEntries({user, system}, QStringLiteral("all"));
    EXPECT_TRUE(answers.isEmpty()) << "answered later, never during the call";
    ASSERT_TRUE(spinUntil([&] { return answers.size() == 1; }));
    EXPECT_EQ(answeredOn, gui);
    EXPECT_EQ(answers[0].first, QStringLiteral("all"));
    QStringList seen;
    for (const QVariant &v : answers[0].second)
        seen << v.toMap().value(QStringLiteral("dir")).toString().section(QLatin1Char('/'), -1) + QLatin1Char(':') + v.toMap().value(QStringLiteral("file")).toString();
    EXPECT_EQ(seen, (QStringList{QStringLiteral("apps-user:firefox.desktop"), QStringLiteral("apps-system:editor.desktop"), QStringLiteral("apps-system:firefox.desktop")}));

    backend.readDesktopEntries({user, system}, QStringLiteral("browsers"), QStringLiteral("WebBrowser"));
    ASSERT_TRUE(spinUntil([&] { return answers.size() == 2; }));
    seen.clear();
    for (const QVariant &v : answers[1].second)
        seen << v.toMap().value(QStringLiteral("file")).toString() + QLatin1Char('=') + v.toMap().value(QStringLiteral("text")).toString().section(QLatin1Char('\n'), 1, 1);
    EXPECT_EQ(seen, (QStringList{QStringLiteral("firefox.desktop=Hidden=true"), QStringLiteral("firefox.desktop=Type=Application")}));

    // Changed since (another size): read again, not taken from the run's cache.
    write(system + QStringLiteral("/editor.desktop"), "[Desktop Entry]\nType=Application\nName=Editor\nCategories=WebBrowser;\n");
    backend.readDesktopEntries({system}, QStringLiteral("again"), QStringLiteral("WebBrowser"));
    ASSERT_TRUE(spinUntil([&] { return answers.size() == 3; }));
    EXPECT_EQ(answers[2].second.size(), 2);
}

// A Backend that goes while a read runs is never answered (the worker posts nowhere).
TEST_F(BackendTest, ADesktopEntriesReadOutlivesNoBackend)
{
    const QString dir = scratch(QStringLiteral("apps-many"));
    QDir().mkpath(dir);
    for (int i = 0; i < 300; ++i) {
        QFile f(dir + QStringLiteral("/app%1.desktop").arg(i));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write("[Desktop Entry]\nType=Application\nName=App\n");
    }
    int answered = 0;
    {
        Backend backend;
        QObject::connect(&backend, &Backend::desktopEntriesRead, [&answered] { ++answered; });
        backend.readDesktopEntries({dir}, QStringLiteral("all"));
    }
    QThreadPool::globalInstance()->waitForDone(5000);
    QCoreApplication::processEvents();
    EXPECT_EQ(answered, 0);
}

// ---- Change signals instead of polls (the audit's notes) ----

namespace {
struct SystemBusDaemon {
    QProcess daemon;
    QString address;
    SystemBusDaemon()
    {
        // The fixture's PATH holds only fake commands: the daemon is looked up where the system keeps it.
        const QString program = QStandardPaths::findExecutable(QStringLiteral("dbus-daemon"), {QStringLiteral("/usr/bin"), QStringLiteral("/usr/sbin"), QStringLiteral("/bin")});
        if (program.isEmpty())
            return;
        daemon.start(program, {QStringLiteral("--session"), QStringLiteral("--nofork"), QStringLiteral("--print-address=1")});
        if (daemon.waitForStarted(3000) && daemon.waitForReadyRead(3000))
            address = QString::fromUtf8(daemon.readLine()).trimmed();
    }
    ~SystemBusDaemon()
    {
        daemon.kill();
        daemon.waitForFinished(3000);
    }
};

// One daemon, both buses, for the tests below: libdbus reads the two addresses once per process, at its first connection by bus type.
class BackendBusTest : public BackendTest
{
protected:
    static void SetUpTestSuite() { bus = std::make_unique<SystemBusDaemon>(); }
    static void TearDownTestSuite() { bus.reset(); }
    void SetUp() override
    {
        BackendTest::SetUp();
        if (bus->address.isEmpty())
            GTEST_SKIP() << "no dbus-daemon here";
        qputenv("DBUS_SYSTEM_BUS_ADDRESS", bus->address.toUtf8());
        qputenv("DBUS_SESSION_BUS_ADDRESS", bus->address.toUtf8());
    }
    static inline std::unique_ptr<SystemBusDaemon> bus;

private:
    EnvGuard m_env{{"DBUS_SYSTEM_BUS_ADDRESS", "DBUS_SESSION_BUS_ADDRESS"}};
};
} // namespace

// The pages follow NetworkManager's, BlueZ's and UPower's change signals: busSignals turns true once subscribed (the pages then
// stop polling), a change is announced at once, and a burst of changes (an access point's strength at every scan) is one more
// announcement after the window, not one per signal. A service not followed is not announced.
TEST_F(BackendBusTest, ChangeSignalsOfTheSystemServicesAreFollowedAndCoalesced)
{
    QDBusConnection nm = QDBusConnection::connectToBus(bus->address, QStringLiteral("fake-nm"));
    ASSERT_TRUE(nm.isConnected());
    ASSERT_TRUE(nm.registerService(QStringLiteral("org.freedesktop.NetworkManager")));
    QDBusConnection upower = QDBusConnection::connectToBus(bus->address, QStringLiteral("fake-upower"));
    ASSERT_TRUE(upower.registerService(QStringLiteral("org.freedesktop.UPower")));
    const auto changed = [](QDBusConnection &c, const QString &path, const QString &iface) {
        QDBusMessage m = QDBusMessage::createSignal(path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"));
        m << iface << QVariantMap{{QStringLiteral("Strength"), QVariant::fromValue<uchar>(40)}} << QStringList{};
        c.send(m);
    };
    {
        Backend backend;
        QStringList announced;
        QObject::connect(&backend, &Backend::busChanged, [&announced](const QString &what) { announced << what; });
        EXPECT_FALSE(backend.busSignals());
        backend.followBus(QStringLiteral("nm"));
        ASSERT_TRUE(spinUntil([&] { return backend.busSignals(); }));
        changed(nm, QStringLiteral("/org/freedesktop/NetworkManager/AccessPoint/7"), QStringLiteral("org.freedesktop.NetworkManager.AccessPoint"));
        ASSERT_TRUE(spinUntil([&] { return announced.size() == 1; }));
        EXPECT_EQ(announced, QStringList{QStringLiteral("nm")});
        for (int i = 0; i < 10; ++i)
            changed(nm, QStringLiteral("/org/freedesktop/NetworkManager/AccessPoint/%1").arg(i), QStringLiteral("org.freedesktop.NetworkManager.AccessPoint"));
        // UPower is not followed: nothing for it.
        changed(upower, QStringLiteral("/org/freedesktop/UPower/devices/DisplayDevice"), QStringLiteral("org.freedesktop.UPower.Device"));
        spinUntil([] { return false; }, 500);
        EXPECT_EQ(announced.size(), 1) << "a burst waits for the window";
        ASSERT_TRUE(spinUntil([&] { return announced.size() == 2; }, 4000));
        spinUntil([] { return false; }, 2000);
        EXPECT_EQ(announced, (QStringList{QStringLiteral("nm"), QStringLiteral("nm")}));
    }
    QDBusConnection::disconnectFromBus(QStringLiteral("fake-nm"));
    QDBusConnection::disconnectFromBus(QStringLiteral("fake-upower"));
}

// Connect (ADR-0103): its service's Changed on the session bus, and the service coming or going; no other name's, and none of the
// system bus's pages is told.
TEST_F(BackendBusTest, ConnectsServiceIsFollowedOnTheSessionBus)
{
    QDBusConnection service = QDBusConnection::connectToBus(bus->address, QStringLiteral("fake-connect"));
    ASSERT_TRUE(service.isConnected());
    {
        Backend backend;
        QStringList announced;
        QObject::connect(&backend, &Backend::busChanged, [&announced](const QString &what) { announced << what; });
        backend.followBus(QStringLiteral("connect"));
        ASSERT_TRUE(spinUntil([&] { return backend.connectSignals(); }));
        EXPECT_FALSE(backend.busSignals());
        ASSERT_TRUE(service.registerService(QStringLiteral("org.example.Other")));
        spinUntil([] { return false; }, 300);
        EXPECT_TRUE(announced.isEmpty());
        ASSERT_TRUE(service.registerService(QStringLiteral("org.grassfield.Connect1")));
        ASSERT_TRUE(spinUntil([&] { return announced.size() == 1; }));
        spinUntil([] { return false; }, 300);
        service.send(QDBusMessage::createSignal(QStringLiteral("/org/grassfield/Connect1"), QStringLiteral("org.grassfield.Connect1"), QStringLiteral("Changed")));
        ASSERT_TRUE(spinUntil([&] { return announced.size() == 2; }));
        spinUntil([] { return false; }, 300);
        ASSERT_TRUE(service.unregisterService(QStringLiteral("org.grassfield.Connect1")));
        ASSERT_TRUE(spinUntil([&] { return announced.size() == 3; }));
        EXPECT_EQ(announced, (QStringList{QStringLiteral("connect"), QStringLiteral("connect"), QStringLiteral("connect")}));
    }
    QDBusConnection::disconnectFromBus(QStringLiteral("fake-connect"));
}

// Without a system bus nothing is followed: the pages keep their polls. A suite of its own, after BackendBusTest: the address of
// whichever connects first is the process's (above), and that daemon is gone by now.
class BackendNoBusTest : public BackendTest
{
};
TEST_F(BackendNoBusTest, WithoutASystemBusThePagesKeepPolling)
{
    EnvGuard env({"DBUS_SYSTEM_BUS_ADDRESS"});
    qputenv("DBUS_SYSTEM_BUS_ADDRESS", "unix:path=/nonexistent/gf-no-bus");
    Backend backend;
    backend.followBus(QStringLiteral("bt"));
    spinUntil([] { return false; }, 500);
    EXPECT_FALSE(backend.busSignals());
}

// Storage's package sizes are added up here, the page gets a number (the audit's notes: pacman's megabyte was parsed in JS on
// the GUI thread).
TEST(BackendInstalledSize, TheInstalledSizeLinesAreAddedUp)
{
    EXPECT_EQ(Backend::installedBytes("Name            : a\nInstalled Size  : 1.50 GiB\nName : b\nInstalled Size  : 512.00 KiB\nInstalled Size  : 10 B\n"),
              qint64(std::llround(1.5 * 1073741824 + 512 * 1024 + 10)));
    EXPECT_EQ(Backend::installedBytes(""), 0);
    EXPECT_EQ(Backend::installedBytes("Installed Size  : 3 parsecs\nInstalled Sizes : 4 KiB\nInstalled Size  : -1 KiB\n"), 0);
}

// General > Backups (ADR-0104): the request goes to the program's standard input, never to its arguments; its JSON answer comes back
// whatever the exit status; one change at a time per tag.
TEST_F(BackendTest, ABackupRequestGoesThroughTheStandardInput)
{
    QFile f(scratch(QStringLiteral("backup-tool")));
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write("#!/bin/sh\necho \"$*\" >> '" + QFile::encodeName(scratch(QStringLiteral("backup.args"))) + "'\n/usr/bin/cat > '" + QFile::encodeName(scratch(QStringLiteral("backup.stdin")))
            + "'\necho '{\"ok\":false,\"reason\":\"full\"}'\nexit 1\n");
    f.close();
    ASSERT_TRUE(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
    const auto read = [this](const char *name) {
        QFile file(scratch(QLatin1String(name)));
        return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
    };
    Backend backend;
    backend.setBackupTool(f.fileName());
    QStringList answers;
    QObject::connect(&backend, &Backend::finished, &backend, [&](const QString &tag, bool ok, const QString &out) { answers << tag + (ok ? QStringLiteral("+") : QStringLiteral("-")) + out.trimmed(); });
    const QString tag = QStringLiteral("backup.setup.act");
    const QVariantMap request{{QStringLiteral("kind"), QStringLiteral("s3")}, {QStringLiteral("secretKey"), QStringLiteral("hush")}};
    ASSERT_TRUE(backend.backup(QStringLiteral("setup"), {}, request, tag));
    EXPECT_TRUE(backend.pendingActions().contains(tag));
    EXPECT_FALSE(backend.backup(QStringLiteral("setup"), {}, request, tag)) << "one at a time";
    ASSERT_TRUE(spinUntil([&] { return !answers.isEmpty(); }));
    EXPECT_EQ(answers, QStringList{tag + QStringLiteral("-{\"ok\":false,\"reason\":\"full\"}")});
    EXPECT_TRUE(backend.pendingActions().isEmpty());
    EXPECT_EQ(read("backup.args"), "setup\n");
    EXPECT_EQ(QJsonDocument::fromJson(read("backup.stdin")).object().value(QStringLiteral("secretKey")).toString(), QStringLiteral("hush"));

    // Refused before anything starts.
    EXPECT_FALSE(backend.backup(QStringLiteral("run"), {}, {}, tag));
    EXPECT_FALSE(backend.backup(QStringLiteral("set"), {}, {}, tag));
    // A program that is not there answers too: the pane never waits for good.
    backend.setBackupTool(scratch(QStringLiteral("gone")));
    answers.clear();
    ASSERT_TRUE(backend.backup(QStringLiteral("state"), {}, {}, QStringLiteral("backup.state")));
    ASSERT_TRUE(spinUntil([&] { return !answers.isEmpty(); }));
    EXPECT_EQ(answers.first(), QStringLiteral("backup.state-{\"ok\":false,\"reason\":\"program\"}"));
}

// A dev session reads the state (a canned one) and changes nothing.
// ADR-0105: the root helper's command line, its answer whatever the exit status, and pkexec's two refusals.
TEST_F(BackendTest, ASnapshotVerbGoesThroughPkexecAndItsRefusalsAreNamed)
{
    QFile f(scratch(QStringLiteral("elevator")));
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write("#!/bin/sh\necho \"$*\" >> '" + QFile::encodeName(scratch(QStringLiteral("elevator.args")))
            + "'\ncase $2 in list) echo '{\"ok\":true}' ;; create) echo '{\"ok\":false,\"reason\":\"snapper\"}'; exit 1 ;; boot) exit $((124 + $3)) ;; esac\n");
    f.close();
    ASSERT_TRUE(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
    Backend backend;
    backend.setElevator(f.fileName());
    QStringList answers;
    QObject::connect(&backend, &Backend::finished, &backend, [&](const QString &, bool ok, const QString &out) { answers << (ok ? QStringLiteral("+") : QStringLiteral("-")) + out.trimmed(); });
    const QString tag = QStringLiteral("snapshots.act");
    const auto ask = [&](const QString &verb, int number) {
        answers.clear();
        return backend.snapshots(verb, number, tag) && spinUntil([&] { return !answers.isEmpty(); }) ? answers.first() : QString();
    };
    ASSERT_TRUE(backend.snapshots(QStringLiteral("list"), 0, tag));
    EXPECT_TRUE(backend.pendingActions().contains(tag));
    EXPECT_FALSE(backend.snapshots(QStringLiteral("list"), 0, tag)) << "one at a time";
    ASSERT_TRUE(spinUntil([&] { return !answers.isEmpty(); }));
    EXPECT_EQ(answers, QStringList{QStringLiteral("+{\"ok\":true}")});
    EXPECT_TRUE(backend.pendingActions().isEmpty());
    EXPECT_EQ(ask(QStringLiteral("create"), 0), QStringLiteral("-{\"ok\":false,\"reason\":\"snapper\"}"));
    EXPECT_EQ(ask(QStringLiteral("boot"), 2), QStringLiteral("-{\"ok\":false,\"reason\":\"cancelled\"}"));
    EXPECT_EQ(ask(QStringLiteral("boot"), 3), QStringLiteral("-{\"ok\":false,\"reason\":\"denied\"}"));
    EXPECT_FALSE(backend.snapshots(QStringLiteral("restore"), 1, tag));
    EXPECT_FALSE(backend.snapshots(QStringLiteral("boot"), 0, tag));
    QFile args(scratch(QStringLiteral("elevator.args")));
    ASSERT_TRUE(args.open(QIODevice::ReadOnly));
    const QByteArray helper("/usr/lib/grassfield/grassfield-snapshot-helper ");
    EXPECT_EQ(args.readAll(), helper + "list\n" + helper + "create\n" + helper + "boot 2\n" + helper + "boot 3\n");
    backend.setElevator(scratch(QStringLiteral("gone")));
    EXPECT_EQ(ask(QStringLiteral("list"), 0), QStringLiteral("-{\"ok\":false,\"reason\":\"program\"}"));
}

TEST_F(BackendTest, ADevSessionRunsNoSnapshotVerb)
{
    EnvGuard env({"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "GRASSFIELD_SNAPSHOT_FIXTURE"});
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    qunsetenv("GRASSFIELD_SNAPSHOT_FIXTURE");
    Backend backend;
    backend.setElevator(QStringLiteral("/bin/false"));
    for (const QString &verb : {QStringLiteral("list"), QStringLiteral("create")})
        EXPECT_FALSE(backend.snapshots(verb, 0, QStringLiteral("snapshots.act")));
    QFile f(scratch(QStringLiteral("snapshots.json")));
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write("{\"ok\":true}");
    f.close();
    qputenv("GRASSFIELD_SNAPSHOT_FIXTURE", QFile::encodeName(f.fileName()));
    QStringList answers;
    QObject::connect(&backend, &Backend::finished, &backend, [&](const QString &, bool, const QString &out) { answers << out; });
    EXPECT_TRUE(backend.snapshotTool());
    EXPECT_FALSE(backend.snapshots(QStringLiteral("boot"), 2, QStringLiteral("snapshots.act")));
    ASSERT_TRUE(backend.snapshots(QStringLiteral("list"), 0, QStringLiteral("snapshots.act")));
    ASSERT_TRUE(spinUntil([&] { return !answers.isEmpty(); }));
    EXPECT_EQ(answers, QStringList{QStringLiteral("{\"ok\":true}")});
}

// Agenda (ADR-0113): as for the backups, the password goes to the standard input and nowhere else.
TEST_F(BackendTest, AnAgendaRequestGoesThroughTheStandardInput)
{
    QFile f(scratch(QStringLiteral("agenda-tool")));
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write("#!/bin/sh\necho \"$*\" >> '" + QFile::encodeName(scratch(QStringLiteral("agenda.args"))) + "'\n/usr/bin/cat > '" + QFile::encodeName(scratch(QStringLiteral("agenda.stdin")))
            + "'\necho '{\"ok\":false,\"why\":\"refused\"}'\nexit 1\n");
    f.close();
    ASSERT_TRUE(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
    const auto read = [this](const char *name) {
        QFile file(scratch(QLatin1String(name)));
        return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
    };
    Backend backend;
    backend.setAgendaTool(f.fileName());
    EXPECT_TRUE(backend.agendaTool());
    QStringList answers;
    QObject::connect(&backend, &Backend::finished, &backend, [&](const QString &tag, bool ok, const QString &out) { answers << tag + (ok ? QStringLiteral("+") : QStringLiteral("-")) + out.trimmed(); });
    const QString tag = QStringLiteral("agenda.add.act");
    const QVariantMap request{{QStringLiteral("kind"), QStringLiteral("caldav")}, {QStringLiteral("password"), QStringLiteral("hush")}};
    ASSERT_TRUE(backend.agenda(QStringLiteral("add"), {}, request, tag));
    EXPECT_FALSE(backend.agenda(QStringLiteral("add"), {}, request, tag)) << "one at a time";
    ASSERT_TRUE(spinUntil([&] { return !answers.isEmpty(); }));
    EXPECT_EQ(answers, QStringList{tag + QStringLiteral("-{\"ok\":false,\"why\":\"refused\"}")});
    EXPECT_EQ(read("agenda.args"), "add\n");
    EXPECT_EQ(QJsonDocument::fromJson(read("agenda.stdin")).object().value(QStringLiteral("password")).toString(), QStringLiteral("hush"));
    EXPECT_FALSE(backend.agenda(QStringLiteral("refresh"), {}, {}, tag)) << "the shell's";
    EXPECT_FALSE(backend.agenda(QStringLiteral("events"), {}, {}, tag));
}

TEST_F(BackendTest, ADevSessionChangesNoAccount)
{
    EnvGuard env({"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "GRASSFIELD_AGENDA_FIXTURE"});
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    QFile f(scratch(QStringLiteral("accounts.json")));
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write("{\"accounts\":[]}");
    f.close();
    qputenv("GRASSFIELD_AGENDA_FIXTURE", QFile::encodeName(f.fileName()));
    Backend backend;
    backend.setAgendaTool(scratch(QStringLiteral("gone")));
    EXPECT_TRUE(backend.agendaTool());
    QStringList answers;
    QObject::connect(&backend, &Backend::finished, &backend, [&](const QString &, bool, const QString &out) { answers << out; });
    EXPECT_FALSE(backend.agenda(QStringLiteral("refresh"), {QStringLiteral("--asked")}, {}, QStringLiteral("agenda.refresh.act")));
    EXPECT_FALSE(backend.agenda(QStringLiteral("add"), {}, {{QStringLiteral("kind"), QStringLiteral("file")}}, QStringLiteral("agenda.add.act")));
    ASSERT_TRUE(backend.agenda(QStringLiteral("accounts"), {}, {}, QStringLiteral("agenda.accounts")));
    ASSERT_TRUE(spinUntil([&] { return !answers.isEmpty(); }));
    EXPECT_EQ(answers, QStringList{QStringLiteral("{\"accounts\":[]}")});
}

TEST_F(BackendTest, ADevSessionChangesNoBackup)
{
    EnvGuard env({"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "GRASSFIELD_BACKUP_FIXTURE"});
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    QFile f(scratch(QStringLiteral("state.json")));
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write("{\"ok\":true}");
    f.close();
    qputenv("GRASSFIELD_BACKUP_FIXTURE", QFile::encodeName(f.fileName()));
    Backend backend;
    backend.setBackupTool(scratch(QStringLiteral("gone")));
    EXPECT_TRUE(backend.backupTool());
    QStringList answers;
    QObject::connect(&backend, &Backend::finished, &backend, [&](const QString &, bool, const QString &out) { answers << out; });
    EXPECT_FALSE(backend.backup(QStringLiteral("now"), {}, {}, QStringLiteral("backup.act")));
    EXPECT_FALSE(backend.backup(QStringLiteral("setup"), {}, {{QStringLiteral("kind"), QStringLiteral("folder")}}, QStringLiteral("backup.act")));
    ASSERT_TRUE(backend.backup(QStringLiteral("state"), {}, {}, QStringLiteral("backup.state")));
    ASSERT_TRUE(spinUntil([&] { return !answers.isEmpty(); }));
    EXPECT_EQ(answers, QStringList{QStringLiteral("{\"ok\":true}")});
}
