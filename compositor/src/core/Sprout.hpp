#pragma once

// A window opened from its Dock tile sprouts from that tile (owner decision Q-54, cahier des charges section 13 and R-7.2;
// docs/design-system.md section 8; docs/specs/compositor.md "Sprout from the Dock tile"). Plain C++ with no Hyprland includes, so
// it is unit-testable (compositor/tests/SproutTest.cpp). The core of the planned path: the shell announces a launch from a tile
// (a gfc/1 request with the app id and the tile's rectangle, layout coordinates, behind a capability), and the first window of
// that app that opens within kLaunchWindowMs grows from motion.sproutFrom of its size about the point of its box nearest the
// tile's centre, past its size and back, in motion.sproutDuration on motion.curveSprout. Same geometry as the shell's popups
// (ui/Grassfield/Ui/SproutPath.js). Under Reduce Motion the shell sends no launch: Hyprland's own Reduce Motion form (a fade in
// place) runs. The Hyprland glue is src/Sprout.cpp (ADR-0078): the request hl.plugin.grassfield.sprout and a window transformer
// on open.

#include "Minimize.hpp"

#include <cstdint>
#include <optional>
#include <span>
#include <string>
#include <string_view>
#include <vector>

namespace gf::sprout {

    using Box = gf::minimize::Box;

    struct Point {
        double x = 0;
        double y = 0;

        bool   operator==(const Point&) const = default;
    };

    // A launch the shell announced: the app and the tile it was launched from, at `atMs` (a steady clock).
    struct Launch {
        std::string appId;
        Box         tile;
        int64_t     atMs = 0;
    };

    // A window of the launched app that opens later than this does not sprout (a slow start shows the tile's launch line meanwhile;
    // what opens long after is not this launch's window).
    inline constexpr int64_t kLaunchWindowMs = 8000;
    // Launches kept at once: older ones are dropped first.
    inline constexpr std::size_t kMaxPending = 8;
    // An application id as the shell sends it: 1 to 255 bytes of letters, digits and . _ - (a desktop entry's or a window's class).
    bool isValidAppId(std::string_view appId);

    // Records a launch: refused (false) for an invalid app id or a tile that is no valid animation target on `monitors`
    // (gf::minimize::isValidTarget). A newer launch of the same app replaces the older one. App ids compare without case (a
    // desktop entry "Discord" and a window class "discord" are one app). One launch may be announced under several ids (the
    // entry's id, its StartupWMClass): announce each with the same tile and `nowMs`.
    bool announce(std::vector<Launch>& pending, std::string_view appId, const Box& tile, std::span<const Box> monitors, int64_t nowMs);

    // The launch a window of `appId` opening at `nowMs` takes, removed from `pending` with the launch's other ids (same tile and
    // time); launches past kLaunchWindowMs go too.
    std::optional<Launch> take(std::vector<Launch>& pending, std::string_view appId, int64_t nowMs);

    // The point the window grows about, in its own coordinates: the tile's centre brought inside the window's box (a window above a
    // bottom Dock grows from its bottom edge, over the tile).
    Point origin(const Box& tile, const Box& window);

    // The window's box drawn at `scale` about `o` (its own coordinates), layout coordinates.
    Box boxAt(const Box& window, const Point& o, double scale);

    // The scale at a share `t` (0 to 1) of motion.sproutDuration: from motion.sproutFrom, past 1 by motion.sproutOvershoot, to 1.
    double scaleAt(double t);

} // namespace gf::sprout
