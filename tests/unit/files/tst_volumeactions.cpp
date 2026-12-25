// Unmounting a volume through udisks2 (volumeactions.h, R-6.13.11), against a stand-in for udisks2 on this process's private bus
// (tst_kiodialogs.cpp starts it): never the machine's disks.
#include "volumeactions.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusVirtualObject>
#include <QEventLoop>
#include <QObject>
#include <QTimer>
#include <QVariantMap>

#include <gtest/gtest.h>

#include <optional>

namespace
{
const QString kPath = QStringLiteral("/org/freedesktop/UDisks2/block_devices/dm_2d1");
const QString kContainer = QStringLiteral("/org/freedesktop/UDisks2/block_devices/sdb1");
const QString kUnmount = QStringLiteral("Filesystem.Unmount dm_2d1");
QStringList s_calls;
QString s_error; // what Unmount answers
bool s_lockAsks = false;
}

// udisks2's objects, without moc: every call of the tree comes here.
class FakeUdisks : public QDBusVirtualObject
{
public:
    QString introspect(const QString &) const override { return {}; }
    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        const QVariantMap options = qdbus_cast<QVariantMap>(message.arguments().value(0));
        const QString call = message.interface().section(QLatin1Char('.'), -1) + QLatin1Char('.') + message.member() + QLatin1Char(' ') + message.path().section(QLatin1Char('/'), -1);
        s_calls << (options.contains(QStringLiteral("force")) ? call + QStringLiteral(" force") : call);
        if (message.member() == QLatin1String("Lock"))
            s_lockAsks = !options.value(QStringLiteral("auth.no_user_interaction")).toBool();
        connection.send(message.member() == QLatin1String("Unmount") && !s_error.isEmpty() ? message.createErrorReply(s_error, QStringLiteral("target is busy"))
                                                                                           : message.createReply());
        return true;
    }
};

class VolumeActionsTest : public ::testing::Test
{
protected:
    void SetUp() override
    {
        const QString address = qEnvironmentVariable("DBUS_SESSION_BUS_ADDRESS");
        if (address.isEmpty())
            GTEST_SKIP() << "no dbus-daemon";
        s_calls.clear();
        s_error.clear();
        m_server.emplace(QDBusConnection::connectToBus(address, QStringLiteral("fake-udisks")));
        m_client.emplace(QDBusConnection::connectToBus(address, QStringLiteral("volume-client")));
        ASSERT_TRUE(m_server->registerService(QStringLiteral("org.freedesktop.UDisks2")));
        ASSERT_TRUE(m_server->registerVirtualObject(QStringLiteral("/org/freedesktop/UDisks2"), &m_udisks, QDBusConnection::SubPath));
    }
    void TearDown() override
    {
        m_server.reset();
        m_client.reset();
        QDBusConnection::disconnectFromBus(QStringLiteral("fake-udisks"));
        QDBusConnection::disconnectFromBus(QStringLiteral("volume-client"));
    }
    VolumeActions::Outcome unmount(const QString &container)
    {
        VolumeActions::Outcome out = VolumeActions::Outcome::Failed;
        QObject context;
        QEventLoop loop;
        int answers = 0;
        VolumeActions::unmount(*m_client, kPath, container, &context, [&](VolumeActions::Outcome o) {
            out = o;
            ++answers;
            QTimer::singleShot(100, &loop, &QEventLoop::quit); // the lock follows
        });
        QTimer::singleShot(5000, &loop, &QEventLoop::quit);
        loop.exec();
        EXPECT_EQ(answers, 1);
        return out;
    }
    std::optional<QDBusConnection> m_server, m_client;
    FakeUdisks m_udisks;
};

TEST_F(VolumeActionsTest, UnmountsAndLocksWhatItCameFrom)
{
    EXPECT_EQ(unmount(QString()), VolumeActions::Outcome::Done);
    EXPECT_EQ(s_calls, QStringList{kUnmount}) << "never forced";
    s_calls.clear();
    EXPECT_EQ(unmount(kContainer), VolumeActions::Outcome::Done);
    EXPECT_EQ(s_calls, (QStringList{kUnmount, QStringLiteral("Encrypted.Lock sdb1")}));
    EXPECT_FALSE(s_lockAsks) << "a second question after the unmount";
}

TEST_F(VolumeActionsTest, AVolumeInUseStaysMountedAndUnlocked)
{
    s_error = QStringLiteral("org.freedesktop.UDisks2.Error.DeviceBusy");
    EXPECT_EQ(unmount(kContainer), VolumeActions::Outcome::InUse);
    EXPECT_EQ(s_calls, QStringList{kUnmount});
}

TEST(VolumeActions, WhatUdisksAnswers)
{
    using namespace VolumeActions;
    EXPECT_EQ(outcomeOf(QString()), Outcome::Done);
    EXPECT_EQ(outcomeOf(QStringLiteral("org.freedesktop.UDisks2.Error.NotAuthorizedDismissed")), Outcome::Dismissed);
    EXPECT_EQ(outcomeOf(QStringLiteral("org.freedesktop.UDisks2.Error.NotAuthorized")), Outcome::Failed);
    EXPECT_EQ(outcomeOf(QStringLiteral("org.freedesktop.UDisks2.Error.NotMounted")), Outcome::NotThere);
    EXPECT_EQ(outcomeOf(QStringLiteral("org.freedesktop.DBus.Error.ServiceUnknown")), Outcome::Failed);
}
