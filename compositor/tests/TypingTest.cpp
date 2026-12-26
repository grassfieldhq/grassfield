#include "core/Typing.hpp"

#include <gtest/gtest.h>

using namespace gf::typing;

namespace {
    constexpr uint32_t kA = 30, kB = 48, kEnter = 28, kShift = 42, kEsc = 1, kF5 = 63, kMute = 113;
}

TEST(Typing, TwoKeysAreTypingForThreeSeconds) {
    CTyping t;
    EXPECT_FALSE(t.active(1000));
    t.key(kA, false, 1000);
    EXPECT_FALSE(t.active(1001)) << "one key may be a choice (Space on a button)";
    t.key(kShift, false, 1100);
    t.key(kB, false, 1200);
    EXPECT_TRUE(t.active(1200));
    EXPECT_TRUE(t.active(1200 + kWindowMs));
    EXPECT_FALSE(t.active(1201 + kWindowMs));
}

TEST(Typing, TwoKeysFarApartAreNot) {
    CTyping t;
    t.key(kA, false, 1000);
    t.key(kB, false, 1001 + kWindowMs);
    EXPECT_FALSE(t.active(1001 + kWindowMs));
    t.key(kB, false, 1200 + kWindowMs);
    EXPECT_TRUE(t.active(1200 + kWindowMs));
}

TEST(Typing, AChoiceEndsIt) {
    for (const uint32_t choice : {kEnter, kEsc, kF5}) {
        CTyping t;
        t.key(kA, false, 1000);
        t.key(kB, false, 1100);
        t.key(choice, false, 1200);
        EXPECT_FALSE(t.active(1200)) << "key " << choice << ": what it opens may come forward";
    }
    CTyping t;
    t.key(kA, false, 1000);
    t.key(kB, false, 1100);
    t.click();
    EXPECT_FALSE(t.active(1101)) << "a link clicked";
    t.key(kA, false, 1200);
    t.key(kB, false, 1300);
    t.key(kA, true, 1400);
    EXPECT_FALSE(t.active(1400)) << "a shortcut";
}

TEST(Typing, KeysThatSayNothing) {
    EXPECT_EQ(kindOf(kShift), Kind::Silent);
    EXPECT_EQ(kindOf(kMute), Kind::Silent);
    EXPECT_EQ(kindOf(163), Kind::Silent) << "next track";
    CTyping t;
    t.key(kA, false, 1000);
    t.key(kB, false, 1100);
    t.key(163, false, 1200);
    EXPECT_TRUE(t.active(1300));
}
