#pragma once

// Show Clicks (gfc/1 feature "pointer-clicks"; ADR-0066 slice D1, ADR-0079 section 5, cahier des charges R-6.14.10).
// Plain C++ with no Hyprland includes, so it is unit-testable (compositor/tests/PointerClicksTest.cpp); the glue is
// src/PresentationPointer.cpp.
//
// While the shell asks for it (config "pointerClicks" = "true"), each press of a pointer button posts where the pointer was, and
// nothing else: not the button, the window under it, a release or a motion, and never a key. Off at load, off while the session
// is locked. The shell draws the ripple (shell/capture/CaptureClicks.qml).

#include "EventThrottle.hpp"

#include <cstdint>
#include <optional>
#include <string_view>

namespace gf::pointerclicks {

    inline constexpr std::string_view kConfigPointerClicks = "pointerClicks";

    // The places posted: at most this many at once, then one per kRefill. A person never clicks so fast; a virtual pointer can,
    // and its flood must leave the event budget to the other events (core/EventThrottle.hpp). What is over is dropped.
    inline constexpr size_t           kBurst  = 8;
    inline constexpr events::Duration kRefill = std::chrono::milliseconds(50);
    // Each click has an event key of its own (the throttle keeps only the latest event of a key), out of this many.
    inline constexpr uint64_t         kKeys = 8;

    struct SClick {
        int      x  = 0; // layout coordinates, whole pixels
        int      y  = 0;
        uint64_t id = 0; // the event key's id (below kKeys)
    };

    class CClickReport {
      public:
        CClickReport();

        void                  setOn(bool on);
        bool                  on() const;

        // A press with the pointer at (x, y): what to post, nullopt while off or locked, for a place that is no number or
        // beyond a million pixels, or over the budget.
        std::optional<SClick> press(double x, double y, bool locked, events::TimePoint now);

      private:
        events::CTokenBucket m_budget;
        uint64_t             m_seq = 0;
        bool                 m_on  = false;
    };

} // namespace gf::pointerclicks
