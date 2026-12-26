// Unit tests of apps/settings/src/connectbus.h (Settings > Connect, ADR-0093) over a fake bus: what is sent to
// org.grassfield.Connect1 and what its answers become, no bus needed.
#include <gtest/gtest.h>

#include <QJsonArray>

#include "connectbus.h"
#include "systemguard.h"

using namespace grassfield::settings;

namespace {
const QString kId = QStringLiteral("a1b2c3d4_e5f6_4789_8abc_def012345678");

struct Sent {
    QString service, path, iface, member;
    QVariantList args;
};

class Bus : public BusCaller
{
public:
    BusReply answer{true, {}, {}};
    QList<Sent> sent;
    BusReply call(const QString &service, const QString &path, const QString &iface, const QString &member, const QVariantList &args, int) override
    {
        sent.append({service, path, iface, member, args});
        return answer;
    }
};
} // namespace

TEST(ConnectBus, OffIsAnAnswerAndAFailureIsNot)
{
    Bus bus;
    bus.answer = {false, {}, QStringLiteral("org.freedesktop.DBus.Error.ServiceUnknown: nobody")};
    StateResult r = connectState(bus);
    EXPECT_TRUE(r.ok);
    EXPECT_EQ(r.json, (QJsonObject{{"running", false}}));
    bus.answer = {false, {}, QStringLiteral("org.freedesktop.DBus.Error.NoReply: late")};
    r = connectState(bus);
    EXPECT_FALSE(r.ok);
    EXPECT_EQ(r.error, QStringLiteral("timed out"));
}

TEST(ConnectBus, TheServicesOwnStateIsPassedOn)
{
    Bus bus;
    bus.answer.args = {QStringLiteral(R"({"version":1,"engine":true,"name":"desk","addresses":[],"devices":[{"id":"x"}]})")};
    const StateResult r = connectState(bus);
    ASSERT_TRUE(r.ok);
    EXPECT_TRUE(r.json.value("running").toBool());
    EXPECT_EQ(r.json.value("devices").toArray().size(), 1);
    ASSERT_EQ(bus.sent.size(), 1);
    EXPECT_EQ(bus.sent[0].service, QStringLiteral("org.grassfield.Connect1"));
    EXPECT_EQ(bus.sent[0].path, QStringLiteral("/org/grassfield/Connect1"));
    EXPECT_EQ(bus.sent[0].member, QStringLiteral("State"));
}

TEST(ConnectBus, AnAnswerThatIsNotAStateIsAFailure)
{
    for (const QString &text : {QString(), QStringLiteral("[]"), QStringLiteral("{\"version\":2}"), QStringLiteral("{\"version\":1"),
                                QStringLiteral("{\"version\":1,\"name\":\"%1\"}").arg(QString(300 * 1024, QLatin1Char('x')))}) {
        Bus bus;
        bus.answer.args = {text};
        const StateResult r = connectState(bus);
        EXPECT_FALSE(r.ok) << text.left(40).toStdString();
        EXPECT_FALSE(r.error.isEmpty());
    }
}

TEST(ConnectBus, EveryActionIsOneCallOfTheService)
{
    const QList<QPair<QVariantMap, Sent>> cases{
        {{{"op", "connect.refresh"}}, {{}, {}, {}, "Refresh", {}}},
        {{{"op", "connect.pair"}, {"id", kId}}, {{}, {}, {}, "RequestPairing", {kId}}},
        {{{"op", "connect.answer"}, {"id", kId}, {"on", true}}, {{}, {}, {}, "AnswerPairing", {kId, true}}},
        {{{"op", "connect.answer"}, {"id", kId}, {"on", false}}, {{}, {}, {}, "AnswerPairing", {kId, false}}},
        {{{"op", "connect.unpair"}, {"id", kId}}, {{}, {}, {}, "Unpair", {kId}}},
        {{{"op", "connect.allow"}, {"id", kId}, {"permission", "files"}, {"on", false}}, {{}, {}, {}, "SetPermission", {kId, "files", false}}},
        {{{"op", "connect.ring"}, {"id", kId}}, {{}, {}, {}, "Ring", {kId}}},
        {{{"op", "connect.edge"}, {"id", kId}, {"edge", "above"}}, {{}, {}, {}, "SetEdge", {kId, "above"}}},
        {{{"op", "connect.address"}, {"address", "10.0.0.7"}, {"on", true}}, {{}, {}, {}, "AddAddress", {"10.0.0.7"}}},
        {{{"op", "connect.address"}, {"address", "10.0.0.7"}, {"on", false}}, {{}, {}, {}, "RemoveAddress", {"10.0.0.7"}}},
        {{{"op", "connect.calls"}, {"address", "AA:BB:CC:DD:EE:0F"}, {"on", false}}, {{}, {}, {}, "SetCalls", {"AA:BB:CC:DD:EE:0F", false}}},
        {{{"op", "connect.alerts"}, {"address", "AA:BB:CC:DD:EE:0F"}, {"on", true}}, {{}, {}, {}, "SetAlerts", {"AA:BB:CC:DD:EE:0F", true}}},
        {{{"op", "connect.texts"}, {"address", "AA:BB:CC:DD:EE:0F"}, {"on", false}}, {{}, {}, {}, "SetTexts", {"AA:BB:CC:DD:EE:0F", false}}},
        {{{"op", "connect.invite"}, {"on", true}}, {{}, {}, {}, "InvitePhone", {true}}},
    };
    for (const auto &[op, want] : cases) {
        Bus bus;
        EXPECT_TRUE(validAction(op)) << want.member.toStdString();
        EXPECT_TRUE(sessionAction(op));
        EXPECT_FALSE(privilegedAction(op));
        EXPECT_EQ(runAction(bus, op), QString());
        ASSERT_EQ(bus.sent.size(), 1);
        EXPECT_EQ(bus.sent[0].service, QStringLiteral("org.grassfield.Connect1"));
        EXPECT_EQ(bus.sent[0].iface, QStringLiteral("org.grassfield.Connect1"));
        EXPECT_EQ(bus.sent[0].member, want.member);
        EXPECT_EQ(bus.sent[0].args, want.args);
        // A dev session sends none of them.
        Bus real;
        GuardedCaller dev(real, true);
        EXPECT_NE(runAction(dev, op), QString());
        EXPECT_TRUE(real.sent.isEmpty());
    }
}

TEST(ConnectBus, ADevSessionMayRead)
{
    EXPECT_TRUE(isReadOnlyCall(QStringLiteral("org.grassfield.Connect1"), QStringLiteral("org.grassfield.Connect1"), QStringLiteral("State"), {}));
    EXPECT_FALSE(isReadOnlyCall(QStringLiteral("org.grassfield.Connect1"), QStringLiteral("org.grassfield.Connect1"), QStringLiteral("Refresh"), {}));
    EXPECT_FALSE(isReadOnlyCall(QStringLiteral("org.kde.kdeconnect"), QStringLiteral("org.grassfield.Connect1"), QStringLiteral("State"), {}));
}

TEST(ConnectBus, WhatIsNotWellFormedNeverReachesTheBus)
{
    const QList<QVariantMap> bad{
        {{"op", "connect.pair"}},
        {{"op", "connect.pair"}, {"id", "short"}},
        {{"op", "connect.pair"}, {"id", kId + "/../x"}},
        {{"op", "connect.pair"}, {"id", kId}, {"on", true}},
        {{"op", "connect.answer"}, {"id", kId}, {"on", "true"}},
        {{"op", "connect.allow"}, {"id", kId}, {"permission", "Files "}, {"on", true}},
        {{"op", "connect.allow"}, {"id", kId}, {"permission", ""}, {"on", true}},
        {{"op", "connect.allow"}, {"id", kId}, {"on", true}},
        {{"op", "connect.edge"}, {"id", kId}, {"edge", "top"}},
        {{"op", "connect.edge"}, {"id", kId}, {"edge", ""}},
        {{"op", "connect.edge"}, {"edge", "left"}, {"on", true}},
        {{"op", "connect.address"}, {"address", ""}, {"on", true}},
        {{"op", "connect.address"}, {"address", "a\nb"}, {"on", true}},
        {{"op", "connect.address"}, {"address", QString(254, QLatin1Char('a'))}, {"on", true}},
        {{"op", "connect.address"}, {"address", 7}, {"on", true}},
        {{"op", "connect.calls"}, {"address", "aa:bb:cc:dd:ee:0f"}, {"on", true}},
        {{"op", "connect.calls"}, {"address", "AA:BB:CC:DD:EE:0F"}},
        {{"op", "connect.alerts"}, {"address", "AA:BB:CC:DD:EE"}, {"on", true}},
        {{"op", "connect.invite"}, {"on", "true"}},
        {{"op", "connect.invite"}, {"on", true}, {"address", "AA:BB:CC:DD:EE:0F"}},
        {{"op", "connect.calls"}, {"address", "AA:BB:CC:DD:EE:0F\n"}, {"on", true}},
        {{"op", "connect.run"}, {"id", kId}},
        {{"op", "connect."}},
    };
    for (const QVariantMap &op : bad) {
        Bus bus;
        EXPECT_FALSE(validAction(op)) << op.value("op").toString().toStdString();
        EXPECT_NE(runAction(bus, op), QString());
        EXPECT_NE(runConnectAction(bus, op), QString());
        EXPECT_TRUE(bus.sent.isEmpty());
    }
}

TEST(ConnectBus, ItsErrorsAreSaidInWords)
{
    const auto said = [](const QString &error) {
        Bus bus;
        bus.answer = {false, {}, error};
        return runAction(bus, {{"op", "connect.pair"}, {"id", kId}});
    };
    EXPECT_EQ(said(QStringLiteral("org.grassfield.Connect1.Error.Unknown: unknown")), QStringLiteral("the device is no longer there"));
    EXPECT_EQ(said(QStringLiteral("org.grassfield.Connect1.Error.Failed: failed")), QStringLiteral("KDE Connect did not complete it"));
    EXPECT_EQ(said(QStringLiteral("org.grassfield.Connect1.Error.Invalid: not an address")), QStringLiteral("this is not a host name or an IP address"));
    EXPECT_EQ(said(QStringLiteral("org.freedesktop.DBus.Error.ServiceUnknown: nobody")), QStringLiteral("the service is not running"));
}

// grassfield-connect-set (ADR-0093 D5): asked with no argument it reads, in a dev session too; `on` and `off` are the only actions, of the
// installed file, and `on` has the time an installation takes. Its root helper is never Settings' to run.
TEST(ConnectSet, OnAndOffAreTheOnlyActionsAndNoArgumentIsAQuery)
{
    const QString set = QStringLiteral("/usr/lib/grassfield/grassfield-connect-set");
    EXPECT_TRUE(isReadOnlyQuery({set}));
    EXPECT_FALSE(isReadOnlyQuery({set, QStringLiteral("on")}));
    EXPECT_FALSE(isReadOnlyQuery({QStringLiteral("grassfield-connect-set")}));
    EXPECT_TRUE(isAllowedAction({set, QStringLiteral("on")}));
    EXPECT_TRUE(isAllowedAction({set, QStringLiteral("off")}));
    EXPECT_FALSE(isAllowedAction({set}));
    EXPECT_FALSE(isAllowedAction({set, QStringLiteral("remove")}));
    EXPECT_FALSE(isAllowedAction({set, QStringLiteral("on"), QStringLiteral("x")}));
    EXPECT_FALSE(isAllowedAction({QStringLiteral("grassfield-connect-set"), QStringLiteral("on")}));
    EXPECT_FALSE(isAllowedAction({QStringLiteral("/usr/lib/grassfield/grassfield-connect-helper"), QStringLiteral("on")}));
    EXPECT_FALSE(isLaunch({set, QStringLiteral("on")}));
    EXPECT_TRUE(asksForPassword({set, QStringLiteral("on")}));
    EXPECT_EQ(actionTimeoutMs({set, QStringLiteral("on")}, 15000), 900000);
    EXPECT_EQ(actionTimeoutMs({set, QStringLiteral("off")}, 15000), 130000);
}
