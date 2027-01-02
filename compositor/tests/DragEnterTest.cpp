// Where a drag is when it enters a surface (core/DragEnter.hpp; audit of file drags, 2027-01-02).

#include "core/DragEnter.hpp"

#include <gtest/gtest.h>

using gf::dragenter::COwed;

TEST(DragEnter, ThePositionFollowsEachEnterOnce) {
    COwed owed;
    EXPECT_FALSE(owed.take(true)) << "nothing entered";
    EXPECT_TRUE(owed.onEnter(true, false));
    EXPECT_TRUE(owed.take(true));
    EXPECT_FALSE(owed.take(true)) << "sent: the button that comes up next sends nothing more";
    EXPECT_TRUE(owed.onEnter(true, false));
    EXPECT_TRUE(owed.take(true));
}

TEST(DragEnter, NotForAPointerWithoutADrag) {
    COwed owed;
    EXPECT_FALSE(owed.onEnter(false, false)) << "the seat says the same of a plain pointer that changes window";
    EXPECT_FALSE(owed.take(true));
}

TEST(DragEnter, NotOnceTheDragIsOver) {
    COwed owed;
    EXPECT_TRUE(owed.onEnter(true, false));
    EXPECT_FALSE(owed.take(false));
    EXPECT_FALSE(owed.take(true)) << "the next drag has entered nothing yet";
}

TEST(DragEnter, AFingerIsNotWhereThePointerIs) {
    COwed owed;
    EXPECT_FALSE(owed.onEnter(true, true));
    EXPECT_FALSE(owed.take(true));
}
