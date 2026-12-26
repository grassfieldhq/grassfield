// The files that hold the same (apps/files/src/duplicatelogic.h; docs/specs/files.md, "Finding duplicates"): the walk, the reading, the one kept.
#include "duplicatelogic.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>

#include <gtest/gtest.h>

#include <sys/stat.h>
#include <unistd.h>

using DuplicateLogic::File;
using DuplicateLogic::Found;
using DuplicateLogic::Group;
using DuplicateLogic::Keep;
using DuplicateLogic::Progress;

namespace
{
class DuplicateLogicTest : public ::testing::Test
{
protected:
    void put(const QString &path, const QByteArray &text, qint64 modified = 1000)
    {
        const QString whole = dir.filePath(path);
        QDir().mkpath(QFileInfo(whole).path());
        QFile f(whole);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(text);
        f.flush();
        ASSERT_TRUE(f.setFileTime(QDateTime::fromSecsSinceEpoch(modified), QFileDevice::FileModificationTime));
    }
    Found walk(const QStringList &folders = {QString()}, int most = DuplicateLogic::kMostFiles)
    {
        QStringList whole;
        for (const QString &folder : folders)
            whole << (folder.isEmpty() ? dir.path() : dir.filePath(folder));
        return DuplicateLogic::walk(whole, progress, [this](const QByteArray &) { return onDisk; }, most);
    }
    QStringList names(const QList<File> &files) const
    {
        QStringList out;
        for (const File &file : files)
            out << file.path.mid(dir.path().size() + 1);
        out.sort();
        return out;
    }
    QStringList groups(const QList<Group> &groups) const
    {
        QStringList out;
        for (const Group &group : groups)
            out << QString::number(group.size) + QStringLiteral(": ") + names(group.files).join(QStringLiteral(", "));
        return out;
    }

    QTemporaryDir dir;
    Progress progress;
    bool onDisk = true;
};
} // namespace

TEST_F(DuplicateLogicTest, WhatIsLookedAt)
{
    put("a.txt", "one");
    put("sub/deep/b.txt", "two");
    put("empty.txt", "");
    put(".hidden", "three");
    put(".git/objects/c", "four");
    put("sub/.cache/d", "five");
    ASSERT_TRUE(QFile::link(dir.filePath("a.txt"), dir.filePath("link.txt")));
    ASSERT_TRUE(QFile::link(dir.filePath("sub"), dir.filePath("folder link")));
    ASSERT_EQ(::link(QFile::encodeName(dir.filePath("a.txt")).constData(), QFile::encodeName(dir.filePath("sub/same file.txt")).constData()), 0);
    ASSERT_EQ(::mkfifo(QFile::encodeName(dir.filePath("pipe")).constData(), 0600), 0);
    Found found = walk();
    EXPECT_EQ(found.files.size(), 2) << names(found.files).join(' ').toStdString();
    EXPECT_TRUE(names(found.files).contains("sub/deep/b.txt"));
    EXPECT_EQ(found.leftOut, 0);
    EXPECT_EQ(progress.found, 2);
    // A folder and one inside it: looked at once. A link asked for is followed.
    EXPECT_EQ(walk({"", "sub"}).files.size(), 2);
    EXPECT_EQ(names(walk({"folder link"}).files).size(), 2);
    EXPECT_EQ(walk({"gone"}).leftOut, 1);
    EXPECT_TRUE(walk({""}, 1).tooMany);
    // Not on a disk of this computer: left out, and counted.
    onDisk = false;
    found = walk();
    EXPECT_TRUE(found.files.isEmpty());
    EXPECT_EQ(found.leftOut, 1);
    progress.stop = true;
    onDisk = true;
    EXPECT_TRUE(walk().files.isEmpty());
}

TEST_F(DuplicateLogicTest, AFolderThatCantBeRead)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "root reads everything";
    put("closed/a.txt", "one");
    put("b.txt", "one");
    ASSERT_EQ(::chmod(QFile::encodeName(dir.filePath("closed")).constData(), 0), 0);
    const Found found = walk();
    ::chmod(QFile::encodeName(dir.filePath("closed")).constData(), 0700);
    EXPECT_EQ(names(found.files), QStringList({"b.txt"}));
    EXPECT_EQ(found.leftOut, 1);
}

TEST_F(DuplicateLogicTest, TheSameToTheLastByte)
{
    // One size and one beginning, another end; one size, another beginning; the same but for the name and the date.
    const QByteArray big(200 * 1024, 'x');
    put("big 1", big + "1");
    put("big 2", big + "2");
    put("other/big 3", big + "1", 9000);
    put("small 1", "abc");
    put("small 2", "abd");
    put("small 3", "abc");
    put("small 4", "abc");
    put("alone", "only one of its size");
    int leftOut = 0;
    QList<Group> same = DuplicateLogic::same(walk().files, progress, leftOut);
    EXPECT_EQ(groups(same), QStringList({"204801: big 1, other/big 3", "3: small 1, small 3, small 4"})) << "the heaviest copies first";
    EXPECT_EQ(leftOut, 0);
    EXPECT_EQ(progress.toRead, 3 * (big.size() + 1)) << "only those of the same beginning are read whole";
    EXPECT_EQ(progress.read, progress.toRead);

    // One that changes between the walk and the reading is in no group.
    QList<File> files = walk().files;
    put("other/big 3", big + "1", 9500);
    same = DuplicateLogic::same(files, progress, leftOut);
    EXPECT_EQ(groups(same), QStringList({"3: small 1, small 3, small 4"}));
    EXPECT_EQ(leftOut, 1);
    progress.stop = true;
    EXPECT_TRUE(DuplicateLogic::same(walk().files, progress, leftOut).isEmpty());
}

TEST_F(DuplicateLogicTest, TheOneThatStays)
{
    const Group group{3, {{"/h/copies/Kribi.jpg", 3, 2000}, {"/h/Kribi.jpg", 3, 2000}, {"/h/old/Kribi.jpg", 3, 3000}}};
    EXPECT_EQ(DuplicateLogic::kept(group, Keep::Every), -1);
    EXPECT_EQ(DuplicateLogic::kept(group, Keep::Oldest), 1) << "of two of the same date, the shortest path";
    EXPECT_EQ(DuplicateLogic::kept(group, Keep::Newest), 2);
}

TEST_F(DuplicateLogicTest, StillWhatWasRead)
{
    put("a", "abc");
    put("b", "abc");
    const QList<File> files = walk().files;
    ASSERT_EQ(files.size(), 2);
    EXPECT_TRUE(DuplicateLogic::unchanged(files.at(0)) && DuplicateLogic::unchanged(files.at(1)));
    const QString first = names({files.at(0)}).constFirst();
    const QString second = names({files.at(1)}).constFirst();
    put(first, "abd", 1001);
    EXPECT_FALSE(DuplicateLogic::unchanged(files.at(0)));
    // The same name, size and date, but another file.
    QFile::remove(dir.filePath(second));
    put("another", "zzz");
    put(second, "abe");
    EXPECT_FALSE(DuplicateLogic::unchanged(files.at(1)));
    QFile::remove(dir.filePath(second));
    EXPECT_FALSE(DuplicateLogic::unchanged(files.at(1)));
}
