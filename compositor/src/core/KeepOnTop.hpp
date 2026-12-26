#pragma once

// Keep on Top (ADR-0079 lot 10, cahier R-6.14.9; docs/specs/compositor.md "Keep on Top"; gfc/1 feature "keep-on-top").
// Plain C++ with no Hyprland includes, so it is unit-testable (compositor/tests/KeepOnTopTest.cpp); the glue is
// src/KeepOnTop.cpp.
//
// Hyprland has no layer between its windows and the shell's surfaces, and its `pin` shows a window on every workspace. The plugin
// keeps the order itself: before each frame is built it looks at the windows of the workspaces that hold a kept one and raises
// again what an ordinary window came over. No frame is built in the wrong order.

#include <cstdint>
#include <optional>
#include <span>
#include <string>
#include <string_view>
#include <vector>

namespace gf::keep {

    // At most this many windows are kept (the event that lists them stays under Hyprland's 1024 bytes).
    inline constexpr size_t kMaxKept = 32;

    enum class Request : uint8_t { On, Off, Toggle, State };
    std::optional<Request> parseRequest(std::string_view text);

    // One window of a workspace, as Hyprland stacks them.
    struct Stacked {
        uint64_t id    = 0;
        bool     kept  = false; // kept, or a window of a kept one (its dialogs go with it)
        bool     child = false; // a sheet or a dialog (it has a parent window), or an X11 menu

        bool     operator==(const Stacked&) const = default;
    };

    // The windows to raise, in this order, so that the kept ones are above every ordinary window of `stack` (bottom to top). Each
    // group keeps its own order. A sheet or a dialog that is over the front ordinary window stays over the kept ones. Empty when
    // the order is right, whatever it is above.
    std::vector<uint64_t> raises(std::span<const Stacked> stack);

    // The gfc/1 event `kept`: the whole set, by address, the first kept first. At most kMaxKept.
    std::string keptJson(std::span<const uint64_t> windows);

} // namespace gf::keep
