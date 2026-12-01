#pragma once

// `hyprctl grassfield-presented` (feature monitor-presented; audit 2026-11-30, 2.1; docs/specs/compositor.md "Monitor
// presented"): for each monitor, whether its output presented a frame since it was last turned on or off (DPMS), its mode
// last changed, it was connected or its rule was applied again by monitors_reapply. One boolean per monitor and nothing else
// (no time, no count, no content), so the reply is given while the session is locked, where nearly every wake happens; the
// frame probe's timestamps (FrameLog.hpp) are not. The security process's display check reads it 2 s after a wake: a monitor
// Hyprland lists on, at its size, that presented nothing since is black (its DPMS-on or modeset commit failed: no CRTC, a
// rejected commit; Hyprland's own fade from black waits for presented frames too).
// Pure: one monitor's state and the reply (unit-tested in tests/MonitorPresentedTest.cpp); the glue (MonitorPresented.*) feeds
// it from Hyprland's monitor signals and aquamarine's present events.

#include <cstdint>
#include <span>
#include <string>
#include <string_view>

namespace gf::monitorPresented {

    // `hyprctl grassfield-presented` (exact, no argument; `j/` accepted, the same JSON either way).
    inline constexpr std::string_view kHyprctlCommand = "grassfield-presented";

    enum class Presence : uint8_t {
        Unknown,      // seen neither changed nor presenting since the plugin was loaded: left out of the reply
        NotPresented, // changed (DPMS on or off, mode, connected, reapplied) and no frame presented since
        Presented,    // a frame presented since the last change, its DPMS on
    };

    // One monitor.
    class CPresence {
      public:
        // DPMS turned on or off (CMonitor::setDPMS emits dpmsChanged before its commit), a mode applied (modeChanged, after the
        // modeset commit), the monitor connected or enabled (connect), monitors_reapply about to apply its rule.
        void reset();

        // A present event of the monitor's output (aquamarine IOutput::SPresentEvent): counted only when the frame really was
        // presented (`presented` false: a queued frame cancelled by a modeset, the session on another VT) and while Hyprland has
        // the monitor enabled with its DPMS on (`on`: the frames of the fade to black after a DPMS off are no wake).
        void present(bool presented, bool on);

        Presence state() const;

      private:
        Presence m_state = Presence::Unknown;
    };

    struct SEntry {
        std::string_view name; // CMonitor::m_name
        Presence         state = Presence::Unknown;
    };

    // The reply: {"v":"gfc/1","type":"presented","monitors":{"DP-3":true,"HDMI-A-1":false}}, monitors in the order given.
    // Left out: an Unknown monitor, a name that is not 1 to 64 characters of [A-Za-z0-9._-] (no key the shell could misread),
    // and a second entry of a name already given.
    std::string presentedJson(std::span<const SEntry> monitors);

} // namespace gf::monitorPresented
