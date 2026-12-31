#pragma once

// Minimize / restore with an animation toward / from the Dock tile (master-prompt §5.6 feature 2,
// ADR-0002). Hyprland glue; geometry, timing and validation live in core/Minimize.*.
//
// Mechanism (Hyprland 0.56.2, see docs/specs/compositor.md "Minimize"):
// - Hidden state = the special workspace `special:minimized`, the same one the shell's fallback uses, so a
//   window stays minimized (and the shell rebuilds its Dock tiles) when the plugin is unloaded or absent.
// - The animation is purely visual: a snapshot of the window (IHyprRenderer::makeSnapshotFB, what Hyprland
//   uses for its close animation) is drawn with a CTexPassElement at interpolated boxes from the
//   render.stage RENDER_POST_WINDOWS event (under the menu bar and the Dock), ticked from render.preChecks
//   like Hyprland's own animations. The window itself is never resized: animating its m_realSize would
//   configure the client to every intermediate size (CWindow's size animation calls sendWindowSize).
// - Minimize: snapshot, move to special:minimized at once (state first, so nothing can act on a half-
//   minimized window), animate window box -> tile. Restore: move back to the focused monitor's workspace,
//   focus, snapshot, keep the window transparent (WINDOW_ALPHA_MOVE_FROM_WORKSPACE, the alpha Hyprland uses
//   to fade windows in on arrival) while the snapshot grows tile -> window box, then show it.
// - Effects (Settings windows.dockEffect, hl.plugin.grassfield.config("minimizeEffect", ...)): Drop (the default, cahier des
//   charges R-4.3.1, ADR-0126) draws the snapshot into a drop of Mist (core/Drop.hpp, src/DropDraw.hpp); Fold draws the snapshot into a band around the window's middle that then travels to the tile
//   (core foldFrameAt); Scale ("shrink") shrinks it uniformly (core frameAt); both with a CTexPassElement into the
//   frame's box. Fade (Reduce Motion) fades it in place.

#include "core/Drop.hpp"
#include "core/Minimize.hpp"

#include <cstdint>
#include <optional>
#include <string_view>
#include <vector>

namespace gf::minimizer {

    // Registers the render / monitor / window listeners. False if any failed (then minimize is not advertised).
    bool start();

    // Unload: completes every animation at once (a restoring window is made visible again; minimized windows
    // stay on special:minimized), drops the snapshots, removes the listeners and the watchdog timer.
    void stop();

    // start() succeeded and stop() has not run.
    bool ready();

    // The effect of the next animations (a running one keeps its own). Drop until the shell says otherwise.
    void                   setEffect(gf::minimize::Effect effect);
    gf::minimize::Effect   effect();

    // A target rectangle the shell sent, validated against the current monitor layout (core isValidTarget).
    std::optional<gf::minimize::Box> validTarget(const gf::minimize::Box& rect);

    // Entry points of hl.plugin.grassfield.minimize / restore, after argument validation. A missing target
    // means "no animation". Unknown or unmapped windows, and windows already in the requested state, are
    // ignored (logged).
    void minimize(uint64_t address, std::optional<gf::minimize::Box> target);
    void restore(uint64_t address, std::optional<gf::minimize::Box> target);

    // Where each window goes when it closes (core/Drop.hpp Home; hl.plugin.grassfield.homes): with the effect Drop, a window that is on
    // screen and is not another's goes into its icon as a drop, in the place of Hyprland's own closing fade. Replaces the list.
    void setHomes(std::vector<gf::drop::Home> homes);

    // The windows the plugin minimized from display `monitor` (their recorded place) that still wait on special:minimized,
    // the latest first: what the tiling suggestions offer besides the windows on screen (tiling.md TL28). Read only.
    std::vector<uint64_t> minimizedFrom(std::string_view monitor);

} // namespace gf::minimizer
