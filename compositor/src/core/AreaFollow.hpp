#pragma once

// TL42 (docs/specs/tiling.md): when the tiles of an output follow its work area. Hyprland says nothing when an output's reserved
// area changes, so each frame gives the area it sees. A change moves the tiles only when the person asked for it: the shell
// announces that they changed the place of the Dock or of the menu bar. Any other change (the one Dock that goes to the display in
// use, the shell away for a moment) moves nothing (TL1).
// Pure: the times are given, the timer and the windows are the glue's (Tiling.cpp); unit-tested in tests/AreaFollowTest.cpp.

#include "Tiling.hpp"

#include <cstdint>
#include <string>
#include <string_view>
#include <vector>

namespace gf::areaFollow {

    // How long an announced change is awaited. Each change of the area that comes in time starts it again: a Dock that takes its
    // place in several steps on a busy computer is followed to the last one.
    inline constexpr uint64_t kAwaitMs = 15000;
    // The Dock's surface may be there before the announcement: a change this recent is the announced one.
    inline constexpr uint64_t kFirstMs = 2000;
    // The tiles move once the area has been still for this long (a slider that is dragged, a Dock that goes from an edge to another).
    inline constexpr uint64_t kSettleMs = 120;

    // The area to carry the tiles of `output` from.
    struct Change {
        std::string  output;
        tiling::Rect was;

        bool         operator==(const Change&) const = default;
    };

    class Follower {
      public:
        // The person changed the place of the Dock or of the menu bar. True: a change is waiting, the settle timer starts again.
        bool announced(uint64_t now);

        // A frame of `output`: its box (`whole`) and its work area. True: the settle timer starts again.
        bool frame(std::string_view output, const tiling::Rect& whole, const tiling::Rect& work, uint64_t now);

        // The settle timer went off: the outputs whose tiles follow now.
        std::vector<Change> settled();

        void clear();

      private:
        struct SOutput {
            std::string  name;
            tiling::Rect whole;
            tiling::Rect work;
            tiling::Rect was;               // the area before the change that is awaited or going on
            uint64_t     changedAt = 0;     // 0: carried, or never changed
            bool         pending   = false; // the tiles follow once it is still
        };

        std::vector<SOutput> outputs;
        uint64_t             until = 0; // an announced change is awaited until then
    };
}
