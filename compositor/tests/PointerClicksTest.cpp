// Show Clicks (gfc/1 "pointer-clicks", ADR-0066 slice D1, ADR-0079 section 5): when a press is posted, what the event says and how
// many go out.

#include "core/PointerClicks.hpp"
#include "core/Protocol.hpp"

#include <gtest/gtest.h>

#include <limits>
#include <set>

using namespace std::chrono_literals;
namespace pc = gf::pointerclicks;
using gf::events::TimePoint;

namespace {
    constexpr TimePoint T0{};
}

TEST(PointerClicks, NothingUntilTheShellAsks) {
    pc::CClickReport r;
    EXPECT_FALSE(r.on());
    EXPECT_FALSE(r.press(10, 20, false, T0));
    r.setOn(true);
    const auto c = r.press(10.4, 19.6, false, T0);
    ASSERT_TRUE(c.has_value());
    const auto at = c.value_or(pc::SClick{});
    EXPECT_EQ(at.x, 10);
    EXPECT_EQ(at.y, 20);
    r.setOn(false);
    EXPECT_FALSE(r.press(10, 20, false, T0));
}

TEST(PointerClicks, NothingWhileLocked) {
    pc::CClickReport r;
    r.setOn(true);
    EXPECT_FALSE(r.press(10, 20, true, T0));
    EXPECT_TRUE(r.press(10, 20, false, T0));
}

TEST(PointerClicks, APlaceThatIsNoPlaceIsNotPosted) {
    pc::CClickReport r;
    r.setOn(true);
    const double nan = std::numeric_limits<double>::quiet_NaN();
    const double inf = std::numeric_limits<double>::infinity();
    EXPECT_FALSE(r.press(nan, 0, false, T0));
    EXPECT_FALSE(r.press(0, nan, false, T0));
    EXPECT_FALSE(r.press(inf, 0, false, T0));
    EXPECT_FALSE(r.press(0, -2e6, false, T0));
    EXPECT_TRUE(r.press(-1920, -1080, false, T0)); // an output left of and above the first one
}

TEST(PointerClicks, AFloodIsCutAndEachClickHasItsOwnKey) {
    pc::CClickReport   r;
    std::set<uint64_t> keys;
    size_t             posted = 0;
    r.setOn(true);
    for (int i = 0; i < 1000; ++i) {
        if (const auto c = r.press(i, 0, false, T0)) {
            keys.insert(c->id);
            ++posted;
        }
    }
    EXPECT_EQ(posted, pc::kBurst);
    EXPECT_EQ(keys.size(), pc::kBurst); // none would replace another in the event throttle
    EXPECT_FALSE(r.press(0, 0, false, T0 + 49ms));
    const auto next = r.press(0, 0, false, T0 + 50ms);
    ASSERT_TRUE(next.has_value());
    EXPECT_LT(next.value_or(pc::SClick{.x = 0, .y = 0, .id = pc::kKeys}).id, pc::kKeys);
}

TEST(PointerClicks, TheEventSaysThePlaceOnly) {
    EXPECT_EQ(gf::gfc::pointerClickJson(-12, 340), R"({"v":"gfc/1","type":"pointer-click","x":-12,"y":340})");
}

TEST(PointerClicks, TheFeatureIsAdvertisedOnlyWhenRegistered) {
    using gf::gfc::capabilitiesJson;
    using gf::gfc::features;
    EXPECT_EQ(gf::gfc::kFeaturePointerClicks, "pointer-clicks");
    EXPECT_EQ(capabilitiesJson(features(false, true, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false,
                                        false, false, false, false, false, false, false, true, false, false, false, true)),
              R"({"v":"gfc/1","type":"capabilities","features":["decorations","config","capsule","pointer-clicks","pointer-shake"]})");
    EXPECT_EQ(capabilitiesJson(features(true, true, true)).find("pointer-clicks"), std::string::npos);
}
