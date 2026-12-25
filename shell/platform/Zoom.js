.pragma library

// Screen magnification (Settings > Accessibility > Zoom, GF-064; Super+Alt+8 toggles,
// Super+Alt+= and - change the level). The compositor does it: Hyprland's `cursor:zoom_factor` magnifies the whole
// output around the pointer (1 = off). Pure functions, unit-tested; Zoom.qml sends the request.

const MIN = 1.5;
const MAX = 5;
const STEP = 0.5;
const DEFAULT = 2;

function clampLevel(level) {
    const n = Number(level);
    if (!isFinite(n))
        return DEFAULT;
    return Math.max(MIN, Math.min(MAX, Math.round(n / STEP) * STEP));
}

// The zoom factor the compositor should have: the level while zoom is on, else 1.
function factor(on, level) {
    return on === true ? clampLevel(level) : 1;
}

// One level in or out (direction +1 / -1), clamped, in steps of 0.5.
function step(level, direction) {
    return clampLevel(clampLevel(level) + (direction > 0 ? STEP : -STEP));
}

// Hyprland's picture follows the pointer at its border only: the pointer can stand anywhere in it, at the border too. So what is further
// from the pointer than a hair, this share of what is shown, may be out of sight.
const EDGE = 0.01;
// The longest part of a wide field brought into the picture with the pointer, as a share of what is shown.
const WIDE = 0.8;

// Where the pointer goes along one side so that `lo`..`lo + length` is in the picture: past it, at its far end, since the picture moves
// just enough to keep the pointer; it stays when it is there already. `from`: where it is, null when not known (the middle then).
function along(from, lo, length, shown) {
    const last = lo + Math.max(0, length - 1);
    if (from === null)
        return lo + length / 2;
    if (from < lo)
        return Math.min(last, lo + WIDE * shown);
    return from > last ? Math.max(lo, last - WIDE * shown) : from;
}

// The point the pointer goes to so that `target` ({x, y, w, h}, the output's logical pixels) shows, null when nothing has to move: no
// zoom, or the pointer (`at` {x, y}, null when not known) near enough. `size` ({w, h}): the screen's.
function placeFor(f, at, target, size) {
    if (!(f > 1) || !target || !size)
        return null;
    const shown = {w: size.w / f, h: size.h / f};
    const to = {x: along(at ? at.x : null, target.x, target.w, shown.w), y: along(at ? at.y : null, target.y, target.h, shown.h)};
    return !at || Math.abs(to.x - at.x) > EDGE * shown.w || Math.abs(to.y - at.y) > EDGE * shown.h ? to : null;
}

// Hyprland's request that puts the pointer at a point of the layout, "" for anything that is not a point.
function moveRequest(x, y) {
    return isFinite(x) && isFinite(y) ? "hl.dsp.cursor.move({ x = " + Math.round(x) + ", y = " + Math.round(y) + " })" : "";
}

// Lua function for Hyprland's eval (Quickshell wraps it as `return hl.dispatch(<request>)`); `pcall` so that a Hyprland
// without the option does nothing instead of raising. "" for a factor that is not a number in [1, MAX].
function request(f) {
    const n = Number(f);
    if (!isFinite(n) || n < 1 || n > MAX)
        return "";
    return "function() pcall(hl.config, { cursor = { zoom_factor = " + n.toFixed(2) + " } }) end";
}
