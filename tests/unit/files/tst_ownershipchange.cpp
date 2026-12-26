// "Take Ownership…" (ADR-0092; apps/files/src/ownershipchange.h): what the sheet is told, what is run and on which item, what is said afterwards. The
// program in pkexec's place is a script of the test's. Part of files-kio-tests.
#include "filesapp.h"
#include "ownershipchange.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QEvent>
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
constexpr uid_t kPerson = 54321;

bool waitFor(const std::function<bool()> &done, int ms = 15000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        QThread::msleep(2);
    }
    return done();
}

class OwnershipChangeTest : public ::testing::Test
{
protected:
    void SetUp() override
    {
        dir = std::make_unique<QTemporaryDir>(QDir::homePath() + QStringLiteral("/owner-XXXXXX"));
        ASSERT_TRUE(dir->isValid());
        put("Photos/2024/a.jpg");
        put("Photos/b.jpg");
        put("Notes.txt");
        me.uid = kPerson;
        me.gid = kPerson;
        me.home = QFile::encodeName(QFileInfo(dir->path()).canonicalFilePath());
        OwnershipChange::setSurroundingsForTests([this] {
            Ownership::Surroundings about;
            about.me = me;
            about.linksProtected = true;
            about.anyDisk = true;
            return about;
        });
        // What it was given, then what it does.
        asker("exit 0");
    }
    void TearDown() override
    {
        OwnershipChange::setAskerForTests({});
        OwnershipChange::setSurroundingsForTests({});
    }
    void put(const char *name)
    {
        QDir().mkpath(QFileInfo(path(name)).path());
        QFile f(path(name));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write("x");
    }
    void asker(const QByteArray &does)
    {
        const QString program = path("asker.sh");
        QFile f(program);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly | QIODevice::Truncate));
        f.write("#!/bin/sh\necho \"$*\" > \"" + QFile::encodeName(path("asked")) + "\"\nreadlink /proc/self/fd/0 >> \"" + QFile::encodeName(path("asked")) + "\"\nenv | sort | grep -v '^\\(PWD\\|_\\|SHLVL\\|OLDPWD\\)=' >> \""
                + QFile::encodeName(path("asked")) + "\"\n" + does + "\n");
        f.close();
        ASSERT_TRUE(f.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        OwnershipChange::setAskerForTests(program);
    }
    QStringList asked() const
    {
        QFile f(path("asked"));
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).split(QLatin1Char('\n'), Qt::SkipEmptyParts) : QStringList();
    }
    QString path(const char *name) const { return dir->filePath(QString::fromUtf8(name)); }
    QUrl url(const char *name) const { return QUrl::fromLocalFile(path(name)); }
    static bool settled(const OwnershipChange *change)
    {
        return waitFor([&] { return change->phase() == QLatin1String("ready") || change->phase() == QLatin1String("refused"); });
    }

    std::unique_ptr<QTemporaryDir> dir;
    Ownership::Account me;
};
} // namespace

TEST_F(OwnershipChangeTest, WhatTheSheetIsTold)
{
    FilesApp app(QList<QUrl>{});
    auto *change = qobject_cast<OwnershipChange *>(app.takeOwnership(url("Photos")));
    ASSERT_TRUE(change);
    EXPECT_EQ(change->phase(), QStringLiteral("looking"));
    ASSERT_TRUE(settled(change));
    EXPECT_EQ(change->phase(), QStringLiteral("ready"));
    EXPECT_EQ(change->name(), QStringLiteral("Photos"));
    EXPECT_EQ(change->owner(), Ownership::nameOf(::geteuid()));
    EXPECT_EQ(change->place(), QFile::decodeName(me.home));
    EXPECT_TRUE(change->folder());
    EXPECT_FALSE(change->mine());
    EXPECT_TRUE(change->countText().isEmpty());
    change->setEnclosed(true);
    ASSERT_TRUE(settled(change));
    EXPECT_EQ(change->countText(), QStringLiteral("4 items change owner."));
    EXPECT_TRUE(change->warning().isEmpty());
    ASSERT_EQ(::chmod(QFile::encodeName(path("Photos/2024")).constData(), 0777), 0);
    me.sharedGroup = true;
    me.group = QStringLiteral("users");
    change->setEnclosed(false);
    change->setEnclosed(true);
    ASSERT_TRUE(settled(change));
    EXPECT_EQ(change->warning(), QStringLiteral("Anyone on this computer can write in it. You can change that afterwards. Its group becomes “users”, which has other members."));
    EXPECT_TRUE(asked().isEmpty()) << "nothing is run for the sheet";
    bool gone = false;
    QObject::connect(change, &QObject::destroyed, change, [&] { gone = true; });
    change->close();
    // No event loop runs here: what deleteLater() posted is sent by hand.
    QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
    EXPECT_TRUE(gone);
}

TEST_F(OwnershipChangeTest, Refused)
{
    FilesApp app(QList<QUrl>{});
    ASSERT_EQ(::link(QFile::encodeName(path("Notes.txt")).constData(), QFile::encodeName(path("Autre.txt")).constData()), 0);
    auto *change = qobject_cast<OwnershipChange *>(app.takeOwnership(url("Notes.txt")));
    ASSERT_TRUE(settled(change));
    EXPECT_EQ(change->phase(), QStringLiteral("refused"));
    EXPECT_EQ(change->reason(), QStringLiteral("It has other names elsewhere, and they would change too."));
    EXPECT_FALSE(change->begin().isEmpty());
    QCoreApplication::processEvents();
    EXPECT_EQ(change->phase(), QStringLiteral("refused"));
    EXPECT_TRUE(asked().isEmpty());
    change->close();
}

// The two commands, on the item that was pinned, with an environment of three lines.
TEST_F(OwnershipChangeTest, WhatIsRun)
{
    FilesApp app(QList<QUrl>{});
    QStringList failed;
    QObject::connect(&app, &FilesApp::operationFailed, &app, [&](const QString &message) { failed << message; });
    int read = 0;
    QObject::connect(&app, &FilesApp::permissionsChanged, &app, [&] { ++read; });
    // The system's answer waits for the test.
    const QByteArray go = QFile::encodeName(path("go"));
    asker("while [ ! -e \"" + go + "\" ]; do sleep .02; done; rm \"" + go + "\"");
    for (const bool enclosed : {false, true}) {
        failed.clear();
        read = 0;
        auto *change = qobject_cast<OwnershipChange *>(app.takeOwnership(url("Photos")));
        ASSERT_TRUE(settled(change));
        change->setEnclosed(enclosed);
        ASSERT_TRUE(settled(change));
        EXPECT_EQ(change->begin(), QString());
        EXPECT_EQ(change->phase(), QStringLiteral("asking"));
        change->close(); // the sheet closes; the change goes on
        // One at a time: a second one, ready, is told so when it begins.
        auto *second = qobject_cast<OwnershipChange *>(app.takeOwnership(url("Notes.txt")));
        ASSERT_TRUE(settled(second));
        EXPECT_EQ(second->begin(), QStringLiteral("Files is already taking another item. Try again when it is done."));
        EXPECT_EQ(second->phase(), QStringLiteral("ready"));
        second->close();
        put("go");
        ASSERT_TRUE(waitFor([&] { return read == 1; }));
        EXPECT_EQ(asked(),
                  (QStringList{enclosed ? QStringLiteral("--disable-internal-agent /usr/bin/chown -R -H -h -- +54321:+54321 /proc/self/fd/0/.")
                                        : QStringLiteral("--disable-internal-agent /usr/bin/chown -- +54321:+54321 /proc/self/fd/0"),
                               QFileInfo(path("Photos")).canonicalFilePath(), QStringLiteral("LC_ALL=C"), QStringLiteral("PATH=/usr/bin"), QStringLiteral("SHELL=/bin/sh")}));
        // The program said yes, and the item is not the person's: what is, counts.
        ASSERT_EQ(failed.count(), 1);
        EXPECT_EQ(failed.first(), enclosed ? QStringLiteral("Not everything in “Photos” could be made yours.") : QStringLiteral("“Photos” couldn’t be made yours."));
    }
}

TEST_F(OwnershipChangeTest, PutAwayAndNoOneToAsk)
{
    FilesApp app(QList<QUrl>{});
    QStringList failed;
    QObject::connect(&app, &FilesApp::operationFailed, &app, [&](const QString &message) { failed << message; });
    const auto say = [&] {
        failed.clear();
        auto *change = qobject_cast<OwnershipChange *>(app.takeOwnership(url("Notes.txt")));
        EXPECT_TRUE(settled(change));
        change->begin();
        EXPECT_TRUE(waitFor([&] { return failed.count() == 1; }));
        return failed.isEmpty() ? QString() : failed.first();
    };
    asker("exit 126");
    EXPECT_EQ(say(), QStringLiteral("Nothing was changed: the question was put away."));
    asker("exit 127");
    EXPECT_EQ(say(), QStringLiteral("Nothing was changed: the system didn’t allow it, or found no one to ask."));
    OwnershipChange::setAskerForTests(path("absent"));
    EXPECT_EQ(say(), QStringLiteral("Nothing was changed: the system didn’t allow it, or found no one to ask."));
}

// Another application moved it while the system was asking: the card, which followed it, is told where it is.
TEST_F(OwnershipChangeTest, MovedMeanwhile)
{
    FilesApp app(QList<QUrl>{});
    QList<QUrl> told;
    QObject::connect(&app, &FilesApp::permissionsChanged, &app, [&](const QUrl &url) { told << url; });
    asker("mv \"" + QFile::encodeName(path("Notes.txt")) + "\" \"" + QFile::encodeName(path("Carnet.txt")) + "\"; exit 126");
    auto *change = qobject_cast<OwnershipChange *>(app.takeOwnership(url("Notes.txt")));
    ASSERT_TRUE(settled(change));
    EXPECT_TRUE(change->begin().isEmpty());
    ASSERT_TRUE(waitFor([&] { return told.size() == 2; }));
    EXPECT_EQ(told.first(), QUrl::fromLocalFile(QFileInfo(path("Carnet.txt")).canonicalFilePath()));
    EXPECT_EQ(told.last(), url("Notes.txt"));
}

TEST_F(OwnershipChangeTest, NothingIsSaidOfWhatIsGone)
{
    FilesApp app(QList<QUrl>{});
    auto *change = qobject_cast<OwnershipChange *>(app.takeOwnership(url("absent.txt")));
    ASSERT_TRUE(settled(change));
    EXPECT_EQ(change->phase(), QStringLiteral("refused"));
    EXPECT_TRUE(change->owner().isEmpty());
    EXPECT_EQ(change->reason(), QStringLiteral("It can’t be found."));
    change->close();
    EXPECT_FALSE(app.takeOwnership(QUrl(QStringLiteral("grassfield-app:/x.desktop")))) << "an application is no item of a disk";
}

TEST_F(OwnershipChangeTest, NoWayToAsk)
{
    FilesApp app(QList<QUrl>{});
    auto *change = qobject_cast<OwnershipChange *>(app.takeOwnership(url("Notes.txt")));
    ASSERT_TRUE(settled(change));
    qputenv("GRASSFIELD_DEV", "1");
    OwnershipChange::setAskerForTests({});
    EXPECT_EQ(change->begin(), QStringLiteral("There is no way to ask for an administrator here."));
    qunsetenv("GRASSFIELD_DEV");
    EXPECT_EQ(change->phase(), QStringLiteral("ready"));
    change->close();
}

TEST_F(OwnershipChangeTest, WhatIsSaid)
{
    EXPECT_TRUE(OwnershipChange::outcome(0, true, false, true, QStringLiteral("A")).isEmpty());
    // Part of the folder was changed before the walk stopped, or a file refused.
    for (const int code : {1, -1, 126, 127})
        EXPECT_EQ(OwnershipChange::outcome(code, true, false, true, QStringLiteral("A")), QStringLiteral("Not everything in “A” could be made yours.")) << code;
    EXPECT_EQ(OwnershipChange::outcome(1, false, true, true, QStringLiteral("A")), QStringLiteral("Not everything in “A” could be made yours."));
    EXPECT_EQ(OwnershipChange::outcome(1, false, true, false, QStringLiteral("A")), QStringLiteral("“A” couldn’t be made yours."));
}

// Changed, or replaced, between the sheet and the question.
TEST_F(OwnershipChangeTest, NoLongerAsShown)
{
    FilesApp app(QList<QUrl>{});
    QStringList failed;
    QObject::connect(&app, &FilesApp::operationFailed, &app, [&](const QString &message) { failed << message; });
    auto *change = qobject_cast<OwnershipChange *>(app.takeOwnership(url("Notes.txt")));
    ASSERT_TRUE(settled(change));
    ASSERT_EQ(::chmod(QFile::encodeName(path("Notes.txt")).constData(), 0600), 0);
    change->begin();
    ASSERT_TRUE(waitFor([&] { return failed.count() == 1; }));
    EXPECT_EQ(failed.first(), QStringLiteral("“Notes.txt” wasn’t changed. It is no longer as it was shown."));
    EXPECT_TRUE(asked().isEmpty());

    failed.clear();
    change = qobject_cast<OwnershipChange *>(app.takeOwnership(url("Photos")));
    ASSERT_TRUE(settled(change));
    ASSERT_TRUE(QDir().rename(path("Photos"), path("Ailleurs")));
    ASSERT_TRUE(QFile::link(QStringLiteral("/etc"), path("Photos")));
    change->begin();
    ASSERT_TRUE(waitFor([&] { return failed.count() == 1; }));
    ASSERT_EQ(asked().size(), 5);
    EXPECT_EQ(asked().at(1), QFileInfo(path("Ailleurs")).canonicalFilePath()) << "the folder that was shown, wherever it is now";
}

TEST_F(OwnershipChangeTest, NothingIsOfferedWithoutAProgram)
{
    qputenv("GRASSFIELD_DEV", "1");
    OwnershipChange::setAskerForTests({});
    EXPECT_TRUE(OwnershipChange::asker().isEmpty()) << "a development session never runs the system's";
    qputenv("GRASSFIELD_FILES_PKEXEC", "/bin/false");
    EXPECT_EQ(OwnershipChange::asker(), QStringLiteral("/bin/false"));
    qunsetenv("GRASSFIELD_FILES_PKEXEC");
    qunsetenv("GRASSFIELD_DEV");
}

// The card stays open while what can be done with its item changes.
TEST_F(OwnershipChangeTest, TheCardIsReadAgain)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "root writes everywhere";
    FilesApp app(QList<QUrl>{});
    const QUrl notes = url("Notes.txt");
    if (!app.tagsUnavailable({url("Photos/b.jpg")}).isEmpty())
        GTEST_SKIP() << "no tags on this disk";
    ASSERT_EQ(::chmod(QFile::encodeName(path("Notes.txt")).constData(), 0444), 0);
    EXPECT_FALSE(app.tagsUnavailable({notes}).isEmpty());
    EXPECT_FALSE(app.permissionsOf(notes).value(QStringLiteral("writable")).toBool());
    EXPECT_FALSE(app.permissionsOf(notes).value(QStringLiteral("takeable")).toBool()) << "it is the person's";
    QString then;
    QObject::connect(&app, &FilesApp::permissionsChanged, &app, [&] { then = app.tagsUnavailable({notes}); });
    then = QStringLiteral("not asked");
    app.setAccess(notes, 0, 3);
    ASSERT_TRUE(waitFor([&] { return then != QLatin1String("not asked"); }));
    EXPECT_TRUE(then.isEmpty()) << qPrintable(then);
    EXPECT_TRUE(app.permissionsOf(notes).value(QStringLiteral("writable")).toBool());
}

TEST_F(OwnershipChangeTest, WhatIsInAFolderOfThePersons)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "nothing is offered to root";
    FilesApp app(QList<QUrl>{});
    int answers = 0;
    bool others = true;
    QObject::connect(&app, &FilesApp::othersFound, &app, [&](const QUrl &, bool found) {
        ++answers;
        others = found;
    });
    app.lookForOthers(QUrl::fromLocalFile(QStringLiteral("/usr")));
    app.lookForOthers(url("Photos"));
    ASSERT_TRUE(waitFor([&] { return answers > 0; }));
    EXPECT_EQ(answers, 1) << "not a place where people keep files";
    EXPECT_FALSE(others);
}

// The whole of it, where the test may give files away (as root, in a throwaway system): the script is then what pkexec becomes.
TEST_F(OwnershipChangeTest, Taken)
{
    if (::geteuid() != 0)
        GTEST_SKIP() << "only root can give a file away";
    asker("shift\nexec \"$@\"");
    ASSERT_EQ(::chmod(QFile::encodeName(path("Photos/b.jpg")).constData(), 02705), 0);
    FilesApp app(QList<QUrl>{});
    QStringList failed;
    QObject::connect(&app, &FilesApp::operationFailed, &app, [&](const QString &message) { failed << message; });
    int read = 0;
    QObject::connect(&app, &FilesApp::permissionsChanged, &app, [&] { ++read; });
    auto *change = qobject_cast<OwnershipChange *>(app.takeOwnership(url("Photos")));
    ASSERT_TRUE(settled(change));
    change->begin();
    ASSERT_TRUE(waitFor([&] { return read == 1; }));
    EXPECT_TRUE(failed.isEmpty());
    EXPECT_EQ(QFileInfo(path("Photos")).ownerId(), kPerson);
    EXPECT_EQ(QFileInfo(path("Photos/b.jpg")).ownerId(), 0u);

    // The folder is the person's: what it holds is what there is to take.
    change = qobject_cast<OwnershipChange *>(app.takeOwnership(url("Photos")));
    ASSERT_TRUE(settled(change));
    EXPECT_EQ(change->phase(), QStringLiteral("ready"));
    EXPECT_TRUE(change->mine() && change->enclosed());
    EXPECT_EQ(change->countText(), QStringLiteral("3 items change owner."));
    change->begin();
    ASSERT_TRUE(waitFor([&] { return read == 2; }));
    EXPECT_TRUE(failed.isEmpty());
    for (const char *name : {"Photos", "Photos/2024", "Photos/2024/a.jpg", "Photos/b.jpg"})
        EXPECT_EQ(QFileInfo(path(name)).ownerId(), kPerson) << name;
    struct stat st{};
    ASSERT_EQ(::stat(QFile::encodeName(path("Photos/b.jpg")).constData(), &st), 0);
    EXPECT_EQ(st.st_mode & 07777, 0705u) << "the kernel leaves setgid here";
    change = qobject_cast<OwnershipChange *>(app.takeOwnership(url("Photos")));
    ASSERT_TRUE(settled(change));
    EXPECT_EQ(change->reason(), QStringLiteral("Everything in it is already yours."));
    change->close();
}
