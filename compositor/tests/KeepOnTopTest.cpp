// Keep on Top (gfc/1 "keep-on-top", ADR-0079 lot 10): the order kept above the ordinary windows, the verb's words and the event.

#include "core/KeepOnTop.hpp"
#include "core/Protocol.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <numeric>
#include <vector>

using namespace gf::keep;

namespace {
    Stacked plain(uint64_t id) {
        return {.id = id};
    }
    Stacked kept(uint64_t id) {
        return {.id = id, .kept = true};
    }
    Stacked sheet(uint64_t id) {
        return {.id = id, .child = true};
    }
    // What Hyprland's stack is once each of `ids` was raised to the top, in order.
    std::vector<Stacked> after(std::vector<Stacked> stack, const std::vector<uint64_t>& ids) {
        for (const auto id : ids) {
            const auto it = std::ranges::find(stack, id, &Stacked::id);
            if (it != stack.end())
                std::rotate(it, it + 1, stack.end());
        }
        return stack;
    }
    std::vector<uint64_t> idsOf(const std::vector<Stacked>& stack) {
        std::vector<uint64_t> out;
        out.reserve(stack.size());
        for (const auto& s : stack)
            out.push_back(s.id);
        return out;
    }
} // namespace

TEST(KeepOnTop, WordsOfTheVerb) {
    EXPECT_EQ(parseRequest("on"), Request::On);
    EXPECT_EQ(parseRequest("off"), Request::Off);
    EXPECT_EQ(parseRequest("toggle"), Request::Toggle);
    EXPECT_EQ(parseRequest("state"), Request::State);
    EXPECT_EQ(parseRequest(""), std::nullopt);
    EXPECT_EQ(parseRequest("On"), std::nullopt);
    EXPECT_EQ(parseRequest("on;"), std::nullopt);
}

TEST(KeepOnTop, NothingToDoWhenTheOrderIsRight) {
    EXPECT_TRUE(raises({}).empty());
    EXPECT_TRUE(raises(std::vector{plain(1), plain(2)}).empty()) << "none kept";
    EXPECT_TRUE(raises(std::vector{kept(1), kept(2)}).empty()) << "only kept ones";
    EXPECT_TRUE(raises(std::vector{plain(1), kept(2)}).empty());
    EXPECT_TRUE(raises(std::vector{plain(1), kept(2), sheet(3)}).empty()) << "a sheet stays over a kept window";
    EXPECT_TRUE(raises(std::vector{kept(2), sheet(3)}).empty());
}

TEST(KeepOnTop, AnOrdinaryWindowRaisedGoesUnderTheKeptOnes) {
    const std::vector stack{plain(1), kept(2), kept(3), plain(4)};
    EXPECT_EQ(raises(stack), (std::vector<uint64_t>{2, 3}));
    EXPECT_EQ(idsOf(after(stack, raises(stack))), (std::vector<uint64_t>{1, 4, 2, 3})) << "the kept ones keep their order";
}

TEST(KeepOnTop, EachGroupKeepsItsOrder) {
    const std::vector stack{kept(1), plain(2), kept(3), sheet(4)};
    EXPECT_EQ(idsOf(after(stack, raises(stack))), (std::vector<uint64_t>{2, 1, 3, 4}));
    // The sheet of the front window stays over the kept one; the one of a window behind stays behind.
    const std::vector sheets{plain(1), sheet(2), kept(3), plain(4), sheet(5)};
    EXPECT_EQ(idsOf(after(sheets, raises(sheets))), (std::vector<uint64_t>{1, 2, 4, 3, 5}));
}

// Whatever the stack: once raised, no ordinary window is over a kept one and a second look finds nothing to do.
TEST(KeepOnTop, OneLookIsEnough) {
    for (unsigned mask = 0; mask < 729; ++mask) { // six windows, each plain, kept or a sheet
        std::vector<Stacked> stack;
        unsigned             m = mask;
        for (uint64_t id = 1; id <= 6; ++id, m /= 3)
            stack.push_back(m % 3 == 0 ? plain(id) : m % 3 == 1 ? kept(id) : sheet(id));
        const auto out = after(stack, raises(stack));
        ASSERT_TRUE(raises(out).empty()) << mask;
        bool seen = false;
        for (const auto& s : out) {
            seen = seen || s.kept;
            ASSERT_FALSE(seen && !s.kept && !s.child) << mask;
        }
        for (const bool group : {true, false}) { // each group's own order
            std::vector<uint64_t> before, now;
            for (const auto& s : stack)
                if (s.kept == group && !s.child)
                    before.push_back(s.id);
            for (const auto& s : out)
                if (s.kept == group && !s.child)
                    now.push_back(s.id);
            ASSERT_EQ(before, now) << mask;
        }
    }
}

TEST(KeepOnTop, TheEventListsTheWholeSetAndFits) {
    EXPECT_EQ(keptJson({}), R"({"v":"gfc/1","type":"kept","windows":[]})");
    EXPECT_EQ(keptJson(std::vector<uint64_t>{0xab, 0x55d2c0ffee}), R"({"v":"gfc/1","type":"kept","windows":["ab","55d2c0ffee"]})");
    std::vector<uint64_t> many(kMaxKept + 8, 0x7fffffffffff);
    const auto            json = keptJson(many);
    EXPECT_LT(json.size(), 1024U - 16U);
    EXPECT_EQ(static_cast<size_t>(std::ranges::count(json, 'f')), 1U + 11U * kMaxKept) << "gfc and the first 32 addresses";
}

TEST(KeepOnTop, VerbAndFeatureAreWhatTheShellUses) {
    EXPECT_EQ(gf::gfc::kLuaKeep, "keep");
    EXPECT_EQ(gf::gfc::kFeatureKeepOnTop, "keep-on-top");
    EXPECT_EQ(gf::gfc::luaDispatchRequest(gf::gfc::kLuaKeep), "hl.plugin.grassfield.keep()");
}
