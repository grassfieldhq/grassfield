#pragma once

// Find Pointer (gfc/1 feature "pointer-shake"; ADR-0079 section 5, cahier des charges R-6.14.10): whether the pointer is being shaken.
// Plain C++ with no Hyprland includes, so it is unit-testable (compositor/tests/PointerShakeTest.cpp); the glue is
// src/PresentationPointer.cpp, the ring is the shell's.
//
// A shake is kStrokes strokes, one after the other, back and forth on one axis, each at least kStroke long, within kWindow. A
// stroke ends when the pointer comes back by kTurn: a trembling hand does not end one. Two targets visited in turn, a line drawn or
// a slow sweep are no shake. Only a state of a few numbers is kept: no path of the pointer, and nothing leaves but the place where
// a shake was seen.

#include "EventThrottle.hpp"

#include <array>
#include <cstddef>
#include <string_view>

namespace gf::pointershake {

    inline constexpr std::string_view kConfigPointerShake = "pointerShake";

    inline constexpr size_t           kStrokes = 5;
    inline constexpr double           kStroke  = 100; // px, layout
    inline constexpr double           kTurn    = 12;  // px
    inline constexpr events::Duration kWindow  = std::chrono::milliseconds(1000);
    // Shaken on: the next shake is told only after this long (the shell's ring has closed by then).
    inline constexpr events::Duration kRest    = std::chrono::milliseconds(1500);

    class CShakeDetector {
      public:
        void setOn(bool on);
        bool on() const;

        // The pointer is at (x, y). `idle`: no button is held (a drag, a drawing or a selection may go back and forth) and the
        // session is not locked; otherwise what was seen is forgotten. True once per shake.
        bool motion(double x, double y, bool idle, events::TimePoint now);

      private:
        // One axis: the stroke under way and the beginnings of the last strokes that were long enough.
        struct SAxis {
            int                                      dir   = 0; // the way it goes: -1, 1, or 0 before the first motion
            double                                   from  = 0; // where the stroke began
            double                                   far   = 0; // the furthest it went
            events::TimePoint                        since = {}; // when it began
            std::array<events::TimePoint, kStrokes>  begun = {};
            size_t                                   count = 0;

            // True when the stroke that just ended makes a shake.
            bool move(double at, events::TimePoint now);
        };

        void              forget();

        SAxis             m_x, m_y;
        events::TimePoint m_restUntil = {};
        bool              m_on        = false;
        bool              m_started   = false;
    };

} // namespace gf::pointershake
