// One instance of the plugin per Hyprland (audit 2026-11-30, G5; core/Instances.hpp): a second copy loaded from another path
// refuses itself when another active copy is listed.

#include "core/Instances.hpp"

#include <gtest/gtest.h>

#include <optional>
#include <vector>

namespace {
    using gf::instances::otherActive;
    using gf::instances::SLoaded;

    constexpr std::string_view kName = "grassfield-compositor";
} // namespace

TEST(Instances, ASecondCopyFindsTheActiveFirstOne) {
    const std::vector<SLoaded> loaded = {SLoaded{.name = "hyprexpo", .description = "x", .self = false, .active = std::nullopt},
                                         SLoaded{.name = kName, .description = "Grassfield titlebars", .self = false, .active = true},
                                         SLoaded{.name = "", .description = "", .self = true, .active = std::nullopt}};
    EXPECT_EQ(otherActive(loaded, kName), 1U);
}

TEST(Instances, TheFirstCopyStartsAlone) {
    const std::vector<SLoaded> loaded = {SLoaded{.name = "", .description = "", .self = true, .active = std::nullopt}};
    EXPECT_EQ(otherActive(loaded, kName), std::nullopt);
    EXPECT_EQ(otherActive({}, kName), std::nullopt);
}

TEST(Instances, AnInactiveCopyDoesNotBlockAnother) {
    // A copy built for another Hyprland, or one that refused itself as a duplicate: the next copy may start.
    const std::vector<SLoaded> answers = {SLoaded{.name = kName, .description = "Grassfield", .self = false, .active = false},
                                          SLoaded{.name = "", .description = "", .self = true, .active = std::nullopt}};
    EXPECT_EQ(otherActive(answers, kName), std::nullopt);
    // An older build that cannot answer: its description says it refused itself.
    const std::vector<SLoaded> older = {
        SLoaded{.name = kName, .description = "Grassfield titlebars [inactive: Hyprland version mismatch]", .self = false, .active = std::nullopt},
        SLoaded{.name = "", .description = "", .self = true, .active = std::nullopt}};
    EXPECT_EQ(otherActive(older, kName), std::nullopt);
}

TEST(Instances, AnOlderActiveCopyThatCannotAnswerStillCounts) {
    const std::vector<SLoaded> loaded = {SLoaded{.name = kName, .description = "Grassfield titlebars", .self = false, .active = std::nullopt}};
    EXPECT_EQ(otherActive(loaded, kName), 0U);
}

TEST(Instances, ThisLibraryAndOtherPluginsNeverCount) {
    const std::vector<SLoaded> loaded = {SLoaded{.name = kName, .description = "Grassfield", .self = true, .active = true},
                                         SLoaded{.name = "grassfield-compositor-fork", .description = "", .self = false, .active = true}};
    EXPECT_EQ(otherActive(loaded, kName), std::nullopt);
}
