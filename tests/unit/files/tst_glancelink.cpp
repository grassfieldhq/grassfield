// Unit tests for apps/files/src/glancelink.{h,cpp} and apps/glancewire.h (gtest): the Glance a window of Files opened (ADR-0084). A
// shell script stands for grassfield-preview: it writes down its arguments and what it hears, and says what the test left for it.
// Built and run by scripts/dev/test.sh; its files are made only under GRASSFIELD_TEST_TMP (inside the repository's .dev/).
#include "glancelink.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QEventLoop>
#include <QFile>
#include <QTemporaryDir>

#include <functional>
#include <memory>

#include <gtest/gtest.h>

namespace wire = grassfield::apps::glancewire;

namespace
{
class GlanceLinkTest : public testing::Test
{
protected:
    void SetUp() override
    {
        static int argc = 1;
        static char name[] = "tst_glancelink";
        static char *argv[] = {name, nullptr};
        if (!QCoreApplication::instance())
            new QCoreApplication(argc, argv);
        const QString base = qEnvironmentVariable("GRASSFIELD_TEST_TMP");
        if (base.isEmpty() || !QDir::cleanPath(base).contains(QLatin1String("/.dev/")))
            GTEST_SKIP() << "GRASSFIELD_TEST_TMP (a directory under .dev/) is not set";
        QDir().mkpath(base);
        m_dir = std::make_unique<QTemporaryDir>(base + QStringLiteral("/glancelink-XXXXXX"));
        ASSERT_TRUE(m_dir->isValid());
        write(QStringLiteral("glance.sh"),
              "out=$1; shift\n"
              "printf '%s\\n' \"$@\" >\"$out/args\"\n"
              "while read -r line; do\n"
              "  [ -f \"$out/say\" ] && { cat \"$out/say\"; rm \"$out/say\"; }\n"
              "  printf '%s\\n' \"$line\" >>\"$out/heard\"\n"
              "  [ -f \"$out/crash\" ] && kill -9 $$\n"
              "done\n"
              "echo ended >\"$out/ended\"\n");
    }

    void write(const QString &name, const QByteArray &text)
    {
        QFile file(m_dir->filePath(name));
        ASSERT_TRUE(file.open(QIODevice::WriteOnly));
        file.write(text);
    }

    QByteArray read(const QString &name) const
    {
        QFile file(m_dir->filePath(name));
        return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
    }

    QStringList command() const { return {QStringLiteral("/bin/sh"), m_dir->filePath(QStringLiteral("glance.sh")), m_dir->path()}; }

    // The messages heard so far.
    QList<wire::Items> heard() const
    {
        QList<wire::Items> out;
        const QList<QByteArray> lines = read(QStringLiteral("heard")).split('\n');
        for (const QByteArray &line : lines) {
            wire::Items items;
            if (wire::readItems(line, &items))
                out.append(items);
        }
        return out;
    }

    static bool waitFor(const std::function<bool()> &done, int ms = 5000)
    {
        for (QDeadlineTimer until(ms); !done() && !until.hasExpired();)
            QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        return done();
    }

    // What FolderModel::glanceList gives: `count` files of /x from number `from`.
    static QVariantMap list(int from, int count, int current, bool several = false)
    {
        QList<QUrl> urls;
        for (int i = from; i < from + count; ++i)
            urls.append(QUrl::fromLocalFile(QStringLiteral("/x/%1").arg(i)));
        return {{QStringLiteral("urls"), QVariant::fromValue(urls)},
                {QStringLiteral("places"), QVariant::fromValue(urls)},
                {QStringLiteral("current"), current},
                {QStringLiteral("several"), several}};
    }

    std::unique_ptr<QTemporaryDir> m_dir;
};
} // namespace

TEST(GlanceWire, LinesAreReadBack)
{
    wire::Items items;
    items.paths = {QStringLiteral("/a \"b\"\n"), QStringLiteral("/é")};
    items.look = QStringLiteral("/é");
    items.around = true;
    items.serial = 7;
    const QByteArray line = wire::itemsLine(items);
    EXPECT_EQ(line.count('\n'), 1) << "one line, whatever the names hold";
    wire::Items back;
    ASSERT_TRUE(wire::readItems(line, &back));
    EXPECT_EQ(back.paths, items.paths);
    EXPECT_EQ(back.look, items.look);
    EXPECT_TRUE(back.around);
    EXPECT_EQ(back.serial, 7);
    wire::Report report;
    ASSERT_TRUE(wire::readReport(wire::reportLine({QStringLiteral("/é"), 3}), &report));
    EXPECT_EQ(report.path, QStringLiteral("/é"));
    EXPECT_EQ(report.serial, 3);
    EXPECT_FALSE(wire::readItems("qt.qpa: a warning\n", &back));
    EXPECT_FALSE(wire::readItems("{\"items\":[]}\n", &back));
    EXPECT_FALSE(wire::readReport("[]\n", &report));
}

TEST(GlanceWire, NeverMoreItemsThanAGlanceTakes)
{
    wire::Items items;
    for (int i = 0; i < wire::kMaxItems + 5; ++i)
        items.paths.append(QStringLiteral("/%1").arg(i));
    wire::Items back;
    ASSERT_TRUE(wire::readItems(wire::itemsLine(items), &back));
    EXPECT_EQ(back.paths.size(), wire::kMaxItems);
}

// The item and the ones around it go to its input; the item alone is on its command line.
TEST_F(GlanceLinkTest, ShowsAnItemAndWhatIsAroundIt)
{
    GlanceLink link;
    link.show(command(), list(0, 5, 2));
    EXPECT_TRUE(link.open());
    ASSERT_TRUE(waitFor([&] { return heard().size() == 1; }));
    EXPECT_EQ(read(QStringLiteral("args")), QByteArray("--\n/x/2\n"));
    EXPECT_EQ(heard()[0].paths.size(), 5);
    EXPECT_EQ(heard()[0].look, QStringLiteral("/x/2"));
    EXPECT_TRUE(heard()[0].around);
    // Another item, the Glance open: the same one shows it.
    link.show(command(), list(0, 5, 4));
    ASSERT_TRUE(waitFor([&] { return heard().size() == 2; }));
    EXPECT_EQ(heard()[1].look, QStringLiteral("/x/4"));
}

// Several: all on the command line, and which one first.
TEST_F(GlanceLinkTest, ShowsASelection)
{
    GlanceLink link;
    link.show(command(), list(0, 3, 1, true));
    ASSERT_TRUE(waitFor([&] { return heard().size() == 1; }));
    EXPECT_EQ(read(QStringLiteral("args")), QByteArray("--start\n1\n--\n/x/0\n/x/1\n/x/2\n"));
    EXPECT_FALSE(heard()[0].around);
}

// Its arrows went to another item: the window's own address of it, a trashed item's too.
TEST_F(GlanceLinkTest, HearsWhereItWent)
{
    QVariantMap trash = list(0, 3, 0);
    trash[QStringLiteral("urls")] = QVariant::fromValue(QList<QUrl>{QUrl(QStringLiteral("trash:/0-a")), QUrl(QStringLiteral("trash:/0-b")), QUrl(QStringLiteral("trash:/0-c"))});
    write(QStringLiteral("say"), "{\"path\":\"/x/1\",\"serial\":1}\n{\"path\":\"/etc/passwd\",\"serial\":1}\nnoise\n");
    GlanceLink link;
    QList<QUrl> moved;
    QObject::connect(&link, &GlanceLink::moved, &link, [&](const QUrl &url, bool several) {
        EXPECT_FALSE(several);
        moved.append(url);
    });
    link.show(command(), trash);
    ASSERT_TRUE(waitFor([&] { return heard().size() == 1 && !moved.isEmpty(); }));
    waitFor([] { return false; }, 100);
    EXPECT_EQ(moved, QList<QUrl>{QUrl(QStringLiteral("trash:/0-b"))}) << "an item Files did not give is not taken";
    // The selection went there: nothing to say.
    link.follow(list(0, 3, 1));
    waitFor([] { return false; }, 100);
    EXPECT_EQ(heard().size(), 1);
}

// A report sent before the Glance read Files' last word changes nothing.
TEST_F(GlanceLinkTest, TheLastWordWins)
{
    GlanceLink link;
    int moved = 0;
    QObject::connect(&link, &GlanceLink::moved, &link, [&] { ++moved; });
    link.show(command(), list(0, 5, 0));
    ASSERT_TRUE(waitFor([&] { return heard().size() == 1; }));
    write(QStringLiteral("say"), "{\"path\":\"/x/1\",\"serial\":1}\n");
    link.follow(list(0, 5, 4));
    ASSERT_TRUE(waitFor([&] { return heard().size() == 2; }));
    waitFor([] { return false; }, 100);
    EXPECT_EQ(moved, 0);
    EXPECT_EQ(heard()[1].look, QStringLiteral("/x/4"));
}

// A long folder: the next items are sent as the arrows near the end of the ones it has, and what it shows stays.
TEST_F(GlanceLinkTest, SendsTheNextItemsNearTheEnd)
{
    write(QStringLiteral("say"), "{\"path\":\"/x/150\",\"serial\":1}\n");
    GlanceLink link;
    bool moved = false;
    QObject::connect(&link, &GlanceLink::moved, &link, [&] { moved = true; });
    link.show(command(), list(0, 200, 100));
    ASSERT_TRUE(waitFor([&] { return moved && heard().size() == 1; }));
    link.follow(list(50, 200, 100)); // item 150, fifty from the end of what it has
    waitFor([] { return false; }, 100);
    EXPECT_EQ(heard().size(), 1);
    link.show(command(), list(0, 200, 190));
    link.follow(list(90, 200, 100)); // item 190, ten from the end
    ASSERT_TRUE(waitFor([&] { return heard().size() == 3; }));
    EXPECT_EQ(heard()[2].paths.constFirst(), QStringLiteral("/x/90"));
    EXPECT_TRUE(heard()[2].look.isEmpty());
}

TEST_F(GlanceLinkTest, ClosesByItself)
{
    GlanceLink link;
    bool failed = false;
    QObject::connect(&link, &GlanceLink::failed, &link, [&] { failed = true; });
    link.show(command(), list(0, 1, 0));
    ASSERT_TRUE(waitFor([&] { return heard().size() == 1; }));
    link.close();
    EXPECT_FALSE(link.open());
    EXPECT_TRUE(waitFor([&] { return !read(QStringLiteral("ended")).isEmpty(); }));
    EXPECT_FALSE(failed);
}

TEST_F(GlanceLinkTest, SaysThatItFailed)
{
    GlanceLink link;
    QList<bool> failed;
    QObject::connect(&link, &GlanceLink::failed, &link, [&](bool started) { failed.append(started); });
    link.show({m_dir->filePath(QStringLiteral("nothing-here"))}, list(0, 1, 0));
    ASSERT_TRUE(waitFor([&] { return !failed.isEmpty(); }));
    EXPECT_EQ(failed, QList<bool>{false});
    EXPECT_FALSE(link.open());
    write(QStringLiteral("crash"), "");
    link.show(command(), list(0, 1, 0));
    ASSERT_TRUE(waitFor([&] { return failed.size() == 2; }));
    EXPECT_TRUE(failed[1]);
    EXPECT_FALSE(link.open());
}

// An item of a server among several is left out; alone, there is nothing to show.
TEST_F(GlanceLinkTest, OnlyWhatIsOnThisComputer)
{
    QVariantMap mixed = list(0, 2, 0, true);
    mixed[QStringLiteral("places")] = QVariant::fromValue(QList<QUrl>{QUrl(QStringLiteral("sftp://host/a")), QUrl::fromLocalFile(QStringLiteral("/x/1"))});
    EXPECT_EQ(GlanceLink::itemsOf(mixed).paths, QStringList{QStringLiteral("/x/1")});
    EXPECT_EQ(GlanceLink::itemsOf(mixed).look, QStringLiteral("/x/1"));
    mixed[QStringLiteral("several")] = false;
    EXPECT_TRUE(GlanceLink::itemsOf(mixed).look.isEmpty());
    GlanceLink link;
    link.show(command(), mixed);
    EXPECT_FALSE(link.open());
}
