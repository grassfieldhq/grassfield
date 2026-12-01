#pragma once

// `hyprctl grassfield-presented` (feature monitor-presented; audit 2026-11-30, 2.1; docs/specs/compositor.md "Monitor
// presented"), Hyprland 0.56.2 glue. The state and the reply are core/MonitorPresented.*.
//
// Per monitor (attached when Hyprland adds it, Event::bus monitor.newMon / added, and to every monitor at load):
// - reset by its CMonitor signals dpmsChanged (setDPMS, emitted before its commit), modeChanged (applyMonitorRule, after its
//   commit; a mirror set) and connect (onConnect), and by monitors_reapply (reapplied());
// - presented by its output's aquamarine present event (IOutput::events.present, the DRM backend's page-flip completion)
//   with SPresentEvent::presented true, while Hyprland has the monitor enabled with its DPMS on. Hyprland's own
//   CMonitor::m_events.presented is not used: it fires for every present event, also the `presented = false` one aquamarine
//   sends for a queued frame that a modeset cancelled (DRM.cpp invalidateFrame).
// Recorded while the session is locked too: a boolean per monitor, no time and no count (the frame probe records nothing
// then). One flag written per presented frame, nothing else on the compositor thread. Compositor thread only.

#include <string>
#include <string_view>

namespace gf::monitorPresented {

    // Listens to the monitors being added and removed, and to every monitor already there. False without the event bus or
    // Hyprland's monitor state.
    bool start();

    // Unload: every listener removed (their callbacks are code of this library).
    void stop();

    bool ready();

    // The reply of `hyprctl grassfield-presented` (core presentedJson), monitors in Hyprland's order.
    std::string json();

    // monitors_reapply is about to apply the rule of the monitor of that name again: it has presented nothing since.
    void reapplied(std::string_view name);

} // namespace gf::monitorPresented
