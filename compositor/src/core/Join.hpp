#pragma once

// Windows joined by bringing them together (owner decision Q-190; ADR-0036, amendment of 2026-12-31; docs/specs/tiling.md TL43): the
// window a drag holds comes near the side of another one, a bridge of Mist forms between them, and the release joins them: the same
// height (or width), one margin between them, one group. Plain C++ with no Hyprland includes, so it is unit-testable
// (compositor/tests/JoinTest.cpp). The glue is src/Tiling.cpp (the drag, the group) with src/Titlebar.cpp and src/DropDraw.cpp (the bridge).

#include "Drop.hpp"
#include "Tiling.hpp"

#include <cstdint>
#include <optional>
#include <span>
#include <vector>

namespace gf::tiling {

    // The side of the still window that the other one comes to.
    enum class JoinSide : uint8_t {
        Left,
        Right,
        Top,
        Bottom,
    };

    // The Mist starts to reach out at kJoinReach between the two sides, and holds both from kJoinHold: the release joins them then, and
    // only then (tokens tiling.joinReach, tiling.joinHold). They face each other along kJoinFacing of the shorter side at least.
    inline constexpr double kJoinReach  = theme::tokens::kTilingJoinReach;
    inline constexpr double kJoinHold   = theme::tokens::kTilingJoinHold;
    inline constexpr double kJoinFacing = 0.3;
    // Two windows that already lie over each other by more than this are being stacked, not joined.
    inline constexpr double kJoinOver = 6.0;
    // The least length a window is shortened to so that a joined group fits the work area.
    inline constexpr double kJoinLeast = 240.0;

    // A window of the Desktop, the frontmost first. `group`: the joined group it is in, 0 none.
    struct JoinWindow {
        uint64_t    id = 0;
        Rect        frame; // titlebar band included
        Constraints limits;
        uint64_t    group = 0;
        bool        still = true; // may be joined (false: it only covers what is behind it)
    };

    struct JoinPlace {
        uint64_t id = 0; // 0: the window the drag holds
        Rect     frame;

        bool     operator==(const JoinPlace&) const = default;
    };

    struct Join {
        uint64_t               mate = 0;
        JoinSide               side = JoinSide::Right;
        double                 gap  = 0;     // between the two sides now
        bool                   holds = false; // the bridge holds both: the release joins them
        Rect                   still;         // the mate's frame now
        Rect                   moved;         // and that of the window the drag holds
        std::vector<JoinPlace> places;        // where every window that moves goes, the one the drag holds first
    };

    // What the window at `moved` (limits `limits`) would join now: the nearest side it faces that nothing covers; nullopt when there is
    // none, or when the two cannot share a side within `area`.
    std::optional<Join> joinAt(const Rect& moved, const Constraints& limits, std::span<const JoinWindow> windows, const Area& area);

    // The Mist between them (core/Drop.hpp): both windows are its bodies, drawn between their two sides only. Nothing to draw: no area in
    // `bounds`.
    drop::Shape bridgeAt(const Rect& still, const Rect& moved, JoinSide side);

    // A joined group moved by (dx, dy), kept in reach: its whole box inside `area` as far as it fits, its top never above it.
    std::vector<JoinPlace> joinMoved(std::span<const JoinPlace> places, double dx, double dy, const Area& area);

    // A joined group on another work area, or on its own one once that changed: where it is when it fits, else made as much smaller as it
    // needs, brought inside.
    std::vector<JoinPlace> joinFitted(std::span<const JoinPlace> places, const Area& area);
    // The same for windows with limits; nullopt when one of them cannot take the size it would have there.
    std::optional<std::vector<JoinPlace>> joinWithin(std::span<const JoinWindow> windows, const Area& area);

    // The windows a kept group is opened again with (hl.plugin.grassfield.group_join): "address x y w h" by window, separated by ";", the
    // boxes of their surfaces in layout coordinates, as the grassfield-tiling reply gives them. Between two and kMostJoined windows, each
    // once, every one of them well formed; nullopt otherwise.
    inline constexpr size_t kMostJoined   = 9;
    inline constexpr size_t kMaxJoinBytes = 640;
    std::optional<std::vector<JoinPlace>> parseJoinPlaces(std::string_view text);

    // The ways a joined group can be set out in its own box (its tab, shell/layouts/GroupTab.qml).
    enum class JoinForm : uint8_t {
        Columns, // side by side, each its share of the width
        Main,    // the first one large, the others in a column beside it
        Grid,    // rows of two, the last one alone taking its row
    };
    std::optional<JoinForm> parseJoinForm(std::string_view name); // "columns", "main", "grid"
    // `windows` (their order: the first is the main one) set out as `form` in the box they take now, grown where their minimum sizes need
    // it. nullopt when `area` has no room for that form.
    std::optional<std::vector<JoinPlace>> joinFormed(JoinForm form, std::span<const JoinWindow> windows, const Area& area);

} // namespace gf::tiling
