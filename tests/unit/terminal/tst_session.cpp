// A pane's session (docs/specs/terminal.md): the engine's terminal and a real program behind it. What a program may ask of the
// desktop is tested by feeding the bytes it would print; the shells are the real ones, with Ghostty's own scripts when they are
// installed.
#include "print.h"
#include "session.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QElapsedTimer>
#include <QEventLoop>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QTemporaryDir>

#include <gtest/gtest.h>

#include <fcntl.h>
#include <sys/mman.h>
#include <unistd.h>

using namespace terminal;

namespace {

bool waitFor(const std::function<bool()> &done, int ms = 10000)
{
    QDeadlineTimer limit(ms);
    while (!done() && !limit.hasExpired())
        QCoreApplication::processEvents(QEventLoop::AllEvents | QEventLoop::WaitForMoreEvents, 20);
    return done();
}

Session::Request request(const QList<QByteArray> &command = {})
{
    Session::Request r;
    r.command = command;
    r.directory = "/tmp";
    r.environment = processEnvironment();
    return r;
}

// For what a test feeds itself: a real shell would write its prompt in the middle of it.
Session::Request silent()
{
    Session::Request r = request();
    setEnvironmentValue(r.environment, "SHELL", "/usr/bin/cat");
    return r;
}

// A session with its program running, 80 by 24.
struct Running {
    explicit Running(const Session::Request &r) : session(r) { session.resize(80, 24, 8, 16); }
    bool shows(const char *text, int ms = 10000)
    {
        return waitFor([&] { return session.plainText().contains(QString::fromUtf8(text)); }, ms);
    }
    Session session;
};

const QByteArray kScripts("/usr/share/ghostty");
bool scriptsInstalled()
{
    return QFileInfo::exists(QString::fromLatin1(kScripts) + QStringLiteral("/shell-integration/bash/ghostty.bash"));
}

} // namespace

TEST(Session, AProgramRunsAndEnds)
{
    Running r(request({"sh", "-c", "printf 'hello \\033[1mworld'; read x; echo got $x"}));
    int code = -1;
    QObject::connect(&r.session, &Session::finished, [&](int c) { code = c; });
    EXPECT_TRUE(r.shows("hello world"));
    EXPECT_TRUE(r.session.running());
    EXPECT_EQ(r.session.title(), QStringLiteral("sh"));
    EXPECT_TRUE(r.session.busyProgram().isEmpty()) << "a pane opened for a command never asks about it";
    r.session.write("abc\r");
    EXPECT_TRUE(waitFor([&] { return code == 0; }));
    EXPECT_TRUE(r.session.plainText().contains(QStringLiteral("got abc"))) << "what it printed last is kept";
    EXPECT_FALSE(r.session.running());
}

TEST(Session, ItsTextStaysWhenItFailsAtOnce)
{
    Running r(request({"sh", "-c", "echo oops; exit 4"}));
    bool closed = false;
    QObject::connect(&r.session, &Session::finished, [&] { closed = true; });
    EXPECT_TRUE(waitFor([&] { return !r.session.running() && r.session.lingers(); }));
    EXPECT_FALSE(closed);
    EXPECT_TRUE(r.session.endText().contains(QStringLiteral("(4)"))) << qPrintable(r.session.endText());
    EXPECT_TRUE(r.session.plainText().contains(QStringLiteral("oops")));
    // Return runs it again, on a clean screen.
    r.session.restart();
    EXPECT_TRUE(waitFor([&] { return r.session.lingers(); }));
}

TEST(Session, HoldKeepsAPaneWhoseCommandWentWell)
{
    Session::Request q = request({"true"});
    q.hold = true;
    Running r(q);
    EXPECT_TRUE(waitFor([&] { return r.session.lingers(); }));
    EXPECT_EQ(r.session.exitCode(), 0);
}

TEST(Session, AProgramThatIsNotThereIsNamed)
{
    Running r(request({"grassfield-no-such-program", "x"}));
    EXPECT_TRUE(waitFor([&] { return r.session.startFailed(); }));
    EXPECT_TRUE(r.session.lingers());
    EXPECT_TRUE(r.session.endText().contains(QStringLiteral("grassfield-no-such-program")));
}

TEST(Session, ItIsToldTheSizeOfThePane)
{
    Running r(request({"sh", "-c", "trap 'stty size' WINCH; stty size; while :; do sleep 0.05; done"}));
    EXPECT_TRUE(r.shows("24 80"));
    r.session.resize(101, 33, 9, 18);
    EXPECT_TRUE(r.shows("33 101"));
    EXPECT_EQ(r.session.columns(), 101);
}

TEST(Session, LotsOfOutputAllArrives)
{
    Running r(request({"sh", "-c", "seq 1 200000; echo done-now; read x"}));
    EXPECT_TRUE(r.shows("done-now", 30000));
    EXPECT_TRUE(r.session.plainText().contains(QStringLiteral("199999\n200000\ndone-now")));
}

TEST(Session, LotsOfInputAllArrives)
{
    // More than the kernel keeps for a pseudo-terminal: the rest waits for the program, and typing never blocks.
    Running r(request({"sh", "-c", "stty raw -echo; echo ready; head -c 300000 | cksum; read x"}));
    ASSERT_TRUE(r.shows("ready"));
    QByteArray text(300000, 'a');
    r.session.write(text);
    EXPECT_TRUE(r.shows("300000", 20000));
}

TEST(Session, TitlesAreCleanedAndGoAway)
{
    Session s(request());
    int changed = 0;
    QObject::connect(&s, &Session::titleChanged, [&] { ++changed; });
    EXPECT_EQ(s.title(), QStringLiteral("tmp"));
    s.feed("\x1b]2;  vim\t\xe2\x80\xae" "gpj.exe  \x1b\\");
    EXPECT_EQ(s.title(), QStringLiteral("vim gpj.exe"));
    EXPECT_EQ(changed, 1);
    s.feed("\x1b]2;" + QByteArray(2000, 'x') + "\x1b\\");
    EXPECT_LE(s.title().size(), 256);
    s.feed("\x1b]2;kept\x1b\\\x1b" "c"); // a full reset
    EXPECT_EQ(s.title(), QStringLiteral("tmp"));
}

TEST(Session, FoldersOfThisComputerOnly)
{
    EXPECT_EQ(Session::reportedDirectory("file://meadow/home/a%20b", "meadow"), QStringLiteral("/home/a b"));
    EXPECT_EQ(Session::reportedDirectory("file:///home/a/../b/", "meadow"), QStringLiteral("/home/b"));
    EXPECT_EQ(Session::reportedDirectory("file://localhost/x", "meadow"), QStringLiteral("/x"));
    EXPECT_EQ(Session::reportedDirectory("kitty-shell-cwd://meadow/a%20b", "meadow"), QStringLiteral("/a%20b"));
    EXPECT_EQ(Session::reportedDirectory("/plain", "meadow"), QStringLiteral("/plain"));
    EXPECT_TRUE(Session::reportedDirectory("file://elsewhere/home", "meadow").isEmpty());
    EXPECT_TRUE(Session::reportedDirectory("http://meadow/x", "meadow").isEmpty());
    EXPECT_TRUE(Session::reportedDirectory("relative", "meadow").isEmpty());
    Session s(request());
    s.feed("\x1b]7;file:///usr/share\x1b\\");
    EXPECT_EQ(s.directory(), QStringLiteral("/usr/share"));
    EXPECT_EQ(s.currentDirectory(), QStringLiteral("/usr/share"));
    EXPECT_EQ(s.title(), QStringLiteral("share"));
}

TEST(Session, ProgressIsFollowedAndEndsAtThePrompt)
{
    Session s(request());
    s.feed("\x1b]9;4;1;42\x1b\\");
    EXPECT_EQ(s.progressState(), 1);
    EXPECT_EQ(s.progress(), 42);
    s.feed("\x1b]9;4;2\x1b\\");
    EXPECT_EQ(s.progressState(), 2);
    s.feed("\x1b]9;4;3\x1b\\");
    EXPECT_EQ(s.progressState(), 3);
    s.feed("\x1b]133;A\x1b\\");
    EXPECT_EQ(s.progressState(), 0);
    EXPECT_EQ(s.progress(), -1);
}

TEST(Session, CommandsAreReadFromThePromptAndTimed)
{
    Session s(silent());
    s.resize(40, 10, 8, 16);
    QString command;
    int code = -2;
    QObject::connect(&s, &Session::commandFinished, [&](const QString &c, int e, qint64) {
        command = c;
        code = e;
    });
    EXPECT_FALSE(s.marked());
    s.feed("\x1b]133;A\x1b\\~ $ \x1b]133;B\x1b\\echo a very long command line that wraps around the screen");
    EXPECT_TRUE(s.marked());
    EXPECT_TRUE(s.command().isEmpty());
    s.feed("\r\n\x1b]133;C\x1b\\");
    EXPECT_EQ(s.command(), QStringLiteral("echo a very long command line that wraps around the screen"));
    EXPECT_EQ(s.title(), s.command());
    s.feed("output\r\n\x1b]133;D;3\x1b\\\x1b]133;A\x1b\\~ $ \x1b]133;B\x1b\\");
    EXPECT_EQ(command, QStringLiteral("echo a very long command line that wraps around the screen"));
    EXPECT_EQ(code, 3);
    EXPECT_TRUE(s.command().isEmpty());
    EXPECT_EQ(s.title(), QStringLiteral("tmp"));
}

TEST(Session, NotificationsAndBellsAreCounted)
{
    Session s(request());
    QStringList notes;
    int rung = 0;
    QObject::connect(&s, &Session::notified, [&](const QString &t, const QString &b) { notes << t + QLatin1Char('|') + b; });
    QObject::connect(&s, &Session::bell, [&] { ++rung; });
    s.feed("\x1b]9;Build done\x1b\\\x1b]777;notify;Title;Body\x1b\\\a\a");
    EXPECT_EQ(notes, (QStringList{QStringLiteral("|Build done"), QStringLiteral("Title|Body")}));
    EXPECT_EQ(rung, 1) << "one sound for one burst";
    EXPECT_EQ(s.bells(), 2);
    s.setSeen(true);
    EXPECT_EQ(s.bells(), 0);
    notes.clear();
    s.feed(QByteArray("\x1b]9;again\x1b\\").repeated(50));
    EXPECT_LE(notes.size(), 4) << "a program cannot flood the desktop";
}

TEST(Session, OnlyThePaneWithTheKeyboardWritesTheClipboard)
{
    Session s(request());
    QStringList written;
    QObject::connect(&s, &Session::clipboardWritten, [&](const QString &t, bool primary) { written << (primary ? QStringLiteral("p:") : QStringLiteral("c:")) + t; });
    s.feed("\x1b]52;c;aGVsbG8=\x1b\\");
    EXPECT_TRUE(written.isEmpty());
    s.setKeyboard(true);
    s.feed("\x1b]52;c;aGVsbG8=\x1b\\");
    s.feed("\x1b]52;p;d29ybGQ=\x1b\\");
    EXPECT_EQ(written, (QStringList{QStringLiteral("c:hello"), QStringLiteral("p:world")}));
}

TEST(Session, ReadingTheClipboardIsRefusedOrAsked)
{
    // The program prints a clipboard request, then what it gets back.
    const auto run = [](bool asks, const QString &answer) {
        Running r(request({"sh", "-c", "stty raw -echo; echo ready; read go; printf '\\033]52;c;?\\033\\\\'; dd bs=1 count=9 2>/dev/null | od -An -c | tr -d ' \\n'; echo; echo over; read x"}));
        r.session.setKeyboard(true);
        r.session.setClipboardReadAsks(asks);
        bool asked = false;
        QObject::connect(&r.session, &Session::clipboardReadAsked, [&] {
            asked = true;
            r.session.answerClipboardRead(answer);
        });
        EXPECT_TRUE(r.shows("ready"));
        r.session.write("\n");
        EXPECT_TRUE(r.shows("over"));
        return qMakePair(asked, r.session.plainText());
    };
    const auto refused = run(false, QString());
    EXPECT_FALSE(refused.first);
    EXPECT_TRUE(refused.second.contains(QStringLiteral("033]52;c;"))) << qPrintable(refused.second);
    const auto asked = run(true, QStringLiteral("hi"));
    EXPECT_TRUE(asked.first);
}

TEST(Session, AProgramCannotReadFilesThroughImages)
{
    QTemporaryDir dir;
    const QString path = dir.filePath(QStringLiteral("secret.raw"));
    QFile f(path);
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write(QByteArray(4 * 4 * 3, 'x'));
    f.close();
    Running r(request({"sh", "-c", "stty raw -echo; echo ready; read go; printf '\\033_Gi=7,s=4,v=4,f=24,t=f;" + path.toLocal8Bit().toBase64() + "\\033\\\\'; dd bs=1 count=12 2>/dev/null | od -An -c | tr -d ' \\n'; echo; echo over; read x"}));
    ASSERT_TRUE(r.shows("ready"));
    r.session.write("\n");
    EXPECT_TRUE(r.shows("over"));
    EXPECT_FALSE(r.session.plainText().contains(QStringLiteral(";OK"))) << qPrintable(r.session.plainText());
    EXPECT_TRUE(QFile::exists(path));
}

TEST(Session, AProgramCannotTakeASharedMemoryThroughImages)
{
    // It is known by a name alone, and reading it as an image would remove it.
    const QByteArray name = "/grassfield-terminal-test-" + QByteArray::number(::getpid());
    const int fd = ::shm_open(name.constData(), O_CREAT | O_EXCL | O_RDWR, 0600);
    ASSERT_GE(fd, 0);
    ASSERT_EQ(::ftruncate(fd, 4 * 4 * 3), 0);
    ::close(fd);
    Session s(silent());
    s.resize(80, 24, 8, 16);
    s.feed("\x1b_Ga=T,i=7,s=4,v=4,f=24,t=s;" + name.toBase64() + "\x1b\\");
    const int still = ::shm_open(name.constData(), O_RDWR, 0);
    EXPECT_GE(still, 0) << "it is still there";
    if (still >= 0)
        ::close(still);
    ::shm_unlink(name.constData());
}

TEST(Session, AFileFullOfPromptMarksIsReadAtOnce)
{
    Session s(silent());
    s.resize(200, 60, 8, 16);
    s.feed(QByteArray("line\r\n").repeated(60));
    QElapsedTimer took;
    took.start();
    s.feed(QByteArray("\x1b]133;C\a").repeated(16384));
    EXPECT_LT(took.elapsed(), 1000) << "the interface waits for the lock meanwhile";
}

TEST(Session, RepliesNobodyReadsAreDropped)
{
    // Asks what the terminal is 600,000 times, each answered with nine bytes, before it reads the first one.
    Running r(request({"sh", "-c", "stty raw -echo; head -c 1800000 /dev/zero | sed 's/\\x00\\x00\\x00/\\x1b[c/g'; echo asked; timeout --foreground 2 cat | wc -c | sed 's/^ */read /; s/$/ bytes/'; read x"}));
    ASSERT_TRUE(r.shows("asked", 30000));
    ASSERT_TRUE(r.shows(" bytes", 30000));
    const QString said = r.session.plainText();
    const qlonglong read = said.mid(said.indexOf(QStringLiteral("read ")) + 5).section(QLatin1Char(' '), 0, 0).toLongLong();
    EXPECT_GT(read, 100000) << qPrintable(said);
    EXPECT_LT(read, 1300000) << qPrintable(said);
}

TEST(Session, WhatOneProgramLeftUnreadIsNotForTheNext)
{
    QTemporaryDir dir;
    const QByteArray mark = QFile::encodeName(dir.filePath(QStringLiteral("ran")));
    Session::Request q = request({"sh", "-c", "stty raw -echo; if [ -e " + mark + " ]; then echo second; exec timeout --foreground 1 cat; fi; : >" + mark + "; echo first; exec sleep 1"});
    q.hold = true;
    Running r(q);
    ASSERT_TRUE(r.shows("first"));
    r.session.write(QByteArray("leftover\r").repeated(20000));
    ASSERT_TRUE(waitFor([&] { return r.session.lingers(); }));
    r.session.restart();
    ASSERT_TRUE(r.shows("second"));
    ASSERT_TRUE(waitFor([&] { return r.session.lingers(); }));
    EXPECT_FALSE(r.session.plainText().contains(QStringLiteral("leftover")));
}

TEST(Session, APasteThatCouldRunIsAskedFirst)
{
    Running r(request({"sh", "-c", "stty -echo; echo ready; while read x; do echo \"[$x]\"; done"}));
    ASSERT_TRUE(r.shows("ready"));
    EXPECT_EQ(r.session.paste(QStringLiteral("rm -rf x\n"), false), Session::Paste::Asks);
    EXPECT_EQ(r.session.paste(QString(), false), Session::Paste::Nothing);
    EXPECT_EQ(r.session.paste(QStringLiteral("safe"), false), Session::Paste::Sent);
    EXPECT_EQ(r.session.paste(QStringLiteral(" text\nsecond\n"), true), Session::Paste::Sent);
    EXPECT_TRUE(r.shows("[safe text]"));
    EXPECT_TRUE(r.shows("[second]"));
    EXPECT_FALSE(r.session.plainText().contains(QStringLiteral("rm -rf")));
    // A program that takes pastes as such gets the lines at once; the mark that ends a paste, inside one, is a trick.
    r.session.feed("\x1b[?2004h");
    EXPECT_EQ(r.session.paste(QStringLiteral("a\nb\n"), false), Session::Paste::Sent);
    EXPECT_EQ(r.session.paste(QStringLiteral("a\x1b[201~rm -rf x\n"), false), Session::Paste::Asks);
}

TEST(Session, SelectionsAreCopiedAsText)
{
    Session s(silent());
    s.resize(20, 5, 8, 16);
    s.feed("a line that is longer than the pane   \r\n\x1b[31mred\x1b[0m");
    EXPECT_FALSE(s.hasSelection());
    EXPECT_TRUE(s.selectAll());
    EXPECT_TRUE(s.hasSelection());
    EXPECT_EQ(s.selectedText(), QStringLiteral("a line that is longer than the pane\nred"));
    EXPECT_TRUE(s.selectedHtml().contains(QStringLiteral("red")));
    s.clearSelection();
    EXPECT_FALSE(s.hasSelection());
    EXPECT_TRUE(s.selectedText().isEmpty());
}

TEST(Session, TheLastOutputIsSelected)
{
    Session s(silent());
    s.resize(40, 12, 8, 16);
    const auto command = [&](const char *typed, const char *printed) {
        s.feed(QByteArray("\x1b]133;A\x1b\\$ \x1b]133;B\x1b\\") + typed + "\r\n\x1b]133;C\x1b\\" + printed + "\r\n\x1b]133;D;0\x1b\\");
    };
    EXPECT_FALSE(s.selectOutput());
    command("one", "first 1\r\nfirst 2");
    command("two", "second");
    s.feed("\x1b]133;A\x1b\\$ \x1b]133;B\x1b\\");
    EXPECT_TRUE(s.selectOutput());
    EXPECT_EQ(s.selectedText(), QStringLiteral("second"));
}

TEST(Session, WordsAreFoundInTheHistory)
{
    Session s(silent());
    s.resize(40, 5, 8, 16);
    for (int i = 0; i < 300; ++i)
        s.feed("line " + QByteArray::number(i) + (i % 100 == 0 ? " needle\r\n" : "\r\n"));
    s.find(QStringLiteral("Needle"));
    EXPECT_TRUE(waitFor([&] { return s.matchCount() == 3 && s.matchIndex() == 0; })) << "the most recent one, at once";
    QList<RowSpan> seen = s.visibleMatches();
    ASSERT_EQ(seen.size(), 1);
    EXPECT_TRUE(seen.constFirst().current);
    EXPECT_EQ(seen.constFirst().from, 9);
    EXPECT_EQ(seen.constFirst().to, 14);
    s.findNext(true);
    EXPECT_TRUE(waitFor([&] { return s.matchIndex() == 1; }));
    s.findNext(false);
    EXPECT_TRUE(waitFor([&] { return s.matchIndex() == 0; }));
    s.find(QString());
    EXPECT_FALSE(s.searching());
    EXPECT_EQ(s.matchCount(), 0);
    EXPECT_TRUE(s.visibleMatches().isEmpty());
}

TEST(Session, ClearForgetsTheHistory)
{
    Session s(silent());
    s.resize(40, 5, 8, 16);
    for (int i = 0; i < 50; ++i)
        s.feed("secret " + QByteArray::number(i) + "\r\n");
    EXPECT_TRUE(s.plainText().contains(QStringLiteral("secret 1\n")));
    s.clear();
    EXPECT_FALSE(s.plainText().contains(QStringLiteral("secret")));
}

TEST(Session, HistoryIsKeptWithinItsLimit)
{
    Session s(silent());
    s.resize(40, 5, 8, 16);
    s.setHistory(0);
    for (int i = 0; i < 50; ++i)
        s.feed("n" + QByteArray::number(i) + "\r\n");
    EXPECT_FALSE(s.plainText().contains(QStringLiteral("n1\n")));
}

TEST(Session, StyledTextComesBackAsItWas)
{
    Session s(silent());
    s.resize(40, 5, 8, 16);
    for (int i = 0; i < 20; ++i)
        s.feed("\x1b[1;32mgreen " + QByteArray::number(i) + "\x1b[0m plain\r\n");
    const QByteArray all = s.styledText(1 << 20);
    Session again(silent());
    again.resize(40, 5, 8, 16);
    again.feed(all);
    EXPECT_EQ(again.plainText().trimmed(), s.plainText().trimmed());
    EXPECT_TRUE(all.contains("\x1b["));
    const QByteArray end = s.styledText(100);
    EXPECT_LE(end.size(), 100);
    EXPECT_TRUE(end.contains("green 19"));
}

TEST(Session, AHeldFrameIsNotDrawnHalfway)
{
    Session s(silent());
    s.resize(20, 3, 8, 16);
    const auto firstCell = [&] {
        Session::Frame frame(&s);
        frame.ready();
        GhosttyRenderStateRowIterator rows = nullptr;
        ghostty_render_state_row_iterator_new(nullptr, &rows);
        ghostty_render_state_get(frame.state(), GHOSTTY_RENDER_STATE_DATA_ROW_ITERATOR, &rows);
        ghostty_render_state_row_iterator_next(rows);
        GhosttyRenderStateRowCells cells = nullptr;
        ghostty_render_state_row_cells_new(nullptr, &cells);
        ghostty_render_state_row_get(rows, GHOSTTY_RENDER_STATE_ROW_DATA_CELLS, &cells);
        ghostty_render_state_row_cells_next(cells);
        GhosttyCell cell{};
        uint32_t codepoint = 0;
        ghostty_render_state_row_cells_get(cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_RAW, &cell);
        ghostty_cell_get(cell, GHOSTTY_CELL_DATA_CODEPOINT, &codepoint);
        ghostty_render_state_row_cells_free(cells);
        ghostty_render_state_row_iterator_free(rows);
        return char(codepoint);
    };
    s.feed("A");
    EXPECT_EQ(firstCell(), 'A');
    s.feed("\x1b[?2026h\x1b[H\x1b[2JB");
    EXPECT_EQ(firstCell(), 'A');
    s.feed("\x1b[?2026l");
    EXPECT_EQ(firstCell(), 'B');
    s.feed("\x1b[?2026h\x1b[H\x1b[2JC");
    EXPECT_EQ(firstCell(), 'B');
    EXPECT_TRUE(waitFor([&] { return firstCell() == 'C'; }, 3000)) << "a program that never lets go is drawn all the same";
}

TEST(Session, ProgramsHearAboutTheKeyboardAndTheColours)
{
    Running r(request({"sh", "-c", "stty raw -echo; printf '\\033[?1004h\\033[?2031hready'; dd bs=1 count=14 2>/dev/null | od -An -c | tr -d ' \\n'; echo; echo over; read x"}));
    ASSERT_TRUE(r.shows("ready"));
    r.session.setKeyboard(true);
    r.session.setKeyboard(false);
    SessionColors light;
    light.dark = false;
    light.foreground = Qt::black;
    light.background = Qt::white;
    light.cursor = Qt::black;
    r.session.setColors(light);
    EXPECT_TRUE(r.shows("over"));
    EXPECT_TRUE(r.session.plainText().contains(QStringLiteral("033[I033[O033[?997;"))) << qPrintable(r.session.plainText());
}

// Ghostty's own scripts, read by real shells through the variables prepareShell() sets.
class ShellIntegration : public ::testing::TestWithParam<const char *>
{
};

TEST_P(ShellIntegration, MarksPromptsCommandsAndFolders)
{
    const QString shell = QStandardPaths::findExecutable(QString::fromLatin1(GetParam()));
    if (shell.isEmpty() || !scriptsInstalled())
        GTEST_SKIP() << GetParam() << " or ghostty-shell-integration is not installed";
    Session::Request q = request();
    setEnvironmentValue(q.environment, "SHELL", shell.toLocal8Bit());
    // A first zsh asks its questions unless there is a file.
    QFile rc(QDir::homePath() + QStringLiteral("/.zshrc"));
    ASSERT_TRUE(rc.open(QIODevice::WriteOnly));
    rc.close();
    q.integration = kScripts;
    Running r(q);
    QString command;
    int code = -2;
    QObject::connect(&r.session, &Session::commandFinished, [&](const QString &c, int e, qint64) {
        command = c;
        code = e;
    });
    ASSERT_TRUE(waitFor([&] { return r.session.marked(); })) << qPrintable(r.session.plainText());
    r.session.write("cd /usr/share\r");
    EXPECT_TRUE(waitFor([&] { return r.session.directory() == QLatin1String("/usr/share"); })) << qPrintable(r.session.plainText());
    EXPECT_TRUE(waitFor([&] { return code == 0; }));
    EXPECT_EQ(command, QStringLiteral("cd /usr/share"));
    code = -2;
    r.session.write("sleep 0.3 && false\r");
    EXPECT_TRUE(waitFor([&] { return r.session.command() == QLatin1String("sleep 0.3 && false"); })) << qPrintable(r.session.command());
    EXPECT_TRUE(waitFor([&] { return code == 1; })) << code;
    EXPECT_TRUE(r.session.busyProgram().isEmpty());
    r.session.write("sleep 30\r");
    EXPECT_TRUE(waitFor([&] { return r.session.busyProgram() == QLatin1String("sleep"); })) << qPrintable(r.session.busyProgram());
    r.session.write("\x03");
    EXPECT_TRUE(waitFor([&] { return r.session.busyProgram().isEmpty(); }));
    bool closed = false;
    QObject::connect(&r.session, &Session::finished, [&] { closed = true; });
    r.session.write("exit\r");
    EXPECT_TRUE(waitFor([&] { return closed; })) << "a shell whose last command failed still closes its pane";
}

INSTANTIATE_TEST_SUITE_P(Shells, ShellIntegration, ::testing::Values("bash", "zsh", "fish"), [](const auto &info) { return std::string(info.param); });
