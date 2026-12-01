// `hyprctl grassfield-presented` (audit 2026-11-30, 2.1; core/MonitorPresented.hpp): per monitor, whether its output presented a
// frame since its last DPMS change, mode change, connection or reapply; the reply, the feature and the command. Test names
// state the rule.

#include "core/MonitorPresented.hpp"
#include "core/Protocol.hpp"

#include <gtest/gtest.h>

#include <string>
#include <vector>

namespace {
    namespace mp = gf::monitorPresented;
    using mp::CPresence;
    using mp::Presence;
    using mp::SEntry;

    constexpr bool kPresented = true; // SPresentEvent::presented
    constexpr bool kCancelled = false;
    constexpr bool kOn        = true; // Hyprland has the monitor enabled with its DPMS on
    constexpr bool kOff       = false;
} // namespace

TEST(MonitorPresented, AMonitorSeenNeitherChangedNorPresentingIsUnknown) {
    // A monitor already there when the plugin was loaded: an idle one presents nothing, and that says nothing about it.
    const CPresence p;
    EXPECT_EQ(p.state(), Presence::Unknown);
}

TEST(MonitorPresented, AChangeMeansNotPresentedUntilAFrameIsPresentedWhileOn) {
    CPresence p;
    p.reset(); // DPMS on (dpmsChanged comes before the commit)
    EXPECT_EQ(p.state(), Presence::NotPresented);
    p.present(kPresented, kOn); // the page flip of the first frame after the commit
    EXPECT_EQ(p.state(), Presence::Presented);
    p.present(kPresented, kOn);
    EXPECT_EQ(p.state(), Presence::Presented);
}

TEST(MonitorPresented, EveryChangeStartsOver) {
    // DPMS on or off, a mode applied, the monitor connected, monitors_reapply: each is a reset, and only a frame after it counts.
    CPresence p;
    for (int change = 0; change < 4; ++change) {
        p.present(kPresented, kOn);
        EXPECT_EQ(p.state(), Presence::Presented) << change;
        p.reset();
        EXPECT_EQ(p.state(), Presence::NotPresented) << change;
    }
}

TEST(MonitorPresented, AFrameThatWasNotPresentedDoesNotCount) {
    // aquamarine sends a present event with presented = false for a queued frame a modeset cancelled, and while the session is
    // on another VT: the output showed nothing new (the DPMS-on commit that failed leaves the output black, audit 2.1).
    CPresence p;
    p.reset();
    p.present(kCancelled, kOn);
    EXPECT_EQ(p.state(), Presence::NotPresented);
    CPresence unknown;
    unknown.present(kCancelled, kOn);
    EXPECT_EQ(unknown.state(), Presence::Unknown);
}

TEST(MonitorPresented, FramesWhileTheMonitorIsOffDoNotCount) {
    // The fade to black after a DPMS off presents frames before the output is disabled: they are no wake.
    CPresence p;
    p.reset(); // DPMS off (dpmsChanged, then the fade)
    p.present(kPresented, kOff);
    p.present(kPresented, kOff);
    EXPECT_EQ(p.state(), Presence::NotPresented);
    p.reset(); // DPMS on
    EXPECT_EQ(p.state(), Presence::NotPresented);
    p.present(kPresented, kOn);
    EXPECT_EQ(p.state(), Presence::Presented);
}

TEST(MonitorPresented, AMonitorThereAtLoadIsKnownFromItsFirstFrame) {
    CPresence p;
    p.present(kPresented, kOff); // off: still unknown
    EXPECT_EQ(p.state(), Presence::Unknown);
    p.present(kPresented, kOn);
    EXPECT_EQ(p.state(), Presence::Presented);
}

TEST(MonitorPresented, TheReplyIsABooleanPerMonitorNameAndNothingElse) {
    const std::vector<SEntry> monitors = {SEntry{.name = "eDP-1", .state = Presence::Presented}, SEntry{.name = "DP-3", .state = Presence::NotPresented},
                                          SEntry{.name = "HDMI-A-1", .state = Presence::Presented}};
    EXPECT_EQ(mp::presentedJson(monitors), R"({"v":"gfc/1","type":"presented","monitors":{"eDP-1":true,"DP-3":false,"HDMI-A-1":true}})");
    EXPECT_EQ(mp::presentedJson({}), R"({"v":"gfc/1","type":"presented","monitors":{}})");
}

TEST(MonitorPresented, AnUnknownMonitorIsLeftOutOfTheReply) {
    const std::vector<SEntry> monitors = {SEntry{.name = "eDP-1", .state = Presence::Unknown}, SEntry{.name = "DP-3", .state = Presence::NotPresented},
                                          SEntry{.name = "DP-4", .state = Presence::Unknown}};
    EXPECT_EQ(mp::presentedJson(monitors), R"({"v":"gfc/1","type":"presented","monitors":{"DP-3":false}})");
}

TEST(MonitorPresented, ANameThatIsNoMonitorNameOrComesTwiceIsLeftOut) {
    // Keys the shell reads by exact name: never one with a quote, a space or a control character, never one twice.
    const std::string tooLong(65, 'D');
    const std::string longest(64, 'D');
    const std::vector<SEntry> monitors = {SEntry{.name = "", .state = Presence::Presented},        SEntry{.name = "DP 3", .state = Presence::Presented},
                                          SEntry{.name = "DP-3\"", .state = Presence::Presented},  SEntry{.name = "DP-3\n", .state = Presence::Presented},
                                          SEntry{.name = tooLong, .state = Presence::Presented},   SEntry{.name = "DP-3", .state = Presence::NotPresented},
                                          SEntry{.name = "DP-3", .state = Presence::Presented},    SEntry{.name = longest, .state = Presence::Presented}};
    EXPECT_EQ(mp::presentedJson(monitors), R"({"v":"gfc/1","type":"presented","monitors":{"DP-3":false,")" + longest + R"(":true}})");
}

TEST(MonitorPresented, TheFeatureAndTheCommandAreAdvertisedOnlyWhenRegistered) {
    using gf::gfc::capabilitiesJson;
    using gf::gfc::features;
    EXPECT_EQ(gf::gfc::kFeatureMonitorPresented, "monitor-presented");
    EXPECT_EQ(mp::kHyprctlCommand, "grassfield-presented");
    EXPECT_EQ(capabilitiesJson(features(false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false,
                                        false, false, false, false, false, false, true)),
              R"({"v":"gfc/1","type":"capabilities","features":["decorations","monitor-presented"]})");
    EXPECT_EQ(capabilitiesJson(features(false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false,
                                        false, false, false, false, false, true, true)),
              R"({"v":"gfc/1","type":"capabilities","features":["decorations","monitor-reapply","monitor-presented"]})");
    EXPECT_EQ(capabilitiesJson(features(true, true, true)).find("monitor-presented"), std::string::npos);
}
