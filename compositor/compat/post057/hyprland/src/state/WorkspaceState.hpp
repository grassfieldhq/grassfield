#pragma once
// Local compatibility (Hyprland after 0.57): Hyprland dropped this shim (d40b795cf); it is restored as it was.
#include <hyprland/src/state/workspace/State.hpp>

namespace State {
    using CWorkspaceStateTracker = Workspace::CState;

    inline UP<CWorkspaceStateTracker>& workspaceState() {
        return Workspace::state();
    }
}
