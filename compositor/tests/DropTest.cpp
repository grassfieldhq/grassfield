// The drop (ADR-0126; cahier des charges R-4.3.1): the shapes of core/Drop.hpp from the Dock tile to the window and back.

#include "core/Drop.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
#include <string>

using namespace gf::drop;

namespace {
    constexpr double RADIUS = 16;
    constexpr Box    WINDOW{330, 90, 760, 520};

    struct Place {
        const char* name;
        Box         tile;
        Box         window;
    };
    // The Dock at the bottom, on the left and on the right, a small window, a wide one, one that covers its tile, one smaller than it, and
    // a tile under the window's corner.
    constexpr std::array<Place, 8> PLACES{{{"bottom", {620, 706, 48, 48}, WINDOW},
                                           {"left", {8, 300, 48, 48}, WINDOW},
                                           {"right", {1310, 500, 48, 48}, WINDOW},
                                           {"small", {900, 706, 48, 48}, {200, 200, 240, 120}},
                                           {"filled", {620, 706, 48, 48}, {0, 24, 1366, 670}},
                                           {"over its tile", {620, 706, 48, 48}, {300, 300, 760, 460}},
                                           {"tiny", {620, 706, 64, 64}, {400, 300, 20, 12}},
                                           {"corner", {1040, 706, 48, 48}, WINDOW}}};
    constexpr int                  STEPS = 700; // half a millisecond apart on the way out

    double right(const Box& b) {
        return b.x + b.w;
    }
    double bottom(const Box& b) {
        return b.y + b.h;
    }
    bool holds(const Box& all, const Box& b, double slack = 0.001) {
        return b.x >= all.x - slack && b.y >= all.y - slack && right(b) <= right(all) + slack && bottom(b) <= bottom(all) + slack;
    }
    Box round(const Point& c, double r) {
        return Box{c.x - r, c.y - r, 2 * r, 2 * r};
    }
} // namespace

TEST(Drop, StartsBehindTheIconAndEndsAsTheWindowAlone) {
    for (const auto& p : PLACES) {
        const auto start = shapeAt(p.window, RADIUS, p.tile, 0);
        EXPECT_TRUE(holds(p.tile, start.window.box)) << p.name;
        EXPECT_FLOAT_EQ(start.picture, 0.F) << p.name << ": the window's picture is not in the drop yet";
        EXPECT_FLOAT_EQ(start.outside, 0.F) << p.name;
        const auto end = shapeAt(p.window, RADIUS, p.tile, 1);
        EXPECT_EQ(end.window, (Body{p.window, std::min(RADIUS, std::min(p.window.w, p.window.h) / 2)})) << p.name;
        EXPECT_FLOAT_EQ(end.picture, 1.F) << p.name;
        EXPECT_FLOAT_EQ(end.outside, 1.F) << p.name;
        EXPECT_FLOAT_EQ(end.mist, 0.F) << p.name;
        EXPECT_EQ(end.neckCount, 0U) << p.name;
    }
}

TEST(Drop, SettlesIntoTheWindowWithoutAJump) {
    for (const auto& p : PLACES) {
        const auto s = shapeAt(p.window, RADIUS, p.tile, 0.9999);
        EXPECT_NEAR(s.window.box.x, p.window.x, 0.5) << p.name;
        EXPECT_NEAR(s.window.box.y, p.window.y, 0.5) << p.name;
        EXPECT_NEAR(s.window.box.w, p.window.w, 0.5) << p.name;
        EXPECT_NEAR(s.window.box.h, p.window.h, 0.5) << p.name;
        EXPECT_NEAR(s.margin, 0, 0.05) << p.name;
        EXPECT_NEAR(s.mist, 0, 0.01) << p.name;
        EXPECT_NEAR(s.outside, 1, 0.01) << p.name;
        EXPECT_FALSE(s.tile.box.w > 0) << p.name << ": the icon is let go before the end";
        EXPECT_EQ(s.neckCount, 0U) << p.name;
    }
}

TEST(Drop, MovesSmoothly) {
    for (const auto& p : PLACES) {
        auto         last = shapeAt(p.window, RADIUS, p.tile, 0);
        const double far  = std::hypot(p.window.x + (p.window.w / 2) - p.tile.x, p.window.y + (p.window.h / 2) - p.tile.y);
        const double most = std::max({far, p.window.w, p.window.h}) * 0.012 + 0.5; // half a millisecond of the fastest part
        for (int i = 1; i <= STEPS; ++i) {
            const auto s = shapeAt(p.window, RADIUS, p.tile, static_cast<double>(i) / STEPS);
            ASSERT_LT(std::abs(s.window.box.x - last.window.box.x), most) << p.name << " " << i;
            ASSERT_LT(std::abs(s.window.box.y - last.window.box.y), most) << p.name << " " << i;
            ASSERT_LT(std::abs(right(s.window.box) - right(last.window.box)), most) << p.name << " " << i;
            ASSERT_LT(std::abs(bottom(s.window.box) - bottom(last.window.box)), most) << p.name << " " << i;
            ASSERT_LT(std::abs(s.window.radius - last.window.radius), 4) << p.name << " " << i;
            ASSERT_LT(std::abs(s.picture - last.picture), 0.02F) << p.name << " " << i;
            last = s;
        }
    }
}

TEST(Drop, PassesTheWindowByLittle) {
    // R-7.2: past its size by 3 % at most, and never more than what pathBounds repaints.
    for (const auto& p : PLACES) {
        for (int i = 0; i <= STEPS; ++i) {
            const auto s = shapeAt(p.window, RADIUS, p.tile, static_cast<double>(i) / STEPS);
            ASSERT_LE(s.window.box.w, std::max(p.window.w, p.tile.w) * 1.03) << p.name << " " << i;
            ASSERT_LE(s.window.box.h, std::max(p.window.h, p.tile.h) * 1.03) << p.name << " " << i;
        }
    }
}

TEST(Drop, KeepsEveryPartInItsBounds) {
    for (const auto& p : PLACES) {
        const Box path = pathBounds(p.window, p.tile);
        for (int i = 0; i <= STEPS; ++i) {
            const auto s = shapeAt(p.window, RADIUS, p.tile, static_cast<double>(i) / STEPS);
            ASSERT_TRUE(holds(path, s.bounds)) << p.name << " " << i;
            ASSERT_TRUE(holds(s.bounds, s.window.box)) << p.name << " " << i;
            if (s.tile.box.w > 0) {
                ASSERT_TRUE(holds(s.bounds, s.tile.box)) << p.name << " " << i;
            }
            for (std::size_t n = 0; n < s.neckCount; ++n) {
                const auto& neck = s.necks.at(n);
                ASSERT_TRUE(holds(s.bounds, round(neck.a, neck.ra))) << p.name << " " << i;
                ASSERT_TRUE(holds(s.bounds, round(neck.b, neck.rb))) << p.name << " " << i;
                ASSERT_GE(neck.ra, 0) << p.name << " " << i;
                ASSERT_GE(neck.rb, 0) << p.name << " " << i;
            }
            ASSERT_LE(s.window.radius, (std::min(s.window.box.w, s.window.box.h) / 2) + 0.001) << p.name << " " << i;
        }
    }
}

TEST(Drop, HoldsTheIconThenLetsGoOnce) {
    // One neck first, its two ends once it has broken, none at the end; never back to one.
    bool held = false, broke = false, gone = false;
    for (int i = 1; i < STEPS; ++i) {
        const auto s = shapeAt(WINDOW, RADIUS, PLACES[0].tile, static_cast<double>(i) / STEPS);
        held         = held || s.neckCount == 1;
        broke        = broke || s.neckCount == 2;
        if (broke) {
            ASSERT_NE(s.neckCount, 1U) << i;
        }
        gone = gone || (broke && s.neckCount == 0);
        if (gone) {
            ASSERT_EQ(s.neckCount, 0U) << i;
        }
        if (s.neckCount == 1) {
            const auto& n = s.necks[0];
            EXPECT_GT(((n.ra + n.rb) / 2) - n.pinch, 0) << "a neck that is whole is whole in its middle, " << i;
        }
    }
    EXPECT_TRUE(held);
    EXPECT_TRUE(broke);
    EXPECT_TRUE(gone);
}

TEST(Drop, KeepsTheFootOfItsNeckWithinTheWindowsSides) {
    // A tile under the window's corner: the foot stands far enough from the side for the melt not to swell it. The side stays straight.
    std::size_t looked = 0, corners = 0;
    for (const auto& place : PLACES) {
        const Point c{place.tile.x + (place.tile.w / 2), place.tile.y + (place.tile.h / 2)};
        for (int i = 1; i < STEPS; ++i) {
            const auto s = shapeAt(place.window, RADIUS, place.tile, static_cast<double>(i) / STEPS);
            if (s.neckCount == 0)
                continue;
            const Point  foot  = s.neckCount == 1 ? s.necks[0].b : s.necks[1].a;
            const double r     = s.neckCount == 1 ? s.necks[0].rb : s.necks[1].ra;
            const double reach = r + kMelt;
            const Box&   box   = s.window.box;
            const double x = std::max(box.x - c.x, c.x - right(box)), y = std::max(box.y - c.y, c.y - bottom(box));
            if (x <= 0 && y > 2 * r && box.w > 2 * reach) { // above or below the tile
                ++looked;
                ASSERT_GE(foot.x - reach, box.x - s.margin - 0.001) << place.name << " " << i;
                ASSERT_LE(foot.x + reach, right(box) + s.margin + 0.001) << place.name << " " << i;
            }
            if (x > 0 && y > 4 * x && y > 2 * r && box.w > 2 * reach) { // past its corner, and mostly above or below it
                ++corners;
                ASSERT_GE(foot.x - r, box.x) << place.name << " " << i;
                ASSERT_LE(foot.x + r, right(box)) << place.name << " " << i;
            }
            if (y <= 0 && x > 2 * r && box.h > 2 * reach) { // beside it
                ++looked;
                ASSERT_GE(foot.y - reach, box.y - s.margin - 0.001) << place.name << " " << i;
                ASSERT_LE(foot.y + reach, bottom(box) + s.margin + 0.001) << place.name << " " << i;
            }
        }
    }
    EXPECT_GT(looked, 300U);
    EXPECT_GT(corners, 20U);
}

TEST(Drop, HasNoNeckOnceTheDropCoversItsTile) {
    // A window low on the display ends over its tile: the neck is gone as soon as there is nothing between the two to join.
    const Box   window{300, 380, 760, 388};
    const auto& tile = PLACES[0].tile;
    bool        covered = false;
    for (int i = 0; i <= STEPS; ++i) {
        const auto  s = shapeAt(window, RADIUS, tile, static_cast<double>(i) / STEPS);
        const Point c{tile.x + (tile.w / 2), tile.y + (tile.h / 2)};
        if (holds(s.window.box, round(c, 36)) && s.window.box.w > 200) {
            covered = true;
            ASSERT_EQ(s.neckCount, 0U) << i;
        }
    }
    EXPECT_TRUE(covered);
}

// The window's own shadow comes back while the Mist leaves: cut at the drop's bounds, it showed as a rectangle.
TEST(Drop, HoldsTheShadowOfTheWindowAsSoonAsItShows) {
    for (const auto& p : PLACES) {
        const Box whole{p.window.x - 60, p.window.y - 40, p.window.w + 120, p.window.h + 130};
        const Box path = pathBounds(p.window, p.tile, whole);
        for (int i = 0; i <= STEPS; ++i) {
            const double place = static_cast<double>(i) / STEPS;
            const auto   s = shapeAt(p.window, RADIUS, p.tile, place, true, whole), alone = shapeAt(p.window, RADIUS, p.tile, place);
            ASSERT_EQ(s.window, alone.window) << p.name << " " << i;
            ASSERT_TRUE(holds(path, s.bounds)) << p.name << " " << i;
            ASSERT_TRUE(holds(s.bounds, alone.bounds)) << p.name << " " << i;
            if (s.outside > 0) {
                const double k = pictureBox(p.window, s.window).w / p.window.w;
                ASSERT_TRUE(holds(s.bounds, Box{s.window.box.x - (59 * k), s.window.box.y, s.window.box.w + (118 * k), s.window.box.h + (88 * k)})) << p.name << " " << i;
            } else {
                ASSERT_EQ(s.bounds, alone.bounds) << p.name << " " << i << ": nothing more to draw before";
            }
        }
        EXPECT_TRUE(holds(shapeAt(p.window, RADIUS, p.tile, 1, true, whole).bounds, whole)) << p.name;
    }
}

TEST(Drop, GoesTheSameWayWithoutItsNeck) {
    for (const auto& p : PLACES) {
        for (int i = 0; i <= 100; ++i) {
            const auto with = shapeAt(p.window, RADIUS, p.tile, i / 100.0), without = shapeAt(p.window, RADIUS, p.tile, i / 100.0, false);
            ASSERT_EQ(without.neckCount, 0U) << p.name << " " << i;
            ASSERT_EQ(without.window, with.window) << p.name << " " << i;
            ASSERT_EQ(without.picture, with.picture) << p.name << " " << i;
            ASSERT_TRUE(holds(with.bounds, without.bounds)) << p.name << " " << i;
        }
    }
}

TEST(Drop, TakesItsTwoSwitchesAndNothingElse) {
    const Style usual;
    EXPECT_TRUE(usual.neck);
    EXPECT_FALSE(usual.plain);
    const auto low = styleWith(usual, kConfigNeck, "false");
    ASSERT_TRUE(low.has_value());
    EXPECT_EQ(low.value_or(usual), (Style{.neck = false, .plain = false}));
    EXPECT_EQ(styleWith(low.value_or(usual), kConfigPlain, "true").value_or(usual), (Style{.neck = false, .plain = true}));
    EXPECT_EQ(styleWith(low.value_or(usual), kConfigNeck, "true").value_or(Style{.neck = false}), usual);
    for (const auto* const value : {"", "1", "True", "true ", "yes"})
        EXPECT_FALSE(styleWith(usual, kConfigNeck, value).has_value()) << value;
    EXPECT_FALSE(styleWith(usual, "dropneck", "true").has_value());
    EXPECT_FALSE(styleWith(usual, "", "true").has_value());
}

TEST(Drop, TakesPlacesAndTimesOutOfRange) {
    const auto& t = PLACES[0].tile;
    EXPECT_EQ(shapeAt(WINDOW, RADIUS, t, -3).window, shapeAt(WINDOW, RADIUS, t, 0).window);
    EXPECT_EQ(shapeAt(WINDOW, RADIUS, t, 7).window, (Body{WINDOW, RADIUS}));
    constexpr double NAN_ = std::numeric_limits<double>::quiet_NaN();
    EXPECT_EQ(shapeAt(WINDOW, RADIUS, t, NAN_).window, (Body{WINDOW, RADIUS})) << "what is unknown is the window, never a lost one";
    EXPECT_EQ(placeAt(Way::Out, -5), 0);
    EXPECT_EQ(placeAt(Way::Out, 1e9), 1);
    EXPECT_EQ(placeAt(Way::Out, NAN_), 1);
    EXPECT_EQ(placeAt(Way::In, -5), 1);
    EXPECT_NEAR(placeAt(Way::In, 1e9), 0, 1e-9);
    EXPECT_EQ(placeAt(Way::In, NAN_), 0);
}

TEST(Drop, GoesOneWayAndNeverBack) {
    double out = -1, in = 2;
    for (int i = 0; i <= STEPS; ++i) {
        const double o = placeAt(Way::Out, durationMs(Way::Out) * i / STEPS), n = placeAt(Way::In, durationMs(Way::In) * i / STEPS);
        ASSERT_GE(o, out) << i;
        ASSERT_LE(n, in) << i;
        out = o;
        in  = n;
    }
}

TEST(Drop, ContinuesFromWhereItWasTakenBack) {
    for (const auto way : {Way::Out, Way::In}) {
        for (int i = 0; i <= 100; ++i) {
            const double place = i / 100.0;
            ASSERT_NEAR(placeAt(way, elapsedFor(way, place)), place, 1e-4) << i;
        }
    }
    EXPECT_NEAR(placeAt(Way::Out, elapsedFor(Way::Out, 4)), 1, 1e-9);
    EXPECT_NEAR(placeAt(Way::In, elapsedFor(Way::In, -4)), 0, 1e-3);
}

TEST(Drop, IsNoLongerThanTheRuleSays) {
    // docs/release/goutte-plan.md section 6: 350 ms at most.
    EXPECT_LE(durationMs(Way::Out), 350);
    EXPECT_LE(durationMs(Way::In), 350);
}

TEST(Drop, NeverBendsThePicture) {
    for (const auto& p : PLACES) {
        for (int i = 0; i <= 50; ++i) {
            const auto s = shapeAt(p.window, RADIUS, p.tile, i / 50.0);
            const auto b = pictureBox(p.window, s.window);
            ASSERT_NEAR(b.w / b.h, p.window.w / p.window.h, 1e-6) << p.name << " " << i;
            ASSERT_TRUE(holds(b, s.window.box)) << p.name << " " << i << ": no hole at the drop's edge";
            ASSERT_NEAR(b.y, s.window.box.y, 1e-9) << p.name << " " << i << ": its top is the window's top";
        }
    }
    EXPECT_EQ(pictureBox(Box{}, Body{WINDOW, 0}), WINDOW);
}

TEST(Drop, ReadsWhereTheWindowsGoWhenTheyClose) {
    const auto homes = parseHomes("0x55d0c1a2b3c0 620 706 48 48;0x1 -1366 300 56 56");
    ASSERT_EQ(homes.size(), 2U);
    EXPECT_EQ(homes[0], (Home{.address = 0x55d0c1a2b3c0, .tile = {620, 706, 48, 48}}));
    EXPECT_EQ(homes[1], (Home{.address = 1, .tile = {-1366, 300, 56, 56}})) << "a display on the left of the first";
    EXPECT_TRUE(parseHomes("").empty());
    // What is wrong is left out, and the rest is kept.
    for (const auto* const wrong : {"0x2", "0x2 1 2 3", "0x2 1 2 3 4 5", "0x2 1 2 3 4 ", "0x2  1 2 3 4", "0x2 a 2 3 4", "0x2 1 2 0 4", "0x2 1 2 3 -4", "0x2 1.5 2 3 4",
                                    "0x2 99999999999 2 3 4", "zz 1 2 3 4", " 1 2 3 4", ""}) {
        const auto left = parseHomes(std::string{wrong} + ";0x3 1 2 3 4");
        ASSERT_EQ(left.size(), 1U) << wrong;
        EXPECT_EQ(left[0].address, 3U) << wrong;
    }
    std::string many;
    for (std::size_t i = 1; i <= kMaxHomes + 20; ++i)
        many += "0x" + std::to_string(i) + " 1 2 3 4;";
    EXPECT_EQ(parseHomes(many).size(), kMaxHomes);
}

TEST(Drop, EndsAfterTwoLateFramesInARow) {
    LateFrames f;
    EXPECT_FALSE(f.late(16));
    EXPECT_FALSE(f.late(kLateMs + 40)) << "one late frame: an app that starts";
    EXPECT_FALSE(f.late(16));
    EXPECT_FALSE(f.late(kLateMs));
    EXPECT_TRUE(f.late(kLateMs));
}
