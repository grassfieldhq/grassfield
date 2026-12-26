// The files that hold the same in a folder, and what goes to the Trash (apps/files/src/folderduplicates.h; docs/specs/files.md, "Finding
// duplicates"; E3.8), over the real KIO and the scratch Trash. Part of files-kio-tests.
#include "filesapp.h"
#include "folderduplicates.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QTemporaryDir>
#include <QThread>

#include <gtest/gtest.h>

#include <functional>
#include <memory>

namespace
{
bool waitFor(const std::function<bool()> &done, int ms = 15000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        QThread::msleep(2);
    }
    return done();
}

bool done(const FolderDuplicates &d)
{
    return waitFor([&] { return !d.busy() && d.phase() == QLatin1String("done"); });
}

QString trash()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash");
}

class FolderDuplicatesTest : public ::testing::Test
{
protected:
    void SetUp() override
    {
        // On the disk of the scratch home: KIO has no Trash for a file in memory (tmpfs).
        dir = std::make_unique<QTemporaryDir>(QDir::homePath() + QStringLiteral("/same-XXXXXX"));
        ASSERT_TRUE(dir->isValid());
        put("Kribi.jpg", "the picture", 3000);
        put("2024/Kribi (1).jpg", "the picture", 1000);
        put("2024/Kribi (2).jpg", "the picture", 2000);
        put("Notes.txt", "notes", 1000);
        put("old/Notes.txt", "notes", 500);
        put("Other.txt", "other", 500);
    }
    void put(const char *path, const QByteArray &text, qint64 modified)
    {
        const QString whole = dir->filePath(QString::fromUtf8(path));
        QDir().mkpath(QFileInfo(whole).path());
        QFile f(whole);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(text);
        f.flush();
        ASSERT_TRUE(f.setFileTime(QDateTime::fromSecsSinceEpoch(modified), QFileDevice::FileModificationTime));
    }
    bool present(const char *path) const { return QFileInfo::exists(dir->filePath(QString::fromUtf8(path))); }
    QList<QUrl> folder() const { return {QUrl::fromLocalFile(dir->path())}; }

    std::unique_ptr<QTemporaryDir> dir;
};

QStringList rows(const FolderDuplicates &d)
{
    QStringList out;
    for (int r = 0; r < d.rowCount(); ++r) {
        const auto say = [&](int role) { return d.data(d.index(r, 0), role); };
        out << say(FolderDuplicates::GroupRole).toString() + QLatin1Char(' ') + say(FolderDuplicates::PathRole).toString() + (say(FolderDuplicates::MarkedRole).toBool() ? QStringLiteral(" x") : QString())
                + (say(FolderDuplicates::LastRole).toBool() ? QStringLiteral(" stays") : QString());
    }
    return out;
}
} // namespace

TEST_F(FolderDuplicatesTest, WhatIsFoundAndTicked)
{
    EXPECT_EQ(FolderDuplicates::refusal({}), QStringLiteral("Select a folder to look for duplicates in it."));
    EXPECT_FALSE(FolderDuplicates::refusal({QUrl(QStringLiteral("sftp://host/home"))}).isEmpty());
    EXPECT_TRUE(FolderDuplicates::refusal(folder()).isEmpty());

    FolderDuplicates d(folder());
    EXPECT_EQ(d.phase(), QStringLiteral("looking"));
    ASSERT_TRUE(done(d));
    EXPECT_EQ(rows(d), QStringList({"0 2024/Kribi (1).jpg", "0 2024/Kribi (2).jpg", "0 Kribi.jpg", "1 Notes.txt", "1 old/Notes.txt"}));
    EXPECT_EQ(d.copies(), 3);
    EXPECT_EQ(d.copiesSize(), QStringLiteral("27 bytes"));
    EXPECT_EQ(d.groupText(QStringLiteral("0")), QStringLiteral("3 files of 11 bytes"));
    EXPECT_EQ(d.marked(), 0) << "nothing at first";

    d.setKeep(QStringLiteral("oldest"));
    EXPECT_EQ(rows(d), QStringList({"0 2024/Kribi (1).jpg stays", "0 2024/Kribi (2).jpg x", "0 Kribi.jpg x", "1 Notes.txt x", "1 old/Notes.txt stays"}));
    EXPECT_EQ(d.marked(), 3);
    d.setKeep(QStringLiteral("newest"));
    EXPECT_EQ(rows(d), QStringList({"0 2024/Kribi (1).jpg x", "0 2024/Kribi (2).jpg x", "0 Kribi.jpg stays", "1 Notes.txt stays", "1 old/Notes.txt x"}));
    // One by one: never the last of them.
    EXPECT_FALSE(d.mark(2));
    EXPECT_TRUE(d.mark(0));
    EXPECT_TRUE(d.mark(2));
    EXPECT_EQ(rows(d).first(3), QStringList({"0 2024/Kribi (1).jpg stays", "0 2024/Kribi (2).jpg x", "0 Kribi.jpg x"}));
    EXPECT_EQ(d.marked(), 3);
    EXPECT_EQ(d.markedSize(), QStringLiteral("27 bytes"));

    // For Glance, in C++ lists: a QML array of addresses is not one.
    const QVariantMap list = d.glanceList(1);
    EXPECT_EQ(list.value(QStringLiteral("urls")).value<QList<QUrl>>().size(), 3);
    EXPECT_EQ(list.value(QStringLiteral("current")).toInt(), 1);
}

TEST_F(FolderDuplicatesTest, ToTheTrashAndBack)
{
    if (QStorageInfo(dir->path()).fileSystemType() == "tmpfs")
        GTEST_SKIP() << "no Trash in memory: set GRASSFIELD_TEST_TMP to a folder on a disk";
    // KIO's worker makes the Trash when it starts, not again: other tests of this binary remove it.
    for (const char *part : {"/files", "/info"})
        ASSERT_TRUE(QDir().mkpath(trash() + QLatin1String(part)));
    // What other tests of this binary left there.
    const auto held = [] { return QDir(trash() + QStringLiteral("/files")).entryList(QDir::AllEntries | QDir::NoDotAndDotDot); };
    const QStringList before = held();
    FilesApp app(QList<QUrl>{});
    std::unique_ptr<QObject> made(app.findDuplicates(folder()));
    auto &d = *static_cast<FolderDuplicates *>(made.get());
    ASSERT_TRUE(done(d));
    app.trashDuplicates(&d);
    EXPECT_FALSE(d.busy()) << "nothing ticked";
    d.setKeep(QStringLiteral("oldest"));
    app.trashDuplicates(&d);
    EXPECT_TRUE(d.busy());
    ASSERT_TRUE(done(d));
    EXPECT_EQ(d.rowCount(), 0);
    EXPECT_EQ(d.spared(), 0);
    EXPECT_TRUE(present("2024/Kribi (1).jpg") && present("old/Notes.txt") && present("Other.txt"));
    EXPECT_FALSE(present("Kribi.jpg") || present("2024/Kribi (2).jpg") || present("Notes.txt"));
    EXPECT_EQ(held().size(), before.size() + 3);
    ASSERT_TRUE(waitFor([&] { return app.canUndo(); }));
    app.undo();
    EXPECT_TRUE(waitFor([&] { return present("Kribi.jpg") && present("2024/Kribi (2).jpg") && present("Notes.txt"); }));
    EXPECT_TRUE(waitFor([&] { return held() == before; }));
}

// R-6.13.7: what changed since it was read is no copy, and nothing goes when the one that stays is gone.
TEST_F(FolderDuplicatesTest, LookedAtAgainFirst)
{
    FilesApp app(QList<QUrl>{});
    FolderDuplicates d(folder());
    ASSERT_TRUE(done(d));
    d.setKeep(QStringLiteral("oldest"));
    put("Kribi.jpg", "the picture, drawn on", 4000);
    QFile::remove(dir->filePath(QStringLiteral("old/Notes.txt")));
    int spared = 0;
    const QList<QUrl> ready = FolderDuplicates::ready(d.removals(), spared);
    EXPECT_EQ(ready, QList<QUrl>({QUrl::fromLocalFile(dir->filePath(QStringLiteral("2024/Kribi (2).jpg")))}));
    EXPECT_EQ(spared, 2);

    QFile::remove(dir->filePath(QStringLiteral("2024/Kribi (1).jpg")));
    app.trashDuplicates(&d);
    ASSERT_TRUE(done(d));
    EXPECT_EQ(d.spared(), 3);
    EXPECT_TRUE(present("Kribi.jpg") && present("2024/Kribi (2).jpg") && present("Notes.txt"));
    EXPECT_EQ(d.rowCount(), 0) << "they are no longer the same";
}
