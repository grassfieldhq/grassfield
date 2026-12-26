// Unit tests for apps/files/src/renamebatch.{h,cpp} (gtest): the names the renaming sheet shows (docs/specs/files.md "Renaming several items"):
// every name at every change of the options, what is wrong and where, and the date each picture was taken, read off the GUI thread. Built and run
// by scripts/dev/test.sh.
#include "renamebatch.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QFile>
#include <QTemporaryDir>

#include <gtest/gtest.h>

namespace
{
bool waitFor(const std::function<bool()> &done, int ms = 15000)
{
    const QDeadlineTimer until(ms);
    while (!done() && !until.hasExpired())
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    return done();
}

QList<RenameBatch::Item> items(const QStringList &names, const QString &folder = QStringLiteral("/d"))
{
    QList<RenameBatch::Item> out;
    for (const QString &name : names)
        out.append({QUrl::fromLocalFile(folder + QLatin1Char('/') + name), false, QDateTime(QDate(2026, 3, 4), QTime(5, 6, 7))});
    return out;
}

QString told(const RenameBatch &batch, int row, int role)
{
    return batch.data(batch.index(row), role).toString();
}

// A JPEG that only says when it was taken: one Exif block, its first table with the camera's one, that with DateTimeOriginal.
QByteArray takenOn(const QByteArray &when)
{
    const auto word = [](quint32 v, int size) {
        QByteArray out;
        for (int i = size - 1; i >= 0; --i)
            out.append(char(v >> 8 * i));
        return out;
    };
    const QByteArray first = word(1, 2) + word(0x8769, 2) + word(4, 2) + word(1, 4) + word(26, 4) + word(0, 4);
    const QByteArray camera = word(1, 2) + word(0x9003, 2) + word(2, 2) + word(quint32(when.size()) + 1, 4) + word(44, 4) + word(0, 4);
    const QByteArray block = QByteArray("Exif\0\0", 6) + "MM" + word(42, 2) + word(8, 4) + first + camera + when + '\0';
    return QByteArray("\xFF\xD8\xFF\xE1", 4) + word(quint32(block.size()) + 2, 2) + block + QByteArray("\xFF\xDA\0\2", 4);
}
} // namespace

TEST(RenameBatch, EveryNameFollowsTheOptions)
{
    RenameBatch batch(items({QStringLiteral("IMG_1.jpg"), QStringLiteral("IMG_2.jpg"), QStringLiteral("notes.txt")}));
    EXPECT_EQ(batch.count(), 3);
    EXPECT_EQ(batch.changes(), 0) << "nothing asked yet";
    EXPECT_EQ(batch.problem(), QString()) << "and nothing wrong about it";
    batch.setOptions({{QStringLiteral("find"), QStringLiteral("IMG")}, {QStringLiteral("replaceWith"), QStringLiteral("Trip")}});
    EXPECT_EQ(batch.changes(), 2);
    EXPECT_EQ(told(batch, 0, RenameBatch::FromRole), QStringLiteral("IMG_1.jpg"));
    EXPECT_EQ(told(batch, 0, RenameBatch::ToRole), QStringLiteral("Trip_1.jpg"));
    EXPECT_FALSE(batch.data(batch.index(2), RenameBatch::ChangesRole).toBool());
    EXPECT_EQ(batch.extensions(), 0);
    batch.setOptions({{QStringLiteral("find"), QStringLiteral("jpg")}, {QStringLiteral("replaceWith"), QStringLiteral("txt")}, {QStringLiteral("part"), 1}});
    EXPECT_EQ(batch.extensions(), 2) << "said before it is done";
}

TEST(RenameBatch, WhatIsWrongIsSaidWhereItIs)
{
    RenameBatch batch(items({QStringLiteral("a1.txt"), QStringLiteral("b.txt"), QStringLiteral("a2.txt")}));
    batch.setOptions({{QStringLiteral("find"), QStringLiteral("\\d")}, {QStringLiteral("expression"), true}});
    EXPECT_NE(batch.problem(), QString());
    EXPECT_NE(told(batch, 0, RenameBatch::ProblemRole), QString());
    EXPECT_EQ(told(batch, 1, RenameBatch::ProblemRole), QString());
    EXPECT_NE(told(batch, 2, RenameBatch::ProblemRole), QString());
    // An expression in the middle of being written: said, nothing changes.
    batch.setOptions({{QStringLiteral("find"), QStringLiteral("a(")}, {QStringLiteral("expression"), true}});
    EXPECT_TRUE(batch.problem().contains(QLatin1Char('3'))) << batch.problem().toStdString();
    EXPECT_EQ(batch.changes(), 0);
}

TEST(RenameBatch, ANameTakenInTheFolderIsMarked)
{
    QTemporaryDir dir;
    for (const QString &name : {QStringLiteral("a.txt"), QStringLiteral("b.txt"), QStringLiteral("trip a.txt"), QStringLiteral(".hidden")}) {
        QFile f(dir.filePath(name));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    }
    RenameBatch batch(items({QStringLiteral("a.txt"), QStringLiteral("b.txt")}, dir.path()));
    batch.setOptions({{QStringLiteral("mode"), 1}, {QStringLiteral("addText"), QStringLiteral("trip ")}, {QStringLiteral("where"), 1}});
    int told_ = 0;
    QObject::connect(&batch, &RenameBatch::namesChanged, &batch, [&told_] { ++told_; });
    batch.lookAround();
    ASSERT_TRUE(waitFor([&] { return told_ > 0; }));
    EXPECT_TRUE(told(batch, 0, RenameBatch::ProblemRole).contains(QStringLiteral("trip a.txt")));
    EXPECT_EQ(told(batch, 1, RenameBatch::ProblemRole), QString());
    EXPECT_NE(batch.problem(), QString());
    // The name another item of the batch leaves is not taken.
    batch.setOptions({{QStringLiteral("find"), QStringLiteral("a")}, {QStringLiteral("replaceWith"), QStringLiteral("b")}});
    EXPECT_NE(batch.problem(), QString()) << "b.txt keeps its name";
    batch.setOptions({{QStringLiteral("find"), QStringLiteral("^(a|b)")}, {QStringLiteral("replaceWith"), QStringLiteral("\\1\\1")}, {QStringLiteral("expression"), true}});
    EXPECT_EQ(batch.problem(), QString());
}

TEST(RenameBatch, TheDatesAreReadOnceAndOffTheThread)
{
    QTemporaryDir dir;
    const auto write = [&dir](const QString &name, const QByteArray &data) {
        QFile f(dir.filePath(name));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(data);
    };
    write(QStringLiteral("one.jpg"), takenOn("2025:08:14 09:05:01"));
    write(QStringLiteral("two.jpg"), "not a picture");
    write(QStringLiteral("notes.txt"), "text");
    RenameBatch batch(items({QStringLiteral("one.jpg"), QStringLiteral("two.jpg"), QStringLiteral("notes.txt")}, dir.path()));
    batch.setOptions({{QStringLiteral("mode"), 2}, {QStringLiteral("format"), 3}});
    EXPECT_FALSE(batch.ready());
    EXPECT_EQ(batch.changes(), 0) << "no name before its date";
    ASSERT_TRUE(waitFor([&] { return batch.ready(); }));
    EXPECT_EQ(batch.names(), (QStringList{QStringLiteral("2025-08-14 09.05.01.jpg"), QStringLiteral("2026-03-04 05.06.07.jpg"), QStringLiteral("2026-03-04 05.06.07.txt")}));
    EXPECT_EQ(batch.modified(), 2) << "the two that don't say when";
    batch.setOptions({{QStringLiteral("mode"), 0}});
    EXPECT_TRUE(batch.ready());
    EXPECT_EQ(batch.modified(), 0);
    // Closing the sheet while they are read asks nothing of it any more.
    auto *gone = new RenameBatch(items(QStringList(500, QStringLiteral("one.jpg")), dir.path()));
    gone->setOptions({{QStringLiteral("mode"), 2}, {QStringLiteral("format"), 3}});
    delete gone;
    waitFor([] { return false; }, 100);
}
