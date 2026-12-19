// A window opened from its Dock tile sprouts from that tile (owner decision Q-54; docs/design-system.md section 8):
// the launch bookkeeping and the geometry of core/Sprout.hpp, the same as the shell's popups (ui/Grassfield/Ui/SproutPath.js,
// tests/unit/tst_sprout.qml).

#include "core/Protocol.hpp"
#include "core/Sprout.hpp"
#include "core/ThemeTokens.hpp"

#include <gtest/gtest.h>

#include <array>
#include <vector>

using namespace gf::sprout;

namespace {
    // GF-REF (1920x1080 at (1440,0) in the nested layout): a Dock tile at the bottom and a window above it.
    constexpr Box MONITOR{1440, 0, 1920, 1080};
    constexpr Box TILE{2300, 1010, 52, 52};
    constexpr Box WINDOW{2050, 236, 702, 530};
    // A constant array, not a std::vector: a namespace-scope vector allocates (and could throw) before main.
    constexpr std::array<Box, 1> MONITORS{MONITOR};
} // namespace

TEST(Sprout, AnnouncedLaunchIsTakenByTheAppsFirstWindow) {
    std::vector<Launch> pending;
    ASSERT_TRUE(announce(pending, "org.grassfield.Files", TILE, MONITORS, 1000));
    EXPECT_FALSE(take(pending, "firefox", 1200).has_value()) << "another app's window does not sprout from this tile";
    const auto l = take(pending, "org.grassfield.Files", 1500);
    ASSERT_TRUE(l.has_value());
    EXPECT_EQ(l.value_or(Launch{}).tile, TILE);
    EXPECT_FALSE(take(pending, "org.grassfield.Files", 1600).has_value()) << "only its first window";
}

TEST(Sprout, AppIdsCompareWithoutCase) {
    std::vector<Launch> pending;
    ASSERT_TRUE(announce(pending, "Discord", TILE, MONITORS, 0));
    EXPECT_TRUE(take(pending, "discord", 100).has_value());
    ASSERT_TRUE(announce(pending, "foot", TILE, MONITORS, 200));
    ASSERT_TRUE(announce(pending, "FOOT", TILE, MONITORS, 210));
    EXPECT_EQ(pending.size(), 1u) << "the same app in another case replaces it";
}

TEST(Sprout, ALaunchUnderSeveralIdsIsTakenOnce) {
    std::vector<Launch> pending;
    ASSERT_TRUE(announce(pending, "com.discordapp.Discord", TILE, MONITORS, 0));
    ASSERT_TRUE(announce(pending, "discord", TILE, MONITORS, 0));
    ASSERT_TRUE(announce(pending, "files", Box{2400, 1010, 52, 52}, MONITORS, 0));
    EXPECT_TRUE(take(pending, "discord", 100).has_value());
    EXPECT_FALSE(take(pending, "com.discordapp.Discord", 120).has_value()) << "its other id went with it";
    EXPECT_TRUE(take(pending, "files", 130).has_value()) << "another tile's launch stays";
}

TEST(Sprout, ALateWindowDoesNotSprout) {
    std::vector<Launch> pending;
    ASSERT_TRUE(announce(pending, "files", TILE, MONITORS, 0));
    EXPECT_FALSE(take(pending, "files", kLaunchWindowMs + 1).has_value());
    EXPECT_TRUE(pending.empty());
}

TEST(Sprout, InvalidLaunchesAreRefused) {
    std::vector<Launch> pending;
    EXPECT_FALSE(announce(pending, "", TILE, MONITORS, 0));
    EXPECT_FALSE(announce(pending, "bad id\"); os.exit(", TILE, MONITORS, 0));
    EXPECT_FALSE(announce(pending, "files", Box{0, 0, 0, 0}, MONITORS, 0)) << "no tile";
    EXPECT_FALSE(announce(pending, "files", Box{10, 10, 52, 52}, MONITORS, 0)) << "off every monitor";
    EXPECT_TRUE(pending.empty());
}

TEST(Sprout, ANewerLaunchReplacesTheOlderAndThePendingListIsBounded) {
    std::vector<Launch> pending;
    ASSERT_TRUE(announce(pending, "files", TILE, MONITORS, 0));
    ASSERT_TRUE(announce(pending, "files", Box{2400, 1010, 52, 52}, MONITORS, 10));
    EXPECT_EQ(pending.size(), 1u);
    for (int i = 0; i < 20; ++i)
        ASSERT_TRUE(announce(pending, "app" + std::to_string(i), TILE, MONITORS, 20 + i));
    EXPECT_LE(pending.size(), kMaxPending);
    EXPECT_EQ(pending.back().appId, "app19");
}

TEST(Sprout, TheWindowGrowsFromThePointNearestItsTile) {
    // The tile under the window: the bottom edge, over the tile's centre.
    EXPECT_EQ(origin(TILE, WINDOW), (Point{2326 - 2050, 530}));
    // A tile to the left (a left Dock): the left edge.
    EXPECT_EQ(origin(Box{1450, 400, 52, 52}, WINDOW), (Point{0, 426 - 236}));
    const Box half = boxAt(WINDOW, origin(TILE, WINDOW), 0.5);
    EXPECT_DOUBLE_EQ(half.w, WINDOW.w / 2);
    EXPECT_DOUBLE_EQ(half.y + half.h, WINDOW.y + WINDOW.h) << "the edge over the tile stays put";
    EXPECT_EQ(boxAt(WINDOW, Point{10, 10}, 1), WINDOW);
}

TEST(Sprout, TheScaleRisesPastItsSizeAndSettles) {
    namespace tk = gf::theme::tokens;
    EXPECT_NEAR(scaleAt(0), tk::kMotionSproutFrom, 1e-9);
    EXPECT_NEAR(scaleAt(1), 1.0, 1e-9);
    double peak = 0;
    for (int i = 0; i <= 1000; ++i)
        peak = std::max(peak, scaleAt(i / 1000.0));
    EXPECT_GT(peak, 1.02) << "rises 2 to 3 % past its size (R-7.2)";
    EXPECT_LT(peak, 1.035);
}

TEST(Sprout, TheFeatureIsAdvertisedOnlyWhenReady) {
    using gf::gfc::capabilitiesJson;
    using gf::gfc::features;
    EXPECT_EQ(gf::gfc::kFeatureSprout, "sprout");
    EXPECT_EQ(gf::gfc::kLuaSprout, "sprout");
    EXPECT_EQ(capabilitiesJson(features(false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false,
                                        false, false, false, false, false, false, false, false, true)),
              R"({"v":"gfc/1","type":"capabilities","features":["decorations","sprout"]})");
    EXPECT_EQ(capabilitiesJson(features(true, true, true)).find("sprout"), std::string::npos);
}
