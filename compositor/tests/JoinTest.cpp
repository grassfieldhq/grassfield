#include "core/Join.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <cmath>
#include <format>
#include <string>
#include <vector>

// Windows joined by bringing them together (docs/specs/tiling.md TL43; owner decision Q-190).

namespace gf::tiling {

    namespace {
        const Area kArea{.box = {0, 40, 1600, 860}, .margin = 8, .grid = {}};
        const Rect kStill{400, 200, 500, 400};

        JoinWindow window(uint64_t id, Rect frame, uint64_t group = 0, Constraints limits = {}) {
            return JoinWindow{.id = id, .frame = frame, .limits = limits, .group = group, .still = true};
        }
        std::optional<Join> at(const Rect& moved, std::vector<JoinWindow> windows, Constraints limits = {}, const Area& area = kArea) {
            return joinAt(moved, limits, windows, area);
        }
        Rect placeOf(const std::vector<JoinPlace>& places, uint64_t id) {
            const auto it = std::ranges::find(places, id, &JoinPlace::id);
            return it == places.end() ? Rect{} : it->frame;
        }
        bool inside(const Rect& r, const Rect& box) {
            return r.x >= box.x - 0.5 && r.y >= box.y - 0.5 && r.x + r.w <= box.x + box.w + 0.5 && r.y + r.h <= box.y + box.h + 0.5;
        }
    } // namespace

    TEST(Join, EachSideWithTheOtherOnesLength) {
        const auto right = at({915, 260, 300, 250}, {window(1, kStill)});
        if (!right)
            FAIL() << "right: nothing";
        EXPECT_EQ(right->side, JoinSide::Right);
        EXPECT_EQ(right->mate, 1U);
        EXPECT_TRUE(right->holds);
        EXPECT_DOUBLE_EQ(right->gap, 15);
        EXPECT_EQ(right->places.at(0), (JoinPlace{0, {908, 200, 300, 400}}));
        EXPECT_EQ(right->places.at(1), (JoinPlace{1, kStill}));
        const auto left = at({80, 260, 300, 250}, {window(1, kStill)});
        if (!left)
            FAIL() << "left: nothing";
        EXPECT_EQ(left->side, JoinSide::Left);
        EXPECT_EQ(left->places.at(0).frame, (Rect{92, 200, 300, 400}));
        const auto below = at({420, 612, 300, 200}, {window(1, kStill)});
        if (!below)
            FAIL() << "below: nothing";
        EXPECT_EQ(below->side, JoinSide::Bottom);
        EXPECT_EQ(below->places.at(0).frame, (Rect{400, 608, 500, 200}));
        const auto above = at({420, 60, 300, 130}, {window(1, kStill)});
        if (!above)
            FAIL() << "above: nothing";
        EXPECT_EQ(above->side, JoinSide::Top);
    }

    TEST(Join, OnlyWhenTheMistHoldsBoth) {
        EXPECT_FALSE(at({900 + kJoinReach, 260, 300, 250}, {window(1, kStill)}));
        const auto reaching = at({900 + kJoinHold, 260, 300, 250}, {window(1, kStill)});
        if (!reaching)
            FAIL() << "reaching: nothing";
        EXPECT_FALSE(reaching->holds);
        const auto held = at({900 + kJoinHold - 1, 260, 300, 250}, {window(1, kStill)});
        if (!held)
            FAIL() << "held: nothing";
        EXPECT_TRUE(held->holds);
        // Laid over it: stacked, not joined.
        EXPECT_FALSE(at({880, 260, 300, 250}, {window(1, kStill)}));
        // Beside it by a corner only.
        EXPECT_FALSE(at({910, 580, 300, 250}, {window(1, kStill)}));
    }

    TEST(Join, NotWithASideThatIsHidden) {
        const auto cover = window(2, {700, 100, 260, 600});
        EXPECT_FALSE(at({910, 260, 300, 250}, {JoinWindow{.id = 2, .frame = cover.frame, .limits = {}, .group = 0, .still = false}, window(1, kStill)}));
        // The one in front is behind: it hides nothing.
        EXPECT_TRUE(at({910, 260, 300, 250}, {window(1, kStill), JoinWindow{.id = 2, .frame = cover.frame, .limits = {}, .group = 0, .still = false}}));
        // Nor with one that is no window to join.
        EXPECT_FALSE(at({910, 260, 300, 250}, {JoinWindow{.id = 1, .frame = kStill, .limits = {}, .group = 0, .still = false}}));
    }

    TEST(Join, TheNearestSideWins) {
        const auto join = at({915, 260, 200, 250}, {window(1, kStill), window(2, {1125, 200, 300, 400})});
        if (!join)
            FAIL() << "join: nothing";
        EXPECT_EQ(join->mate, 2U);
        EXPECT_EQ(join->side, JoinSide::Left);
    }

    TEST(Join, KeepsBothInTheWorkArea) {
        // No room on the right: the pair moves left, as one.
        const auto moved = at({1412, 260, 300, 250}, {window(1, {900, 200, 500, 400})});
        if (!moved)
            FAIL() << "moved: nothing";
        EXPECT_EQ(moved->places.at(0).frame, (Rect{1292, 200, 300, 400}));
        EXPECT_EQ(moved->places.at(1).frame, (Rect{784, 200, 500, 400}));
        // Two that are too wide together share the width.
        const auto wide = at({1010, 260, 1000, 250}, {window(1, {0, 200, 1000, 400})});
        if (!wide)
            FAIL() << "wide: nothing";
        for (const auto& p : wide->places)
            EXPECT_TRUE(inside(p.frame, kArea.box));
        EXPECT_NEAR(wide->places.at(0).frame.w, 788, 1);
        EXPECT_NEAR(wide->places.at(0).frame.x - (wide->places.at(1).frame.x + wide->places.at(1).frame.w), 8, 0.01);
        // Not when one of them cannot be made that small.
        EXPECT_FALSE(at({1010, 260, 1000, 250}, {window(1, {0, 200, 1000, 400}, 0, {.minW = 900})}, {.minW = 900}));
    }

    TEST(Join, TheLimitsOfEachAreKept) {
        // The one that comes is taller at its least: both take that height.
        const auto taller = at({910, 260, 300, 500}, {window(1, kStill)}, {.minH = 468, .band = 32});
        if (!taller)
            FAIL() << "taller: nothing";
        EXPECT_DOUBLE_EQ(taller->places.at(0).frame.h, 500);
        EXPECT_DOUBLE_EQ(taller->places.at(1).frame.h, 500);
        // It cannot grow: no common side.
        EXPECT_FALSE(at({910, 260, 300, 250}, {window(1, kStill)}, {.maxH = 250}));
        EXPECT_FALSE(at({910, 260, 300, 500}, {window(1, kStill, 0, {.maxH = 400})}, {.minH = 500}));
    }

    TEST(Join, AThirdJoinsTheGroup) {
        const std::vector<JoinWindow> pair{window(1, {100, 200, 400, 400}, 7), window(2, {508, 200, 400, 400}, 7)};
        const auto third = at({920, 260, 300, 250}, pair);
        if (!third)
            FAIL() << "third: nothing";
        EXPECT_EQ(third->mate, 2U);
        ASSERT_EQ(third->places.size(), 3U);
        EXPECT_EQ(placeOf(third->places, 0), (Rect{916, 200, 300, 400}));
        EXPECT_EQ(placeOf(third->places, 1), pair[0].frame);
        // Wider than what is left: it takes what is left, and the group moves when it must.
        const auto wide = at({920, 260, 900, 250}, pair);
        if (!wide)
            FAIL() << "wide: nothing";
        EXPECT_DOUBLE_EQ(placeOf(wide->places, 0).w, 1584 - 808 - 8);
        for (const auto& p : wide->places)
            EXPECT_TRUE(inside(p.frame, kArea.box));
        // Nothing comes between two that are joined.
        const auto below = at({110, 612, 380, 200}, pair);
        if (!below)
            FAIL() << "below: nothing";
        EXPECT_EQ(below->places.at(0).frame, (Rect{100, 608, 400, 200}));
        const auto taken = at({110, 612, 380, 200}, {pair[0], pair[1], window(3, {100, 608, 400, 200}, 7)});
        EXPECT_FALSE(taken && taken->mate == 1U);
    }

    TEST(Join, OnTheOutputsGrid) {
        const Area area{.box = {0, 40, 1536, 824}, .margin = 8, .grid = {.originX = 0, .originY = 0, .step = 4}};
        const auto join = at({915.4, 260.2, 301.7, 250.3}, {window(1, {401.3, 199.6, 500.2, 401.1})}, {}, area);
        if (!join)
            FAIL() << "join: nothing";
        for (const auto& p : join->places) {
            for (const double v : {p.frame.x, p.frame.y, p.frame.w, p.frame.h})
                EXPECT_DOUBLE_EQ(std::fmod(v, 4), 0) << v;
        }
    }

    TEST(Join, TheBridgeLiesBetweenThem) {
        for (const double gap : {1.0, 8.0, 20.0, kJoinHold, 30.0, 39.0}) {
            const Rect moved{900 + gap, 260, 300, 250};
            const auto shape = bridgeAt(kStill, moved, JoinSide::Right);
            EXPECT_EQ(shape.neckCount, gap < kJoinHold ? 1U : 2U) << gap;
            EXPECT_DOUBLE_EQ(shape.bounds.x, 900) << gap;
            EXPECT_DOUBLE_EQ(shape.bounds.w, gap) << gap;
            EXPECT_GE(shape.bounds.y, 260) << gap;
            EXPECT_LE(shape.bounds.y + shape.bounds.h, 510) << gap;
            for (size_t i = 0; i < shape.neckCount; ++i) {
                const auto& n = shape.necks.at(i);
                EXPECT_GE(n.pinch, 0) << gap;
                EXPECT_LT(n.pinch, std::max(n.ra, n.rb)) << gap;
            }
            EXPECT_FLOAT_EQ(shape.picture, 0.F);
        }
        for (const double gap : {0.0, -3.0, kJoinReach, 90.0})
            EXPECT_DOUBLE_EQ(bridgeAt(kStill, {900 + gap, 260, 300, 250}, JoinSide::Right).bounds.w, 0) << gap;
        const auto above = bridgeAt(kStill, {420, 60, 300, 130}, JoinSide::Top);
        EXPECT_DOUBLE_EQ(above.bounds.y, 190);
        EXPECT_DOUBLE_EQ(above.bounds.h, 10);
        EXPECT_DOUBLE_EQ(bridgeAt(kStill, {80, 260, 300, 250}, JoinSide::Left).bounds.x, 380);
    }

    TEST(Join, AGroupMovesAsOne) {
        const std::vector<JoinPlace> places{{1, {100, 200, 400, 400}}, {2, {508, 200, 400, 400}}};
        const auto moved = joinMoved(places, 60, -20, kArea);
        EXPECT_EQ(moved.at(0).frame, (Rect{160, 180, 400, 400}));
        EXPECT_EQ(moved.at(1).frame, (Rect{568, 180, 400, 400}));
        const auto far = joinMoved(places, 5000, -5000, kArea);
        EXPECT_DOUBLE_EQ(far.at(1).frame.x + 400, 1592);
        EXPECT_DOUBLE_EQ(far.at(0).frame.y, 48);
        EXPECT_DOUBLE_EQ(far.at(1).frame.x - far.at(0).frame.x, 408);
    }

    TEST(Join, AGroupFitsAnotherWorkArea) {
        const std::vector<JoinPlace> places{{1, {8, 48, 700, 844}}, {2, {716, 48, 876, 418}}, {3, {716, 474, 876, 418}}};
        EXPECT_EQ(joinFitted(places, kArea), places);
        const Area small{.box = {0, 40, 1280, 700}, .margin = 8, .grid = {}};
        const auto fitted = joinFitted(places, small);
        for (const auto& p : fitted)
            EXPECT_TRUE(inside(p.frame, {8, 48, 1264, 684}));
        EXPECT_NEAR(fitted.at(1).frame.x - (fitted.at(0).frame.x + fitted.at(0).frame.w), 8, 1.01);
        EXPECT_NEAR(fitted.at(2).frame.y - (fitted.at(1).frame.y + fitted.at(1).frame.h), 8, 1.01);
        EXPECT_EQ(joinFitted(fitted, small), fitted); // again: nothing moves
        const Area moved{.box = {1600, 0, 1600, 900}, .margin = 8, .grid = {}};
        EXPECT_DOUBLE_EQ(joinFitted(places, moved).at(0).frame.x, 1608);
    }

    TEST(Join, AGroupIsNotMadeSmallerThanItsWindowsCanBe) {
        const Area                    small{.box = {0, 40, 1280, 700}, .margin = 8, .grid = {}};
        const std::vector<JoinWindow> free{window(1, {8, 48, 788, 844}), window(2, {804, 48, 788, 844})};
        const auto                    within = joinWithin(free, small);
        if (!within)
            FAIL() << "within: nothing";
        EXPECT_TRUE(inside(within->at(0).frame, {8, 48, 1264, 684}));
        EXPECT_TRUE(inside(within->at(1).frame, {8, 48, 1264, 684}));
        // 628 each there: one that needs 700 cannot.
        const std::vector<JoinWindow> wide{window(1, {8, 48, 788, 844}, 0, {.minW = 700}), window(2, {804, 48, 788, 844})};
        EXPECT_TRUE(joinWithin(wide, kArea));
        EXPECT_FALSE(joinWithin(wide, small));
        // Nor is one squeezed to nothing beside a huge one; one that is small by itself stays as it is.
        EXPECT_FALSE(joinWithin(std::vector{window(1, {0, 48, 20000, 400}), window(2, {20008, 48, 400, 400})}, kArea));
        EXPECT_TRUE(joinWithin(std::vector{window(1, {8, 48, 900, 400}), window(2, {916, 48, 120, 400})}, kArea));
    }

    TEST(Join, NoMoreThanAKeptGroupMayHold) {
        std::vector<JoinWindow> row;
        row.reserve(kMostJoined);
        for (size_t i = 0; i < kMostJoined - 1; ++i)
            row.push_back(window(i + 1, {8 + (108.0 * static_cast<double>(i)), 200, 100, 400}, 7));
        const double end = row.back().frame.x + 100;
        EXPECT_TRUE(at({end + 12, 260, 100, 300}, row));
        row.push_back(window(kMostJoined, {end + 8, 200, 100, 400}, 7));
        EXPECT_FALSE(at({end + 120, 260, 100, 300}, row));
    }

    TEST(Join, AKeptGroupIsReadWholeOrNotAtAll) {
        const auto two = parseJoinPlaces("0x55aa 8 48 700 844;55ab 716 48 876 844");
        if (!two)
            FAIL() << "two: nothing";
        EXPECT_EQ(two->at(0), (JoinPlace{0x55aa, {8, 48, 700, 844}}));
        EXPECT_EQ(two->at(1).id, 0x55abU);
        for (const std::string_view bad : {"", "55aa 8 48 700 844", "55aa 8 48 700 844;", "55aa 8 48 700 844;55ab 716 48 876", "55aa 8 48 700 844;55aa 716 48 876 844",
                                           "55aa 8 48 700 844;zz 716 48 876 844"})
            EXPECT_FALSE(parseJoinPlaces(bad)) << bad;
        std::string many = "1 0 0 9 9";
        for (int i = 2; i <= 10; ++i)
            many += std::format(";{} 0 0 9 9", i);
        EXPECT_FALSE(parseJoinPlaces(many));
    }

    // The tile book's side of it (TL43): a joined group lasts as long as its windows touch.
    TEST(JoinedGroup, LastsWhileItsWindowsTouch) {
        const Placement joined{.place = {}, .layout = {}, .zone = -1, .sides = 0, .zones = 0, .joined = true};
        const auto      three = [&](CTileBook& book) {
            const auto group = book.newGroup();
            for (uint64_t id = 1; id <= 3; ++id)
                book.placed(id, {5, 5, 200, 200}, {100 + (static_cast<double>(id) * 308), 132, 300, 368}, 32, joined, "DP-1", 1, group);
            return group;
        };
        CTileBook  book;
        const auto group = three(book);
        for (uint64_t id = 1; id <= 3; ++id)
            EXPECT_EQ(book.find(id)->group, group) << id;
        // The one at the end goes: the two others stay together.
        EXPECT_EQ(book.beginMove(3), (Rect{5, 5, 200, 200})); // its size from before
        EXPECT_EQ(book.find(1)->group, group);
        EXPECT_EQ(book.find(2)->group, group);
        book.endMove(3);
        // One of two goes: the other is Free where it is.
        EXPECT_TRUE(book.beginMove(2));
        EXPECT_EQ(book.find(1), nullptr);
        ASSERT_NE(book.find(2), nullptr); // still held by the drag
        book.endMove(2);
        EXPECT_TRUE(book.records().empty());
        // The one in the middle goes: nothing holds the two others together.
        CTileBook middle;
        three(middle);
        middle.forget(2);
        EXPECT_TRUE(middle.records().empty());
        // One is minimized: its place is kept for it.
        CTileBook away;
        const auto kept = three(away);
        EXPECT_TRUE(away.suspend(2));
        ASSERT_NE(away.find(3), nullptr);
        EXPECT_EQ(away.find(3)->group, kept);
        // The edge two of them share is dragged: both change, one after the other, and stay together.
        CTileBook  shared;
        const auto still = three(shared);
        const auto one = shared.find(1)->box, two = shared.find(2)->box;
        ASSERT_TRUE(shared.beginResize(1));
        ASSERT_TRUE(shared.beginResize(2));
        shared.endResize(1, {one.x, one.y, one.w + 60, one.h});
        shared.endResize(2, {two.x + 60, two.y, two.w - 60, two.h});
        for (const uint64_t id : {1U, 2U, 3U}) {
            ASSERT_NE(shared.find(id), nullptr);
            EXPECT_EQ(shared.find(id)->group, still);
        }
        // One is made smaller, away from the others.
        CTileBook pulled;
        three(pulled);
        ASSERT_TRUE(pulled.beginResize(3));
        pulled.endResize(3, {1100, 132, 224, 368});
        EXPECT_EQ(pulled.find(3), nullptr);
        EXPECT_NE(pulled.find(1), nullptr);
        // From one group to another.
        CTileBook both;
        const auto first = three(both), second = both.newGroup();
        both.placed(9, {0, 0, 1, 1}, {100, 632, 300, 200}, 32, joined, "DP-1", 1, second);
        both.placed(3, {5, 5, 200, 200}, {408, 632, 300, 200}, 32, joined, "DP-1", 1, second);
        EXPECT_EQ(both.find(3)->group, second);
        EXPECT_EQ(both.find(1)->group, first);
    }

    TEST(Join, TheFormsFillTheGroupsBox) {
        const std::vector<JoinWindow> three{window(1, {100, 200, 300, 400}, 7), window(2, {408, 200, 300, 400}, 7), window(3, {716, 200, 300, 400}, 7)};
        for (const auto form : {JoinForm::Columns, JoinForm::Main, JoinForm::Grid}) {
            const auto places = joinFormed(form, three, kArea);
            if (!places)
                FAIL() << "places: nothing";
            double area = 0;
            for (size_t i = 0; i < places->size(); ++i) {
                area += places->at(i).frame.w * places->at(i).frame.h;
                EXPECT_TRUE(inside(places->at(i).frame, {100, 200, 916, 400}));
                for (size_t j = i + 1; j < places->size(); ++j) {
                    const auto &a = places->at(i).frame, &b = places->at(j).frame;
                    EXPECT_TRUE(a.x + a.w <= b.x || b.x + b.w <= a.x || a.y + a.h <= b.y || b.y + b.h <= a.y);
                }
            }
            EXPECT_GT(area, 916 * 400 * 0.95);
        }
        const auto main = joinFormed(JoinForm::Main, three, kArea);
        EXPECT_GT(main->at(0).frame.w, main->at(1).frame.w);
        EXPECT_DOUBLE_EQ(main->at(0).frame.h, 400);
        EXPECT_DOUBLE_EQ(main->at(1).frame.x, main->at(2).frame.x);
        const auto grid = joinFormed(JoinForm::Grid, three, kArea);
        EXPECT_DOUBLE_EQ(grid->at(2).frame.w, 916);
        // Its box grows for the least sizes, and stops at the work area.
        std::vector<JoinWindow> tall = three;
        for (auto& w : tall)
            w.limits.minH = 350;
        const auto grown = joinFormed(JoinForm::Main, tall, kArea);
        if (!grown)
            FAIL() << "grown: nothing";
        EXPECT_GE(grown->at(1).frame.h, 350);
        for (auto& w : tall)
            w.limits.minH = 500;
        EXPECT_FALSE(joinFormed(JoinForm::Main, tall, kArea));
        EXPECT_FALSE(joinFormed(JoinForm::Grid, std::span{three}.first(1), kArea));
        EXPECT_EQ(parseJoinForm("main"), JoinForm::Main);
        EXPECT_FALSE(parseJoinForm("Main"));
    }

} // namespace gf::tiling
