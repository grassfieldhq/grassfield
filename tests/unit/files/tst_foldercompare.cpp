// Two folders listed and compared (docs/specs/files.md, "Comparing two folders"; E3.8), over the real KIO, in scratch folders.
// Part of files-kio-tests.
#include "foldercompare.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QThread>

#include <gtest/gtest.h>

#include <functional>
#include <memory>

#include <sys/stat.h>
#include <unistd.h>

namespace
{
bool waitFor(const std::function<bool()> &done, int ms = 10000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        QThread::msleep(2);
    }
    return done();
}

class FolderCompareTest : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(dir.isValid());
        put("Photos/a.jpg", "same", 1000);
        put("Copie/a.jpg", "same", 1000);
        put("Photos/2024/plage.jpg", "new one", 5000);
        put("Copie/2024/plage.jpg", "old", 1000);
        put("Photos/2024/kribi.jpg", "k", 1000);
        put("Copie/2025/noël.jpg", "nn", 1000);
        put("Copie/2025/nouvel an.jpg", "nnn", 1000);
        put("Photos/.caché", "h", 1000);
        put("Photos/.Trash-1000/info/x", "t", 1000);
        put("Photos/dates.txt", "text", 1000);
        put("Copie/dates.txt", "text", 9000);
    }

    void put(const char *path, const QByteArray &text, qint64 modified)
    {
        const QString whole = dir.filePath(QString::fromUtf8(path));
        QDir().mkpath(QFileInfo(whole).path());
        QFile f(whole);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(text);
        f.flush();
        ASSERT_TRUE(f.setFileTime(QDateTime::fromSecsSinceEpoch(modified), QFileDevice::FileModificationTime));
    }
    QUrl at(const char *path) const { return QUrl::fromLocalFile(dir.filePath(QString::fromUtf8(path))); }

    static QStringList rows(const FolderCompare &c)
    {
        QStringList out;
        for (int r = 0; r < c.rowCount(); ++r)
            out << c.data(c.index(r, 0), FolderCompare::PathRole).toString() + QStringLiteral(": ") + c.data(c.index(r, 0), FolderCompare::SaysRole).toString();
        return out;
    }

    QTemporaryDir dir;
};
} // namespace

TEST_F(FolderCompareTest, WhatDiffersInAllTheyHold)
{
    FolderCompare c(at("Photos/"), at("Copie"));
    EXPECT_EQ(c.phase(), QStringLiteral("listing"));
    ASSERT_TRUE(waitFor([&] { return c.phase() == QLatin1String("done"); })) << c.error().toStdString();
    EXPECT_EQ(rows(c), (QStringList{".caché: only in “Photos”", "2024/kribi.jpg: only in “Photos”", "2024/plage.jpg: newer in “Photos”", "2025: only in “Copie”", "dates.txt: newer in “Copie”"}));
    EXPECT_EQ(c.counts().value(QStringLiteral("differences")).toInt(), 5);
    EXPECT_EQ(c.counts().value(QStringLiteral("same")).toInt(), 1);
    const int folder = 3;
    EXPECT_EQ(c.data(c.index(folder, 0), FolderCompare::LeftTextRole).toString(), QStringLiteral("Not there"));
    EXPECT_EQ(c.data(c.index(folder, 0), FolderCompare::RightTextRole).toString(), QStringLiteral("2 items, 5 bytes"));
    EXPECT_FALSE(c.data(c.index(folder, 0), FolderCompare::LeftUrlRole).toUrl().isValid());
    EXPECT_EQ(c.data(c.index(folder, 0), FolderCompare::RightUrlRole).toUrl(), at("Copie/2025"));
    EXPECT_TRUE(c.data(c.index(2, 0), FolderCompare::LeftTextRole).toString().startsWith(QStringLiteral("Newer: ")));
    // What Glance reads (GlanceLink::itemsOf): addresses, not a list of anything.
    const QVariantMap both = c.glanceList(2);
    EXPECT_EQ(both.value(QStringLiteral("places")).value<QList<QUrl>>(), (QList<QUrl>{at("Photos/2024/plage.jpg"), at("Copie/2024/plage.jpg")}));
    EXPECT_TRUE(both.value(QStringLiteral("several")).toBool());
    EXPECT_EQ(c.glanceList(folder).value(QStringLiteral("places")).value<QList<QUrl>>(), QList<QUrl>{at("Copie/2025")});
    EXPECT_FALSE(c.glanceList(folder).value(QStringLiteral("several")).toBool());
    EXPECT_TRUE(c.glanceList(99).isEmpty());
    c.setShown(QStringLiteral("onlyRight"));
    EXPECT_EQ(rows(c), QStringList{"2025: only in “Copie”"});
    c.setShown(QStringLiteral("all"));
    EXPECT_EQ(c.rowCount(), 6);
    // Again, after something changed.
    c.setShown(QStringLiteral("differences"));
    put("Copie/2024/kribi.jpg", "k", 1000);
    c.again();
    ASSERT_TRUE(waitFor([&] { return c.phase() == QLatin1String("done"); }));
    EXPECT_EQ(c.rowCount(), 4);
}

TEST_F(FolderCompareTest, WhatFilesHoldWhateverTheirDates)
{
    put("Copie/a.jpg", "sbme", 1000);
    FolderCompare c(at("Photos"), at("Copie"));
    EXPECT_TRUE(c.canReadContents());
    ASSERT_TRUE(waitFor([&] { return c.phase() == QLatin1String("done"); }));
    EXPECT_EQ(c.counts().value(QStringLiteral("same")).toInt(), 1) << "one size, one date";
    c.setContents(true);
    ASSERT_TRUE(waitFor([&] { return c.phase() == QLatin1String("done"); }));
    const QStringList said = rows(c);
    EXPECT_TRUE(said.contains(QStringLiteral("a.jpg: different"))) << said.join(QStringLiteral(" | ")).toStdString();
    EXPECT_FALSE(said.join(QLatin1Char(' ')).contains(QStringLiteral("dates.txt"))) << "the same text";
    EXPECT_FALSE(FolderCompare(at("Photos"), QUrl(QStringLiteral("sftp://nowhere.invalid/x"))).canReadContents());
}

TEST_F(FolderCompareTest, AFolderThatCantBeListedIsNotAnEmptyOne)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "root reads every folder";
    const QByteArray locked = QFile::encodeName(dir.filePath(QStringLiteral("Photos/2024")));
    ASSERT_EQ(::chmod(locked.constData(), 0), 0);
    FolderCompare c(at("Photos"), at("Copie"));
    ASSERT_TRUE(waitFor([&] { return c.phase() == QLatin1String("done"); }));
    ::chmod(locked.constData(), 0700);
    EXPECT_TRUE(rows(c).contains(QStringLiteral("2024: can’t be read"))) << rows(c).join(QStringLiteral(" | ")).toStdString();
    EXPECT_FALSE(rows(c).join(QLatin1Char(' ')).contains(QStringLiteral("plage")));
}

TEST_F(FolderCompareTest, WhatCantBeComparedIsSaid)
{
    EXPECT_FALSE(FolderCompare::refusal(at("Photos"), at("Photos/")).isEmpty());
    EXPECT_FALSE(FolderCompare::refusal(at("Photos"), at("Photos/2024")).isEmpty());
    EXPECT_TRUE(FolderCompare::refusal(at("Photos"), at("Photos 2")).isEmpty());
    // The same folder by a link.
    ASSERT_TRUE(QFile::link(dir.filePath(QStringLiteral("Photos/2024")), dir.filePath(QStringLiteral("lien"))));
    FolderCompare same(at("Photos"), at("lien/"));
    ASSERT_TRUE(waitFor([&] { return same.phase() == QLatin1String("failed"); })) << same.phase().toStdString();
    EXPECT_FALSE(same.error().isEmpty());
    FolderCompare gone(at("Photos"), at("nowhere"));
    ASSERT_TRUE(waitFor([&] { return gone.phase() == QLatin1String("failed"); }));
    EXPECT_TRUE(gone.error().contains(QStringLiteral("nowhere"))) << gone.error().toStdString();
    EXPECT_EQ(gone.rowCount(), 0);
}
