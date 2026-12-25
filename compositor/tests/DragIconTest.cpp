// The drag picture stands where it was taken (spec "Drag picture", A4-14): the offsets of its commits add up. No Hyprland needed.

#include "core/DragIcon.hpp"

#include <gtest/gtest.h>

using gf::dragicon::COffset;

TEST(DragIcon, QtSendsTheOffsetOnceThenZeroWithEachFrame) {
    COffset offset;
    auto    at = offset.commit(true, {-55, -36});
    EXPECT_EQ(at.x, -55);
    EXPECT_EQ(at.y, -36);
    for (int frame = 0; frame < 5; ++frame)
        at = offset.commit(true, {0, 0});
    EXPECT_EQ(at.x, -55);
    EXPECT_EQ(at.y, -36);
}

// As recorded from Qt 6.12: a first commit at (0, 0) before start_drag, then the hot spot, then nothing more.
TEST(DragIcon, TheCommitBeforeTheDragCounts) {
    COffset offset;
    offset.commit(true, {0, 0});
    offset.commit(true, {-56, -40});
    const auto at = offset.commit(false, {-56, -40});
    EXPECT_EQ(at.x, -56);
    EXPECT_EQ(at.y, -40);
}

TEST(DragIcon, MovesAddUpAndACommitWithoutOneChangesNothing) {
    COffset offset;
    offset.commit(true, {-10, -10});
    offset.commit(false, {99, 99});
    const auto at = offset.commit(true, {4, -2});
    EXPECT_EQ(at.x, -6);
    EXPECT_EQ(at.y, -12);
}
