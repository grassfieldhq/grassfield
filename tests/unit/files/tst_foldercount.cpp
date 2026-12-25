// Unit tests for apps/files/src/foldercount.{h,cpp} (gtest): how many items a folder holds, for the list view's Size column
// (docs/specs/files.md F4): hidden items told apart, a link followed, a file and a folder on a share never opened, answers off the
// GUI thread and only once asked, counted again when the folder changes. Built and run by scripts/dev/test.sh; the folders are made
// only under GRASSFIELD_TEST_TMP (inside the repository's .dev/), the tests skip without it.
#include "foldercount.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QEventLoop>
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>

#include <functional>
#include <memory>

#include <gtest/gtest.h>

namespace
{
class FolderCountTest : public testing::Test
{
protected:
    void SetUp() override
    {
        static int argc = 1;
        static char name[] = "tst_foldercount";
        static char *argv[] = {name, nullptr};
        if (!QCoreApplication::instance())
            new QCoreApplication(argc, argv);
        const QString base = qEnvironmentVariable("GRASSFIELD_TEST_TMP");
        if (base.isEmpty() || !QDir::cleanPath(base).contains(QLatin1String("/.dev/")))
            GTEST_SKIP() << "GRASSFIELD_TEST_TMP (a directory under .dev/) is not set";
        QDir().mkpath(base);
        m_dir = std::make_unique<QTemporaryDir>(base + QStringLiteral("/foldercount-XXXXXX"));
        ASSERT_TRUE(m_dir->isValid());
        m_disk.mounted = {{QStringLiteral("/"), QStringLiteral("ext4")}};
    }

    QString folder(const QString &name, const QStringList &items)
    {
        const QString path = m_dir->filePath(name);
        QDir().mkpath(path);
        for (const QString &item : items)
            QFile(path + QLatin1Char('/') + item).open(QIODevice::WriteOnly);
        return path;
    }

    static bool waitFor(const std::function<bool()> &done, int ms = 5000)
    {
        for (QDeadlineTimer until(ms); !done() && !until.hasExpired();)
            QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        return done();
    }

    std::unique_ptr<QTemporaryDir> m_dir;
    FolderStyleStore::Mounts m_disk;
};
} // namespace

TEST_F(FolderCountTest, HiddenItemsAreToldApartAndLinksFollowed)
{
    using FolderCount::Count;
    const QString path = folder(QStringLiteral("three"), {QStringLiteral("a"), QStringLiteral("b"), QStringLiteral(".c")});
    EXPECT_EQ(FolderCount::count(path, m_disk), (Count{2, 3}));
    EXPECT_EQ(FolderCount::count(folder(QStringLiteral("none"), {}), m_disk), (Count{0, 0}));
    const QString link = m_dir->filePath(QStringLiteral("link"));
    ASSERT_TRUE(QFile::link(path, link));
    EXPECT_EQ(FolderCount::count(link, m_disk), (Count{2, 3}));
    EXPECT_EQ(FolderCount::count(path + QStringLiteral("/a"), m_disk), Count()) << "a file";
    EXPECT_EQ(FolderCount::count(m_dir->filePath(QStringLiteral("gone")), m_disk), Count());
}

TEST_F(FolderCountTest, AFolderOnAShareIsNotOpened)
{
    const QString path = folder(QStringLiteral("share"), {QStringLiteral("a")});
    FolderStyleStore::Mounts mounts = m_disk;
    mounts.mounted.append({path, QStringLiteral("nfs4")});
    EXPECT_EQ(FolderCount::count(path, mounts), FolderCount::Count());
}

TEST_F(FolderCountTest, AnswersLaterOnceAndAgainWhenTheFolderChanges)
{
    const QString path = folder(QStringLiteral("live"), {QStringLiteral("a")});
    FolderCounts counts;
    counts.setMountsForTests(m_disk);
    QSignalSpy told(&counts, &FolderCounts::counted);
    EXPECT_EQ(counts.of(path).shown, -1) << "never waited for";
    EXPECT_EQ(counts.of(path).shown, -1);
    ASSERT_TRUE(waitFor([&] { return counts.of(path).shown == 1; }));
    EXPECT_EQ(told.count(), 1);
    folder(QStringLiteral("live"), {QStringLiteral("b"), QStringLiteral("c")});
    EXPECT_TRUE(waitFor([&] { return counts.of(path).shown == 3; })) << counts.of(path).shown;
    EXPECT_EQ(told.count(), 2);
    // Another folder is shown: an answer on its way is dropped.
    const QString other = folder(QStringLiteral("other"), {QStringLiteral("a")});
    counts.of(other);
    counts.clear();
    waitFor([] { return false; }, 100);
    EXPECT_EQ(told.count(), 2);
}
