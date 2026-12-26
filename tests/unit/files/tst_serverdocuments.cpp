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
#include <QTcpServer>
#include <QTcpSocket>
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
    // Of a server that can't prove who it is, over the network `m_here`.
    ServerDocuments::Network unproved()
    {
        return {[this] { return m_here; }, [](const QUrl &) { return false; }};
    }
    QString open(const char *name, bool proved = true)
    {
        QString path;
        bool answered = false;
        ServerDocumentFetch fetch(root());
        if (!proved)
            fetch.setNetwork(unproved());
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
    QStringList m_here{QStringLiteral("home")};
};

// A WebDAV server over http, as anyone can put on a network. It says what it was asked, and may give back something else than it took.
class StandIn : public QTcpServer
{
public:
    StandIn()
    {
        connect(this, &QTcpServer::newConnection, this, [this] {
            while (QTcpSocket *socket = nextPendingConnection()) {
                ++connections;
                connect(socket, &QTcpSocket::readyRead, this, [this, socket] { hear(socket); });
                connect(socket, &QTcpSocket::disconnected, socket, &QObject::deleteLater);
            }
        });
        listen(QHostAddress::LocalHost);
    }
    QUrl url(const QString &path) const { return QUrl(QStringLiteral("webdav://127.0.0.1:%1%2").arg(serverPort()).arg(path)); }

    int connections = 0;
    QStringList asked;
    QByteArray file;
    bool there = false;
    bool alters = false;

private:
    void hear(QTcpSocket *socket)
    {
        QByteArray &in = m_in[socket];
        in += socket->readAll();
        const qsizetype end = in.indexOf("\r\n\r\n");
        if (end < 0)
            return;
        qsizetype length = 0;
        const QList<QByteArray> lines = in.left(end).split('\n');
        for (const QByteArray &line : lines) {
            if (line.toLower().startsWith("content-length:"))
                length = line.mid(15).trimmed().toLongLong();
        }
        if (in.size() < end + 4 + length)
            return;
        const QByteArray body = in.mid(end + 4, length);
        const QByteArray method = lines.first().left(lines.first().indexOf(' '));
        in.clear();
        asked << QString::fromLatin1(method);
        if (method == "PUT") {
            file = body;
            there = true;
            answer(socket, "201 Created", QByteArray());
        } else if (!there) {
            answer(socket, "404 Not Found", QByteArray());
        } else if (method == "PROPFIND") {
            answer(socket, "207 Multi-Status",
                   "<?xml version=\"1.0\"?><D:multistatus xmlns:D=\"DAV:\"><D:response><D:href>/rapport.txt</D:href><D:propstat><D:prop><D:getcontentlength>" + QByteArray::number(file.size())
                       + "</D:getcontentlength><D:getlastmodified>Sat, 26 Dec 2026 10:00:00 GMT</D:getlastmodified><D:resourcetype/></D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat></D:response></D:multistatus>");
        } else if (method == "GET") {
            answer(socket, "200 OK", alters ? QByteArray(file.size(), 'x') : file);
        } else {
            answer(socket, "405 Method Not Allowed", QByteArray());
        }
    }
    static void answer(QTcpSocket *socket, const QByteArray &status, const QByteArray &body)
    {
        socket->write("HTTP/1.1 " + status + "\r\nContent-Type: text/xml\r\nConnection: close\r\nContent-Length: " + QByteArray::number(body.size()) + "\r\n\r\n" + body);
        socket->disconnectFromHost();
    }
    QHash<QTcpSocket *, QByteArray> m_in;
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

// A document of a server that can't prove who it is, saved on another network, where another computer has the server's name.
TEST_F(ServerDocumentsTest, OnAnotherNetworkNothingGoesByItself)
{
    const QString copy = open("rapport.txt", false);
    ASSERT_FALSE(copy.isEmpty());
    const QString home = m_dir.path() + QStringLiteral("/server");
    const QString away = m_dir.path() + QStringLiteral("/away");
    // The stand-in: the same address, and a file of its own.
    ASSERT_TRUE(QDir().rename(home, away));
    ASSERT_TRUE(QDir().mkpath(QFileInfo(server("rapport.txt")).path()));
    write(server("rapport.txt"), "un autre ordinateur\n");
    m_here = {QStringLiteral("cafe")};
    write(copy, "TRAVAIL IMPORTANT\n");
    {
        // At once, and at the next session.
        for (const QString &session : {ServerDocuments::currentSession(), QStringLiteral("another session")}) {
            ServerDocumentKeeper keeper(root(), session);
            quick(keeper);
            keeper.setNetwork(unproved());
            QSignalSpy waits(&keeper, &ServerDocumentKeeper::waits);
            QSignalSpy lost(&keeper, &ServerDocumentKeeper::notSaved);
            ASSERT_TRUE(keeper.start());
            ASSERT_TRUE(waitFor([&] { return waits.count() == 1; }));
            keeper.tryAgain();
            waitFor([] { return false; }, 700);
            EXPECT_EQ(waits.count(), 1) << "told once";
            EXPECT_EQ(waits.at(0).at(0).toString(), copy);
            EXPECT_EQ(lost.count(), 0);
            EXPECT_EQ(read(server("rapport.txt")), "un autre ordinateur\n");
            EXPECT_EQ(QDir(QFileInfo(server("rapport.txt")).path()).entryList(QDir::Files).size(), 1);
            EXPECT_EQ(read(copy), "TRAVAIL IMPORTANT\n");
        }
    }
    // A second connection beside the first one: it may be the one that answers.
    m_here = {QStringLiteral("cafe"), QStringLiteral("home")};
    ServerDocumentKeeper keeper(root(), QStringLiteral("another session"));
    quick(keeper);
    keeper.setNetwork(unproved());
    QSignalSpy waits(&keeper, &ServerDocumentKeeper::waits);
    QSignalSpy nothing(&keeper, &ServerDocumentKeeper::nothingLeft);
    ASSERT_TRUE(keeper.start());
    ASSERT_TRUE(waitFor([&] { return waits.count() == 1; }));
    // Home again: it goes by itself, and the copy after it.
    ASSERT_TRUE(QDir(home).removeRecursively());
    ASSERT_TRUE(QDir().rename(away, home));
    m_here = {QStringLiteral("home")};
    keeper.networkMoved();
    ASSERT_TRUE(waitFor([&] { return nothing.count() > 0; }));
    EXPECT_EQ(read(server("rapport.txt")), "TRAVAIL IMPORTANT\n");
    EXPECT_FALSE(QFileInfo::exists(copy));
    EXPECT_TRUE(QDir(root()).entryList({QStringLiteral("*.json"), QStringLiteral("*.network")}).isEmpty());
}

// The person sends it from there all the same: it goes once, and the copy stays until its own network has the document.
TEST_F(ServerDocumentsTest, SentFromAnotherNetworkTheCopyStaysUntilItsOwnServerHasIt)
{
    const QString copy = open("rapport.txt", false);
    const QString home = m_dir.path() + QStringLiteral("/server");
    const QString away = m_dir.path() + QStringLiteral("/away");
    ASSERT_TRUE(QDir().rename(home, away));
    ASSERT_TRUE(QDir().mkpath(QFileInfo(server("rapport.txt")).path()));
    m_here = {QStringLiteral("cafe")};
    write(copy, "TRAVAIL IMPORTANT\n");
    {
        ServerDocumentKeeper keeper(root(), ServerDocuments::currentSession());
        quick(keeper);
        keeper.setNetwork(unproved());
        QSignalSpy waits(&keeper, &ServerDocumentKeeper::waits);
        QSignalSpy saved(&keeper, &ServerDocumentKeeper::saved);
        ASSERT_TRUE(keeper.start());
        ASSERT_TRUE(waitFor([&] { return waits.count() == 1; }));
        keeper.sendHere(copy);
        ASSERT_TRUE(waitFor([&] { return saved.count() == 1; }));
        EXPECT_EQ(read(server("rapport.txt")), "TRAVAIL IMPORTANT\n");
        // The next save is another question.
        waitFor([] { return false; }, 50);
        write(copy, "TRAVAIL IMPORTANT, la suite\n");
        ASSERT_TRUE(waitFor([&] { return waits.count() == 2; }));
        EXPECT_EQ(read(server("rapport.txt")), "TRAVAIL IMPORTANT\n");
        keeper.sendHere(copy);
        ASSERT_TRUE(waitFor([&] { return saved.count() == 2; }));
    }
    ServerDocumentKeeper keeper(root(), QStringLiteral("another session"));
    quick(keeper);
    keeper.setNetwork(unproved());
    QSignalSpy nothing(&keeper, &ServerDocumentKeeper::nothingLeft);
    ASSERT_TRUE(keeper.start());
    waitFor([] { return false; }, 500);
    EXPECT_EQ(nothing.count(), 0);
    EXPECT_EQ(read(copy), "TRAVAIL IMPORTANT, la suite\n") << "only another computer said it had it";
    ASSERT_TRUE(QDir(home).removeRecursively());
    ASSERT_TRUE(QDir().rename(away, home));
    m_here = {QStringLiteral("home")};
    keeper.networkMoved();
    ASSERT_TRUE(waitFor([&] { return nothing.count() > 0; }));
    const QDir there(QFileInfo(server("rapport.txt")).path());
    const QStringList files = there.entryList(QDir::Files);
    EXPECT_EQ(files.size(), 2) << "beside what the server had";
    bool found = false;
    for (const QString &name : files)
        found = found || read(there.filePath(name)) == "TRAVAIL IMPORTANT, la suite\n";
    EXPECT_TRUE(found);
    EXPECT_FALSE(QFileInfo::exists(copy));
}

// With a real protocol: not one connection reaches a server of a network that is not the document's; on its own, the copy is done only
// once the server gave back what it took.
TEST_F(ServerDocumentsTest, AStandInHearsNothingAndAServerIsReadBack)
{
    StandIn there;
    ASSERT_TRUE(there.isListening());
    const QString dir = root() + QStringLiteral("/0123");
    ASSERT_TRUE(QDir().mkpath(dir));
    const QString copy = dir + QStringLiteral("/rapport.txt");
    write(copy, "TRAVAIL IMPORTANT\n");
    ASSERT_TRUE(ServerDocuments::write(root(), {QStringLiteral("0123"), there.url(QStringLiteral("/")), QStringLiteral("s"), {{QStringLiteral("rapport.txt"), there.url(QStringLiteral("/rapport.txt")), "0", "0", -1, -1}}}));
    ASSERT_TRUE(ServerDocuments::writeNetwork(root(), QStringLiteral("0123"), {QStringLiteral("home")}));
    ServerDocuments::Network network{[this] { return m_here; }, &NetworkPlace::proved};
    m_here = {QStringLiteral("cafe")};
    ServerDocumentKeeper keeper(root(), QStringLiteral("another session"));
    quick(keeper);
    keeper.setNetwork(network);
    QSignalSpy waits(&keeper, &ServerDocumentKeeper::waits);
    QSignalSpy lost(&keeper, &ServerDocumentKeeper::notSaved);
    QSignalSpy saved(&keeper, &ServerDocumentKeeper::saved);
    ASSERT_TRUE(keeper.start());
    ASSERT_TRUE(waitFor([&] { return waits.count() == 1; }));
    waitFor([] { return false; }, 800);
    EXPECT_EQ(there.connections, 0);
    there.alters = true;
    m_here = {QStringLiteral("home")};
    keeper.networkMoved();
    ASSERT_TRUE(waitFor([&] { return lost.count() == 1; })) << there.asked.join(QLatin1Char(' ')).toStdString();
    EXPECT_EQ(there.file, "TRAVAIL IMPORTANT\n");
    EXPECT_EQ(saved.count(), 0) << "it gave back something else";
    EXPECT_TRUE(QFileInfo::exists(copy));
    there.alters = false;
    ASSERT_TRUE(waitFor([&] { return saved.count() == 1; })) << there.asked.join(QLatin1Char(' ')).toStdString();
    ASSERT_TRUE(waitFor([&] { return !QFileInfo::exists(copy); }));
}

TEST(ServerDocumentsLogic, WhichNetworkIsTheSame)
{
    using namespace NetworkPlace;
    const QString wifi = QStringLiteral("802-11-wireless");
    const Link home{QStringLiteral("u1"), wifi, true, QStringLiteral("192.168.1.1"), QStringLiteral("aa:bb"), QStringLiteral("stay 1")};
    ASSERT_FALSE(mark(home).isEmpty());
    EXPECT_FALSE(mark(home).contains(QStringLiteral("u1"))) << "the record says nothing of the place";
    Link link = home;
    link.visit = QStringLiteral("stay 2");
    EXPECT_EQ(mark(link), mark(home)) << "come back another day";
    link.hardware = QStringLiteral("cc:dd");
    EXPECT_NE(mark(link), mark(home)) << "another network of the same name and key";
    link.hardware.clear();
    EXPECT_EQ(mark(link), QString()) << "the gateway does not say who it is";
    // Without a key, anyone can give the network its name, and the gateway's address is no secret: the same only while it lasts.
    link = home;
    link.keyed = false;
    EXPECT_NE(mark(link), mark(home));
    Link later = link;
    later.visit = QStringLiteral("stay 2");
    EXPECT_NE(mark(link), mark(later));
    // A cable is known by its gateway, and without one by its stay.
    link = home;
    link.keyed = false;
    link.type = QStringLiteral("802-3-ethernet");
    later = link;
    later.visit = QStringLiteral("stay 2");
    EXPECT_EQ(mark(link), mark(later));
    link.gateway.clear();
    link.hardware.clear();
    later = link;
    later.visit = QStringLiteral("stay 2");
    EXPECT_NE(mark(link), mark(later));
    // A tunnel proves both its ends.
    EXPECT_FALSE(mark({QStringLiteral("v"), QStringLiteral("wireguard"), false, QStringLiteral("10.0.0.1"), QString(), QString()}).isEmpty());

    const QString a = QStringLiteral("a");
    const QString b = QStringLiteral("b");
    EXPECT_TRUE(same({a}, {a}));
    EXPECT_TRUE(same({a, b}, {b}));
    EXPECT_FALSE(same({a}, {a, b})) << "one more could be the one that answers";
    EXPECT_FALSE(same({a}, {}));
    EXPECT_FALSE(same({}, {}));
    EXPECT_FALSE(same({}, {a}));
    EXPECT_FALSE(same({QString()}, {QString()}));
    here(); // of this computer, whatever it is: it ends

    for (const char *proving : {"sftp://nas/a", "webdavs://cloud/a", "mtp:/Phone/a.jpg"})
        EXPECT_TRUE(proved(QUrl(QString::fromLatin1(proving)))) << proving;
    for (const char *unproved : {"smb://nas/a", "ftp://nas/a", "ftps://nas/a", "webdav://nas/a", "nfs://nas/a", "smb://192.168.1.10/a"})
        EXPECT_FALSE(proved(QUrl(QString::fromLatin1(unproved)))) << unproved;
}

TEST(ServerDocumentsLogic, FilesIsStartedApartWithItsWordsAsTheyAre)
{
    EXPECT_EQ(ServerDocuments::sessionCommand(QStringLiteral("/usr/bin/grassfield-files"), {QStringLiteral("--select"), QStringLiteral("--"), QStringLiteral("/a/${HOME} $x.txt")}, true),
              (QStringList{QStringLiteral("--user"), QStringLiteral("--collect"), QStringLiteral("--quiet"), QStringLiteral("--"), QStringLiteral("uwsm-app"), QStringLiteral("--"), QStringLiteral("/usr/bin/grassfield-files"),
                           QStringLiteral("--select"), QStringLiteral("--"), QStringLiteral("/a/$${HOME} $$x.txt")}));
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
