// Files while the person is elsewhere (docs/specs/files.md, "Long operations"): the sleep lock it asks logind for around its long
// operations and gives back, and the notification that says a question or a failure. Stand-ins for both services on the test's own bus.
#include "desktopnotice.h"
#include "sleepblock.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusUnixFileDescriptor>
#include <QDBusVirtualObject>
#include <QDeadlineTimer>
#include <QThread>

#include <gtest/gtest.h>

#include <functional>
#include <unistd.h>

namespace
{
bool waitFor(const std::function<bool()> &done, int ms = 5000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        QThread::msleep(2);
    }
    return done();
}

// Answers every call with `answer`, and keeps them.
class Service : public QDBusVirtualObject
{
public:
    std::function<QVariant(const QDBusMessage &)> answer;
    QList<QDBusMessage> calls;
    QString introspect(const QString &) const override { return QString(); }
    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        calls << message;
        connection.send(message.createReply(answer(message)));
        return true;
    }
};

struct OnTheBus {
    OnTheBus(Service *service, const QString &name)
        : connection(QDBusConnection::connectToBus(QDBusConnection::SessionBus, name))
        , bus(name)
    {
        ok = connection.isConnected() && connection.registerVirtualObject(QStringLiteral("/"), service, QDBusConnection::SubPath) && connection.registerService(name);
    }
    ~OnTheBus()
    {
        connection.unregisterService(bus);
        QDBusConnection::disconnectFromBus(bus);
    }
    QDBusConnection connection;
    QString bus;
    bool ok = false;
};
} // namespace

TEST(FilesAway, TheSleepLockIsHeldWhileAnOperationRunsAndNoLonger)
{
    int ends[2];
    ASSERT_EQ(::pipe(ends), 0);
    Service logind;
    logind.answer = [&](const QDBusMessage &) { return QVariant::fromValue(QDBusUnixFileDescriptor(ends[1])); };
    OnTheBus there(&logind, QStringLiteral("org.grassfield.Test.login1"));
    if (!there.ok)
        GTEST_SKIP() << "no session bus";
    {
        SleepBlock block(QDBusConnection::sessionBus(), QStringLiteral("org.grassfield.Test.login1"));
        block.hold(true, QStringLiteral("Copying “film.mkv”"));
        block.hold(true, QStringLiteral("Copying “film.mkv”")); // each time the rows are published
        ASSERT_TRUE(waitFor([&] { return block.held(); }));
        ASSERT_EQ(logind.calls.size(), 1) << "asked once";
        EXPECT_EQ(logind.calls.first().member(), QStringLiteral("Inhibit"));
        const QVariantList arguments = logind.calls.first().arguments();
        ASSERT_EQ(arguments.size(), 4);
        EXPECT_EQ(arguments.at(0).toString(), QStringLiteral("sleep"));
        EXPECT_EQ(arguments.at(2).toString(), QStringLiteral("Copying “film.mkv”"));
        EXPECT_EQ(arguments.at(3).toString(), QStringLiteral("block"));
        block.hold(false);
        EXPECT_FALSE(block.held()) << "a question, or the end: the computer may sleep";
        // Ended before logind had answered: the lock is not kept.
        block.hold(true, QStringLiteral("x"));
        block.hold(false);
        ASSERT_TRUE(waitFor([&] { return logind.calls.size() == 2; }));
        waitFor([] { return false; }, 100);
        EXPECT_FALSE(block.held());
    }
    ::close(ends[0]);
    ::close(ends[1]);
}

TEST(FilesAway, OneNotificationForAQuestionReplacedAndTakenAway)
{
    Service server;
    uint next = 7;
    server.answer = [&](const QDBusMessage &m) { return m.member() == QLatin1String("Notify") ? QVariant(next++) : QVariant(); };
    OnTheBus there(&server, QStringLiteral("org.freedesktop.Notifications"));
    if (!there.ok)
        GTEST_SKIP() << "no session bus, or a notification server on it";
    DesktopNotice notice(QDBusConnection::sessionBus());
    QStringList pressed;
    QObject::connect(&notice, &DesktopNotice::pressed, &notice, [&](const QString &key, const QString &button) { pressed << key + QLatin1Char(':') + button; });
    notice.show(QStringLiteral("question"), QStringLiteral("Files is waiting for your answer"), QStringLiteral("Copying “<b>a</b>”"));
    ASSERT_TRUE(waitFor([&] { return server.calls.size() == 1; }));
    const QVariantList first = server.calls.at(0).arguments();
    EXPECT_EQ(first.at(1).toUInt(), 0u);
    EXPECT_EQ(first.at(4).toString(), QStringLiteral("Copying “&lt;b&gt;a&lt;/b&gt;”")) << "a name is never markup";
    waitFor([] { return false; }, 100);
    notice.show(QStringLiteral("question"), QStringLiteral("again"), QString());
    ASSERT_TRUE(waitFor([&] { return server.calls.size() == 2; }));
    EXPECT_EQ(server.calls.at(1).arguments().at(1).toUInt(), 7u) << "in the place of the first";
    waitFor([] { return false; }, 100);
    QDBusMessage press = QDBusMessage::createSignal(QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("ActionInvoked"));
    press << 8u << QStringLiteral("default");
    there.connection.send(press);
    EXPECT_TRUE(waitFor([&] { return pressed == QStringList{QStringLiteral("question:default")}; }));
    notice.withdraw(QStringLiteral("question"));
    ASSERT_TRUE(waitFor([&] { return server.calls.size() == 3; }));
    EXPECT_EQ(server.calls.at(2).member(), QStringLiteral("CloseNotification"));
}
