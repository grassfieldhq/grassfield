// Two folders brought together (docs/specs/files.md, "Synchronising two folders"; E3.8): what is decided, what is done, and its one Undo step,
// over the real KIO and the scratch Trash. Part of files-kio-tests.
#include "filesapp.h"
#include "foldercompare.h"

#include <KIO/FileUndoManager>

#include <QCoreApplication>
#include <QDateTime>
#include <QDeadlineTimer>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QTemporaryDir>
#include <QThread>

#include <gtest/gtest.h>

#include <functional>
#include <memory>

#include <unistd.h>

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

class FolderSyncTest : public ::testing::Test
{
protected:
    void SetUp() override
    {
        // On the disk of the scratch home: KIO has no Trash for a file in memory (tmpfs).
        dir = std::make_unique<QTemporaryDir>(QDir::homePath() + QStringLiteral("/sync-XXXXXX"));
        ASSERT_TRUE(dir->isValid());
        if (QStorageInfo(dir->path()).fileSystemType() == "tmpfs")
            GTEST_SKIP() << "no Trash in memory: set GRASSFIELD_TEST_TMP to a folder on a disk";
        // KIO's worker makes the Trash when it starts, not again: other tests of this binary remove it.
        for (const char *part : {"/Trash/files", "/Trash/info"})
            ASSERT_TRUE(QDir().mkpath(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QLatin1String(part)));
        put("A/same.txt", "same", 1000);
        put("B/same.txt", "same", 1000);
        put("A/later.txt", "the new text", 5000);
        put("B/later.txt", "the old text", 1000);
        put("A/sub/earlier.txt", "old", 1000);
        put("B/sub/earlier.txt", "newer one", 5000);
        put("A/new/deep/1.txt", "one", 1000);
        put("A/new/2.txt", "two", 1000);
        put("B/extra/3.txt", "three", 1000);
        put("A/unlike.txt", "aaaa", 1000);
        put("B/unlike.txt", "bbbbb", 1000);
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
    QUrl at(const char *path) const { return QUrl::fromLocalFile(dir->filePath(QString::fromUtf8(path))); }

    // All a folder holds: "path=text@date".
    QStringList all(const char *folder) const
    {
        QStringList out;
        const QString top = dir->filePath(QString::fromUtf8(folder));
        QDirIterator it(top, QDir::Files | QDir::Hidden, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            QFile f(it.next());
            (void)f.open(QIODevice::ReadOnly);
            out << f.fileName().mid(top.size() + 1) + QLatin1Char('=') + QString::fromUtf8(f.readAll()) + QLatin1Char('@') + QString::number(QFileInfo(f).lastModified().toSecsSinceEpoch());
        }
        out.sort();
        return out;
    }

    static bool done(FolderCompare &c)
    {
        return waitFor([&] { return !c.busy() && c.phase() == QLatin1String("done"); });
    }

    static void emptyTrash()
    {
        const QString trash = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash");
        for (const char *part : {"/files", "/info"}) {
            const QDir folder(trash + QLatin1String(part));
            const QFileInfoList items = folder.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
            for (const QFileInfo &item : items) {
                if (item.isDir() && !item.isSymLink())
                    QDir(item.filePath()).removeRecursively();
                else
                    QFile::remove(item.filePath());
            }
        }
    }
    void TearDown() override
    {
        if (dir && !IsSkipped())
            emptyTrash();
    }

    std::unique_ptr<QTemporaryDir> dir;
};

QStringList takes(FolderCompare &c)
{
    QStringList out;
    for (int r = 0; r < c.rowCount(); ++r)
        out << c.data(c.index(r, 0), FolderCompare::PathRole).toString() + QStringLiteral(": ") + c.data(c.index(r, 0), FolderCompare::TakeTextRole).toString();
    return out;
}
} // namespace

TEST_F(FolderSyncTest, BothUpToDateAndBack)
{
    FilesApp app(QList<QUrl>{});
    QStringList said;
    QObject::connect(&app, &FilesApp::operationFailed, &app, [&said](const QString &m) { said << m; });
    const QStringList a = all("A");
    const QStringList b = all("B");
    std::unique_ptr<QObject> made(app.compareFolders(at("A"), at("B")));
    auto &c = *static_cast<FolderCompare *>(made.get());
    c.setAim(QStringLiteral("both"));
    app.synchronize(&c);
    EXPECT_FALSE(c.busy()) << "not before the comparison is done";
    ASSERT_TRUE(done(c));
    c.setAim(QStringLiteral("compare"));
    EXPECT_EQ(c.plan().value(QStringLiteral("items")).toInt(), 0);
    app.synchronize(&c);
    EXPECT_FALSE(c.busy()) << "nothing decided, nothing done";

    c.setAim(QStringLiteral("both"));
    EXPECT_EQ(takes(c), (QStringList{"extra: Copied to “A”", "later.txt: Replaced in “B”", "new: Copied to “B”", "sub/earlier.txt: Replaced in “A”", "unlike.txt: Left as it is"}));
    EXPECT_EQ(c.plan().value(QStringLiteral("bytes")).toInt(), 5 + 12 + 6 + 9);
    // One the person decides.
    c.turn(4, 1);
    EXPECT_EQ(takes(c).last(), QStringLiteral("unlike.txt: Replaced in “B”"));
    c.turn(4, 1);
    EXPECT_EQ(takes(c).last(), QStringLiteral("unlike.txt: Replaced in “B”")) << "as far as it goes";
    const QVariantMap right = c.plan().value(QStringLiteral("right")).toMap();
    EXPECT_EQ(right.value(QStringLiteral("added")).toInt(), 1);
    EXPECT_EQ(right.value(QStringLiteral("replaced")).toInt(), 2);
    EXPECT_EQ(right.value(QStringLiteral("newer")).toInt(), 0);

    app.synchronize(&c);
    EXPECT_TRUE(c.busy());
    ASSERT_EQ(app.jobs().size(), 1);
    ASSERT_TRUE(done(c));
    EXPECT_EQ(c.rowCount(), 0) << takes(c).join(QStringLiteral(" | ")).toStdString();
    EXPECT_EQ(all("A"), all("B"));
    EXPECT_TRUE(all("B").contains(QStringLiteral("new/deep/1.txt=one@1000"))) << all("B").join(QLatin1Char(' ')).toStdString();
    EXPECT_TRUE(all("A").contains(QStringLiteral("sub/earlier.txt=newer one@5000")));

    // One Undo step, whatever it took: both as they were, and nothing stays in the Trash but what was copied.
    ASSERT_TRUE(waitFor([&] { return app.canUndo(); }));
    EXPECT_EQ(app.undoText(), QStringLiteral("Undo Synchronize"));
    app.undo();
    ASSERT_TRUE(waitFor([&] { return !c.busy() && c.phase() == QLatin1String("done") && c.rowCount() == 5; }));
    EXPECT_EQ(all("A"), a);
    EXPECT_EQ(all("B"), b);
    EXPECT_FALSE(app.canRedo());
    EXPECT_EQ(said, QStringList());
}

TEST_F(FolderSyncTest, LikeTheOther)
{
    FilesApp app(QList<QUrl>{});
    const QStringList a = all("A");
    FolderCompare c(at("A"), at("B"));
    ASSERT_TRUE(done(c));
    c.setAim(QStringLiteral("likeLeft"));
    EXPECT_EQ(takes(c).constFirst(), QStringLiteral("extra: Left as it is"));
    EXPECT_EQ(c.plan().value(QStringLiteral("right")).toMap().value(QStringLiteral("newer")).toInt(), 1) << "sub/earlier.txt";
    c.setRemoves(true);
    EXPECT_EQ(takes(c).constFirst(), QStringLiteral("extra: Removed from “B”"));
    app.synchronize(&c);
    ASSERT_TRUE(done(c));
    EXPECT_EQ(all("A"), a) << "the model is left alone";
    EXPECT_EQ(all("B"), a);
    // R-6.13.7: what was replaced and what was removed are in the Trash.
    QStringList kept = QDir(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash/files")).entryList(QDir::AllEntries | QDir::NoDotAndDotDot);
    kept.sort();
    EXPECT_EQ(kept, (QStringList{"earlier.txt", "extra", "later.txt", "unlike.txt"}));
}

// A folder in the place of a file, a link: the other one goes first, and comes back with Undo.
TEST_F(FolderSyncTest, OneKindInThePlaceOfAnother)
{
    FilesApp app(QList<QUrl>{});
    put("A/thing/in.txt", "in", 1000);
    put("B/thing", "a file", 1000);
    ASSERT_TRUE(QFile::link(QStringLiteral("same.txt"), dir->filePath(QStringLiteral("A/link"))));
    ASSERT_TRUE(QFile::link(QStringLiteral("elsewhere"), dir->filePath(QStringLiteral("B/link"))));
    FolderCompare c(at("A"), at("B"));
    ASSERT_TRUE(done(c));
    c.setAim(QStringLiteral("likeLeft"));
    app.synchronize(&c);
    ASSERT_TRUE(done(c));
    EXPECT_EQ(QFile::symLinkTarget(dir->filePath(QStringLiteral("B/link"))), dir->filePath(QStringLiteral("B/same.txt")));
    EXPECT_TRUE(QFileInfo(dir->filePath(QStringLiteral("B/thing/in.txt"))).isFile());
    ASSERT_TRUE(waitFor([&] { return app.canUndo(); }));
    app.undo();
    ASSERT_TRUE(waitFor([&] { return QFileInfo(dir->filePath(QStringLiteral("B/thing"))).isFile() && !c.busy(); }));
    EXPECT_EQ(QFileInfo(dir->filePath(QStringLiteral("B/link"))).symLinkTarget(), dir->filePath(QStringLiteral("B/elsewhere")));
}

// Paused before it starts: nothing happens until it goes on. Stopped: said to nobody, and what was done can be undone.
TEST_F(FolderSyncTest, PausedAndStopped)
{
    FilesApp app(QList<QUrl>{});
    const QStringList b = all("B");
    FolderCompare c(at("A"), at("B"));
    ASSERT_TRUE(done(c));
    c.setAim(QStringLiteral("likeLeft"));
    app.synchronize(&c);
    ASSERT_EQ(app.jobs().size(), 1);
    const int id = app.jobs().constFirst().toMap().value(QStringLiteral("id")).toInt();
    app.pauseJob(id);
    waitFor([] { return false; }, 300);
    EXPECT_EQ(all("B"), b);
    EXPECT_TRUE(c.busy());
    app.resumeJob(id);
    ASSERT_TRUE(done(c));
    EXPECT_NE(all("B"), b);

    FolderCompare again(at("B"), at("A"));
    ASSERT_TRUE(done(again));
    again.setAim(QStringLiteral("likeLeft"));
    again.setRemoves(true);
    const QStringList a = all("A");
    app.synchronize(&again);
    app.cancelJob(app.jobs().constFirst().toMap().value(QStringLiteral("id")).toInt());
    ASSERT_TRUE(done(again));
    EXPECT_EQ(all("A"), a);
}

// A folder that can't be written in: it stops there, says why, and the rest can be undone.
TEST_F(FolderSyncTest, ItStopsAtWhatFails)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "root writes everywhere";
    FilesApp app(QList<QUrl>{});
    QStringList said;
    QObject::connect(&app, &FilesApp::operationFailed, &app, [&said](const QString &m) { said << m; });
    FolderCompare c(at("A"), at("B"));
    ASSERT_TRUE(done(c));
    c.setAim(QStringLiteral("both"));
    c.turn(0, -1);
    c.turn(1, -1);
    c.turn(3, -1);
    ASSERT_EQ(c.plan().value(QStringLiteral("items")).toInt(), 3) << takes(c).join(QStringLiteral(" | ")).toStdString();
    const QString b = dir->filePath(QStringLiteral("B"));
    ASSERT_TRUE(QFile::setPermissions(b, QFileDevice::ReadOwner | QFileDevice::ExeOwner));
    app.synchronize(&c);
    ASSERT_TRUE(waitFor([&] { return !c.busy(); }));
    QFile::setPermissions(b, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    EXPECT_EQ(said.size(), 1) << said.join(QStringLiteral(" | ")).toStdString();
    EXPECT_TRUE(QFileInfo::exists(dir->filePath(QStringLiteral("B/later.txt"))));
}
