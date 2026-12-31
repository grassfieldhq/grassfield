// TL42: when the tiles of an output follow its work area (core/AreaFollow.hpp). Test names state the rule.

#include "core/AreaFollow.hpp"

#include <gtest/gtest.h>

#include <vector>

namespace {
    using gf::areaFollow::Change;
    using gf::areaFollow::Follower;
    using gf::areaFollow::kAwaitMs;
    using gf::areaFollow::kFirstMs;
    using gf::tiling::Rect;

    constexpr Rect kWhole{0, 0, 1280, 800};
    constexpr Rect kHidden{0, 24, 1280, 776};
    constexpr Rect kHalf{0, 24, 1280, 733}; // a Dock that has not taken all its place yet
    constexpr Rect kShown{0, 24, 1280, 702};
    constexpr Rect kSide{66, 24, 1214, 776};

    // The outputs' first frames are never a change.
    Follower started() {
        Follower follower;
        EXPECT_FALSE(follower.frame("A", kWhole, kHidden, 1000));
        EXPECT_FALSE(follower.frame("B", kWhole, kHidden, 1000));
        return follower;
    }
    std::vector<Change> from(const Rect& was) {
        return {Change{.output = "A", .was = was}};
    }
}

TEST(AreaFollow, AnAnnouncedChangeIsCarriedOnceItIsStill) {
    auto follower = started();
    EXPECT_FALSE(follower.announced(2000));
    EXPECT_FALSE(follower.frame("A", kWhole, kHidden, 2010));
    EXPECT_TRUE(follower.frame("A", kWhole, kShown, 2030));
    EXPECT_FALSE(follower.frame("A", kWhole, kShown, 2050));
    EXPECT_EQ(follower.settled(), from(kHidden));
    EXPECT_TRUE(follower.settled().empty()); // once
}

TEST(AreaFollow, TheSurfaceMayComeBeforeTheAnnouncement) {
    auto follower = started();
    EXPECT_FALSE(follower.frame("A", kWhole, kShown, 2000));
    EXPECT_TRUE(follower.announced(2000 + kFirstMs - 1));
    EXPECT_EQ(follower.settled(), from(kHidden));
}

TEST(AreaFollow, AChangeNobodyAskedForMovesNothing) {
    auto follower = started();
    EXPECT_FALSE(follower.frame("A", kWhole, kShown, 2000));
    EXPECT_TRUE(follower.settled().empty());
    // Too old to be the announced one: the next change is, and it is carried from the area it changes.
    EXPECT_FALSE(follower.announced(2000 + kFirstMs));
    EXPECT_TRUE(follower.frame("A", kWhole, kHidden, 2000 + kFirstMs + 20));
    EXPECT_EQ(follower.settled(), from(kShown));
}

TEST(AreaFollow, AWaitThatGotNoChangeEnds) {
    auto follower = started();
    follower.announced(2000);
    EXPECT_FALSE(follower.frame("A", kWhole, kShown, 2000 + kAwaitMs));
    EXPECT_TRUE(follower.settled().empty());
}

// The virtual machine of 2026-12-31: the Dock came back in two steps, seconds apart, and the window stayed at the first.
TEST(AreaFollow, ADockInSeveralStepsOnABusyComputerIsFollowedToTheLast) {
    auto     follower = started();
    uint64_t now      = 2000;
    follower.announced(now);
    now += kAwaitMs - 1;
    EXPECT_TRUE(follower.frame("A", kWhole, kHalf, now));
    EXPECT_EQ(follower.settled(), from(kHidden));
    now += kAwaitMs - 1;
    EXPECT_TRUE(follower.frame("A", kWhole, kShown, now));
    EXPECT_EQ(follower.settled(), from(kHalf));
}

TEST(AreaFollow, ADockThatGoesFromAnEdgeToAnotherIsCarriedOnceFromTheStart) {
    auto follower = started();
    follower.frame("A", kWhole, kShown, 1500);
    follower.announced(9000);
    EXPECT_TRUE(follower.frame("A", kWhole, kHidden, 9010)); // it leaves the bottom
    EXPECT_TRUE(follower.frame("A", kWhole, kSide, 9060));   // it takes the side
    EXPECT_EQ(follower.settled(), from(kShown));
}

TEST(AreaFollow, AnotherModeIsNotTheDocksDoing) {
    auto follower = started();
    follower.announced(2000);
    EXPECT_TRUE(follower.frame("A", kWhole, kShown, 2010));
    EXPECT_FALSE(follower.frame("A", Rect{0, 0, 1920, 1080}, Rect{0, 24, 1920, 982}, 2020));
    EXPECT_TRUE(follower.settled().empty());
}

TEST(AreaFollow, EachOutputHasItsOwnArea) {
    auto follower = started();
    follower.announced(2000);
    EXPECT_TRUE(follower.frame("A", kWhole, kShown, 2010));
    EXPECT_TRUE(follower.frame("B", kWhole, kHalf, 2020));
    EXPECT_EQ(follower.settled(), (std::vector<Change>{{.output = "A", .was = kHidden}, {.output = "B", .was = kHidden}}));
    follower.clear();
    EXPECT_FALSE(follower.frame("A", kWhole, kHidden, 2030)); // seen for the first time again
}
