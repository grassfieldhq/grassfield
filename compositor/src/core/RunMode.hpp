#pragma once

// The run mode (ADR-0019): the one rule every Grassfield component uses. A development run is GRASSFIELD_DEV == "1"
// while GRASSFIELD_SESSION != "1"; only the exact string "1" counts for either. The plugin has no Qt, so a development
// hook of the plugin reads Hyprland's process environment and decides here. A GRASSFIELD_DEV=1 that leaked into a
// Grassfield session opens no development hook: session.lua sets GRASSFIELD_SESSION=1 with hl.env, which calls setenv in
// Hyprland's own process (read from the 0.56.2 binary), so the plugin sees it. The plugin has no development hook at
// present (its only one, the funnel's shader fault, went with the funnel in lot 2 of ADR-0068); the rule stays here for
// the next one. Pure (no Hyprland include): tests/RunModeTest.cpp checks it against the shared vectors
// (tests/fixtures/run-mode-vectors.json), the ones the shell's RunMode.js and the apps are held to.

namespace gf::runmode {

    // `devValue`, `sessionValue`: the raw values of GRASSFIELD_DEV and GRASSFIELD_SESSION (null: unset).
    bool dev(const char* devValue, const char* sessionValue);

    // A Grassfield session: GRASSFIELD_SESSION == "1".
    bool session(const char* sessionValue);

} // namespace gf::runmode
