#pragma once

// hl.plugin.grassfield.monitors_reapply(name) (feature monitor-reapply; audit 2026-11-30, 2.1-2.3; docs/specs/compositor.md
// "Monitor reapply"): the shell asks Hyprland to apply a monitor's rule again from scratch (mode, position, scale) and to
// really turn its output on again, as Hyprland does itself when its session becomes active again (0.56.2 Compositor.cpp:
// every monitor's m_activeMonitorRule cleared, then monitorRuleMgr()->scheduleReload()). A config reload cannot: it skips a
// monitor whose recorded rule already matches (MonitorRuleManager.cpp ensureMonitorStatus, COMPARISON_FULL_MATCH), and
// Hyprland records the rule even when no mode could be set (Monitor.cpp applyMonitorRule's failure path).
// Pure: which monitors a request names, whose output gets a forced DPMS on and which DRM devices re-check their CRTCs first
// (unit-tested in tests/MonitorReapplyTest.cpp); the glue (MonitorReapply.*) does the work on Hyprland's event loop.

#include <cstddef>
#include <cstdint>
#include <span>
#include <string_view>
#include <vector>

namespace gf::monitorReapply {

    // A monitor as Hyprland lists it (CMonitorStateTracker::allMonitors: the enabled ones and those a rule disables).
    struct SMonitor {
        std::string_view name;            // CMonitor::m_name ("DP-3", "HDMI-A-1", "eDP-1")
        bool             reapplicable = true; // it has an output and is not Hyprland's unsafe fallback (what ensureMonitorStatus
                                              // looks at)
    };

    enum class Refusal : uint8_t {
        None,
        InvalidName, // the argument is not "" nor 1 to 64 characters of [A-Za-z0-9._-] (core/Tiling.hpp outputNameOk)
        NoMatch,     // a valid name that no reapplicable monitor has, or no reapplicable monitor at all for ""
    };

    struct SSelection {
        std::vector<size_t> monitors; // indexes into the list given, in its order
        Refusal             refusal = Refusal::None;
    };

    // The monitors a request names. `request` empty (Lua nil or ""): every reapplicable monitor. Otherwise exactly the
    // reapplicable monitor of that name (case-sensitive, Hyprland's names), never every monitor for a name that matches none
    // (`hyprctl dispatch dpms off <unknown name>` turns every output off: audit 2.1). Refused: nothing selected.
    SSelection select(std::string_view request, std::span<const SMonitor> monitors);

    // Whether the reapply also forces a real DPMS-on commit for a monitor: it is enabled and Hyprland believes its DPMS on.
    // CMonitor::setDPMS returns at once when m_dpmsStatus already equals the request, even when the commit that set it failed
    // (Monitor.cpp commitDPMSState: one retry, then nothing), so an output left black that Hyprland believes on is never
    // turned on again by a "dpms on"; the glue resets that status first. An output Hyprland believes off stays off (the shell's
    // own dpms on wakes it); its rule is applied again all the same.
    bool forcesDpmsOn(bool enabled, bool dpmsOn);

    // What the glue knows of a monitor's output before the reapply.
    struct SOutput {
        bool drm           = false; // its output is aquamarine's DRM backend's (IOutput::getBackend()->type() AQ_BACKEND_DRM)
        bool enabled       = false; // Hyprland has the monitor enabled (m_enabled)
        bool dpmsOn        = false; // and believes its DPMS on (m_dpmsStatus)
        bool outputEnabled = true;  // aquamarine's own state of the output (CDRMOutput::enabledState: the last commit that
                                    // succeeded enabled it)
        int  device        = -1;    // its DRM device (the backend's drmFD()), -1 when unknown
    };

    // Whether the reapply first has the monitor's DRM device re-check its connectors and CRTCs, as a hotplug does (aquamarine
    // CDRMBackend::recheckOutputs, the same re-check as at the session's return from another VT; audit 2.1, the lost CRTC):
    // Hyprland has it on, but the DRM output is still disabled, so the commit that should have enabled it failed. Its usual
    // cause with three displays: the output gave its CRTC back while it was off ("No CRTC attached to output"), and aquamarine
    // hands a free CRTC to an output only in that re-check, which otherwise runs at a hotplug, at the session's return and
    // after another output was enabled or disabled. Never for a working output (it is enabled) nor another backend's.
    bool rechecksOutputs(const SOutput& output);

    // The DRM devices to re-check for the monitors of one reapply: each device of an output rechecksOutputs names, once, in
    // the order of the monitors (one re-check covers every connector of its device); none for an unknown device.
    std::vector<int> recheckDevices(std::span<const SOutput> outputs);

} // namespace gf::monitorReapply
