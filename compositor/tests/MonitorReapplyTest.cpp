// hl.plugin.grassfield.monitors_reapply(name) (audit 2026-11-30, 2.1-2.3; core/MonitorReapply.hpp): which monitors a request
// names, the DPMS rule, the event and the feature. Test names state the rule.

#include "core/MonitorReapply.hpp"
#include "core/Protocol.hpp"

#include <gtest/gtest.h>

#include <string>
#include <string_view>
#include <vector>

namespace {
    using gf::monitorReapply::Refusal;
    namespace mr = gf::monitorReapply;
    using gf::monitorReapply::SMonitor;

    // A function, not a global vector: a static initializer that allocates could throw before main (clang-tidy
    // bugprone-throwing-static-initialization).
    std::vector<SMonitor> three() {
        return {SMonitor{.name = "eDP-1"}, SMonitor{.name = "DP-3"}, SMonitor{.name = "HDMI-A-1"}};
    }
} // namespace

TEST(MonitorReapply, AnEmptyRequestNamesEveryMonitorThatHasAnOutput) {
    std::vector<SMonitor> monitors = three();
    monitors.push_back(SMonitor{.name = "FALLBACK", .reapplicable = false}); // Hyprland's unsafe fallback, or no output
    const auto s = mr::select("", monitors);
    EXPECT_EQ(s.refusal, Refusal::None);
    EXPECT_EQ(s.monitors, (std::vector<size_t>{0, 1, 2}));
}

TEST(MonitorReapply, ANameNamesExactlyThatMonitor) {
    const auto s = mr::select("DP-3", three());
    EXPECT_EQ(s.refusal, Refusal::None);
    EXPECT_EQ(s.monitors, (std::vector<size_t>{1}));
    EXPECT_EQ(mr::select("HDMI-A-1", three()).monitors, (std::vector<size_t>{2}));
}

TEST(MonitorReapply, AnUnknownNameNamesNothingNeverEveryMonitor) {
    // `hyprctl dispatch dpms off <unknown>` turns every output off (audit 2.1): an unknown name here changes nothing.
    for (const std::string_view name : {"DP-4", "dp-3", "DP-3 ", "DP", "eDP-1-1"}) {
        const auto s = mr::select(name, three());
        EXPECT_TRUE(s.monitors.empty()) << name;
        EXPECT_NE(s.refusal, Refusal::None) << name;
    }
    EXPECT_EQ(mr::select("DP-4", three()).refusal, Refusal::NoMatch);
}

TEST(MonitorReapply, AMonitorWithoutAnOutputIsNeverNamed) {
    const std::vector<SMonitor> monitors = {SMonitor{.name = "DP-3", .reapplicable = false}};
    const auto                  s        = mr::select("DP-3", monitors);
    EXPECT_TRUE(s.monitors.empty());
    EXPECT_EQ(s.refusal, Refusal::NoMatch);
    EXPECT_EQ(mr::select("", monitors).refusal, Refusal::NoMatch);
    EXPECT_EQ(mr::select("", {}).refusal, Refusal::NoMatch);
}

TEST(MonitorReapply, ANameThatIsNoMonitorNameIsRefusedBeforeAnyLookup) {
    const std::string tooLong(65, 'D');
    for (const std::string_view name : {std::string_view{"DP-3\""}, std::string_view{"DP-3;x"}, std::string_view{"*"}, std::string_view{"desc:Foo"},
                                        std::string_view{"DP 3"}, std::string_view{tooLong}}) {
        const auto s = mr::select(name, three());
        EXPECT_EQ(s.refusal, Refusal::InvalidName) << name;
        EXPECT_TRUE(s.monitors.empty()) << name;
    }
    const std::vector<SMonitor> one = {SMonitor{.name = "x"}};
    EXPECT_EQ(mr::select(std::string(64, 'D'), one).refusal, Refusal::NoMatch); // 64 is a valid length
}

TEST(MonitorReapply, OnlyAnOutputHyprlandBelievesOnGetsTheForcedDpmsOn) {
    using gf::monitorReapply::forcesDpmsOn;
    EXPECT_TRUE(forcesDpmsOn(true, true));   // the stuck case: Hyprland says on, setDPMS(true) would return at once
    EXPECT_FALSE(forcesDpmsOn(true, false)); // turned off on purpose (the idle timeout): the shell's dpms on wakes it
    EXPECT_FALSE(forcesDpmsOn(false, true)); // disabled by its rule
    EXPECT_FALSE(forcesDpmsOn(false, false));
}

TEST(MonitorReapply, OneEventPerMonitorSaysWhatWasDone) {
    // One event per monitor: no event grows with the number of monitors (ADR-0007 "Consequences").
    using gf::gfc::monitorReappliedJson;
    EXPECT_EQ(monitorReappliedJson("DP-3", true), R"({"v":"gfc/1","type":"monitor-reapplied","monitor":"DP-3","dpms":true})");
    EXPECT_EQ(monitorReappliedJson("HDMI-A-1", false), R"({"v":"gfc/1","type":"monitor-reapplied","monitor":"HDMI-A-1","dpms":false})");
    const auto longest = monitorReappliedJson(std::string(200, 'A'), true); // a name is cut at 64 characters
    EXPECT_LT(longest.size(), gf::gfc::kMaxEventBytes);
    EXPECT_NE(longest.find(std::string(64, 'A') + "\""), std::string::npos);
    EXPECT_EQ(longest.find(std::string(65, 'A')), std::string::npos);
    EXPECT_EQ(monitorReappliedJson("a\"b", false), R"({"v":"gfc/1","type":"monitor-reapplied","monitor":"a\"b","dpms":false})");
}

TEST(MonitorReapply, TheFeatureAndTheVerbAreAdvertisedOnlyWhenRegistered) {
    using gf::gfc::capabilitiesJson;
    using gf::gfc::features;
    EXPECT_EQ(gf::gfc::kFeatureMonitorReapply, "monitor-reapply");
    EXPECT_EQ(gf::gfc::kLuaMonitorsReapply, "monitors_reapply");
    EXPECT_EQ(capabilitiesJson(features(false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false,
                                        false, false, false, false, false, true)),
              R"({"v":"gfc/1","type":"capabilities","features":["decorations","monitor-reapply"]})");
    EXPECT_EQ(capabilitiesJson(features(false, true, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false,
                                        false, false, false, false, true, true)),
              R"({"v":"gfc/1","type":"capabilities","features":["decorations","config","toplevel-drag","monitor-reapply"]})");
    EXPECT_EQ(capabilitiesJson(features(true, true, true)).find("monitor-reapply"), std::string::npos);
}
