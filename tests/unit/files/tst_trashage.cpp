// The Trash after 30 days (apps/files/src/trashage.h; files.md, "Settings"): which items have had their time, that only those are deleted, for
// good, that one that cannot be deleted keeps no other from its turn, and that nothing is looked at until it is asked for, then once a day.
// Over the real kio_trash, in the scratch home of files-kio-tests. Its listing covers the trash of every mounted volume, the owner's too, so
// every deletion here is held to the home trash (Options::only; kio_trash numbers it 0).
// Part of files-kio-tests.
#include "filesapp.h"
#include "runmode.h"
#include "trashage.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSettings>
#include <QStandardPaths>
#include <QThread>

#include <gtest/gtest.h>

#include <functional>
#include <unistd.h>

namespace
{
const QDateTime kNow(QDate(2026, 12, 25), QTime(12, 0));

bool waitFor(const std::function<bool()> &done, int ms = 10000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        QThread::msleep(2);
    }
    return done();
}

QString trashDir()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash");
}

void write(const QString &path, const QByteArray &bytes)
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write(bytes);
}

// An item of the home trash, deleted on `date` (as it stands in its .trashinfo).
void trashed(const QString &name, const QByteArray &date, bool folder = false)
{
    write(trashDir() + QStringLiteral("/files/") + name + (folder ? QStringLiteral("/inside.txt") : QString()), "x");
    write(trashDir() + QStringLiteral("/info/") + name + QStringLiteral(".trashinfo"),
          "[Trash Info]\nPath=/tmp/" + name.toUtf8() + (date.isEmpty() ? QByteArray() : "\nDeletionDate=" + date) + "\n");
}

QStringList inTrash()
{
    return QDir(trashDir() + QStringLiteral("/files")).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden, QDir::Name);
}

QStringList infos()
{
    return QDir(trashDir() + QStringLiteral("/info")).entryList(QDir::Files | QDir::Hidden, QDir::Name);
}

TrashAge::Options options()
{
    TrashAge::Options o;
    o.firstMs = 50;
    o.tickMs = 100;
    o.only = [](const QUrl &item) { return item.path().startsWith(QLatin1String("/0-")); };
    o.now = [] { return kNow; };
    return o;
}

class TrashAgeRun : public ::testing::Test
{
protected:
    void SetUp() override
    {
        if (grassfield::apps::runmode::dev())
            GTEST_SKIP() << "a dev session never touches the trash (ADR-0011)";
        QDir(trashDir()).removeRecursively();
        QDir().mkpath(trashDir() + QStringLiteral("/files"));
        QDir().mkpath(trashDir() + QStringLiteral("/info"));
    }
    void TearDown() override
    {
        QFile::setPermissions(trashDir() + QStringLiteral("/files"), QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
        QDir(trashDir()).removeRecursively();
    }
};
} // namespace

TEST(TrashAgeDue, ThirtyDaysAndADateThatIsKnown)
{
    EXPECT_FALSE(TrashAge::due(kNow, kNow));
    EXPECT_FALSE(TrashAge::due(kNow.addDays(-30), kNow)) << "to the second";
    EXPECT_TRUE(TrashAge::due(kNow.addDays(-30).addSecs(-1), kNow));
    EXPECT_TRUE(TrashAge::due(kNow.addYears(-3), kNow));
    EXPECT_FALSE(TrashAge::due(QDateTime(), kNow)) << "no date: never";
    EXPECT_FALSE(TrashAge::due(kNow.addDays(3), kNow)) << "a date to come: a clock that was wrong";
}

TEST_F(TrashAgeRun, OnlyWhatHasHadItsTimeIsDeleted)
{
    trashed(QStringLiteral("old.txt"), "2026-11-01T10:00:00");
    trashed(QStringLiteral("old folder"), "2026-10-01T10:00:00", true);
    trashed(QStringLiteral(".old hidden"), "2026-10-01T10:00:00");
    trashed(QStringLiteral("recent.txt"), "2026-12-01T10:00:00");
    trashed(QStringLiteral("no date.txt"), "");
    trashed(QStringLiteral("junk date.txt"), "yesterday");
    trashed(QStringLiteral("to come.txt"), "2031-01-01T10:00:00");
    TrashAge age(options(), nullptr);
    std::optional<QList<QUrl>> found;
    bool answered = false;
    age.look([&](const std::optional<QList<QUrl>> &items) {
        found = items;
        answered = true;
    });
    ASSERT_TRUE(waitFor([&] { return answered; }));
    ASSERT_TRUE(found);
    EXPECT_EQ(found->size(), 3);
    EXPECT_EQ(inTrash().size(), 7) << "counting deletes nothing";

    int deleted = -1;
    int kept = -1;
    QObject::connect(&age, &TrashAge::done, &age, [&](int d, int k) {
        deleted = d;
        kept = k;
    });
    age.start(QDate());
    ASSERT_TRUE(waitFor([&] { return deleted >= 0; }));
    EXPECT_EQ(deleted, 3);
    EXPECT_EQ(kept, 0);
    EXPECT_EQ(inTrash(), (QStringList{QStringLiteral("junk date.txt"), QStringLiteral("no date.txt"), QStringLiteral("recent.txt"), QStringLiteral("to come.txt")}));
    EXPECT_EQ(infos().size(), 4) << "and their record in the Trash";
}

TEST_F(TrashAgeRun, OnceADayAndNeverWhenItIsOff)
{
    trashed(QStringLiteral("old.txt"), "2026-11-01T10:00:00");
    QDateTime now = kNow;
    TrashAge::Options o = options();
    o.now = [&now] { return now; };
    TrashAge age(o, nullptr);
    int runs = 0;
    QObject::connect(&age, &TrashAge::done, &age, [&] { ++runs; });
    waitFor([] { return false; }, 400);
    EXPECT_EQ(runs, 0) << "not asked for";
    age.start(kNow.date());
    waitFor([] { return false; }, 400);
    EXPECT_EQ(runs, 0) << "done today already";
    EXPECT_EQ(inTrash().size(), 1);
    now = kNow.addDays(1);
    ASSERT_TRUE(waitFor([&] { return runs == 1; })) << "the day changed";
    EXPECT_TRUE(inTrash().isEmpty());
    waitFor([] { return false; }, 400);
    EXPECT_EQ(runs, 1);
    trashed(QStringLiteral("old.txt"), "2026-11-01T10:00:00");
    age.stop();
    now = kNow.addDays(2);
    waitFor([] { return false; }, 400);
    EXPECT_EQ(runs, 1);
    EXPECT_EQ(inTrash().size(), 1);
}

TEST_F(TrashAgeRun, WhatCannotBeDeletedIsSaidAndEachIsTried)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "root deletes everything";
    for (const char *name : {"a", "b", "c"})
        trashed(QLatin1String(name), "2026-11-01T10:00:00");
    const QString files = trashDir() + QStringLiteral("/files");
    ASSERT_TRUE(QFile::setPermissions(files, QFileDevice::ReadOwner | QFileDevice::ExeOwner)); // a volume mounted read-only
    TrashAge age(options(), nullptr);
    int deleted = -1;
    int kept = -1;
    QString why;
    QObject::connect(&age, &TrashAge::done, &age, [&](int d, int k, const QString &w) {
        deleted = d;
        kept = k;
        why = w;
    });
    age.start(QDate());
    ASSERT_TRUE(waitFor([&] { return deleted >= 0; }));
    EXPECT_EQ(deleted, 0);
    EXPECT_EQ(kept, 3) << "the first one kept no other from its try";
    EXPECT_FALSE(why.isEmpty());
    EXPECT_EQ(inTrash().size(), 3);
    ASSERT_TRUE(QFile::setPermissions(files, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
    deleted = -1;
    age.start(QDate());
    ASSERT_TRUE(waitFor([&] { return deleted >= 0; }));
    EXPECT_EQ(deleted, 3);
}

// Files itself: off until it is asked for. Its own deletion is not run here (it covers every volume's trash).
TEST(TrashAgeSetting, OffUntilItIsAskedFor)
{
    FilesApp app(QList<QUrl>{});
    EXPECT_FALSE(app.removesOldTrash());
    app.setRemovesOldTrash(true); // this process does not hold the name of Files: nothing starts
    EXPECT_EQ(app.removesOldTrash(), !grassfield::apps::runmode::dev());
    app.setRemovesOldTrash(false);
    EXPECT_FALSE(app.removesOldTrash());
    QSettings(QStringLiteral("Grassfield"), QStringLiteral("Files")).remove(QStringLiteral("trash/removeOld"));
}
