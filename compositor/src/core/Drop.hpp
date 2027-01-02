#pragma once

// The drop: a window opened from its Dock tile comes away from it like a drop, and gathers back into it when it is minimized or
// closed (owner decisions Q-190 and Q-191; ADR-0126; cahier des charges R-4.3.1 and R-7.2; docs/design-system.md section 8).
// Plain C++ with no Hyprland includes, so it is unit-testable (compositor/tests/DropTest.cpp). The glue is src/DropDraw.cpp (the
// drawing) with src/Sprout.cpp (opening) and src/Minimize.cpp (minimizing, restoring, closing).
//
// One path, from the tile (0) to the window (1), and a shape for every place on it. Leaving the tile walks it forward and going
// back walks it backward, so a gesture taken back halfway continues from the shape on screen. The window's picture is never bent:
// it is scaled whole and cut by the drop's outline.

#include "Minimize.hpp"

#include <array>
#include <cstddef>
#include <cstdint>
#include <optional>
#include <string_view>
#include <vector>

namespace gf::drop {

    using Box = gf::minimize::Box;

    struct Point {
        double x = 0;
        double y = 0;

        bool   operator==(const Point&) const = default;
    };

    // A rounded box (layout).
    struct Body {
        Box    box;
        double radius = 0;

        bool   operator==(const Body&) const = default;
    };

    // A neck of Mist from `a` to `b`: a cone with round ends, thinner by `pinch` at its middle (layout).
    struct Neck {
        Point  a, b;
        double ra    = 0;
        double rb    = 0;
        double pinch = 0;

        bool   operator==(const Neck&) const = default;
    };

    // How far two parts of the drop reach to melt into each other, and how far its shadow goes (layout pixels). They are the shape's
    // own: the drawing and the bounds use the same.
    inline constexpr double kMelt   = 26.0;
    inline constexpr double kShadow = 24.0;

    // What is drawn at one place of the path. All lengths are layout pixels.
    struct Shape {
        Body                window;      // where the window's picture is, and the outline that cuts it
        double              margin  = 0; // how far the Mist reaches past the window
        Body                tile;        // the Mist behind the icon; no area: none
        std::array<Neck, 2> necks{};     // one neck, or its two ends once it has let go
        std::size_t         neckCount = 0;
        float               picture   = 1.F; // the opacity of the window's picture
        float               mist      = 0.F; // the opacity of the Mist (0: only the window is left)
        float               outside   = 1.F; // the opacity of what the window draws past its outline (its shadow)
        double              melt    = kMelt; // how far its parts reach to melt into each other
        Box                 bounds;          // everything above, with the Mist's own shadow
    };

    enum class Way : uint8_t {
        Out, // from the tile: open, restore
        In,  // to the tile: minimize, close
    };

    double durationMs(Way way);

    // The place on the path after `elapsedMs`: 0 the tile, 1 the window. Before the start and with a non-finite time: the start of
    // `way`, and its end.
    double placeAt(Way way, double elapsedMs);
    // When `way` is at `place` (clamped to [0, 1]): where a gesture taken back continues from.
    double elapsedFor(Way way, double place);

    // The drop at `place` between `tile` and `window` (its visible box, corners of `radius`). `place` outside [0, 1] is clamped. Without
    // `neck`, nothing joins the two (Low Power Mode): the same way, less to draw. `whole`: the window with everything it draws around
    // itself (its shadow), which the bounds hold as soon as it shows; no area: it draws nothing there.
    Shape shapeAt(const Box& window, double radius, const Box& tile, double place, bool neck = true, const Box& whole = {});

    // Everything the drop may touch on its whole path (layout): what is redrawn before its backdrop is taken.
    Box pathBounds(const Box& window, const Box& tile, const Box& whole = {});

    // The box the window's whole picture is drawn into so that it covers `body`: scaled evenly, centred, its top on the body's.
    Box pictureBox(const Box& window, const Body& body);

    // hl.plugin.grassfield.config: kConfigNeck "false" in Low Power Mode, kConfigPlain "true" under Reduce Transparency (the Mist hides
    // what is behind). "true" or "false", nothing else.
    inline constexpr std::string_view kConfigNeck  = "dropNeck";
    inline constexpr std::string_view kConfigPlain = "dropPlain";
    struct Style {
        bool neck  = true;
        bool plain = false;
        bool operator==(const Style&) const = default;
    };
    // `style` with that key's value; nullopt for another key or value.
    std::optional<Style> styleWith(Style style, std::string_view key, std::string_view value);

    // Where a window goes when it closes: the icon of its app in the Dock, by window (hl.plugin.grassfield.homes). The shell names only the
    // windows whose icon stays once they are gone.
    struct Home {
        uint64_t address = 0;
        Box      tile;
        bool     operator==(const Home&) const = default;
    };
    inline constexpr std::size_t kMaxHomes      = 200;
    inline constexpr std::size_t kMaxHomesBytes = 12288; // 200 of the longest entries of a real layout
    // "address x y w h", the address as minimize's, whole layout coordinates, separated by ";". A malformed entry is left out, what comes
    // after kMaxHomes too.
    std::vector<Home> parseHomes(std::string_view text);

    // The drop never drags (docs/release/goutte-plan.md section 6): two frames in a row that took kLateMs or more, under 20 a second,
    // and it goes to its end. A single late frame is common when an app starts, and shows as nothing.
    inline constexpr double kLateMs = 50.0;
    class LateFrames {
      public:
        // `intervalMs`: since the drop's last frame. True once it is time to end.
        bool late(double intervalMs);

      private:
        int m_row = 0;
    };

} // namespace gf::drop
