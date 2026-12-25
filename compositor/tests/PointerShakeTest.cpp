// Find Pointer (gfc/1 "pointer-shake", ADR-0079 section 5): which motions of the pointer are a shake.

#include "core/PointerShake.hpp"
#include "core/Protocol.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <cmath>
#include <limits>
#include <numbers>

using namespace std::chrono_literals;
namespace ps = gf::pointershake;
using gf::events::TimePoint;

namespace {
    constexpr auto STEP = 4ms; // a 250 Hz pointer

    // The pointer led along a path of time (seconds) for `length`; true at the first shake seen.
    struct SHand {
        ps::CShakeDetector detector;
        TimePoint          now{};
        int                shakes = 0;

        SHand() {
            detector.setOn(true);
        }

        template <typename TPath>
        void lead(std::chrono::milliseconds length, TPath&& path, bool idle = true) {
            for (auto t = 0ms; t < length; t += STEP, now += STEP) {
                const auto [x, y] = path(std::chrono::duration<double>(t).count());
                shakes += detector.motion(x, y, idle, now);
            }
        }
    };

    // Back and forth along x: `half` px each way, `hz` times a second.
    auto swing(double half, double hz) {
        return [=](double t) { return std::pair{500 + half * std::sin(2 * std::numbers::pi * hz * t), 400 + 3 * std::sin(40 * t)}; };
    }
}

TEST(PointerShake, OffUntilTheShellAsks) {
    SHand h;
    h.detector.setOn(false);
    h.lead(2s, swing(150, 4));
    EXPECT_EQ(h.shakes, 0);
}

TEST(PointerShake, AShakeIsSeenWithinASecond) {
    SHand h;
    h.lead(1s, swing(150, 4));
    EXPECT_EQ(h.shakes, 1);
}

TEST(PointerShake, UpAndDownToo) {
    SHand h;
    h.lead(1s, [](double t) { return std::pair{500.0, 400 + 120 * std::sin(2 * std::numbers::pi * 4 * t)}; });
    EXPECT_EQ(h.shakes, 1);
}

TEST(PointerShake, SlowShortOrFewIsNoShake) {
    SHand slow;
    slow.lead(5s, swing(400, 1.5));
    EXPECT_EQ(slow.shakes, 0) << "a sweep back and forth";
    SHand small;
    small.lead(5s, swing(40, 6));
    EXPECT_EQ(small.shakes, 0) << "a trembling hand";
    SHand few;
    few.lead(500ms, swing(300, 4));
    few.lead(3s, [&](double) { return std::pair{500.0, 400.0}; });
    EXPECT_EQ(few.shakes, 0) << "there, back and there again";
}

TEST(PointerShake, ALineDrawnOrADragIsNoShake) {
    SHand line;
    line.lead(2s, [](double t) { return std::pair{800 * t, 300 * t}; });
    EXPECT_EQ(line.shakes, 0);
    SHand drag;
    drag.lead(3s, swing(200, 4), false);
    EXPECT_EQ(drag.shakes, 0) << "a button is held, or the session is locked";
}

// What was seen before a press does not count after the release.
TEST(PointerShake, AHeldButtonForgets) {
    SHand h;
    h.lead(500ms, swing(200, 4));
    h.lead(20ms, swing(200, 4), false);
    h.lead(500ms, swing(200, 4));
    EXPECT_EQ(h.shakes, 0);
}

// Shaken on and on: told again only after kRest, so a held shake cannot fill the event budget.
TEST(PointerShake, TellsOncePerRest) {
    SHand h;
    h.lead(10s, swing(200, 5));
    EXPECT_GE(h.shakes, 3);
    EXPECT_LE(h.shakes, 1 + 10s / ps::kRest);
}

TEST(PointerShake, APlaceThatIsNoPlaceForgets) {
    SHand h;
    h.lead(2s, [](double t) {
        const double x = 500 + 200 * std::sin(2 * std::numbers::pi * 4 * t);
        return std::pair{std::fmod(t, 0.2) < 0.004 ? std::numeric_limits<double>::quiet_NaN() : x, 400.0};
    });
    EXPECT_EQ(h.shakes, 0);
}

TEST(PointerShake, TheEventAndTheFeature) {
    EXPECT_EQ(gf::gfc::pointerShakeJson(12, -7), R"({"v":"gfc/1","type":"pointer-shake","x":12,"y":-7})");
    const auto none = gf::gfc::features(true, true, true, true, true, true, true);
    EXPECT_EQ(std::ranges::count(none, gf::gfc::kFeaturePointerShake), 0);
    std::string payload = gf::gfc::capabilitiesJson(gf::gfc::features(false, true, false, false, false, false, false, false, false, false, false, false, false, false,
                                                                      false, false, false, false, false, false, false, false, false, false, false, false, false, false, true));
    EXPECT_EQ(payload, R"({"v":"gfc/1","type":"capabilities","features":["decorations","config","pointer-clicks","pointer-shake"]})");
}
