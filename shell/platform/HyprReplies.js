.pragma library

// Hyprland's answers to a few questions asked on its request socket (HyprQuery), read as data.

// `getprop address:0x… no_screen_share`: true when the window is hidden from captures. Hyprland answers with the value alone, or as
// JSON; anything else (an older Hyprland without the property, no answer) is not a yes: Hyprland draws no pixel of a protected
// window for a capture in any case.
function isYes(reply) {
    return /(^|[\s:"{])(true|1)([\s"},]|$)/.test(String(reply || "").trim());
}

// `cursorpos` ("812, 455"): the pointer in layout coordinates, {x, y}; null for anything else.
function pointerOf(reply) {
    const m = /^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$/.exec(String(reply || ""));
    return m ? {x: Number(m[1]), y: Number(m[2])} : null;
}
