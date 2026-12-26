// One process for every window of Files (apps/files/src/filesinstance.h, ADR-0086 A): the bus name, which keeps a development or isolated
// run away from the person's own Files; what an address must be to be shown; and the hand-over itself on a private session bus: a start
// takes the name, or hands over what it was asked to show and leaves, or runs by itself when the running Files says nothing. No test
// touches the session's own bus.
#include "filesinstance.h"

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QMutex>
#include <QProcess>
#include <QThread>

#include <gtest/gtest.h>

namespace
{
void needApplication()
{
    static int argc = 1;
    static char name[] = "tst_filesinstance";
    static char *argv[] = {name, nullptr};
    if (!QCoreApplication::instance())
        new QCoreApplication(argc, argv);
}

// The variables that choose the name, put back as they were.
class RunModeGuard
{
public:
    RunModeGuard()
    {
        for (const char *n : {"GRASSFIELD_DEV", "GRASSFIELD_SESSION", "GRASSFIELD_STATE_HOME"}) {
            m_saved.append({n, qEnvironmentVariableIsSet(n), qgetenv(n)});
            qunsetenv(n);
        }
    }
    ~RunModeGuard()
    {
        for (const Saved &s : std::as_const(m_saved))
            s.set ? qputenv(s.name, s.value) : qunsetenv(s.name);
    }

private:
    struct Saved {
        const char *name;
        bool set;
        QByteArray value;
    };
    QList<Saved> m_saved;
};

// A session bus for one test, stopped with it; no address where there is no dbus-daemon.
struct PrivateBus {
    QProcess daemon;
    QString address;
    PrivateBus()
    {
        daemon.start(QStringLiteral("dbus-daemon"), {QStringLiteral("--session"), QStringLiteral("--nofork"), QStringLiteral("--print-address=1")});
        if (daemon.waitForStarted(3000) && daemon.waitForReadyRead(3000))
            address = QString::fromUtf8(daemon.readLine()).trimmed();
    }
    ~PrivateBus()
    {
        daemon.kill();
        daemon.waitForFinished(3000);
    }
};

// What the running Files was asked to show, from any thread.
struct Requests {
    QMutex mutex;
    QStringList seen;

    void listen(FilesInstance *instance)
    {
        QObject::connect(
            instance, &FilesInstance::showRequested, instance,
            [this](const QList<QUrl> &urls, const QString &how, const QString &token) {
                QMutexLocker lock(&mutex);
                seen << QStringLiteral("%1 [%2] %3").arg(how, QUrl::toStringList(urls, QUrl::FullyEncoded).join(QLatin1Char(' ')), token);
            },
            Qt::DirectConnection);
    }
    QStringList list()
    {
        QMutexLocker lock(&mutex);
        return seen;
    }
};

void release(QDBusConnection &bus)
{
    bus.unregisterService(FilesInstance::serviceName());
    bus.unregisterObject(FilesInstance::objectPath());
}

const QString kWindows = QStringLiteral("windows");
const QString kSelect = QStringLiteral("select");
} // namespace

TEST(FilesInstance, ADevelopmentOrIsolatedRunHasANameOfItsOwn)
{
    RunModeGuard guard;
    EXPECT_EQ(FilesInstance::serviceName(), QStringLiteral("org.grassfield.Files"));
    qputenv("GRASSFIELD_DEV", "1");
    EXPECT_EQ(FilesInstance::serviceName(), QStringLiteral("org.grassfield.Files.Dev"));
    qputenv("GRASSFIELD_STATE_HOME", "/home/u/grassfield/.dev/state");
    const QString run = FilesInstance::serviceName();
    EXPECT_TRUE(run.startsWith(QStringLiteral("org.grassfield.Files.Dev.s"))) << qPrintable(run);
    EXPECT_EQ(FilesInstance::serviceName(), run);
    qputenv("GRASSFIELD_STATE_HOME", "/home/u/grassfield/.dev/isolated/visual/state");
    EXPECT_NE(FilesInstance::serviceName(), run);
    // GRASSFIELD_DEV=1 leaked into the packaged session is not a development run (ADR-0019).
    qunsetenv("GRASSFIELD_STATE_HOME");
    qputenv("GRASSFIELD_SESSION", "1");
    EXPECT_EQ(FilesInstance::serviceName(), QStringLiteral("org.grassfield.Files"));
}

TEST(FilesInstance, OnlyAbsoluteAddressesAreShown)
{
    const auto one = [](const QString &address) { return FilesInstance::accepted({address}); };
    EXPECT_EQ(one(QStringLiteral("file:///home/u/a%20b%23c.pdf")), QList<QUrl>{QUrl::fromLocalFile(QStringLiteral("/home/u/a b#c.pdf"))});
    EXPECT_EQ(one(QStringLiteral("trash:///")), QList<QUrl>{QUrl(QStringLiteral("trash:/"))}); // as Files lists it
    EXPECT_TRUE(one(QStringLiteral("sftp://host/folder")));
    EXPECT_TRUE(FilesInstance::accepted({})->isEmpty());
    for (const QString &bad : {QStringLiteral("a.txt"), QStringLiteral("/home/u/a.txt"), QStringLiteral("../a"), QString(), QStringLiteral("file:relative"),
                               QStringLiteral("file:///a%zz"), QStringLiteral("file:///") + QString(FilesInstance::kMaxAddressLength, QLatin1Char('a'))})
        EXPECT_FALSE(one(bad)) << qPrintable(bad.left(60));
    // One that is not an address, and nothing is shown.
    EXPECT_FALSE(FilesInstance::accepted({QStringLiteral("file:///home/u"), QStringLiteral("a.txt")}));
    const QString home = QStringLiteral("file:///home/u");
    EXPECT_TRUE(FilesInstance::accepted(QStringList(FilesInstance::kMaxAddresses, home)));
    EXPECT_FALSE(FilesInstance::accepted(QStringList(FilesInstance::kMaxAddresses + 1, home)));
}

// R-6.13.2: what comes over the bus is shown. No word of it opens.
TEST(FilesInstance, NothingAskedOverTheBusOpensADocument)
{
    FilesInstance instance;
    Requests requests;
    requests.listen(&instance);
    const QStringList file{QStringLiteral("file:///home/u/run.sh")};
    for (const QString &how : {QStringLiteral("open"), QStringLiteral("Open"), QStringLiteral("--open"), QString()})
        instance.Show(file, how, QString());
    instance.Show({}, kSelect, QString()); // nothing to select
    instance.Show({}, QStringLiteral("info"), QString());
    EXPECT_TRUE(requests.list().isEmpty());
    instance.Show(file, kSelect, QStringLiteral("token-1"));
    instance.Show(file, QStringLiteral("info"), QStringLiteral("not a token"));
    instance.Show({}, kWindows, QString(300, QLatin1Char('a')));
    EXPECT_EQ(requests.list(), (QStringList{QStringLiteral("select [file:///home/u/run.sh] token-1"), QStringLiteral("info [file:///home/u/run.sh] "), QStringLiteral("windows [] ")}));
}

TEST(FilesInstance, AStartTakesTheNameOrHandsOverAndLeaves)
{
    needApplication();
    RunModeGuard guard;
    PrivateBus pb;
    if (pb.address.isEmpty())
        GTEST_SKIP() << "no dbus-daemon here";
    QDBusConnection first = QDBusConnection::connectToBus(pb.address, QStringLiteral("files-first"));
    QDBusConnection second = QDBusConnection::connectToBus(pb.address, QStringLiteral("files-second"));
    ASSERT_TRUE(first.isConnected() && second.isConnected());

    QThread running;
    running.start();
    auto *a = new FilesInstance;
    a->moveToThread(&running);
    Requests requests;
    requests.listen(a);
    FilesInstance b;
    EXPECT_EQ(claimOrHandOver(first, a, {}, kWindows, QString()), FilesLaunch::Run);
    const QList<QUrl> two{QUrl::fromLocalFile(QStringLiteral("/home/u/a b%.txt")), QUrl(QStringLiteral("trash:/"))};
    EXPECT_EQ(claimOrHandOver(second, &b, two, kSelect, QStringLiteral("token-2")), FilesLaunch::Leave);
    EXPECT_EQ(claimOrHandOver(second, &b, {}, kWindows, QString()), FilesLaunch::Leave);
    EXPECT_EQ(requests.list(), (QStringList{QStringLiteral("select [file:///home/u/a%20b%25.txt trash:/] token-2"), QStringLiteral("windows [] ")}));

    // It stops: the next start takes the name.
    release(first);
    running.quit();
    running.wait();
    delete a;
    EXPECT_EQ(claimOrHandOver(second, &b, {}, kWindows, QString()), FilesLaunch::Run);
    release(second);
}

// R-6.13.12: a Files that hangs (on a server that does not answer, say) keeps no window from coming.
TEST(FilesInstance, AStartDoesNotWaitForAFilesThatSaysNothing)
{
    needApplication();
    RunModeGuard guard;
    PrivateBus pb;
    if (pb.address.isEmpty())
        GTEST_SKIP() << "no dbus-daemon here";
    QDBusConnection first = QDBusConnection::connectToBus(pb.address, QStringLiteral("files-silent"));
    QDBusConnection second = QDBusConnection::connectToBus(pb.address, QStringLiteral("files-next"));
    ASSERT_TRUE(first.isConnected() && second.isConnected());
    FilesInstance silent, b; // `silent` lives on this thread, which waits for the answer below
    EXPECT_EQ(claimOrHandOver(first, &silent, {}, kWindows, QString()), FilesLaunch::Run);
    QElapsedTimer t;
    t.start();
    EXPECT_EQ(claimOrHandOver(second, &b, {}, kWindows, QString(), 300), FilesLaunch::Alone);
    EXPECT_GE(t.elapsed(), 150); // it asked, and waited (a D-Bus wait may end a few milliseconds early)
    EXPECT_LT(t.elapsed(), 3000);
    EXPECT_FALSE(second.objectRegisteredAt(FilesInstance::objectPath())); // it answers nobody
    release(first);
}

TEST(FilesInstance, WithoutABusFilesRuns)
{
    needApplication();
    QDBusConnection none(QStringLiteral("files-no-bus"));
    FilesInstance instance;
    EXPECT_EQ(claimOrHandOver(none, &instance, {}, kWindows, QString()), FilesLaunch::Alone);
}
