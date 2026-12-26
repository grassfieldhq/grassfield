// Archives opened as folders (ADR-0089, docs/specs/files.md "Archives as folders"; apps/files/src/archivefolder.h, localcopy.h): the address of an archive,
// the check before it is listed, its listing by KIO's worker, what is copied or opened out of it. Real archives, made with bsdtar in a scratch folder;
// part of files-kio-tests (main, tst_kiodialogs.cpp).
#include "archivefolder.h"
#include "filesapp.h"
#include "foldermodel.h"
#include "launchguard.h"
#include "localcopy.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QThread>

#include <gtest/gtest.h>

#include <sys/stat.h>
#include <sys/xattr.h>
#include <unistd.h>

namespace
{
bool waitFor(const std::function<bool()> &done, int ms = 20000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
        QThread::msleep(5);
    }
    return done();
}

class ArchiveFolders : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(m_dir.isValid());
        if (QStandardPaths::findExecutable(QStringLiteral("bsdtar")).isEmpty())
            GTEST_SKIP() << "bsdtar is not installed";
        ASSERT_TRUE(QDir().mkpath(d("In/Trip/Photos")));
        write(d("In/Trip/Notes.txt"), "Hello\n");
        write(d("In/Trip/Photos/One.jpg"), "one");
        write(d("In/Trip/run.sh"), "#!/bin/sh\n", 04755);
        ASSERT_EQ(::symlink("/etc/passwd", qPrintable(d("In/Trip/away.txt"))), 0);
    }
    static void write(const QString &path, const QByteArray &data, unsigned mode = 0644)
    {
        QFile f(path);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(data);
        f.close();
        ASSERT_EQ(::chmod(QFile::encodeName(path).constData(), mode), 0);
    }
    QString make(const QString &name, const QStringList &options, const QStringList &what = {QStringLiteral("Trip")})
    {
        QProcess tar;
        tar.start(QStringLiteral("bsdtar"), options + QStringList{QStringLiteral("-cf"), d(name), QStringLiteral("-C"), d("In")} + what);
        EXPECT_TRUE(tar.waitForFinished() && tar.exitCode() == 0) << tar.readAllStandardError().toStdString();
        return d(name);
    }
    static QStringList namesIn(FolderModel &folder)
    {
        QStringList names;
        for (int row = 0; row < folder.rowCount(); ++row)
            names << folder.nameAt(row);
        names.sort();
        return names;
    }
    QString d(const QString &name) const { return m_dir.filePath(name); }

    QTemporaryDir m_dir{QDir(qEnvironmentVariableIsEmpty("GRASSFIELD_TEST_TMP") ? QDir::tempPath() : qEnvironmentVariable("GRASSFIELD_TEST_TMP")).filePath(QStringLiteral("archivefolder-XXXXXX"))};
};

} // namespace

TEST(ArchiveAddress, ToAndFro)
{
    EXPECT_EQ(ArchiveFolder::urlOf(QStringLiteral("/a b/c#1.zip")).path(), QStringLiteral("/a b/c#1.zip"));
    EXPECT_EQ(ArchiveFolder::urlOf(QStringLiteral("/a/c.tar.zst")).scheme(), QStringLiteral("tar"));
    EXPECT_EQ(ArchiveFolder::urlOf(QStringLiteral("/a/c.7Z")).scheme(), QStringLiteral("sevenz"));
    EXPECT_TRUE(ArchiveFolder::urlOf(QStringLiteral("/a/c.pdf")).isEmpty());
    EXPECT_EQ(ArchiveFolder::archiveOf(QUrl(QStringLiteral("zip:/a/c.zip/in/d.zip.txt"))), QStringLiteral("/a/c.zip"));
    EXPECT_TRUE(ArchiveFolder::archiveOf(QUrl(QStringLiteral("zip:/a/c/in"))).isEmpty());
    EXPECT_TRUE(ArchiveFolder::archiveOf(QUrl(QStringLiteral("file:///a/c.zip"))).isEmpty());
    EXPECT_FALSE(ArchiveFolder::isInside(QUrl(QStringLiteral("file:///a/c.zip"))));
}

TEST_F(ArchiveFolders, AFolderCanHaveAnArchivesName)
{
    ASSERT_TRUE(QDir().mkpath(d("old.zip")));
    QUrl url = ArchiveFolder::urlOf(make(QStringLiteral("old.zip/new.zip"), {QStringLiteral("--format"), QStringLiteral("zip")}));
    EXPECT_EQ(ArchiveFolder::archiveOf(url), d("old.zip/new.zip"));
}

TEST_F(ArchiveFolders, WhatATarHoldsIsCountedToItsLastByte)
{
    const QString tar = make(QStringLiteral("a.tar.xz"), {QStringLiteral("-J")});
    EXPECT_EQ(ArchiveFolder::look(tar), ArchiveFolder::Trouble::None);
    EXPECT_EQ(ArchiveFolder::look(tar, {}, 1000), ArchiveFolder::Trouble::TooLarge);
    EXPECT_EQ(ArchiveFolder::look(tar, {}, ArchiveFolder::kMostUnpacked, 1000), ArchiveFolder::Trouble::NoRoom);
    EXPECT_EQ(ArchiveFolder::look(d("none.tar.gz")), ArchiveFolder::Trouble::Gone);
    QFile whole(tar);
    ASSERT_TRUE(whole.open(QIODevice::ReadOnly));
    write(d("cut.tar.xz"), whole.readAll().left(whole.size() / 2));
    EXPECT_EQ(ArchiveFolder::look(d("cut.tar.xz")), ArchiveFolder::Trouble::Damaged);
    // Past the end that the table tells: 64 MiB of nothing in some 10 KiB.
    QProcess bomb;
    bomb.start(QStringLiteral("sh"), {QStringLiteral("-c"), QStringLiteral("{ bsdtar -cf - -C \"$1\" Trip; head -c 67108864 /dev/zero; } | xz -T1 > \"$2\""), QStringLiteral("sh"), d("In"), d("bomb.tar.xz")});
    ASSERT_TRUE(bomb.waitForFinished() && bomb.exitCode() == 0);
    EXPECT_EQ(ArchiveFolder::look(d("bomb.tar.xz"), {}, 32 * 1024 * 1024), ArchiveFolder::Trouble::TooLarge);
}

TEST_F(ArchiveFolders, ItsFoldersAreListedAndNothingCanBeWritten)
{
    FilesApp app(QList<QUrl>{});
    const QList<QPair<QString, QStringList>> kinds{{QStringLiteral("a.zip"), {QStringLiteral("--format"), QStringLiteral("zip")}},
                                                   {QStringLiteral("a.tar.gz"), {QStringLiteral("-z")}},
                                                   {QStringLiteral("a.tar.zst"), {QStringLiteral("--zstd")}},
                                                   {QStringLiteral("a.7z"), {QStringLiteral("--format"), QStringLiteral("7zip")}}};
    for (const auto &kind : kinds) {
        const QString path = make(kind.first, kind.second);
        FolderModel folder;
        folder.setUrl(app.archiveFolder(QUrl::fromLocalFile(path)));
        EXPECT_TRUE(folder.loading());
        ASSERT_TRUE(waitFor([&] { return !folder.loading(); })) << path.toStdString();
        EXPECT_EQ(namesIn(folder), QStringList{QStringLiteral("Trip")}) << path.toStdString() << folder.error().toStdString();
        EXPECT_TRUE(folder.isDirAt(0));
        EXPECT_FALSE(folder.writable());
        folder.setUrl(folder.urlAt(0));
        ASSERT_TRUE(waitFor([&] { return !folder.loading() && folder.rowCount() > 1; }));
        EXPECT_EQ(namesIn(folder), (QStringList{QStringLiteral("Notes.txt"), QStringLiteral("Photos"), QStringLiteral("away.txt"), QStringLiteral("run.sh")})) << path.toStdString();
        const QVariantList crumbs = app.pathSegments(folder.url());
        ASSERT_GE(crumbs.size(), 3);
        EXPECT_EQ(crumbs.at(crumbs.size() - 2).toMap().value(QStringLiteral("label")).toString(), kind.first);
        EXPECT_EQ(crumbs.at(crumbs.size() - 3).toMap().value(QStringLiteral("url")).toUrl(), QUrl::fromLocalFile(m_dir.path()));
        EXPECT_EQ(app.itemOf(app.archiveFolder(QUrl::fromLocalFile(path))), QUrl::fromLocalFile(path)) << "what is selected once one has gone up";
        EXPECT_EQ(app.itemOf(folder.url()), folder.url());
    }
}

TEST_F(ArchiveFolders, OneThatCantBeReadSaysSo)
{
    write(d("no.zip"), "not an archive");
    write(d("no.tar.gz"), "not an archive");
    for (const char *name : {"no.zip", "no.tar.gz", "none.zip"}) {
        FolderModel folder;
        folder.setUrl(ArchiveFolder::urlOf(d(QString::fromLatin1(name))));
        ASSERT_TRUE(waitFor([&] { return !folder.loading(); }));
        EXPECT_FALSE(folder.error().isEmpty()) << name;
        EXPECT_EQ(folder.rowCount(), 0);
    }
}

TEST_F(ArchiveFolders, ACopyOutKeepsTheMarksAndNoRight)
{
    FilesApp app(QList<QUrl>{});
    const QString path = make(QStringLiteral("a.tar.gz"), {QStringLiteral("-z")});
    if (::setxattr(QFile::encodeName(path).constData(), "user.xdg.origin.url", "https://example.org/a", 21, 0) != 0)
        GTEST_SKIP() << "no user extended attributes here";
    QUrl script = ArchiveFolder::urlOf(path);
    script.setPath(path + QStringLiteral("/Trip/run.sh"));
    ASSERT_TRUE(QDir().mkpath(d("Out")));
    app.transfer({script}, QUrl::fromLocalFile(d("Out")), nullptr, false);
    ASSERT_TRUE(waitFor([&] { return QFileInfo::exists(d("Out/run.sh")) && app.jobs().isEmpty(); }));
    EXPECT_EQ(LaunchGuard::downloadMarks(d("Out/run.sh")).origin, QByteArray("https://example.org/a"));
    struct stat st{};
    ASSERT_EQ(::stat(qPrintable(d("Out/run.sh")), &st), 0);
    EXPECT_EQ(st.st_mode & 07000, 0u) << "no right of the archive's making";
}

TEST_F(ArchiveFolders, AnItemIsOpenedFromACopy)
{
    FilesApp app(QList<QUrl>{});
    QStringList told;
    QObject::connect(&app, &FilesApp::operationFailed, &app, [&](const QString &m) { told << m; });
    const QString path = make(QStringLiteral("a.zip"), {QStringLiteral("--format"), QStringLiteral("zip")});
    QUrl notes = ArchiveFolder::urlOf(path);
    notes.setPath(path + QStringLiteral("/Trip/Notes.txt"));
    LocalCopy copy(notes);
    copy.setAutoDelete(false);
    bool ended = false;
    QObject::connect(&copy, &KJob::result, &copy, [&] { ended = true; });
    copy.start();
    ASSERT_TRUE(waitFor([&] { return ended; }));
    ASSERT_EQ(copy.error(), 0) << copy.errorString().toStdString();
    EXPECT_TRUE(copy.path().startsWith(LocalCopy::root()));
    QFile f(copy.path());
    ASSERT_TRUE(f.open(QIODevice::ReadOnly));
    EXPECT_EQ(f.readAll(), QByteArray("Hello\n"));
    struct stat st{};
    ASSERT_EQ(::stat(qPrintable(copy.path()), &st), 0);
    EXPECT_EQ(st.st_mode & 07777, 0400u);
    ASSERT_EQ(::stat(qPrintable(QFileInfo(copy.path()).path()), &st), 0);
    EXPECT_EQ(st.st_mode & 07777, 0700u);
    // Opening one gets that far: the copy goes on to what opens a file of this computer.
    qputenv("GRASSFIELD_FILES_NO_LAUNCH", "1");
    app.open({notes});
    ASSERT_TRUE(waitFor([&] { return told.size() == 1; }));
    qunsetenv("GRASSFIELD_FILES_NO_LAUNCH");
    EXPECT_TRUE(told.constFirst().contains(QStringLiteral("GRASSFIELD_FILES_NO_LAUNCH")));
    told.clear();
    // A program, or an archive in the archive, is not opened from there.
    QUrl script = notes;
    script.setPath(path + QStringLiteral("/Trip/in.zip"));
    app.open({script});
    ASSERT_TRUE(waitFor([&] { return told.size() == 1; }));
    EXPECT_TRUE(told.constFirst().contains(QStringLiteral("Copy it to a folder")));
}

TEST_F(ArchiveFolders, ALinkOutOfItShowsNothingOfTheComputer)
{
    const QString path = make(QStringLiteral("a.tar.gz"), {QStringLiteral("-z")});
    QUrl link = ArchiveFolder::urlOf(path);
    link.setPath(path + QStringLiteral("/Trip/away.txt"));
    LocalCopy copy(link);
    copy.setAutoDelete(false);
    bool ended = false;
    QObject::connect(&copy, &KJob::result, &copy, [&] { ended = true; });
    copy.start();
    ASSERT_TRUE(waitFor([&] { return ended; }));
    EXPECT_NE(copy.error(), 0) << QFile::exists(copy.path());
    EXPECT_TRUE(QDir(LocalCopy::root()).entryList(QDir::Dirs | QDir::NoDotAndDotDot).isEmpty() || copy.path().isEmpty());
}

// KIO's worker shows the names of some, opens none of their items, and reads nothing of the others.
TEST_F(ArchiveFolders, OneUnderAPasswordSaysSo)
{
    for (const char *encryption : {"zip:encryption=zipcrypt", "zip:encryption=aes256"}) {
        const QString path = make(QStringLiteral("lock.zip"), {QStringLiteral("--format"), QStringLiteral("zip"), QStringLiteral("--options"), QString::fromLatin1(encryption), QStringLiteral("--passphrase"), QStringLiteral("x")});
        EXPECT_EQ(ArchiveFolder::look(path), ArchiveFolder::Trouble::Locked) << encryption;
    }
    EXPECT_EQ(ArchiveFolder::look(make(QStringLiteral("open.zip"), {QStringLiteral("--format"), QStringLiteral("zip")})), ArchiveFolder::Trouble::None);
}
