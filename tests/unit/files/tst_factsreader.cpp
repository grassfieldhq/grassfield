// Unit tests for apps/files/src/factsreader.{h,cpp} (gtest): what a file says of itself is read away from the interface (R-6.13.12), by a
// program that sees nothing but the file (R-6.13.6; ADR-0087): asked once for one state of the file, never for what is not a regular
// file, a program that hangs or says too much is ended, and the sandbox's walls hold. Built and run by scripts/dev/test.sh. The files are
// made only under GRASSFIELD_TEST_TMP; the tests skip without it. The last two also need a kernel that lets bubblewrap work, and ffmpeg.
#include "confine.h"
#include "factsreader.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QThread>

#include <functional>
#include <memory>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#include <gtest/gtest.h>

using namespace FileFacts;

namespace
{
QCoreApplication &app()
{
    static int argc = 1;
    static char name[] = "tst_factsreader";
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

QString valueOf(const QVariantList &rows, const char *key)
{
    for (const QVariant &row : rows) {
        if (row.toMap().value(QStringLiteral("key")).toString() == QLatin1String(key))
            return row.toMap().value(QStringLiteral("value")).toString();
    }
    return {};
}

QString noSandbox()
{
    if (!QFileInfo(QStringLiteral("/usr/bin/bwrap")).isExecutable())
        return QStringLiteral("no bubblewrap here");
    QProcess probe;
    probe.start(QStringLiteral("/usr/bin/bwrap"), {QStringLiteral("--unshare-user"), QStringLiteral("--unshare-net"), QStringLiteral("--unshare-pid"), QStringLiteral("--unshare-cgroup"),
                                                   QStringLiteral("--ro-bind"), QStringLiteral("/"), QStringLiteral("/"), QStringLiteral("--proc"), QStringLiteral("/proc"), QStringLiteral("/usr/bin/true")});
    return probe.waitForFinished() && probe.exitCode() == 0 ? QString() : QStringLiteral("the kernel refuses the namespaces here");
}

class FactsReaderTest : public testing::Test
{
protected:
    void SetUp() override
    {
        app();
        const QString base = qEnvironmentVariable("GRASSFIELD_TEST_TMP");
        if (base.isEmpty() || !QDir::cleanPath(base).contains(QLatin1String("/.dev/")))
            GTEST_SKIP() << "GRASSFIELD_TEST_TMP is not set";
        QDir().mkpath(base);
        m_dir = std::make_unique<QTemporaryDir>(base + QStringLiteral("/facts-XXXXXX"));
        ASSERT_TRUE(m_dir->isValid());
    }
    QString file(const QString &name, const QByteArray &bytes = QByteArray("x"))
    {
        QFile f(m_dir->filePath(name));
        EXPECT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(bytes);
        return f.fileName();
    }
    // A command in the place of the two programs; each start leaves a line in `starts`.
    FactsReader::Means instead(const QString &script)
    {
        FactsReader::Means means;
        means.settleMs = 0;
        means.command = [log = starts(), script](Reader reader, int fd, int) {
            return QStringList{QStringLiteral("/bin/sh"), QStringLiteral("-c"), QStringLiteral("echo \"$2\" $(cat <&$1) >>\"$0\"; ") + script, log, QString::number(fd),
                               reader == Reader::Pdf ? QStringLiteral("pdf") : QStringLiteral("media")};
        };
        return means;
    }
    QString starts() const { return m_dir->filePath(QStringLiteral("starts")); }
    QList<QByteArray> started() const
    {
        QFile f(starts());
        return f.open(QIODevice::ReadOnly) ? f.readAll().trimmed().split('\n') : QList<QByteArray>();
    }

    std::unique_ptr<QTemporaryDir> m_dir;
};
} // namespace

TEST_F(FactsReaderTest, AFileIsReadOnceForEachState)
{
    FactsReader facts(instead(QStringLiteral("echo '{\"format\":{\"duration\":\"61\"}}'")), nullptr);
    int changed = 0;
    QObject::connect(&facts, &FactsReader::changed, [&changed] { ++changed; });
    const QString film = file(QStringLiteral("a.mp4"), "one");
    EXPECT_TRUE(facts.of(film, QStringLiteral("1")).isEmpty()) << "asked, not waited for";
    EXPECT_TRUE(facts.of(film, QStringLiteral("1")).isEmpty());
    ASSERT_TRUE(waitFor([&changed] { return changed > 0; }));
    EXPECT_EQ(valueOf(facts.of(film, QStringLiteral("1")), "duration"), QStringLiteral("1:01"));
    file(QStringLiteral("a.mp4"), "two");
    EXPECT_EQ(valueOf(facts.of(film, QStringLiteral("2")), "duration"), QStringLiteral("1:01")) << "stays in sight while it is read again";
    ASSERT_TRUE(waitFor([this] { return started().size() == 2; }));
    EXPECT_EQ(started(), (QList<QByteArray>{"media one", "media two"})) << "through the file it opened, not its name";
}

TEST_F(FactsReaderTest, OnlyARegularFileIsRead)
{
    FactsReader facts(instead(QStringLiteral("echo '{\"format\":{\"duration\":\"61\"}}'")), nullptr);
    const QString pipe = m_dir->filePath(QStringLiteral("pipe.mp4"));
    ASSERT_EQ(::mkfifo(QFile::encodeName(pipe).constData(), 0600), 0);
    const QString zero = m_dir->filePath(QStringLiteral("zero.mp4"));
    ASSERT_TRUE(QFile::link(QStringLiteral("/dev/zero"), zero));
    for (const QString &path : {pipe, zero, m_dir->filePath(QStringLiteral("gone.mp4")), m_dir->path(), file(QStringLiteral("note.txt")), QString()})
        EXPECT_TRUE(facts.of(path, QStringLiteral("1")).isEmpty());
    // They were asked first: by the time this one is answered they have been seen.
    const QString last = file(QStringLiteral("b.pdf"), "last");
    facts.of(last, QStringLiteral("1"));
    ASSERT_TRUE(waitFor([this] { return !started().isEmpty(); }));
    waitFor([] { return false; }, 200);
    EXPECT_EQ(started(), QList<QByteArray>{"pdf last"});
}

// One that hangs, one that never stops talking, one that fails: no facts, and the next is read.
TEST_F(FactsReaderTest, AProgramThatGoesWrongKeepsNothingWaiting)
{
    for (const char *script : {"exec sleep 60", "exec cat /dev/zero", "echo '{\"format\":{\"duration\":\"61\"}}'; exit 1", "kill -9 $$"}) {
        SCOPED_TRACE(script);
        FactsReader::Means means = instead(QStringLiteral("case $2 in pdf) echo '{\"pages\":3}';; *) %1;; esac").arg(QLatin1String(script)));
        means.deadlineMs = 400;
        FactsReader facts(means, nullptr);
        const QString bad = file(QStringLiteral("bad.mp4")), good = file(QStringLiteral("good.pdf"));
        facts.of(bad, QStringLiteral("1"));
        ASSERT_TRUE(waitFor([this] { return !started().isEmpty(); }));
        facts.of(good, QStringLiteral("1"));
        EXPECT_TRUE(waitFor([&] { return valueOf(facts.of(good, QStringLiteral("1")), "pages") == QLatin1String("3"); }));
        EXPECT_TRUE(facts.of(bad, QStringLiteral("1")).isEmpty());
        QFile::remove(starts());
    }
}

TEST_F(FactsReaderTest, WhatIsShownLastIsReadFirst)
{
    FactsReader::Means means = instead(QStringLiteral("echo '{\"pages\":3}'"));
    means.settleMs = 300;
    FactsReader facts(means, nullptr);
    for (int i = 0; i < 20; ++i) {
        facts.of(file(QStringLiteral("%1.pdf").arg(i), QByteArray::number(i)), QStringLiteral("1"));
        waitFor([] { return false; }, 10);
    }
    ASSERT_TRUE(waitFor([this] { return started().size() >= 8; }));
    waitFor([] { return false; }, 700);
    EXPECT_EQ(started().first(), QByteArray("pdf 19"));
    EXPECT_EQ(started().size(), 8) << "those passed over long ago start no program";
}

// The sandbox as it is given to ffprobe, with a script that tries its walls in ffprobe's place.
TEST_F(FactsReaderTest, TheWallsHold)
{
    if (const QString why = noSandbox(); !why.isEmpty())
        GTEST_SKIP() << qPrintable(why);
    const QString secret = file(QStringLiteral("secret.txt"), "KEEPTHIS");
    const int fd = ::open(QFile::encodeName(file(QStringLiteral("a.pdf"), "what it holds")).constData(), O_RDONLY | O_CLOEXEC);
    const int calls = grassfield::apps::confine::inMemory("calls", grassfield::apps::confine::refusedCalls());
    QStringList c = command(Reader::Media, fd, calls, {});
    c = c.mid(0, c.indexOf(QStringLiteral("/usr/bin/ffprobe"))) << QStringLiteral("/usr/bin/sh") << QStringLiteral("-c")
        << QStringLiteral("exec 2>&1; cat '%1' \"/proc/1/root%1\"; env; echo doc: $(cat /file); echo root: $(ls -A /);"
                          " for f in /x /usr/x /etc/x /dev/x /dev/shm/x /file; do (echo x >$f) 2>/dev/null && echo WROTE $f; done;"
                          " echo net: $(tail -n +3 /proc/net/dev | cut -d: -f1); unshare -U true && echo NAMESPACE; echo procs: $(ls -d /proc/[0-9]* | wc -l);"
                          " echo open: $(ls /proc/$$/fd | tr '\\n' ' '); (sleep 1 & sleep 1 & sleep 1 & sleep 1 & sleep 1 & wait) || echo BOUNDED;"
                          " grep -E '^(CapEff|CapBnd|NoNewPrivs|Seccomp):' /proc/self/status").arg(secret);
    qputenv("GF_TEST_SECRET", "KEEPTHIS");
    QProcess process;
    process.setProcessChannelMode(QProcess::MergedChannels);
    process.setChildProcessModifier([fd, calls] { grassfield::apps::confine::caller({kDataBytes, kCpuSeconds}, {fd, calls, -1}); });
    process.start(c.constFirst(), c.mid(1));
    ASSERT_TRUE(process.waitForFinished());
    qunsetenv("GF_TEST_SECRET");
    ::close(fd);
    ::close(calls);
    const QByteArray said = process.readAll();
    SCOPED_TRACE(said.constData());
    EXPECT_TRUE(said.contains("doc: what it holds\n"));
    EXPECT_FALSE(said.contains("KEEPTHIS")) << "a file, or a variable, of the user's";
    EXPECT_FALSE(said.contains("WROTE"));
    EXPECT_FALSE(said.contains("NAMESPACE"));
    EXPECT_TRUE(said.contains("root: bin dev etc file lib lib64 proc usr\n"));
    EXPECT_TRUE(said.contains("net: lo\n"));
    EXPECT_TRUE(said.contains("BOUNDED") || said.contains("Cannot fork") || said.contains("Resource temporarily unavailable"));
    for (const char *held : {"CapEff:\t0000000000000000\n", "CapBnd:\t0000000000000000\n", "NoNewPrivs:\t1\n", "Seccomp:\t2\n"})
        EXPECT_TRUE(said.contains(held)) << held;
}

TEST_F(FactsReaderTest, FfprobeAnswersFromTheSandbox)
{
    const QString ffmpeg = QStandardPaths::findExecutable(QStringLiteral("ffmpeg"));
    if (ffmpeg.isEmpty() || !QFileInfo(QStringLiteral("/usr/bin/ffprobe")).isExecutable())
        GTEST_SKIP() << "no ffmpeg here";
    if (const QString why = noSandbox(); !why.isEmpty())
        GTEST_SKIP() << qPrintable(why);
    const auto make = [&](const QString &name, const QStringList &how) {
        const QString path = m_dir->filePath(name);
        EXPECT_EQ(QProcess::execute(ffmpeg, QStringList{QStringLiteral("-v"), QStringLiteral("error"), QStringLiteral("-y")} + how + QStringList{path}), 0) << qPrintable(name);
        return path;
    };
    const QStringList picture{QStringLiteral("-f"), QStringLiteral("lavfi"), QStringLiteral("-i"), QStringLiteral("testsrc=size=160x90:rate=5:duration=75")};
    const QStringList tone{QStringLiteral("-f"), QStringLiteral("lavfi"), QStringLiteral("-i"), QStringLiteral("sine=duration=65"), QStringLiteral("-metadata"), QStringLiteral("artist=Manu Dibango")};
    FactsReader::Means means;
    means.settleMs = 0;
    FactsReader facts(means, nullptr);
    for (const QString &film : {make(QStringLiteral("a.mkv"), picture), make(QStringLiteral("a.mp4"), picture)}) {
        ASSERT_TRUE(waitFor([&] { return !facts.of(film, QStringLiteral("1")).isEmpty(); }, 30000)) << qPrintable(film);
        EXPECT_EQ(valueOf(facts.of(film, QStringLiteral("1")), "duration"), QStringLiteral("1:15"));
        EXPECT_EQ(valueOf(facts.of(film, QStringLiteral("1")), "dimensions"), QStringLiteral("160 × 90"));
    }
    for (const QString &song : {make(QStringLiteral("a.flac"), tone), make(QStringLiteral("a.ogg"), tone), make(QStringLiteral("a.mp3"), tone)}) {
        ASSERT_TRUE(waitFor([&] { return !facts.of(song, QStringLiteral("1")).isEmpty(); }, 30000)) << qPrintable(song);
        EXPECT_EQ(valueOf(facts.of(song, QStringLiteral("1")), "duration"), QStringLiteral("1:05")) << qPrintable(song);
        EXPECT_EQ(valueOf(facts.of(song, QStringLiteral("1")), "artist"), QStringLiteral("Manu Dibango")) << qPrintable(song);
    }
}
