#pragma once

// hl.plugin.grassfield.monitors_reapply(name) (feature monitor-reapply; audit 2026-11-30, 2.1-2.3; docs/specs/compositor.md
// "Monitor reapply"), Hyprland 0.56.2 glue. The selection is core/MonitorReapply.*.
//
// On Hyprland's event loop, right after the Lua call (never inside it), for each monitor the request names:
// - first, when its DRM output is still disabled although Hyprland has it on (its enabling commit failed, most often for lack
//   of a CRTC: audit 2.1, core rechecksOutputs), its DRM device re-checks its outputs and CRTCs, once per device: the change
//   event a kernel hotplug gives the device's aquamarine session device, whose one listener is that DRM backend
//   (recheckOutputs, the re-check of a hotplug and of the session's return from another VT);
// - an output Hyprland believes on (enabled, m_dpmsStatus on) gets a real DPMS-on commit: m_dpmsStatus is reset first, then
//   CMonitor::setDPMS(true), Hyprland's own path (the output state enabled, a commit with its one retry, dpmsChanged, the fade
//   from black). setDPMS alone returns at once while the status already says on, which is how a failed DPMS on leaves an
//   output black for good;
// - its recorded rule is cleared (m_activeMonitorRule = {}, as Hyprland does for every monitor when its session becomes
//   active again, Compositor.cpp), then CMonitorRuleManager::scheduleReload() and ensureMonitorStatus() (what a config reload
//   runs): the rule no longer "matches", so applyMonitorRule runs in full: mode, position, scale, a modeset commit, the layout
//   arranged again; ensureVRR() follows.
// Then one gfc/1 `monitor-reapplied` event per monitor says it was done. Nothing while Hyprland's session is inactive (another
// VT: its own return reapplies every monitor). Requests of one event loop pass are done together. Compositor thread only.

#include <string_view>

namespace gf::monitorReapply {

    // Ready when Hyprland's monitor state and rule manager exist. Safe more than once.
    bool start();

    // Unload: a reapply still scheduled is dropped (its callback is code of this library).
    void stop();

    bool ready();

    // A request (Lua argument copied out already; `request` "" for nil): true when at least one monitor is named and its
    // reapply is scheduled; false for an invalid name, a name no monitor has (nothing is done, never every monitor), an
    // inactive session or when not ready (no event then).
    bool request(std::string_view request);

} // namespace gf::monitorReapply
