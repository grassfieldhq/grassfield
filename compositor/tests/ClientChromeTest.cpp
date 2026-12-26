// Windows that draw their own chrome (ADR-0015, docs/specs/compositor.md "Plugin work item: client chrome"): the tag
// predicate (P1), the feature (P2), the band (P3), the zoomed drag (P4), Option+click full screen and its glyph (P6) and
// the one token source of the lights (P7). Test names state the user-visible rule.

#include "core/ClientChrome.hpp"
#include "core/Protocol.hpp"
#include "core/Stages.hpp"
#include "core/Theme.hpp"
#include "core/ThemeTokens.hpp"
#include "core/TitlebarLayout.hpp"

#include <gtest/gtest.h>

#include <limits>
#include <vector>

// P8 (GF-056 part 2): a window that draws its own controls is told it can be minimized (GTK4 greys a minimize button the
// compositor does not offer); every other window keeps exactly what Hyprland 0.56.2 sends.
TEST(ClientChromeCapabilities, ClientChromeWindowsAreToldMinimizeWhileTheBridgeRuns) {
    using gf::chrome::wmCapabilities;
    const std::vector<uint32_t> hyprland{gf::chrome::kCapFullscreen, gf::chrome::kCapMaximize};
    EXPECT_EQ(wmCapabilities(false, true), hyprland) << "not client chrome: Hyprland's own capabilities";
    EXPECT_EQ(wmCapabilities(true, false), hyprland) << "no bridge (unload, start failed): Hyprland's own capabilities";
    EXPECT_EQ(wmCapabilities(false, false), hyprland);
    const auto chrome = wmCapabilities(true, true);
    ASSERT_EQ(chrome.size(), 3U);
    EXPECT_EQ(chrome[0], gf::chrome::kCapFullscreen);
    EXPECT_EQ(chrome[1], gf::chrome::kCapMaximize);
    EXPECT_EQ(chrome[2], gf::chrome::kCapMinimize);
}

TEST(ClientChromeCapabilities, TheValuesAreTheProtocolsEnum) {
    // xdg-shell.xml xdg_toplevel.wm_capabilities: window_menu 1, maximize 2, fullscreen 3, minimize 4; the event since v5.
    EXPECT_EQ(gf::chrome::kCapWindowMenu, 1U);
    EXPECT_EQ(gf::chrome::kCapMaximize, 2U);
    EXPECT_EQ(gf::chrome::kCapFullscreen, 3U);
    EXPECT_EQ(gf::chrome::kCapMinimize, 4U);
    EXPECT_EQ(gf::chrome::kWmCapabilitiesSince, 5U);
}

// The walk over a client's resources reads a resource through CXDGToplevelResource::fromResource only when it can be the
// window's toplevel and be told: an xdg_toplevel, v5 or later, still holding its user data (null while it is destroyed;
// fromResource would read through it).
TEST(ClientChromeCapabilities, OnlyALiveToplevelWithTheEventIsReadDuringTheWalk) {
    using gf::chrome::capabilityCandidate;
    EXPECT_TRUE(capabilityCandidate("xdg_toplevel", 5, true));
    EXPECT_TRUE(capabilityCandidate("xdg_toplevel", 7, true));
    EXPECT_FALSE(capabilityCandidate("xdg_toplevel", 7, false)) << "a resource being destroyed (no user data) is never read";
    EXPECT_FALSE(capabilityCandidate("xdg_toplevel", 4, true)) << "older than v5: it never had the event";
    EXPECT_FALSE(capabilityCandidate("xdg_toplevel", 1, true));
    EXPECT_FALSE(capabilityCandidate("xdg_surface", 7, true)) << "another interface";
    EXPECT_FALSE(capabilityCandidate("xdg_popup", 7, true));
    EXPECT_FALSE(capabilityCandidate("", 7, true));
    EXPECT_FALSE(capabilityCandidate("xdg_toplevel_extra", 7, true)) << "the exact interface name, no prefix";
}

// A window is told only when the answer changes, and a window that could not be told is never walked again (every rule
// change would repeat the walk for nothing).
TEST(ClientChromeCapabilities, AWindowIsToldOnceAndAnUnreachableOneNeverAgain) {
    using gf::chrome::CapabilityTell;
    using gf::chrome::needsTell;
    CapabilityTell fresh;
    EXPECT_TRUE(needsTell(fresh, true)) << "a new client-chrome window: told minimize";
    EXPECT_FALSE(needsTell(fresh, false)) << "a new other window: it already has Hyprland's own capabilities";
    const CapabilityTell told{.minimizeTold = true, .unreachable = false};
    EXPECT_FALSE(needsTell(told, true)) << "same answer: nothing sent again on the next rule change";
    EXPECT_TRUE(needsTell(told, false)) << "the tag went, or the unload: told Hyprland's own capabilities again";
    const CapabilityTell unreachable{.minimizeTold = false, .unreachable = true};
    EXPECT_FALSE(needsTell(unreachable, true));
    EXPECT_FALSE(needsTell(unreachable, false));
}

#include <cmath>
#include <set>
#include <string>
#include <vector>

using namespace gf::chrome;

// ---- P1 ----

TEST(ClientChromeTag, TheSessionRulesTagMarksTheWindow) {
    EXPECT_TRUE(hasClientChromeTag({"grassfield-client-chrome"}));
    EXPECT_TRUE(hasClientChromeTag({"grassfield-client-chrome*"})) << "a dynamic (rule-set) tag prints with a trailing *";
    EXPECT_TRUE(hasClientChromeTag({"other", "grassfield-client-chrome*", "third*"}));
}

TEST(ClientChromeTag, NoOtherTagCounts) {
    EXPECT_FALSE(hasClientChromeTag({}));
    EXPECT_FALSE(hasClientChromeTag({"grassfield-client-chrome-x"}));
    EXPECT_FALSE(hasClientChromeTag({"grassfield-client-chrom"}));
    EXPECT_FALSE(hasClientChromeTag({"Grassfield-Client-Chrome"})) << "exact, case-sensitive";
    EXPECT_FALSE(hasClientChromeTag({"grassfield-client-chrome**"})) << "one star only";
    EXPECT_FALSE(hasClientChromeTag({"*grassfield-client-chrome"}));
    EXPECT_FALSE(hasClientChromeTag({"grassfield-client-chrome "}));
}

TEST(ClientChromeTag, TheTagIsTheShellsAndTheSessionRules) {
    // shell/overview/ClientChrome.js TAG and config/hypr/grassfield/windows.lua `tag = "+grassfield-client-chrome"`
    // (tests/shell/client_chrome_rules.sh compares them with the spec).
    EXPECT_EQ(kTag, "grassfield-client-chrome");
}

// P9c: the mark of gf-csd-chrome is a tag of its own. It never counts as client chrome (it would withhold the capsule from a
// Chromium on its system title bar), and client chrome never counts as the mark.
TEST(ClientChromeTag, TheCsdMarkIsNotTheClientChromeTag) {
    using gf::chrome::hasTag;
    using gf::chrome::kCsdTag;
    EXPECT_EQ(kCsdTag, "grassfield-csd-chrome") << "config/hypr/grassfield/windows.lua gf-csd-chrome";
    EXPECT_TRUE(hasTag({"grassfield-csd-chrome*"}, kCsdTag)) << "the session rule's tag, dynamic";
    EXPECT_TRUE(hasTag({"grassfield-csd-chrome"}, kCsdTag));
    EXPECT_FALSE(hasClientChromeTag({"grassfield-csd-chrome*"})) << "the mark alone is not client chrome";
    EXPECT_FALSE(hasTag({"grassfield-client-chrome*"}, kCsdTag));
    EXPECT_FALSE(hasTag({"grassfield-csd-chrome-x*", "grassfield-csd-chrom"}, kCsdTag)) << "exact names";
    EXPECT_FALSE(hasTag({}, kCsdTag));
}

// ---- P9: the decoration the client negotiated (owner report on 1.0.0-rc6: two title bars on Telegram and ArtCraft) ----

TEST(ClientChromeDecoration, TheValuesAreTheProtocolsEnums) {
    // xdg-decoration-unstable-v1.xml zxdg_toplevel_decoration_v1.mode: client_side 1, server_side 2;
    // kde-server-decoration.xml org_kde_kwin_server_decoration.mode: None 0, Client 1, Server 2.
    EXPECT_EQ(gf::chrome::kXdgModeClientSide, 1U);
    EXPECT_EQ(gf::chrome::kXdgModeServerSide, 2U);
    EXPECT_EQ(gf::chrome::kKdeModeClient, 1U);
    EXPECT_EQ(gf::chrome::kKdeModeServer, 2U);
}

// The review of 3ca47a4b (nested at 1.25): imv (no decoration manager bound) and foot -o csd.preferred=client (xdg client_side,
// then Hyprland's server_side answer taken) were tagged and lost every title bar. A window the plugin tags must draw its own.
TEST(ClientChromeDecoration, OnlyARequestThatProvesABarOfItsOwnTagsTheWindow) {
    using gf::chrome::DecorationRequest;
    using gf::chrome::drawsOwnTitlebar;
    EXPECT_TRUE(drawsOwnTitlebar(DecorationRequest{.kdeObject = true, .kdeRequested = 1, .managerBound = true, .clientHasObject = true}))
        << "KDE client: a GTK header bar";
    EXPECT_TRUE(drawsOwnTitlebar(DecorationRequest{.managerBound = true, .framed = true}))
        << "a manager bound, no object in the client, its own frame drawn: Telegram's frameless window and its shadow margins";
}

// The rc7 audit (R7-REQ-01, R7-UX-01; owner 2026-11-08: not accepted for 1.0): a Qt frameless window that draws nothing was
// tagged for its negotiation alone (a manager bound, no decoration object) and had neither a bar of its own nor the plugin's.
// Qt negotiates the same for Telegram, which draws its own bar; what sets them apart is the frame: Telegram's lib_ui draws its
// shadow and sets QtWayland's custom margins, so its xdg window geometry lies inside its surface.
TEST(ClientChromeDecoration, AFramelessWindowThatDrawsNothingKeepsThePluginsTitlebar) {
    using gf::chrome::DecorationRequest;
    using gf::chrome::drawsOwnTitlebar;
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.managerBound = true}))
        << "a manager bound, no decoration object, no frame of its own: a Qt frameless window that draws nothing";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.managerBound = true, .clientHasObject = true, .framed = true}))
        << "framed, but the client holds a decoration object not found for this window: nothing proved";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.framed = true})) << "framed without a manager bound: no negotiation proves a bar";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.xdgObject = true, .xdgRequested = 2, .managerBound = true, .clientHasObject = true, .framed = true}))
        << "a frame does not outweigh a server_side request";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.xdgObject = true, .xdgRequested = 1, .managerBound = true, .clientHasObject = true, .framed = true}))
        << "nor an xdg client_side request (Chromium's --app windows stay the plugin's; Chromium is P9c's, by its mark)";
}

TEST(ClientChromeDecoration, AFrameIsAWindowGeometryInsideItsSurface) {
    using gf::chrome::FrameRead;
    using gf::chrome::frameRead;
    using gf::titlebar::Rect;
    EXPECT_EQ(frameRead(Rect{16, 16, 420, 260}, 452, 292), FrameRead::Inside) << "shadow margins on every side (lib_ui, GTK CSD)";
    EXPECT_EQ(frameRead(Rect{0, 0, 420, 260}, 420, 280), FrameRead::Inside) << "a margin on one side only";
    EXPECT_EQ(frameRead(Rect{2, 0, 418, 260}, 420, 260), FrameRead::Inside) << "kFrameInsetMin exactly";
    EXPECT_EQ(frameRead(Rect{0, 0, 420, 260}, 420, 260), FrameRead::Whole) << "the whole surface: Qt without custom margins, foot";
    EXPECT_EQ(frameRead(Rect{1, 1, 419, 259}, 421, 261), FrameRead::Whole) << "under kFrameInsetMin: a rounding, not a frame";
    EXPECT_EQ(frameRead(Rect{}, 420, 260), FrameRead::Unknown) << "never set: nothing proved";
    EXPECT_EQ(frameRead(Rect{16, 16, 420, 260}, 0, 0), FrameRead::Unknown) << "no surface size yet";
    EXPECT_EQ(frameRead(Rect{-10, 0, 440, 260}, 420, 260), FrameRead::Unknown) << "reaches outside the surface";
    EXPECT_EQ(frameRead(Rect{0, 0, 1904, 1040}, 420, 260), FrameRead::Unknown)
        << "a growing window's new geometry before its buffer (zooming to Fill): nothing proved";
    EXPECT_EQ(frameRead(Rect{16, 16, 420, 260}, std::numeric_limits<double>::quiet_NaN(), 292), FrameRead::Unknown) << "an unknown size";
}

// Review of c36220a3: QtWayland sends a shrinking window's new geometry before the buffer of that size, so one commit in between
// reads Inside for a frameless window that draws nothing (leaving Fill at scale 1: geometry 420x260 on the 1904x1040 buffer).
// Kept for the window's life, as c36220a3 did, that one read would have taken its only bar away for good (R7-REQ-01 again).
TEST(ClientChromeDecoration, AShrinkingWindowsGeometryBeforeItsBufferDoesNotTagIt) {
    using gf::chrome::CFrameEvidence;
    using gf::chrome::FrameRead;
    using gf::chrome::frameRead;
    using gf::titlebar::Rect;
    CFrameEvidence e;
    e.atMap(frameRead(Rect{0, 0, 420, 260}, 420, 260), true);
    EXPECT_FALSE(e.framed()) << "a frameless window that draws nothing, at its map";
    EXPECT_FALSE(e.onCommit(frameRead(Rect{0, 0, 1904, 1040}, 420, 260), false)) << "zooming: the geometry first (Unknown)";
    EXPECT_FALSE(e.onCommit(frameRead(Rect{0, 0, 1904, 1040}, 1904, 1040), true)) << "zoomed: its buffer";
    EXPECT_FALSE(e.onCommit(frameRead(Rect{0, 0, 420, 260}, 1904, 1040), false)) << "leaving Fill: the geometry before the buffer";
    EXPECT_FALSE(e.framed()) << "one Inside read tags nothing";
    EXPECT_FALSE(e.onCommit(frameRead(Rect{0, 0, 420, 260}, 420, 260), false)) << "its buffer of that size";
    EXPECT_FALSE(e.framed());
    for (int step = 0; step < 5; ++step) { // an interactive shrink: each step's geometry before its buffer
        const double w = 400.0 - (step * 10.0);
        e.onCommit(frameRead(Rect{0, 0, w, 250}, w + 10.0, 250), false);
        e.onCommit(frameRead(Rect{0, 0, w, 250}, w, 250), false);
    }
    EXPECT_FALSE(e.framed()) << "a resize never tags it either";
}

TEST(ClientChromeDecoration, AFrameDrawnSinceTheMapOrForTwoCommitsTagsTheWindow) {
    using gf::chrome::CFrameEvidence;
    using gf::chrome::FrameRead;
    CFrameEvidence atMap;
    atMap.atMap(FrameRead::Inside, true);
    EXPECT_TRUE(atMap.framed()) << "Telegram: its first buffer already has its shadow margins";
    EXPECT_TRUE(atMap.kept());
    CFrameEvidence later;
    later.atMap(FrameRead::Whole, true);
    EXPECT_FALSE(later.onCommit(FrameRead::Inside, false));
    EXPECT_TRUE(later.onCommit(FrameRead::Inside, false)) << "margins set after the map: two commits";
    CFrameEvidence gap;
    gap.atMap(FrameRead::Unknown, true);
    EXPECT_FALSE(gap.framed()) << "nothing proved at the map";
    EXPECT_FALSE(gap.onCommit(FrameRead::Inside, false));
    EXPECT_FALSE(gap.onCommit(FrameRead::Unknown, false)) << "an Unknown read neither counts nor breaks the run";
    EXPECT_TRUE(gap.onCommit(FrameRead::Inside, false));
}

// frameless_chrome.sh F3 then F6 (integrator's nested run of 74e35ae6, scale 1): the fixture, a QtWayland frameless window with
// its own bar and 16 px custom margins, mapped with its margins (Inside), was maximized by Hyprland's dispatcher (its margins
// dropped: Whole) and restored; it came back without its margins (the capture: its bar at the window's left edge, 452 px
// wide), so every later commit read Whole, and the move and raise of F6 brought the second one: the two-reads rule took its
// tag and the plugin's bar came over its own. A frame of the first buffer is the window's for its life.
TEST(ClientChromeDecoration, AFrameOfTheFirstBufferSurvivesAZoomAndMarginsThatDoNotComeBack) {
    using gf::chrome::CFrameEvidence;
    using gf::chrome::FrameRead;
    for (const bool marginsBack : {false, true}) {
        CFrameEvidence e;
        e.atMap(FrameRead::Inside, true);
        EXPECT_FALSE(e.onCommit(FrameRead::Inside, false)) << "a repaint before the zoom";
        EXPECT_FALSE(e.onCommit(FrameRead::Unknown, true)) << "maximized: the geometry before the buffer (it grows)";
        EXPECT_FALSE(e.onCommit(FrameRead::Whole, true)) << "maximized: no margins";
        EXPECT_FALSE(e.onCommit(FrameRead::Whole, true));
        EXPECT_FALSE(e.onCommit(marginsBack ? FrameRead::Inside : FrameRead::Whole, false)) << "restored";
        EXPECT_FALSE(e.onCommit(marginsBack ? FrameRead::Inside : FrameRead::Whole, false)) << "moved";
        EXPECT_FALSE(e.onCommit(marginsBack ? FrameRead::Inside : FrameRead::Whole, false)) << "raised (activated)";
        EXPECT_TRUE(e.framed()) << (marginsBack ? "margins back" : "margins never back") << ": still its own bar, one bar";
    }
}

TEST(ClientChromeDecoration, AFrameSeenOnlyAfterTheMapIsKeptOnceSustainedAndElseTwoBareCommitsRemoveIt) {
    using gf::chrome::CFrameEvidence;
    using gf::chrome::FrameRead;
    CFrameEvidence brief;
    brief.atMap(FrameRead::Whole, true);
    EXPECT_FALSE(brief.onCommit(FrameRead::Inside, false));
    EXPECT_TRUE(brief.onCommit(FrameRead::Inside, false)) << "two Inside reads: framed";
    EXPECT_FALSE(brief.kept()) << "two reads could still be a transient pair";
    for (int i = 0; i < 3; ++i)
        EXPECT_FALSE(brief.onCommit(FrameRead::Whole, true)) << "zoomed: dropped shadow, not counted";
    EXPECT_TRUE(brief.framed());
    EXPECT_FALSE(brief.onCommit(FrameRead::Whole, false)) << "back from Fill, one commit before its margins return";
    EXPECT_FALSE(brief.onCommit(FrameRead::Inside, false));
    EXPECT_TRUE(brief.framed()) << "keeps its tag";
    EXPECT_FALSE(brief.onCommit(FrameRead::Whole, false));
    EXPECT_TRUE(brief.onCommit(FrameRead::Whole, false)) << "two bare commits while floating: the plugin's bar again";
    EXPECT_FALSE(brief.framed());

    CFrameEvidence sustained;
    sustained.atMap(FrameRead::Whole, true);
    for (int i = 0; i < 4; ++i)
        sustained.onCommit(FrameRead::Inside, false);
    EXPECT_TRUE(sustained.kept()) << "four consecutive Inside reads: no transient lasts that long, a frame of its own";
    sustained.onCommit(FrameRead::Whole, false);
    sustained.onCommit(FrameRead::Whole, false);
    EXPECT_TRUE(sustained.framed());

    CFrameEvidence reload;
    reload.atMap(FrameRead::Inside, false);
    EXPECT_TRUE(reload.framed()) << "the plugin started over a mapped window with a frame";
    EXPECT_FALSE(reload.kept()) << "not its first buffer: it could be a commit between a geometry and its buffer";
    reload.onCommit(FrameRead::Whole, false);
    EXPECT_TRUE(reload.onCommit(FrameRead::Whole, false)) << "so two bare commits give a window that draws nothing its controls back";
}

// The accepted exception of "decided at the first buffer, kept for life" (delta review of 364b812d; ADR-0015 amendment
// 2026-11-08): a window that declares a frame at its first buffer and then draws nothing, a splash screen with a shadow that
// becomes a plain window in the same toplevel or a client with a wrong geometry, stays tagged: no plugin bar: a
// borderless window stays borderless. It reverses the 2026-11-07 "when unsure, the plugin's bar stays" for this case only; keyboard
// close, the Dock's Quit and Force Quit remain.
TEST(ClientChromeDecoration, AcceptedExceptionAWindowFramedAtItsFirstBufferThatThenDrawsNothingStaysTagged) {
    using gf::chrome::CFrameEvidence;
    using gf::chrome::FrameRead;
    CFrameEvidence e;
    e.atMap(FrameRead::Inside, true);
    for (int i = 0; i < 20; ++i)
        EXPECT_FALSE(e.onCommit(FrameRead::Whole, false)) << "bare for good while floating";
    EXPECT_TRUE(e.framed()) << "accepted: tagged, no plugin bar";
    EXPECT_TRUE(e.kept());
}

TEST(ClientChromeDecoration, ThreeInsideReadsAfterABareMapAreNotKept) {
    using gf::chrome::CFrameEvidence;
    using gf::chrome::FrameRead;
    using gf::chrome::kFrameReadsToKeep;
    static_assert(kFrameReadsToKeep == 4, "the boundary this test pins");
    CFrameEvidence e;
    e.atMap(FrameRead::Whole, true);
    for (int i = 0; i < 3; ++i)
        e.onCommit(FrameRead::Inside, false);
    EXPECT_TRUE(e.framed()) << "framed after two";
    EXPECT_FALSE(e.kept()) << "three reads are not four";
    e.onCommit(FrameRead::Whole, false);
    EXPECT_TRUE(e.onCommit(FrameRead::Whole, false)) << "still removable: two bare commits";
    EXPECT_FALSE(e.framed());
}

// Accepted trade-off (ADR-0015 amendment 2026-11-08, two bars): a frameless app with margins that maps already zoomed or in full
// screen shows no frame at its first buffer; it gets the plugin's bar above its own until two consecutive commits show its
// margins, and keeps it as long as they never come back.
TEST(ClientChromeDecoration, AWindowMappedZoomedWithoutItsMarginsGetsThePluginsBarUntilTheyCome) {
    using gf::chrome::CFrameEvidence;
    using gf::chrome::FrameRead;
    CFrameEvidence e;
    e.atMap(FrameRead::Whole, true);
    for (int i = 0; i < 3; ++i)
        EXPECT_FALSE(e.onCommit(FrameRead::Whole, true)) << "zoomed: no frame at its first buffer, none since";
    EXPECT_FALSE(e.framed()) << "accepted: two bars while its margins stay away";
    EXPECT_FALSE(e.onCommit(FrameRead::Inside, false)) << "unzoomed, its margins back";
    EXPECT_TRUE(e.onCommit(FrameRead::Inside, false)) << "two commits with them: one bar";
}

// Accepted trade-off (ADR-0015 amendment 2026-11-08, two bars): a window already mapped when the plugin starts or reloads has no
// first buffer seen; its frame stays removable, so if its margins then go for good it gets the plugin's bar above its own.
TEST(ClientChromeDecoration, AWindowSeenOnlyAtThePluginsStartLosesItsTagWhenItsMarginsGo) {
    using gf::chrome::CFrameEvidence;
    using gf::chrome::FrameRead;
    CFrameEvidence e;
    e.atMap(FrameRead::Inside, false);
    EXPECT_TRUE(e.framed()) << "framed at the plugin's start";
    EXPECT_FALSE(e.kept());
    EXPECT_FALSE(e.onCommit(FrameRead::Whole, true)) << "zoomed: not counted";
    EXPECT_FALSE(e.onCommit(FrameRead::Whole, false)) << "restored without its margins";
    EXPECT_TRUE(e.onCommit(FrameRead::Whole, false)) << "accepted: the second bare commit takes its tag (two bars)";
    EXPECT_FALSE(e.framed());
}

TEST(ClientChromeDecoration, ARequestThatProvesNoBarKeepsThePluginsTitlebar) {
    using gf::chrome::DecorationRequest;
    using gf::chrome::drawsOwnTitlebar;
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{})) << "nothing negotiated, no manager bound: imv draws nothing";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.xdgObject = true, .xdgRequested = 1, .managerBound = true, .clientHasObject = true}))
        << "xdg client_side alone: foot -o csd.preferred=client draws nothing under Hyprland (Chromium is P9c's, by its mark)";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.xdgObject = true, .xdgRequested = 2, .managerBound = true, .clientHasObject = true}))
        << "xdg server_side (foot, Qt, SDL, mpv)";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.xdgObject = true, .xdgRequested = 0, .managerBound = true, .clientHasObject = true}))
        << "xdg object, mode left to the compositor";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.kdeObject = true, .kdeRequested = 2, .managerBound = true, .clientHasObject = true}))
        << "KDE server (a GTK window without a header bar)";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.kdeObject = true, .kdeRequested = 0, .managerBound = true, .clientHasObject = true}))
        << "KDE object, never asked (or KDE's none)";
}

// What degrades when Hyprland changes its private decoration containers' meaning (ADR-0015, amendment 2026-11-07): the lookups
// miss, and a window whose client holds any decoration object keeps the plugin's titlebar; only a client with none is tagged.
TEST(ClientChromeDecoration, AnObjectNotFoundForTheWindowKeepsThePluginsTitlebar) {
    using gf::chrome::DecorationRequest;
    using gf::chrome::drawsOwnTitlebar;
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.managerBound = true, .clientHasObject = true}))
        << "the client holds an object not found for this window: another of its windows, or a changed private map";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.clientHasObject = true})) << "an object without its manager: nothing proved";
}

TEST(ClientChromeDecoration, AKdeClientRequestIsAHeaderBarWhateverTheXdgSide) {
    using gf::chrome::DecorationRequest;
    using gf::chrome::drawsOwnTitlebar;
    EXPECT_FALSE(drawsOwnTitlebar(
        DecorationRequest{.xdgObject = true, .xdgRequested = 1, .kdeObject = true, .kdeRequested = 2, .managerBound = true, .clientHasObject = true}));
    EXPECT_TRUE(drawsOwnTitlebar(
        DecorationRequest{.xdgObject = true, .xdgRequested = 2, .kdeObject = true, .kdeRequested = 1, .managerBound = true, .clientHasObject = true}));
}

// P9c (Omarchy 4.6: every Chromium profile on "Use system title bar and borders", and no controls at all while the class rule
// withheld the plugin's capsule). Measured nested with Chromium 159: its own frame asks client_side, the system title bar
// asks server_side. On a marked window the request alone decides, so it has one set of controls in either mode.
TEST(ClientChromeDecoration, AMarkedBrowserDrawsItsOwnBarExactlyWhileItAsksClientSide) {
    using gf::chrome::DecorationRequest;
    using gf::chrome::drawsOwnTitlebar;
    // What Chromium 159 negotiated: the xdg manager and the KDE manager bound, one xdg object, no KDE object.
    EXPECT_TRUE(drawsOwnTitlebar(DecorationRequest{.xdgObject = true, .xdgRequested = 1, .managerBound = true, .clientHasObject = true, .framed = true,
                                                   .csdChrome = true}))
        << "custom_chrome_frame true: its own frame, its own controls in the tab strip";
    EXPECT_TRUE(drawsOwnTitlebar(DecorationRequest{.xdgObject = true, .xdgRequested = 1, .managerBound = true, .clientHasObject = true, .csdChrome = true}))
        << "its own frame zoomed or tiled, where it drops its shadow inset: still its own controls";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.xdgObject = true, .xdgRequested = 2, .managerBound = true, .clientHasObject = true, .csdChrome = true}))
        << "custom_chrome_frame false (Omarchy 4.6): the system title bar, the plugin's capsule";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.xdgObject = true, .xdgRequested = 2, .managerBound = true, .clientHasObject = true, .framed = true,
                                                    .csdChrome = true}))
        << "server_side outweighs a frame read (a commit caught between its two modes)";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.xdgObject = true, .xdgRequested = 0, .managerBound = true, .clientHasObject = true, .csdChrome = true}))
        << "a mode left to the compositor proves no frame: the capsule";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.xdgObject = true, .xdgRequested = 3, .managerBound = true, .clientHasObject = true, .csdChrome = true}))
        << "an unknown mode proves nothing: the capsule";
}

// Chromium's Picture in picture: no app id, a localized title (measured: "Picture in picture", "Mode PIP
// (Picture-in-Picture)", "Bild im Bild", "Imagen en imagen"), client_side in both modes, its own buttons. It shares the
// browser's Wayland connection, whose windows carry the mark.
TEST(ClientChromeDecoration, AWindowWithoutAppIdOfAMarkedBrowsersClientIsMarkedToo) {
    using gf::chrome::csdChrome;
    EXPECT_TRUE(csdChrome(true, false, false)) << "the session rule's mark";
    EXPECT_TRUE(csdChrome(true, true, false)) << "the mark on a window without an app id";
    EXPECT_TRUE(csdChrome(false, true, true)) << "Picture in picture: no app id, its browser's window is marked, whatever its title";
    EXPECT_FALSE(csdChrome(false, false, true)) << "an app id of its own (a --app web app of the same browser): not marked";
    EXPECT_FALSE(csdChrome(false, true, false)) << "no app id, no marked window in its client (another program): not marked";
    EXPECT_FALSE(csdChrome(false, false, false));
}

// Negative controls: the mark changes nothing else, and nothing but the mark turns client_side into a bar of its own.
TEST(ClientChromeDecoration, TheCsdMarkDecidesOnlyForAMarkedWindowWithAnXdgObject) {
    using gf::chrome::DecorationRequest;
    using gf::chrome::drawsOwnTitlebar;
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.xdgObject = true, .xdgRequested = 1, .managerBound = true, .clientHasObject = true, .framed = true}))
        << "unmarked: client_side still proves nothing (foot -o csd.preferred=client, a Chromium --app window)";
    EXPECT_FALSE(drawsOwnTitlebar(DecorationRequest{.managerBound = true, .csdChrome = true}))
        << "marked without an xdg object: the general rules, a frameless window that draws nothing keeps the plugin's titlebar";
    EXPECT_TRUE(drawsOwnTitlebar(DecorationRequest{.managerBound = true, .framed = true, .csdChrome = true}))
        << "marked without an xdg object: the general rules, a framed one without any object draws its own";
    EXPECT_TRUE(drawsOwnTitlebar(
        DecorationRequest{.xdgObject = true, .xdgRequested = 2, .kdeObject = true, .kdeRequested = 1, .managerBound = true, .clientHasObject = true, .csdChrome = true}))
        << "a KDE client request is a header bar first, marked or not";
}

TEST(ClientChromeDecoration, TheDecorationInterfacesAreTheProtocolsNames) {
    using gf::chrome::DecorationInterface;
    using gf::chrome::decorationInterface;
    EXPECT_EQ(decorationInterface("zxdg_decoration_manager_v1"), DecorationInterface::XdgManager);
    EXPECT_EQ(decorationInterface("org_kde_kwin_server_decoration_manager"), DecorationInterface::KdeManager);
    EXPECT_EQ(decorationInterface("zxdg_toplevel_decoration_v1"), DecorationInterface::Object);
    EXPECT_EQ(decorationInterface("org_kde_kwin_server_decoration"), DecorationInterface::Object);
    EXPECT_EQ(decorationInterface("xdg_wm_base"), DecorationInterface::Other);
    EXPECT_EQ(decorationInterface("zxdg_decoration_manager_v2"), DecorationInterface::Other) << "exact names";
    EXPECT_EQ(decorationInterface(""), DecorationInterface::Other);
}

TEST(ClientChromeDecoration, TheDecorationKeyIsAnyLiveToplevel) {
    using gf::chrome::toplevelCandidate;
    EXPECT_TRUE(toplevelCandidate("xdg_toplevel", true)) << "any version: xdg-decoration does not need v5";
    EXPECT_FALSE(toplevelCandidate("xdg_toplevel", false)) << "being destroyed: never handed to fromResource";
    EXPECT_FALSE(toplevelCandidate("xdg_popup", true));
    EXPECT_FALSE(toplevelCandidate("zxdg_toplevel_decoration_v1", true));
}

TEST(ClientChromeDecoration, ThePluginOnlyEverRemovesTheTagItAdded) {
    using gf::chrome::TagChange;
    using gf::chrome::tagChange;
    EXPECT_EQ(tagChange(true, false, false), TagChange::Add) << "draws its own, untagged: the plugin tags it";
    EXPECT_EQ(tagChange(true, true, false), TagChange::None) << "already tagged by a session rule";
    EXPECT_EQ(tagChange(true, true, true), TagChange::None) << "already tagged by the plugin";
    EXPECT_EQ(tagChange(false, true, true), TagChange::Remove) << "switched to server-side decorations: the plugin's tag goes";
    EXPECT_EQ(tagChange(false, true, false), TagChange::None) << "the per-app fallback rule's tag is never removed";
    EXPECT_EQ(tagChange(false, false, false), TagChange::None);
    EXPECT_EQ(tagChange(false, false, true), TagChange::None) << "the plugin's tag already gone: nothing to remove";
}

// ---- P2 ----

TEST(ClientChromeFeature, AdvertisedOnlyWhenItsListenersAreRegistered) {
    using namespace gf::gfc;
    EXPECT_EQ(capabilitiesJson(features(false, false, false, false, false, false, false, false, false, false, false, false, false, true)),
              R"({"v":"gfc/1","type":"capabilities","features":["decorations","client-chrome"]})");
    EXPECT_EQ(capabilitiesJson(features(true, true, false, false, false, false, false, false, false, false, false, false, true, true)),
              R"({"v":"gfc/1","type":"capabilities","features":["decorations","minimize","config","appearance","client-chrome"]})");
    EXPECT_EQ(capabilitiesJson(features(true, true, true, true, true, true, true, true, true, true, true, true, true, false)).find("client-chrome"),
              std::string::npos);
    EXPECT_EQ(kFeatureClientChrome, "client-chrome") << "the name the shell's ClientChrome.js FEATURE waits for";
}

// ---- P3 ----

TEST(ClientChromeBand, NoTitlebarBandAboveSuchAWindow) {
    EXPECT_EQ(band(true), 0.0);
    EXPECT_EQ(band(false), gf::theme::kTitlebarHeight);
}

// TL33, step 6e (ADR-0036 D73): a Split View member's titlebar is away, so its half is filled from the output's top edge.
TEST(ClientChromeBand, NoBandAboveASplitViewMember) {
    EXPECT_EQ(band(false, true), 0.0) << "a member: its bar is away";
    EXPECT_EQ(band(true, true), 0.0);
    EXPECT_EQ(band(false, false), gf::theme::kTitlebarHeight) << "an ordinary window keeps its band";
    EXPECT_EQ(band(true, false), 0.0) << "client chrome, as before";
}

TEST(ClientChromeBand, StagesThumbnailOfSuchAWindowHasNoBand) {
    using namespace gf::stages;
    const Box                 tile{16, 120, 180, 130};
    const std::vector<Box>    surfaces{{500, 300, 700, 500}};
    const std::vector<double> none{band(true)};
    const auto                r = thumbRects(tile, surfaces, none);
    ASSERT_EQ(r.size(), 1U);
    const double s = std::min(180.0 / 700, 130.0 / 500);
    EXPECT_NEAR(r[0].w, 700 * s, 1e-9) << "fitted on the surface alone";
    EXPECT_NEAR(r[0].y, tile.y + ((130 - (500 * s)) / 2), 1e-9) << "centred with no band above it";
    const auto withBar = thumbRects(tile, surfaces);
    EXPECT_LT(withBar[0].h, r[0].h) << "a window with the plugin's strip is fitted with its band, so it is smaller";
}

TEST(ClientChromeBand, StagesBandsArePerWindowAndBadValuesFallBack) {
    using namespace gf::stages;
    const Box                 tile{0, 0, 300, 300};
    const std::vector<Box>    surfaces{{0, 0, 200, 100}, {0, 0, 200, 100}, {0, 0, 200, 100}};
    const std::vector<double> bands{0.0, std::nan(""), -5.0}; // the client-chrome window first, then two invalid bands
    const auto                r     = thumbRects(tile, surfaces, bands);
    const auto                plain = thumbRects(tile, surfaces);
    ASSERT_EQ(r.size(), 3U);
    EXPECT_NE(r[0].y, plain[0].y) << "band 0 for the first window";
    EXPECT_EQ(r[1], plain[1]) << "NaN: the titlebar band";
    EXPECT_EQ(r[2], plain[2]) << "negative: the titlebar band";
    const std::vector<double> shortList{0.0};
    EXPECT_EQ(thumbRects(tile, surfaces, shortList)[2], plain[2]) << "a shorter list: the titlebar band for the rest";
}

TEST(ClientChromeBand, StripTargetsPassTheBandsOn) {
    using namespace gf::stages;
    const std::vector<Box>    tiles{{16, 120, 180, 130}};
    const std::vector<Box>    surfaces{{500, 300, 700, 500}};
    const std::vector<double> none{0.0};
    const Box                 monitor{0, 0, 1920, 1080};
    const auto                t = stripTargets(0, tiles, false, false, monitor, surfaces, none);
    ASSERT_EQ(t.size(), 1U);
    EXPECT_EQ(t[0].to, thumbRects(tiles[0], surfaces, none)[0]);
}

// ---- P4 ----

TEST(ClientChromeZoomedDrag, AMoveRequestAnswersTheRecordedPressOfTheSameWindow) {
    const ZoomedPress press{.window = 0xabc, .zoomed = {0, 30, 1920, 1050}, .x = 960, .y = 56, .timeMs = 1000};
    EXPECT_TRUE(moveAnswersPress(press, 0xabc, true, 1010));
    EXPECT_TRUE(moveAnswersPress(press, 0xabc, true, 1000 + kMovePressMaxAgeMs));
    EXPECT_FALSE(moveAnswersPress(press, 0xdef, true, 1010)) << "another window";
    EXPECT_FALSE(moveAnswersPress(press, 0xabc, false, 1010)) << "the button was released";
    EXPECT_FALSE(moveAnswersPress(press, 0xabc, true, 1001 + kMovePressMaxAgeMs)) << "too late";
    EXPECT_FALSE(moveAnswersPress(press, 0xabc, true, 999)) << "a clock that went backwards";
    EXPECT_FALSE(moveAnswersPress(std::nullopt, 0xabc, true, 1010)) << "no press recorded";
    EXPECT_FALSE(moveAnswersPress(ZoomedPress{}, 0, true, 0)) << "no window";
}

TEST(ClientChromeZoomedDrag, TheWindowComesBackUnderThePointerAtTheSamePlaceInItsRow) {
    // Zoomed: the surface fills 1920 x 1050 below the menu bar; the press is in the toolbar row, three quarters across.
    const ZoomedPress press{.window = 1, .zoomed = {0, 30, 1920, 1050}, .x = 1440, .y = 56, .timeMs = 0};
    const auto        box = unzoomedBox(press, 800, 500, 1450, 70); // the pointer moved by (10, 14) before the request
    EXPECT_DOUBLE_EQ(box.w, 800);
    EXPECT_DOUBLE_EQ(box.h, 500);
    EXPECT_DOUBLE_EQ(box.x, 1450 - (0.75 * 800)) << "the same horizontal fraction";
    EXPECT_DOUBLE_EQ(box.y, 70 - 26) << "the same height below the top edge: the toolbar row stays under the pointer";
}

TEST(ClientChromeZoomedDrag, APressBelowTheRestoredHeightKeepsThePointerOnTheWindow) {
    const ZoomedPress press{.window = 1, .zoomed = {0, 30, 1920, 1050}, .x = 100, .y = 900, .timeMs = 0};
    const auto        box = unzoomedBox(press, 800, 500, 100, 900);
    EXPECT_DOUBLE_EQ(box.y, 900 - 500) << "never below the restored window";
}

// ---- P6 ----

TEST(ClientChromeZoomLight, OptionClickIsTrueFullScreen) {
    EXPECT_EQ(zoomAction(false, false, false), ZoomAction::Zoom);
    EXPECT_EQ(zoomAction(true, false, false), ZoomAction::Unzoom);
    EXPECT_EQ(zoomAction(false, false, true), ZoomAction::EnterFullscreen);
    EXPECT_EQ(zoomAction(true, false, true), ZoomAction::EnterFullscreen) << "from zoomed too";
    EXPECT_EQ(zoomAction(false, true, false), ZoomAction::LeaveFullscreen);
    EXPECT_EQ(zoomAction(false, true, true), ZoomAction::LeaveFullscreen) << "the light of a full-screen window leaves it";
}

TEST(ClientChromeZoomLight, TheGlyphShowsTheArrowsWhileOptionIsHeld) {
    EXPECT_TRUE(zoomGlyphIsArrows(true, false));
    EXPECT_FALSE(zoomGlyphIsArrows(false, false));
    EXPECT_TRUE(zoomGlyphIsArrows(false, true)) << "the light of a full-screen window leaves it: arrows";
}

// Reviewer, 2026-10-23: a window in full screen had no titlebar, so the pointer had no way out of it (LeaveFullscreen was
// unreachable). The pointer at the top edge reveals the titlebar below the menu bar.
TEST(ClientChromeFullscreenTitlebar, ThePointerAtTheTopEdgeRevealsIt) {
    RevealInput in{.revealable = true, .onMonitor = true, .pointerY = 0.0, .barTop = 30.0, .pressing = false};
    EXPECT_TRUE(nextRevealed(false, in)) << "at the top edge";
    in.pointerY = kRevealEdge;
    EXPECT_TRUE(nextRevealed(false, in));
    in.pointerY = kRevealEdge + 1.0;
    EXPECT_FALSE(nextRevealed(false, in)) << "below the edge: the content's own";
    in.pointerY = 45.0;
    EXPECT_FALSE(nextRevealed(false, in)) << "where the bar would be, coming from below: never revealed";
}

TEST(ClientChromeFullscreenTitlebar, ItStaysWhileThePointerIsOnItAndGoesBelowIt) {
    RevealInput in{.revealable = true, .onMonitor = true, .pointerY = 30.0 + 16.0, .barTop = 30.0, .pressing = false};
    EXPECT_TRUE(nextRevealed(true, in)) << "on the bar, below the menu bar";
    in.pointerY = 5.0;
    EXPECT_TRUE(nextRevealed(true, in)) << "over the menu bar";
    in.pointerY = 30.0 + gf::theme::kTitlebarHeight + kRevealSlack - 0.5;
    EXPECT_TRUE(nextRevealed(true, in)) << "within the slack";
    in.pointerY = 30.0 + gf::theme::kTitlebarHeight + kRevealSlack;
    EXPECT_FALSE(nextRevealed(true, in)) << "below the slack: away";
    in.pressing = true;
    EXPECT_TRUE(nextRevealed(true, in)) << "a press on a light is decided at its release";
    in.pressing   = false;
    in.pointerY   = 0.0;
    in.onMonitor  = false;
    EXPECT_FALSE(nextRevealed(true, in)) << "the pointer went to another monitor";
    in.onMonitor  = true;
    in.revealable = false;
    EXPECT_FALSE(nextRevealed(true, in)) << "the window left full screen";
    in.pressing = true;
    EXPECT_FALSE(nextRevealed(true, in)) << "even during a press";
}

// TL33, step 6e (ADR-0036 D74): each half of a Split View reveals its own bar; the pointer moving across within the band
// hands the bar over to the other half (one menu bar over both).
TEST(ClientChromeSplitTitlebar, EachHalfRevealsItsOwnBar) {
    RevealInput in{.revealable = true, .onMonitor = true, .pointerY = 0.0, .barTop = 30.0, .pressing = false, .inSpan = true, .handOver = false};
    EXPECT_TRUE(nextRevealed(false, in)) << "at the top edge over its half";
    in.inSpan = false;
    EXPECT_FALSE(nextRevealed(false, in)) << "at the top edge over the other half: that half's bar, not this one";
    in.pointerY = 20.0;
    in.inSpan   = true;
    EXPECT_TRUE(nextRevealed(true, in)) << "revealed, the pointer on it";
    in.inSpan = false;
    EXPECT_TRUE(nextRevealed(true, in)) << "in the gap between the halves: still its bar";
    in.overOther = true;
    EXPECT_FALSE(nextRevealed(true, in)) << "the pointer went across to the other half: it goes";
    in.pointerY = 0.0;
    EXPECT_FALSE(nextRevealed(false, in)) << "over the other half at the top edge: that half's bar, not this one";
}

namespace {
    // Two members side by side (the review of #99: an 8 px gap between the halves), the pointer walked along the band from
    // `from` to `to` in `step` px: at every step exactly one bar is revealed, the left one until the pointer is over the
    // right half, the right one from there. Both bars' states come from nextRevealed, each motion seeing the other's state
    // before it (updateReveal's handOver).
    void walkTheGap(double from, double to, double step) {
        constexpr double kLeftEnd = 956.0, kRightStart = 964.0, kWidth = 1920.0, kBarTop = 24.0;
        bool             left = false, right = false;
        const auto       input = [&]([[maybe_unused]] double x, bool inOwn, bool overOther, bool otherRevealed) {
            return RevealInput{.revealable = true, .onMonitor = true, .pointerY = 20.0, .barTop = kBarTop, .pressing = false, .inSpan = inOwn,
                               .handOver = otherRevealed, .overOther = overOther};
        };
        // Revealed first over the left half, at the top edge.
        left = nextRevealed(left, RevealInput{.revealable = true, .onMonitor = true, .pointerY = 0.0, .barTop = kBarTop, .pressing = false, .inSpan = true});
        ASSERT_TRUE(left);
        const int steps = static_cast<int>((to - from) / step);
        for (int i = 0; i <= steps; ++i) {
            const double x = from + (i * step);
            const bool inLeft  = x >= 0 && x < kLeftEnd;
            const bool inRight = x >= kRightStart && x < kWidth;
            const bool l = nextRevealed(left, input(x, inLeft, inRight, right));
            const bool r = nextRevealed(right, input(x, inRight, inLeft, left));
            left  = l;
            right = r;
            EXPECT_EQ(left, x < kRightStart) << "the left bar at x " << x;
            EXPECT_EQ(right, x >= kRightStart) << "the right bar at x " << x;
        }
    }
} // namespace

TEST(ClientChromeSplitTitlebar, TheBarIsHandedOverAcrossTheGapInSmallSteps) {
    walkTheGap(900.0, 1020.0, 4.0);
    walkTheGap(900.0, 1020.0, 12.0);
    walkTheGap(950.0, 970.0, 1.0);
    walkTheGap(940.0, 980.0, 40.0); // one jump over the gap, as before
}

TEST(ClientChromeSplitTitlebar, AndBackTheOtherWay) {
    // Revealed over the right half, walked left in small steps: the right bar until the pointer is over the left half.
    constexpr double kLeftEnd = 956.0, kRightStart = 964.0, kBarTop = 24.0;
    bool             left = false;
    bool             right = nextRevealed(false, RevealInput{.revealable = true, .onMonitor = true, .pointerY = 0.0, .barTop = kBarTop, .pressing = false});
    for (int i = 0; i <= 25; ++i) {
        const double x       = 1000.0 - (i * 4.0); // 1000 down to 900
        const bool   inLeft  = x < kLeftEnd;
        const bool inRight = x >= kRightStart;
        const auto in      = [&](bool own, bool other, bool otherRevealed) {
            return RevealInput{.revealable = true, .onMonitor = true, .pointerY = 20.0, .barTop = kBarTop, .pressing = false, .inSpan = own,
                               .handOver = otherRevealed, .overOther = other};
        };
        const bool l = nextRevealed(left, in(inLeft, inRight, right));
        const bool r = nextRevealed(right, in(inRight, inLeft, left));
        left  = l;
        right = r;
        EXPECT_EQ(right, x >= kLeftEnd) << "the right bar at x " << x;
        EXPECT_EQ(left, x < kLeftEnd) << "the left bar at x " << x;
    }
}

TEST(ClientChromeSplitTitlebar, TheOtherHalfsBarComesAcrossTheBand) {
    RevealInput in{.revealable = true, .onMonitor = true, .pointerY = 20.0, .barTop = 30.0, .pressing = false, .inSpan = true, .handOver = true};
    EXPECT_TRUE(nextRevealed(false, in)) << "the other half's bar is revealed: within the band this one comes";
    in.pointerY = 30.0 + gf::theme::kTitlebarHeight + kRevealSlack - 0.5;
    EXPECT_TRUE(nextRevealed(false, in)) << "within the slack too";
    in.pointerY = 30.0 + gf::theme::kTitlebarHeight + kRevealSlack;
    EXPECT_FALSE(nextRevealed(false, in)) << "below the band: the content's own";
    in.pointerY = 20.0;
    in.handOver = false;
    EXPECT_FALSE(nextRevealed(false, in)) << "no bar revealed on this monitor: only the top edge reveals";
    in.handOver = true;
    in.inSpan   = false;
    EXPECT_FALSE(nextRevealed(false, in)) << "not over its half";
    in.inSpan    = true;
    in.onMonitor = false;
    EXPECT_FALSE(nextRevealed(false, in)) << "not on its monitor";
    in.onMonitor = true;
    in.pointerY  = -1.0;
    EXPECT_FALSE(nextRevealed(false, in)) << "above its monitor";
    in.pointerY   = 20.0;
    in.revealable = false;
    EXPECT_FALSE(nextRevealed(false, in)) << "a window that cannot show it";
}

TEST(ClientChromeSplitTitlebar, APressOnARevealedBarHoldsItAndNoOtherComes) {
    RevealInput in{.revealable = true, .onMonitor = true, .pointerY = 600.0, .barTop = 30.0, .pressing = true, .inSpan = false, .handOver = true};
    EXPECT_TRUE(nextRevealed(true, in)) << "a member dragged by its revealed bar keeps it, wherever the pointer goes";
    in.pointerY = 0.0;
    in.inSpan   = true;
    EXPECT_FALSE(nextRevealed(false, in)) << "the other half's bar does not come during that press, even at the top edge";
}

TEST(ClientChromeFullscreenTitlebar, MinimizeIsUnavailable) {
    EXPECT_TRUE(lightAvailableInFullscreen(gf::titlebar::Button::Close));
    EXPECT_FALSE(lightAvailableInFullscreen(gf::titlebar::Button::Minimize));
    EXPECT_TRUE(lightAvailableInFullscreen(gf::titlebar::Button::Zoom));
}

// TL33, step 6e (ADR-0036 D75): the revealed bar of a Split View member takes its drag as well as its lights.
TEST(ClientChromeSplitTitlebar, ARevealedMembersBarStartsItsDragAwayFromTheLights) {
    using gf::titlebar::HitTarget;
    EXPECT_EQ(revealedPress(HitTarget::DragArea, true), RevealedPress::MemberDrag) << "a member in its half: its drag (D59)";
    EXPECT_EQ(revealedPress(HitTarget::DragArea, false), RevealedPress::Nothing) << "full screen, or a member zoomed: focus only";
    EXPECT_EQ(revealedPress(HitTarget::Zoom, true), RevealedPress::ArmLight) << "the green light leaves the Split View at its release";
    EXPECT_EQ(revealedPress(HitTarget::Close, true), RevealedPress::ArmLight);
    EXPECT_EQ(revealedPress(HitTarget::Close, false), RevealedPress::ArmLight) << "full screen's lights, as before";
    EXPECT_EQ(revealedPress(HitTarget::Zoom, false), RevealedPress::ArmLight);
    EXPECT_EQ(revealedPress(HitTarget::Minimize, true), RevealedPress::Nothing) << "minimize is inert (D56), never a drag";
    EXPECT_EQ(revealedPress(HitTarget::Minimize, false), RevealedPress::Nothing);
    EXPECT_EQ(revealedPress(HitTarget::None, true), RevealedPress::Nothing) << "off the bar";
}

// ADR-0040 step 1b's review: a window of fixed size drawn with the plugin's titlebar showed a live zoom light and a click
// zoomed it. Its zoom light is disabled (the window cannot be resized), unless it is zoomed
// or in full screen already (the light brings it back, as the menu's Unzoom and Exit Full Screen); its other lights are not.
TEST(ClientChromeFixedSize, TheZoomLightOfAWindowOfFixedSizeIsDisabled) {
    using gf::titlebar::Button;
    EXPECT_FALSE(lightAvailable(Button::Zoom, false, true, false)) << "fixed size, as it is";
    EXPECT_TRUE(lightAvailable(Button::Zoom, false, true, true)) << "fixed size but zoomed: Unzoom";
    EXPECT_TRUE(lightAvailable(Button::Zoom, true, true, true)) << "fixed size in full screen: Exit Full Screen";
    EXPECT_TRUE(lightAvailable(Button::Zoom, false, false, false)) << "a resizable window";
    EXPECT_TRUE(lightAvailable(Button::Close, false, true, false));
    EXPECT_TRUE(lightAvailable(Button::Minimize, false, true, false));
    EXPECT_FALSE(lightAvailable(Button::Minimize, true, false, true)) << "full screen keeps its rule";
    EXPECT_TRUE(lightAvailable(Button::Close, true, false, true));
}

TEST(ClientChromeFullscreenTitlebar, OnlyThePressesOnTheBarHaveTheirReleaseCancelled) {
    constexpr uint32_t kLeft  = 0x110;
    constexpr uint32_t kRight = 0x111;
    CRevealPresses     p;
    p.onPress(kLeft, true);
    EXPECT_TRUE(p.pressing());
    EXPECT_FALSE(p.takeRelease(kRight)) << "another button's release is Hyprland's";
    EXPECT_TRUE(p.takeRelease(kLeft)) << "the bar's press: its release is cancelled too";
    EXPECT_FALSE(p.pressing());
    EXPECT_FALSE(p.takeRelease(kLeft)) << "only once";

    p.onPress(kLeft, false);
    EXPECT_FALSE(p.takeRelease(kLeft)) << "a press elsewhere: Hyprland records it and gets its release";
}

TEST(ClientChromeFullscreenTitlebar, ALostReleaseIsForgottenAtTheNextPress) {
    constexpr uint32_t kLeft = 0x110;
    CRevealPresses     p;
    p.onPress(kLeft, true); // its release never comes (the device went away)
    p.onPress(kLeft, false);
    EXPECT_FALSE(p.takeRelease(kLeft)) << "the release of a press Hyprland recorded is never cancelled";
    EXPECT_FALSE(p.pressing());
    p.onPress(kLeft, true);
    p.reset();
    EXPECT_FALSE(p.pressing());
}

// Review of part B, 2026-10-24: a button already held when the plugin loads must not be mistaken for nothing held.
TEST(ClientChromeFullscreenTitlebar, HeldButtonsAreUnknownUntilHyprlandHoldsNone) {
    constexpr uint32_t kLeft  = 0x110;
    constexpr uint32_t kRight = 0x111;
    CHeldButtons       held;
    EXPECT_FALSE(held.mayTake(kLeft, false)) << "just loaded, Hyprland holds something: unknown, refused";
    EXPECT_FALSE(held.known());
    EXPECT_TRUE(held.mayTake(kLeft, true)) << "Hyprland holds nothing: known from here";
    held.observe(kRight, true);
    EXPECT_TRUE(held.mayTake(kLeft, false)) << "another button held";
    EXPECT_FALSE(held.mayTake(kRight, false)) << "the same button held by another device: refused";
    held.observe(kRight, false);
    EXPECT_TRUE(held.mayTake(kRight, false));
    held.observe(kLeft, true); // its release lost (a device that went away): Hyprland keeps it too
    EXPECT_FALSE(held.mayTake(kLeft, false));
    EXPECT_TRUE(held.mayTake(kLeft, true)) << "Hyprland holds nothing again: the record starts over";
    held.reset();
    EXPECT_FALSE(held.mayTake(kLeft, false)) << "reset: unknown again";
}

TEST(ClientChromeZoomLight, TheArrowsAreTwoTrianglesAtOppositeCorners) {
    using namespace gf::titlebar;
    const int  n    = 16;
    const auto mask = glyphMask(Button::Zoom, n, 0.12 * 14, true);
    ASSERT_EQ(mask.size(), static_cast<size_t>(n * n));
    const auto at = [&](int x, int y) { return mask[(static_cast<size_t>(y) * n) + static_cast<size_t>(x)]; };
    EXPECT_EQ(at(0, n - 1), 255) << "bottom-left corner filled";
    EXPECT_EQ(at(n - 1, 0), 255) << "top-right corner filled";
    EXPECT_EQ(at(0, 0), 0) << "top-left corner empty";
    EXPECT_EQ(at(n - 1, n - 1), 0) << "bottom-right corner empty";
    EXPECT_EQ(at(n / 2, n / 2), 0) << "the middle is empty: two arrows, not a block";
    for (int y = 0; y < n; ++y) {
        for (int x = 0; x < n; ++x)
            EXPECT_EQ(at(x, y), at(n - 1 - x, n - 1 - y)) << "point symmetry at " << x << "," << y;
    }
    EXPECT_NE(glyphMask(Button::Zoom, n, 0.12 * 14, false), mask) << "the square without Alt";
    EXPECT_EQ(glyphMask(Button::Close, n, 0.12 * 14, true), glyphMask(Button::Close, n, 0.12 * 14)) << "only the zoom light changes";
}

// ---- P7 ----

TEST(ClientChromeTokens, ThePluginsCapsuleIsTheAppsCapsule) {
    namespace t = gf::theme::tokens;
    using namespace gf::theme;
    EXPECT_EQ(kTitlebarHeight, t::kWindowTitlebarHeight);
    EXPECT_EQ(kCapsuleHeight, t::kWindowCapsuleHeight);
    EXPECT_EQ(kCapsuleButton, t::kWindowCapsuleButtonSize);
    EXPECT_EQ(kCapsulePadding, t::kWindowCapsulePadding);
    EXPECT_EQ(kCapsuleGap, t::kWindowCapsuleGap);
    EXPECT_EQ(kCapsuleInset, t::kWindowCapsuleInsetTitlebar);
    EXPECT_EQ(kCapsuleRadius, t::kWindowCapsuleRadius);
    EXPECT_EQ(kTitlePadding, t::kWindowTitleGap);
    EXPECT_EQ(kGlyphSize, t::kWindowCapsuleGlyphSize);
    EXPECT_EQ(kGlyphStroke, t::kWindowCapsuleGlyphStroke);
    const auto same = [](const Rgba& c, uint32_t hex) {
        const Rgba want = fromHex(hex);
        return c.r == want.r && c.g == want.g && c.b == want.b;
    };
    EXPECT_TRUE(same(kCloseColor, t::kWindowCloseColor));
    EXPECT_TRUE(same(kCloseGlyphColor, t::kWindowCapsuleCloseGlyph));
    EXPECT_TRUE(same(kDefaultAccent, t::kWindowZoomColor));
}

// ADR-0036 D78, ADR-0015 Q4 amended (opus review of fix/zoom-is-fill: Settings' own green light glued the window in
// Hyprland's maximized mode while Window > Zoom filled it): while window-tiling is advertised the plugin owns a
// client-chrome window's maximize requests (Zoom is Fill); otherwise Hyprland's own, as before (gate C2).
TEST(ClientChromeZoom, ThePluginOwnsAClientChromeMaximizeOnlyWithWindowTiling) {
    using gf::chrome::ownsMaximize;
    EXPECT_TRUE(ownsMaximize(true, true, true));
    EXPECT_FALSE(ownsMaximize(true, false, true)) << "no window-tiling (a degraded plugin): Hyprland's maximized mode";
    EXPECT_FALSE(ownsMaximize(false, true, true)) << "the bridge stopped (unload): Hyprland's maximized mode";
    EXPECT_FALSE(ownsMaximize(true, true, false)) << "not client chrome: its maximize stays whatever the session rules say";
}

TEST(ClientChromeZoom, TheEchoAfterFullScreenIsSwallowedForABoundedTime) {
    using gf::chrome::kMaximizeEchoMs;
    using gf::chrome::maximizeEcho;
    EXPECT_FALSE(maximizeEcho(0, 5000)) << "never left full screen";
    EXPECT_TRUE(maximizeEcho(5000, 5000));
    EXPECT_TRUE(maximizeEcho(5000, 5000 + kMaximizeEchoMs));
    EXPECT_FALSE(maximizeEcho(5000, 5001 + kMaximizeEchoMs)) << "a later request is the user's zoom";
    EXPECT_FALSE(maximizeEcho(5000, 4999)) << "a clock that went back counts as no echo";
}

// Audit of 2026-12-25, A2b-04: a GTK 4 application closed while it believed it was enlarged opens without its frame the next time.
TEST(ClientChromeDecoration, AnApplicationSeenWithItsFrameKeepsItsOneTitleBar) {
    CFrameEvidence first;
    first.atMap(FrameRead::Whole, true);
    EXPECT_FALSE(first.framed()) << "never seen with a frame: nothing proves it draws one";
    // Told for a moment that it is not maximized, it shows its shadow: proved at once, and kept when the shadow goes again.
    first.prove();
    EXPECT_TRUE(first.framed());
    EXPECT_FALSE(first.onCommit(FrameRead::Whole, false));
    EXPECT_FALSE(first.onCommit(FrameRead::Whole, false));
    EXPECT_TRUE(first.framed());
    CFrameEvidence next;
    next.atMap(FrameRead::Whole, true, true);
    EXPECT_TRUE(next.framed()) << "the same application again: from its first buffer";
    EXPECT_TRUE(next.kept());
}

// A2b-04: which windows are asked to show the frame they may have. Measured on Hyprland 0.57.2 with GTK 4.20: a window with a header bar makes no
// decoration object and shows a shadow of 20 px, one maximized from its start the same without the shadow, one without a header bar makes a KDE
// object, one that is not decorated makes none and shows nothing (it is asked, shows nothing and keeps the plugin's titlebar).
TEST(ClientChromeDecoration, OnlyAWindowThatMayHideItsFrameIsAskedToShowIt) {
    EXPECT_TRUE(asksForFrame(true, false, false, false, FrameRead::Whole)) << "GTK 4, maximized from its start";
    EXPECT_TRUE(asksForFrame(true, false, false, false, FrameRead::Unknown));
    EXPECT_FALSE(asksForFrame(true, false, false, false, FrameRead::Inside)) << "its shadow is there: proved";
    EXPECT_FALSE(asksForFrame(true, false, false, true, FrameRead::Whole)) << "proved by an earlier window";
    EXPECT_FALSE(asksForFrame(true, false, true, false, FrameRead::Whole)) << "no header bar: it asks for the compositor's title bar";
    EXPECT_FALSE(asksForFrame(true, true, false, false, FrameRead::Whole)) << "Qt knows both protocols: its frameless window draws nothing or its frame is seen";
    EXPECT_FALSE(asksForFrame(false, true, false, false, FrameRead::Whole));
    EXPECT_FALSE(asksForFrame(false, false, false, false, FrameRead::Whole));
}

// The size a window had before it showed its frame comes back; a change that is not the frame's stays.
TEST(ClientChromeDecoration, AWindowDoesNotKeepTheMarginOfTheFrameItShowed) {
    using Rect = gf::titlebar::Rect;
    const Rect before{460, 39, 360, 616};
    EXPECT_TRUE(grewForFrame(before, Rect{450, 60, 380, 636})) << "GNOME Calculator, measured";
    EXPECT_FALSE(grewForFrame(before, before));
    EXPECT_FALSE(grewForFrame(before, Rect{460, 39, 360, 500})) << "made smaller";
    EXPECT_FALSE(grewForFrame(before, Rect{8, 32, 1264, 606})) << "it fills the screen";
    EXPECT_FALSE(grewForFrame(before, Rect{700, 39, 380, 636})) << "moved away meanwhile";
}

// A11-16: Brave, Edge and Electron applications say with the same request which title bar they draw.
TEST(ClientChromeDecoration, EveryWindowOfChromiumsEngineTellsItsTitleBarByItsRequest) {
    DecorationRequest r{.xdgObject = true, .xdgRequested = kXdgModeClientSide, .managerBound = true, .clientHasObject = true};
    EXPECT_FALSE(drawsOwnTitlebar(r)) << "foot asks the same and draws nothing";
    r.chromium = true;
    EXPECT_TRUE(drawsOwnTitlebar(r));
    r.fixedSize = true;
    EXPECT_FALSE(drawsOwnTitlebar(r)) << "a splash screen";
    r.fixedSize    = false;
    r.xdgRequested = 2;
    EXPECT_FALSE(drawsOwnTitlebar(r)) << "the system's title bar, which Omarchy sets in Brave and Edge";
    r.xdgObject = false;
    EXPECT_FALSE(drawsOwnTitlebar(r)) << "no object found for the window";
}

TEST(ClientChromeDecoration, TheEngineIsKnownByTheFileBesideTheProgram) {
    EXPECT_EQ(enginePakPath("/usr/lib/electron39/electron", 42), "/proc/42/root/usr/lib/electron39/chrome_100_percent.pak");
    EXPECT_EQ(enginePakPath("/opt/brave-bin/brave (deleted)", 7), "/proc/7/root/opt/brave-bin/chrome_100_percent.pak");
    EXPECT_EQ(enginePakPath("", 7), "");
    EXPECT_EQ(enginePakPath("foot", 7), "");
    EXPECT_EQ(enginePakPath("/usr/bin/foot", 0), "");
    EXPECT_TRUE(isWebApp("chrome-example.com__-Default"));
    EXPECT_TRUE(isWebApp("msedge-mail.example.com__inbox-Profile_1"));
    EXPECT_TRUE(isWebApp("crx_abcdef"));
    for (const char* app : {"chromium", "google-chrome", "brave-browser", "microsoft-edge", "vivaldi-stable", "code", "discord", ""})
        EXPECT_FALSE(isWebApp(app)) << app;
}
