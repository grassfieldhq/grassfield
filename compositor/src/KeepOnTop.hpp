#pragma once

// Keep on Top (gfc/1 feature "keep-on-top", core/KeepOnTop.hpp): which windows are kept, and their order. Compositor thread only.
//
// The order is put right in render.preChecks: Hyprland says it at the start of every frame of a display, before it ticks its
// animations, reads the damage and draws (0.56.2, the point where Stages and the minimize animation already work). A window
// raised since the last frame is therefore under the kept ones in the first frame that shows it. CWindowState::raise damages the
// displays itself; the pointer's focus is read again after the frame, since the window under the cursor may have changed.

#include <hyprland/src/desktop/DesktopTypes.hpp>

#include <string_view>

namespace gf::keepOnTop {

    // Listens to the frames and to the windows that go. False without the event bus.
    bool start();

    // Unload: every window is an ordinary one again, listeners and callbacks removed. Safe to call more than once.
    void stop();

    bool ready();

    // Entry point of hl.plugin.grassfield.keep(address, request): untrusted, checked here. "state" only says the set again.
    void request(std::string_view address, std::string_view what);

} // namespace gf::keepOnTop
