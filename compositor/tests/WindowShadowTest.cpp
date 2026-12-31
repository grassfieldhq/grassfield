// The window shadow the plugin draws (core/WindowShadow.hpp; ADR-0076; docs/design-system.md section 7; UI audit of 2026-12-12,
// O2): the key window's 0 24 60, the reduced 0 10 28 of a window that is not key, laid out as Hyprland lays out its own drop
// shadow (CHyprDropShadowDecoration::getRenderData at v0.56.2 and v0.57.2), and a 100 ms crossfade when the key window changes.
// Test names state the user-visible rule.

#include "core/ThemeTokens.hpp"
#include "core/WindowShadow.hpp"

#include <gtest/gtest.h>

#include <array>
#include <cmath>
#include <limits>

namespace {
    namespace shadow = gf::shadow;
    namespace tokens = gf::theme::tokens;
    using shadow::Box;

    constexpr std::array<float, 4> kScales{1.F, 1.25F, 1.5F, 2.F};

    bool whole(double v) {
        return std::abs(v - std::round(v)) < 1e-9;
    }

    bool inside(const Box& in, const Box& out) {
        return in.x >= out.x && in.y >= out.y && in.x + in.w <= out.x + out.w && in.y + in.h <= out.y + out.h;
    }
} // namespace

TEST(WindowShadow, TheKeyWindowCastsTheLargeShadowAndAnotherWindowTheReducedOne) {
    const auto key   = shadow::elevation(true);
    const auto other = shadow::elevation(false);
    EXPECT_EQ(key.blur, tokens::kWindowShadowActiveBlur);
    EXPECT_EQ(key.offsetY, tokens::kWindowShadowActiveOffsetY);
    EXPECT_EQ(other.blur, tokens::kWindowShadowInactiveBlur);
    EXPECT_EQ(other.offsetY, tokens::kWindowShadowInactiveOffsetY);
    // docs/design-system.md section 7: 0 24 60 and 0 10 28.
    EXPECT_EQ(key.blur, 60);
    EXPECT_EQ(key.offsetY, 24);
    EXPECT_EQ(other.blur, 28);
    EXPECT_EQ(other.offsetY, 10);
}

TEST(WindowShadow, TheShadowIsLaidOutAsHyprlandLaysOutItsDropShadow) {
    // A frame at 100, 200 of 800 x 600 at scale 1: grown by the falloff's reach outside it (68 of the 84 it runs over, for a blur of
    // 60) on every side, moved down by the drop.
    const Box  frame{.x = 100, .y = 200, .w = 800, .h = 600};
    const auto key = shadow::draw(frame, shadow::elevation(true), 23.1, 1.F);
    ASSERT_TRUE(key.valid);
    EXPECT_DOUBLE_EQ(key.box.x, 32);
    EXPECT_DOUBLE_EQ(key.box.y, 156);
    EXPECT_DOUBLE_EQ(key.box.w, 936);
    EXPECT_DOUBLE_EQ(key.box.h, 736);
    EXPECT_EQ(key.rangePx, 84);
    EXPECT_EQ(key.roundPx, 23);
    const auto other = shadow::draw(frame, shadow::elevation(false), 23.1, 1.F);
    ASSERT_TRUE(other.valid);
    EXPECT_DOUBLE_EQ(other.box.x, 68);
    EXPECT_DOUBLE_EQ(other.box.y, 178);
    EXPECT_DOUBLE_EQ(other.box.w, 864);
    EXPECT_DOUBLE_EQ(other.box.h, 664);
    EXPECT_EQ(other.rangePx, 39);
    // At 1.25 the falloff is the logical value times the scale on the nearest pixel, the corner truncated as Hyprland passes it.
    const auto scaled = shadow::draw(frame, shadow::elevation(false), 23.1, 1.25F);
    EXPECT_EQ(scaled.rangePx, 49);
    EXPECT_EQ(scaled.roundPx, 28);
}

// Audit of 2026-12-24, D3: a flat grey band under every window, then a steep fall.
TEST(WindowShadow, TheEdgeIsSoftAsABlurredShadowAndHasNoFlatBandUnderTheWindow) {
    for (const bool active : {true, false}) {
        const auto   e     = shadow::elevation(active);
        const double sigma = e.blur / 2.0;
        // From the window's bottom edge (offsetY inside the shadow's box) to where the shadow ends.
        double    before = 1.0;
        const int steps  = static_cast<int>((e.blur * 1.2 + e.offsetY) / 0.5); // half a pixel each
        for (int i = 0; i <= steps; ++i) {
            const double d     = -e.offsetY + 0.5 * i;
            const double drawn = shadow::profile(d, e.blur);
            EXPECT_NEAR(drawn, 0.5 * std::erfc(d / (sigma * std::sqrt(2.0))), 0.05) << "at " << d << (active ? " key" : " other");
            EXPECT_LE(drawn, before);
            before = drawn;
        }
        // It already fades right under the window: the band loses a third of its darkness over the drop.
        EXPECT_LT(shadow::profile(0, e.blur), 0.75 * shadow::profile(-e.offsetY, e.blur));
        EXPECT_DOUBLE_EQ(shadow::profile(2 * e.blur, e.blur), 0);
    }
}

TEST(WindowShadow, ASmallWindowKeepsAFalloffThatFits) {
    const auto d = shadow::draw(Box{.x = 0, .y = 0, .w = 20, .h = 10}, shadow::elevation(true), 5, 1.F);
    ASSERT_TRUE(d.valid);
    EXPECT_LE(d.rangePx * 2, d.box.h);
}

TEST(WindowShadow, TheReducedShadowReachesLessFarThanTheKeyWindowsOnEverySide) {
    for (const float scale : kScales) {
        for (int i = 0; i < 16; ++i) {
            const Box  frame{.x = 37.3 + (i * 13.7), .y = 41.1 + (i * 7.9), .w = 640.0 + i, .h = 420.0 + (2.0 * i)};
            const auto key   = shadow::draw(frame, shadow::elevation(true), 23.1, scale);
            const auto other = shadow::draw(frame, shadow::elevation(false), 23.1, scale);
            ASSERT_TRUE(key.valid && other.valid);
            EXPECT_TRUE(inside(other.box, key.box)) << "scale " << scale << " frame " << i;
            EXPECT_LT(other.rangePx, key.rangePx);
        }
    }
}

TEST(WindowShadow, TheShadowLiesOnWholeDevicePixelsAtEveryScale) {
    // hyprutils' CBox::round, as Hyprland rounds its decorations (rim::snap): the edges on whole device pixels wherever the window
    // is (ADR-0073: one device pixel grid).
    for (const float scale : kScales) {
        for (int i = 0; i < 16; ++i) {
            const Box frame{.x = 10.0 + (i * 0.37), .y = 20.0 + (i * 0.61), .w = 500.0 + (i * 0.29), .h = 300.0 + (i * 0.43)};
            for (const bool active : {true, false}) {
                const auto d = shadow::draw(frame, shadow::elevation(active), 22.1, scale);
                ASSERT_TRUE(d.valid);
                EXPECT_TRUE(whole(d.box.x) && whole(d.box.y) && whole(d.box.w) && whole(d.box.h)) << "scale " << scale << " frame " << i;
            }
        }
    }
}

TEST(WindowShadow, TheCornerIsHyprlandsForTheWindowsRoundingAndBorder) {
    // Hyprland 0.56.2's window radius: decoration.rounding 17 x rounding_power 2.6 / 2 = 22.1 (core/WindowRim.hpp).
    EXPECT_DOUBLE_EQ(shadow::cornerRadius(22.1, 0, 2.6), 22.1);
    // At a power of 2 or more the border adds its whole width.
    EXPECT_DOUBLE_EQ(shadow::cornerRadius(22.1, 1, 2.6), 23.1);
    // Under a power of 2 the border's diagonal is taken back.
    EXPECT_NEAR(shadow::cornerRadius(22.1, 1, 1.0), 23.1 - (std::sqrt(2.0) - 1.0), 1e-12);
    // A square window casts a square shadow.
    EXPECT_DOUBLE_EQ(shadow::cornerRadius(0, 1, 2.6), 0);
}

TEST(WindowShadow, AChangeOfKeyWindowIsAHundredMillisecondCrossfade) {
    // motion.reducedMax: a fade, its own Reduce Motion form (docs/design-system.md section 8).
    EXPECT_DOUBLE_EQ(shadow::kFadeMs, static_cast<double>(tokens::kMotionReducedMax));
    EXPECT_LE(shadow::kFadeMs, 100.0);
    const auto rest = shadow::Fade::at(1);
    EXPECT_DOUBLE_EQ(rest.weight(0), 1);
    EXPECT_FALSE(rest.running(0));
    // The window loses the key at 1000 ms.
    const auto out = rest.retarget(0, 1000);
    EXPECT_DOUBLE_EQ(out.weight(1000), 1);
    EXPECT_TRUE(out.running(1000));
    EXPECT_DOUBLE_EQ(out.weight(1050), 0.5);
    EXPECT_DOUBLE_EQ(out.weight(1100), 0);
    EXPECT_FALSE(out.running(1100));
    EXPECT_DOUBLE_EQ(out.weight(5000), 0);
}

TEST(WindowShadow, AChangeDuringACrossfadeStartsFromTheWeightsOnScreen) {
    const auto out = shadow::Fade::at(1).retarget(0, 1000);
    // Back to key halfway: from 0.5, over the half of the way left.
    const auto back = out.retarget(1, 1050);
    EXPECT_DOUBLE_EQ(back.weight(1050), 0.5);
    EXPECT_DOUBLE_EQ(back.weight(1075), 0.75);
    EXPECT_DOUBLE_EQ(back.weight(1100), 1);
    EXPECT_FALSE(back.running(1100));
    // The same target again changes nothing (the fade goes on).
    const auto same = back.retarget(1, 1060);
    EXPECT_DOUBLE_EQ(same.startMs, back.startMs);
    EXPECT_DOUBLE_EQ(same.weight(1075), 0.75);
}

TEST(WindowShadow, TheDecorationReportsAndDamagesWhereEitherShadowReaches) {
    const auto e = shadow::extents();
    EXPECT_DOUBLE_EQ(e.left, 70);
    EXPECT_DOUBLE_EQ(e.right, 70);
    EXPECT_DOUBLE_EQ(e.top, 46);
    EXPECT_DOUBLE_EQ(e.bottom, 94);
    const Box frame{.x = 300, .y = 150, .w = 640, .h = 480};
    const Box damage = shadow::damageBox(frame);
    for (const bool active : {true, false}) {
        const auto d = shadow::draw(frame, shadow::elevation(active), 23.1, 1.F);
        EXPECT_TRUE(inside(d.box, damage)) << (active ? "key" : "other");
    }
}

// Hyprland repaints a window that moves from its surface and the declared extents: they reach the top of the shadow over the titlebar.
TEST(WindowShadow, TheDeclaredExtentsHoldTheShadowAboveTheTitlebar) {
    constexpr double kBar = 32;
    const Box        surface{.x = 200, .y = 180, .w = 300, .h = 220};
    const Box        frame{.x = surface.x, .y = surface.y - kBar, .w = surface.w, .h = surface.h + kBar};
    const auto       e = shadow::surfaceExtents(kBar);
    const Box        declared{.x = surface.x - e.left, .y = surface.y - e.top, .w = surface.w + e.left + e.right, .h = surface.h + e.top + e.bottom};
    EXPECT_TRUE(inside(shadow::damageBox(frame), declared));
    // A window without a titlebar: at least its own shadow.
    EXPECT_TRUE(inside(shadow::damageBox(surface), declared));
    EXPECT_DOUBLE_EQ(shadow::surfaceExtents(-1).top, shadow::extents().top);
}

TEST(WindowShadow, NoShadowWhereHyprlandDrawsNoEdgeOrTheWindowsOwnRulesAskNone) {
    EXPECT_TRUE(shadow::draws({}));
    EXPECT_FALSE(shadow::draws({.enabled = false}));
    EXPECT_FALSE(shadow::draws({.mapped = false}));
    EXPECT_FALSE(shadow::draws({.edged = false}));
    EXPECT_FALSE(shadow::draws({.ownNoShadow = true}));
    EXPECT_FALSE(shadow::draws({.fullscreen = true}));
}

TEST(WindowShadow, ABrokenFrameDrawsNothing) {
    const double nan = std::numeric_limits<double>::quiet_NaN();
    EXPECT_FALSE(shadow::draw(Box{.x = nan, .y = 0, .w = 10, .h = 10}, shadow::elevation(true), 0, 1.F).valid);
    EXPECT_FALSE(shadow::draw(Box{.x = 0, .y = 0, .w = 10, .h = 10}, shadow::elevation(true), 0, 0.F).valid);
    // A window of no size still casts its spread (Hyprland draws a box of at least one pixel).
    EXPECT_TRUE(shadow::draw(Box{.x = 0, .y = 0, .w = 0, .h = 0}, shadow::elevation(false), 0, 1.F).valid);
}
