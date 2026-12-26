// A server's document opened in an app that reads files (serverdocuments.h, ADR-0093): the work goes back to the server at each save, is
// never deleted before the server holds it, never writes over what someone else saved, and stays, told, when it can't be sent.
// "The server" is a folder here (KIO copies the same way); real servers: docs/specs/files.md, "A document of a server".
#include "serverdocuments.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QThread>

#include <KJob>
#include <KService>

#include <gtest/gtest.h>

#include <functional>

namespace
{
bool waitFor(const std::function<bool()> &done, int ms = 15000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
        QThread::msleep(5);
    }
    return done();
}

void write(const QString &path, const QByteArray &bytes)
{
    QFile f(path);
    ASSERT_TRUE(f.open(QIODevice::WriteOnly)) << qPrintable(path);
    f.write(bytes);
}

QByteArray read(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

class ServerDocumentsTest : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(m_dir.isValid());
        ASSERT_TRUE(QDir(m_dir.path()).mkpath(QStringLiteral("server/projets")));
        write(server("rapport.txt"), "version du serveur\n");
        // An hour old, as most documents are.
        QFile f(server("rapport.txt"));
        ASSERT_TRUE(f.open(QIODevice::ReadWrite));
        ASSERT_TRUE(f.setFileTime(QDateTime::currentDateTime().addSecs(-3600), QFileDevice::FileModificationTime));
    }
    void TearDown() override { QFile::setPermissions(server(""), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner); }
    QString server(const char *name) const { return m_dir.path() + QStringLiteral("/server/projets/") + QString::fromUtf8(name); }
    QString root() const { return m_dir.path() + QStringLiteral("/copies"); }
    QString open(const char *name)
    {
        QString path;
        bool answered = false;
        ServerDocumentFetch fetch(root());
        fetch.fetch(QUrl::fromLocalFile(server(name)), [&](const QString &p, KJob *) {
            path = p;
            answered = true;
        });
        EXPECT_TRUE(waitFor([&] { return answered; }));
        return path;
    }
    static void quick(ServerDocumentKeeper &keeper) { keeper.setPauses(40, 100); }
    int records() const { return int(QDir(root()).entryList({QStringLiteral("*.json")}).size()); }
    QTemporaryDir m_dir;
};
} // namespace

TEST_F(ServerDocumentsTest, EachSaveGoesBackToTheServerAndTheCopyStaysForTheSession)
{
    const QString copy = open("rapport.txt");
    ASSERT_EQ(QFileInfo(copy).fileName(), QStringLiteral("rapport.txt")) << "under its own name";
    ASSERT_EQ(read(copy), "version du serveur\n");
    ServerDocumentKeeper keeper(root(), ServerDocuments::currentSession());
    quick(keeper);
    QSignalSpy saved(&keeper, &ServerDocumentKeeper::saved);
    QSignalSpy lost(&keeper, &ServerDocumentKeeper::notSaved);
    ASSERT_TRUE(keeper.start());

    write(copy, "TRAVAIL IMPORTANT\n");
    ASSERT_TRUE(waitFor([&] { return read(server("rapport.txt")) == "TRAVAIL IMPORTANT\n"; }));
    ASSERT_TRUE(waitFor([&] { return saved.count() == 1; }));
    // As editors save: a new file under another name, then the name.
    write(copy + QStringLiteral(".tmp"), "seconde version\n");
    QFile::remove(copy);
    ASSERT_TRUE(QFile::rename(copy + QStringLiteral(".tmp"), copy));
    ASSERT_TRUE(waitFor([&] { return read(server("rapport.txt")) == "seconde version\n"; }));
    ASSERT_TRUE(waitFor([&] { return saved.count() == 2; }));
    EXPECT_EQ(lost.count(), 0);
    EXPECT_TRUE(QFileInfo::exists(copy)) << "the app still has it open";
    EXPECT_EQ(QDir(QFileInfo(server("rapport.txt")).path()).entryList(QDir::Files).size(), 1) << "one document on the server, not two";
    // Opened again: the same copy, one window of the editor.
    EXPECT_EQ(open("rapport.txt"), copy);
}

TEST_F(ServerDocumentsTest, WhatCannotBeSentStaysIsToldAndGoesLater)
{
    const QString copy = open("rapport.txt");
    ASSERT_FALSE(copy.isEmpty());
    // The server is away.
    ASSERT_TRUE(QDir().rename(m_dir.path() + QStringLiteral("/server"), m_dir.path() + QStringLiteral("/away")));
    write(copy, "TRAVAIL IMPORTANT\n");
    {
        ServerDocumentKeeper keeper(root(), ServerDocuments::currentSession());
        quick(keeper);
        QSignalSpy lost(&keeper, &ServerDocumentKeeper::notSaved);
        ASSERT_TRUE(keeper.start());
        ASSERT_TRUE(waitFor([&] { return lost.count() == 1; }));
        EXPECT_EQ(lost.at(0).at(0).toString(), copy) << "the person is told where it is";
        waitFor([] { return false; }, 700);
        EXPECT_EQ(lost.count(), 1) << "once, not at each try";
        EXPECT_EQ(read(copy), "TRAVAIL IMPORTANT\n");
    }
    // The session ended meanwhile, the computer was started again: another session's keeper finds it, and the server is back.
    ASSERT_TRUE(QDir().rename(m_dir.path() + QStringLiteral("/away"), m_dir.path() + QStringLiteral("/server")));
    ServerDocumentKeeper keeper(root(), QStringLiteral("another session"));
    quick(keeper);
    QSignalSpy nothing(&keeper, &ServerDocumentKeeper::nothingLeft);
    ASSERT_TRUE(keeper.start());
    ASSERT_TRUE(waitFor([&] { return nothing.count() > 0; }));
    EXPECT_EQ(read(server("rapport.txt")), "TRAVAIL IMPORTANT\n");
    EXPECT_FALSE(QFileInfo::exists(copy)) << "the server has it, and no app of that session is left";
    EXPECT_EQ(records(), 0);
}

// The server comes back without the person's password (its "denied" is the only word a Windows server has for it): they are told
// once more, that it is theirs to answer.
TEST_F(ServerDocumentsTest, AServerThatComesBackAndWantsThePasswordSaysSo)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "root writes everywhere";
    const QString copy = open("rapport.txt");
    const QString folder = m_dir.path() + QStringLiteral("/server");
    ASSERT_TRUE(QDir().rename(folder, m_dir.path() + QStringLiteral("/away")));
    ServerDocumentKeeper keeper(root(), ServerDocuments::currentSession());
    quick(keeper);
    QSignalSpy lost(&keeper, &ServerDocumentKeeper::notSaved);
    write(copy, "TRAVAIL IMPORTANT\n");
    ASSERT_TRUE(keeper.start());
    ASSERT_TRUE(waitFor([&] { return lost.count() == 1; }));
    EXPECT_FALSE(ServerDocuments::asksThePerson(lost.at(0).at(2).toInt()));
    // Closed before it is back in its place.
    const QString shared = QFileInfo(server("rapport.txt")).path().replace(QStringLiteral("/server"), QStringLiteral("/away"));
    ASSERT_TRUE(QFile::setPermissions(shared + QStringLiteral("/rapport.txt"), QFile::ReadOwner));
    ASSERT_TRUE(QFile::setPermissions(shared, QFile::ReadOwner | QFile::ExeOwner));
    ASSERT_TRUE(QDir().rename(m_dir.path() + QStringLiteral("/away"), folder));
    const bool told = waitFor([&] { return lost.count() == 2; });
    QFile::setPermissions(QFileInfo(server("rapport.txt")).path(), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    ASSERT_TRUE(told);
    EXPECT_TRUE(ServerDocuments::asksThePerson(lost.at(1).at(2).toInt())) << lost.at(1).at(2).toInt();
}

// What an app that stopped short put aside to recover the work is newer than the document: it is not thrown away.
TEST_F(ServerDocumentsTest, WhatAnAppPutAsideToRecoverTheWorkStays)
{
    const QString copy = open("rapport.txt");
    ASSERT_FALSE(copy.isEmpty());
    const QString dir = QFileInfo(copy).path();
    const auto pass = [this] {
        ServerDocumentKeeper keeper(root(), QStringLiteral("another session"));
        quick(keeper);
        QSignalSpy nothing(&keeper, &ServerDocumentKeeper::nothingLeft);
        return keeper.start() && waitFor([&] { return nothing.count() > 0; });
    };
    waitFor([] { return false; }, 30);
    write(dir + QStringLiteral("/.rapport.txt.swp"), "what was typed and never saved");
    write(dir + QStringLiteral("/.~lock.rapport.txt#"), "awa");
    ASSERT_TRUE(pass());
    EXPECT_EQ(read(dir + QStringLiteral("/.rapport.txt.swp")), "what was typed and never saved");
    ASSERT_TRUE(QFile::remove(dir + QStringLiteral("/.rapport.txt.swp")));
    ASSERT_TRUE(pass());
    EXPECT_FALSE(QFileInfo::exists(dir)) << "a lock alone is nothing";
}

TEST_F(ServerDocumentsTest, ARefusalIsToldOnceAndTheDocumentGoesWhenItCan)
{
    if (::geteuid() == 0)
        GTEST_SKIP() << "root writes everywhere";
    const QString copy = open("rapport.txt");
    ASSERT_TRUE(QFile::setPermissions(server("rapport.txt"), QFile::ReadOwner));
    ASSERT_TRUE(QFile::setPermissions(server(""), QFile::ReadOwner | QFile::ExeOwner));
    ServerDocumentKeeper keeper(root(), ServerDocuments::currentSession());
    keeper.setPauses(40, 60000); // by itself, not before a minute
    QSignalSpy lost(&keeper, &ServerDocumentKeeper::notSaved);
    QSignalSpy saved(&keeper, &ServerDocumentKeeper::saved);
    ASSERT_TRUE(keeper.start());
    write(copy, "TRAVAIL IMPORTANT\n");
    ASSERT_TRUE(waitFor([&] { return lost.count() == 1; }));
    ASSERT_TRUE(QFile::setPermissions(server(""), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
    ASSERT_TRUE(QFile::setPermissions(server("rapport.txt"), QFile::ReadOwner | QFile::WriteOwner));
    waitFor([] { return false; }, 300);
    EXPECT_EQ(saved.count(), 0);
    keeper.tryAgain();
    ASSERT_TRUE(waitFor([&] { return saved.count() == 1; }));
    EXPECT_TRUE(saved.at(0).at(2).toBool()) << "said, as the failure was";
    EXPECT_EQ(read(server("rapport.txt")), "TRAVAIL IMPORTANT\n");
}

TEST_F(ServerDocumentsTest, AChangeOfSomeoneElseIsNeverWrittenOver)
{
    const QString copy = open("rapport.txt");
    write(server("rapport.txt"), "version de quelqu'un d'autre\n");
    ServerDocumentKeeper keeper(root(), ServerDocuments::currentSession());
    quick(keeper);
    QSignalSpy beside(&keeper, &ServerDocumentKeeper::savedBeside);
    ASSERT_TRUE(keeper.start());
    write(copy, "TRAVAIL IMPORTANT\n");
    ASSERT_TRUE(waitFor([&] { return beside.count() == 1; }));
    EXPECT_EQ(read(server("rapport.txt")), "version de quelqu'un d'autre\n");
    const QString mine = beside.at(0).at(2).toUrl().toLocalFile();
    EXPECT_EQ(read(mine), "TRAVAIL IMPORTANT\n");
    EXPECT_TRUE(mine.endsWith(QStringLiteral(".txt")) && mine.contains(QStringLiteral("rapport (my version of ")));
    // The next saves go on in that version.
    write(copy, "suite\n");
    ASSERT_TRUE(waitFor([&] { return read(mine) == "suite\n"; }));
    EXPECT_EQ(beside.count(), 1);
}

TEST_F(ServerDocumentsTest, WhatIsSavedBesideTheDocumentGoesToItsFolder)
{
    const QString copy = open("rapport.txt");
    const QString folder = QFileInfo(copy).path();
    ServerDocumentKeeper keeper(root(), ServerDocuments::currentSession());
    quick(keeper);
    ASSERT_TRUE(keeper.start());
    write(folder + QStringLiteral("/.~lock.rapport.txt#"), "x");
    write(folder + QStringLiteral("/rapport.pdf"), "%PDF");
    ASSERT_TRUE(waitFor([&] { return read(server("rapport.pdf")) == "%PDF"; }));
    EXPECT_FALSE(QFileInfo::exists(server(".~lock.rapport.txt#")));
}

TEST_F(ServerDocumentsTest, OneKeeperAndPrivateCopies)
{
    const QString copy = open("rapport.txt");
    EXPECT_EQ(QFileInfo(root()).permissions() & (QFile::ReadGroup | QFile::ReadOther | QFile::ExeOther), 0);
    EXPECT_EQ(QFileInfo(copy).permissions() & (QFile::ReadGroup | QFile::ReadOther), 0);
    ServerDocumentKeeper first(root(), QStringLiteral("s"));
    ServerDocumentKeeper second(root(), QStringLiteral("s"));
    EXPECT_TRUE(first.start());
    EXPECT_FALSE(second.start());
}

// The folder of a copy has a number for a name: Files says whose document it is.
TEST(ServerDocumentsLogic, TheFolderOfACopyIsCalledByItsServer)
{
    const QString root = ServerDocuments::root();
    ASSERT_TRUE(QDir().mkpath(root + QStringLiteral("/0123")));
    ASSERT_TRUE(ServerDocuments::write(root, {QStringLiteral("0123"), QUrl(QStringLiteral("smb://nas/projets")), QStringLiteral("s"), {}}));
    EXPECT_TRUE(ServerDocuments::folderTitle(root + QStringLiteral("/0123/")).contains(QStringLiteral("nas")));
    EXPECT_EQ(ServerDocuments::folderTitle(root + QStringLiteral("/other")), QString());
    EXPECT_EQ(ServerDocuments::folderTitle(QDir::homePath()), QString());
    QDir(root).removeRecursively();
}

TEST(ServerDocumentsLogic, WhichPlacesAreServersAndWhichAppsReadThem)
{
    using namespace ServerDocuments;
    for (const char *there : {"smb://nas/photos/a.odt", "sftp://awa@nas/a.txt", "ftp://nas/a.txt", "webdavs://cloud/a.txt", "mtp:/Phone/a.jpg"})
        EXPECT_TRUE(isOnServer(QUrl(QString::fromLatin1(there)))) << there;
    for (const char *here : {"file:///home/awa/a.txt", "trash:/0-a.txt", "grassfield-app:/firefox"})
        EXPECT_FALSE(isOnServer(QUrl(QString::fromLatin1(here)))) << here;
    QTemporaryDir dir;
    const auto service = [&dir](const char *name, const char *lines) {
        const QString path = dir.filePath(QString::fromLatin1(name) + QStringLiteral(".desktop"));
        write(path, QByteArray("[Desktop Entry]\nType=Application\nName=x\n") + lines);
        return KService(path);
    };
    const KService gnome = service("gnome", "Exec=gnome-text-editor %U\nCategories=GNOME;\n");
    const KService mpv = service("mpv", "Exec=mpv %U\nX-KDE-Protocols=ftp,smb,sftp\n");
    EXPECT_FALSE(readsAddress(gnome, QUrl(QStringLiteral("ftp://nas/a.txt")))) << "%U alone promises nothing";
    EXPECT_TRUE(readsAddress(mpv, QUrl(QStringLiteral("smb://nas/film.mkv"))));
    EXPECT_FALSE(readsAddress(mpv, QUrl(QStringLiteral("smb://awa@nas/film.mkv")))) << "it would have no password";
    EXPECT_FALSE(readsAddress(mpv, QUrl(QStringLiteral("webdavs://nas/film.mkv"))));
    for (const char *scratch : {".goutputstream-X", "a.txt~", "#a.txt#", "a.odt.tmp", ".~lock.a.odt#"})
        EXPECT_TRUE(isScratch(QString::fromLatin1(scratch))) << scratch;
    EXPECT_FALSE(isScratch(QStringLiteral("rapport.pdf")));
}
