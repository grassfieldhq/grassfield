#pragma once

// What the presentation tools of the shell need of the pointer (ADR-0079 section 5): the places of the clicks for Show Clicks
// (gfc/1 feature "pointer-clicks") and whether it is being shaken for Find Pointer ("pointer-shake"). Hyprland glue; the decisions are in
// core/PointerClicks.* and core/PointerShake.*.
//
// No listener of its own: the plugin's pointer button and motion listeners (main.cpp) call it. Nothing is computed, read or posted
// until the shell turned it on, and nothing while the session is locked. Observed, never cancelled. Compositor thread only,
// nothing blocks.

#include <string_view>

namespace gf::presentation {

    // hl.plugin.grassfield.config(key, value): true when the key is one of these tools' (a value it does not take is refused and
    // logged here), false for any other key.
    bool config(std::string_view key, std::string_view value);

    // From the plugin's first pointer button listener, before Hyprland handles the button.
    void beforePointerButton(bool pressed);

    // From the plugin's pointer motion listener.
    void beforePointerMotion();

    // Unload: everything off, as at load.
    void stop();

} // namespace gf::presentation
