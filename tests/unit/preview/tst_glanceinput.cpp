// Unit tests for apps/preview/src/glanceinput.{h,cpp} (gtest): what a Glance hears of the Files that opened it, and says to it (ADR-0084).
// Pipes of this process stand for the two programs.
#include "glanceinput.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QEventLoop>

#include <functional>
#include <unistd.h>

#include <gtest/gtest.h>

namespace wire = grassfield::apps::glancewire;

namespace
{
class GlanceInputTest : public testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(QCoreApplication::instance());
        ASSERT_EQ(::pipe(m_in), 0);
        ASSERT_EQ(::pipe(m_out), 0);
    }

    void TearDown() override
    {
        for (const int fd : {m_in[0], m_in[1], m_out[0], m_out[1]}) {
            if (fd >= 0)
                ::close(fd);
        }
    }

    void say(const QByteArray &bytes) { ASSERT_EQ(::write(m_in[1], bytes.constData(), size_t(bytes.size())), ssize_t(bytes.size())); }

    void end()
    {
        ::close(m_in[1]);
        m_in[1] = -1;
    }

    static bool waitFor(const std::function<bool()> &done, int ms = 5000)
    {
        for (QDeadlineTimer until(ms); !done() && !until.hasExpired();)
            QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        return done();
    }

    static QByteArray line(const QStringList &paths, const QString &look, int serial)
    {
        wire::Items items;
        items.paths = paths;
        items.look = look;
        items.around = true;
        items.serial = serial;
        return wire::itemsLine(items);
    }

    int m_in[2] = {-1, -1};
    int m_out[2] = {-1, -1};
};
} // namespace

// A selection that ran through several items: the last one, and a list around it said after.
// A line that never ends is not kept for ever: nothing Files writes is that long.
TEST_F(GlanceInputTest, ALineWithoutAnEndClosesIt)
{
    GlanceInput input(m_in[0], m_out[1]);
    int closed = 0;
    QObject::connect(&input, &GlanceInput::closed, &input, [&closed](bool) { ++closed; });
    input.start();
    const QByteArray chunk(32768, 'x');
    for (qint64 sent = 0; sent <= wire::kMaxLine + chunk.size() && closed == 0; sent += chunk.size()) {
        say(chunk);
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    }
    EXPECT_TRUE(waitFor([&closed] { return closed == 1; }));
}

TEST_F(GlanceInputTest, TheLastWordCounts)
{
    GlanceInput input(m_in[0], m_out[1]);
    QList<wire::Items> heard;
    QObject::connect(&input, &GlanceInput::items, &input, [&](const wire::Items &items) { heard.append(items); });
    say(line({QStringLiteral("/a"), QStringLiteral("/b")}, QStringLiteral("/a"), 1) + line({QStringLiteral("/a"), QStringLiteral("/b")}, QStringLiteral("/b"), 2)
        + "noise\n" + line({QStringLiteral("/b"), QStringLiteral("/c")}, QString(), 3));
    input.start();
    ASSERT_TRUE(waitFor([&] { return !heard.isEmpty(); }));
    ASSERT_EQ(heard.size(), 1);
    EXPECT_EQ(heard[0].look, QStringLiteral("/b"));
    EXPECT_EQ(heard[0].paths, (QStringList{QStringLiteral("/b"), QStringLiteral("/c")}));
    // A line in two pieces is one line.
    const QByteArray next = line({QStringLiteral("/d")}, QStringLiteral("/d"), 4);
    say(next.left(9));
    waitFor([] { return false; }, 50);
    EXPECT_EQ(heard.size(), 1);
    say(next.mid(9));
    ASSERT_TRUE(waitFor([&] { return heard.size() == 2; }));
    EXPECT_EQ(heard[1].look, QStringLiteral("/d"));
}

// The report carries the number of the last message read.
TEST_F(GlanceInputTest, Reports)
{
    GlanceInput input(m_in[0], m_out[1]);
    bool heard = false;
    QObject::connect(&input, &GlanceInput::items, &input, [&] { heard = true; });
    input.start();
    say(line({QStringLiteral("/a"), QStringLiteral("/b")}, QStringLiteral("/a"), 6));
    ASSERT_TRUE(waitFor([&] { return heard; }));
    input.report(QStringLiteral("/b"));
    char bytes[256];
    const ssize_t got = ::read(m_out[0], bytes, sizeof bytes);
    ASSERT_GT(got, 0);
    wire::Report report;
    ASSERT_TRUE(wire::readReport(QByteArray(bytes, qsizetype(got)), &report));
    EXPECT_EQ(report.path, QStringLiteral("/b"));
    EXPECT_EQ(report.serial, 6);
    // Nobody reads any more: no signal ends this process.
    ::close(m_out[0]);
    m_out[0] = -1;
    input.report(QStringLiteral("/a"));
}

// Its window went: the Glance knows whether Files had spoken (it closes) or never reached it (it goes on by itself).
TEST_F(GlanceInputTest, KnowsWhetherFilesSpoke)
{
    {
        GlanceInput input(m_in[0], m_out[1]);
        QList<bool> closed;
        QObject::connect(&input, &GlanceInput::closed, &input, [&](bool heard) { closed.append(heard); });
        input.start();
        say(line({QStringLiteral("/a")}, QStringLiteral("/a"), 1));
        end();
        ASSERT_TRUE(waitFor([&] { return !closed.isEmpty(); }));
        waitFor([] { return false; }, 50);
        EXPECT_EQ(closed, QList<bool>{true});
    }
    ::close(m_in[0]);
    ASSERT_EQ(::pipe(m_in), 0);
    GlanceInput input(m_in[0], m_out[1]);
    QList<bool> closed;
    QObject::connect(&input, &GlanceInput::closed, &input, [&](bool heard) { closed.append(heard); });
    input.start();
    end();
    ASSERT_TRUE(waitFor([&] { return !closed.isEmpty(); }));
    EXPECT_EQ(closed, QList<bool>{false});
}
