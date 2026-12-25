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

// How much of the visible part of the screen, on each side of the pointer, what is written or focused may stand from it before the
// picture follows: past it, it could be out of sight.
const NEAR = 0.3;

// Whether the picture must move to show `target` ({x, y, w, h}, the output's logical pixels): its middle is further from the last known
// place of the pointer (`at` {x, y}, or null) than NEAR of what a screen of `size` ({w, h}) shows at `f`.
function mustFollow(f, at, target, size) {
    if (!(f > 1) || !target || !size)
        return false;
    if (!at)
        return true;
    const c = middle(target);
    return Math.abs(c.x - at.x) > NEAR * size.w / f || Math.abs(c.y - at.y) > NEAR * size.h / f;
}

// The point the pointer goes to: the middle of a field or a button, the text cursor's place in a wide one.
function middle(target) {
    return {x: target.x + target.w / 2, y: target.y + target.h / 2};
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
