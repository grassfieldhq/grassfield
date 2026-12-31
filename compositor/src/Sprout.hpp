#pragma once

// The sprout from the Dock tile (owner decision Q-54, cahier des charges R-7.2; ADR-0078): Hyprland glue for core/Sprout.*.
// The shell announces a launch from a tile (hl.plugin.grassfield.sprout); the first window of that app that opens within
// core/Sprout.hpp kLaunchWindowMs gets a window transformer that draws it growing from the tile, from motion.sproutFrom of its
// size past it and back, in motion.sproutDuration (WindowTransform.hpp drawFitted: nothing is resized or configured, the client
// never sees it). Hyprland's own popin is settled for that window; its fade runs as usual. Compositor thread only.
// Spec: docs/specs/compositor.md "Sprout from the Dock tile".

#include "core/Minimize.hpp"

#include <hyprland/src/desktop/DesktopTypes.hpp>

#include <span>
#include <string_view>

namespace gf::sprouter {

    // Registers the listeners (window open and close, the frame tick). False if anything failed (sprout is then not advertised;
    // stop() undoes what was registered).
    bool start();

    // Unload: every sprouting window drawn normally again, pending launches forgotten.
    void stop();

    // start() succeeded and stop() has not run.
    bool ready();

    // `w` is coming out of its tile now.
    bool growing(const PHLWINDOW& w);

    // A launch from the tile `tile` (layout coordinates) of the app whose windows may have one of `appIds` as their class.
    // False when nothing was recorded (no valid id, or the tile is on no monitor).
    bool announce(std::span<const std::string_view> appIds, const gf::minimize::Box& tile);

} // namespace gf::sprouter
