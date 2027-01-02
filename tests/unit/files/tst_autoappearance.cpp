// Unit tests for apps/autoappearance.h (gtest): the Auto appearance schedule of Files and Preview; and for apps/mist.h.
#include "autoappearance.h"
#include "mist.h"

#include <QJsonDocument>
#include <gtest/gtest.h>

using grassfield::apps::isDarkAppearance;

TEST(AutoAppearance, LightAndDarkIgnoreTheClock)
{
    EXPECT_FALSE(isDarkAppearance(QStringLiteral("light"), QTime(23, 0)));
    EXPECT_TRUE(isDarkAppearance(QStringLiteral("dark"), QTime(12, 0)));
    EXPECT_TRUE(isDarkAppearance(QStringLiteral("garbage"), QTime(12, 0)));
}

TEST(AutoAppearance, AutoIsDarkFromSevenInTheEveningToSevenInTheMorning)
{
    const QString a = QStringLiteral("auto");
    EXPECT_FALSE(isDarkAppearance(a, QTime(12, 0)));
    EXPECT_FALSE(isDarkAppearance(a, QTime(7, 0)));
    EXPECT_FALSE(isDarkAppearance(a, QTime(18, 59)));
    EXPECT_TRUE(isDarkAppearance(a, QTime(19, 0)));
    EXPECT_TRUE(isDarkAppearance(a, QTime(23, 59)));
    EXPECT_TRUE(isDarkAppearance(a, QTime(0, 0)));
    EXPECT_TRUE(isDarkAppearance(a, QTime(6, 59)));
}

// Every process re-reads the schedule on the wall clock's minute (UI audit of 2026-12-12, M2): the wait is what is left of the
// minute, never 0 and never more than a minute.
TEST(AutoAppearance, TheRecheckFallsOnTheMinute)
{
    using grassfield::apps::kAutoRecheckMs;
    using grassfield::apps::msToNextMinute;
    EXPECT_EQ(msToNextMinute(QTime(12, 0, 0, 0)), kAutoRecheckMs);
    EXPECT_EQ(msToNextMinute(QTime(12, 0, 30, 0)), 30000);
    EXPECT_EQ(msToNextMinute(QTime(12, 0, 59, 999)), 1);
    EXPECT_EQ(msToNextMinute(QTime(23, 59, 59, 500)), 500);
    for (int s = 0; s < 60; s += 7) {
        const int ms = msToNextMinute(QTime(8, 30, s, 250));
        EXPECT_GE(ms, 1);
        EXPECT_LE(ms, kAutoRecheckMs);
        EXPECT_EQ((s * 1000 + 250 + ms) % kAutoRecheckMs, 0) << s;
    }
}

// The session's Mist for the print sheet (apps/mist.h): the shell's rule, material.level and Reduce Transparency first.
TEST(SessionMist, TheShellsSettings)
{
    using grassfield::apps::mistLevelName;
    using grassfield::apps::mistTransparency;
    const auto settings = [](const char *json) { return QJsonDocument::fromJson(json).object(); };
    EXPECT_EQ(mistTransparency(settings("{}")), -1) << "none stored: the token's default";
    EXPECT_EQ(mistLevelName(settings("{}")), QStringLiteral("mist"));
    EXPECT_EQ(mistTransparency(settings(R"({"material":{"transparency":0.5}})")), 0.5);
    EXPECT_EQ(mistTransparency(settings(R"({"material":{"transparency":7}})")), 1);
    EXPECT_EQ(mistTransparency(settings(R"({"material":{"transparency":"0.5"}})")), -1);
    EXPECT_EQ(mistTransparency(settings(R"({"material":{"transparency":0.5,"level":"opaque"}})")), 0);
    EXPECT_EQ(mistTransparency(settings(R"({"material":{"transparency":0.5},"accessibility":{"reduceTransparency":true}})")), 0);
    EXPECT_EQ(mistLevelName(settings(R"({"material":{"level":"light"}})")), QStringLiteral("light"));
    EXPECT_EQ(mistLevelName(settings(R"({"material":{"level":"glass"}})")), QStringLiteral("mist"));
}
