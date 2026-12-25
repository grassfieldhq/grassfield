.pragma library

// The frozen screen's decisions (ADR-0066 D-1 and D-2, slices A5 and A6; spec docs/specs/capture-suite.md § 3.1): which frozen
// screen the shell shows, where a point of a display lies in its picture's device pixels, the pixels a choice covers, and the
// loupe: what it magnifies and where its plate goes. Pure functions (tests/unit/tst_capturefrozen.qml); CaptureFrozen.qml holds
// the state and FrozenLoupe.qml draws the loupe.
//
// Three units: `bounds` {w, h} is a display in logical pixels, `pixels` {w, h} the picture of it in device pixels, and a `pixel`
// {x, y} one device pixel of that picture, whole numbers from 0.

// The loupe shows each device pixel ZOOM device pixels wide.
var ZOOM = 8;

// The tools of the frozen screen (ADR-0079 section 3.2), as the shell asks for them.
var TOOLS = ["color", "ruler"];

// What the shell shows after a change of the helper's state: {kind, mode, token, frames, tool}, or null. A frozen state with a token
// and its frames is shown, unless it was answered already (`answered`, its token); one for a tool only when the shell asked for one
// (`tool`); anything else closes it.
function follow(state, answered, tool) {
    if (!state || state.phase !== "frozen" || state.token === "" || state.token === answered || state.frames.length === 0)
        return null;
    if (state.kind !== "shot" && !(state.kind === "tool" && TOOLS.indexOf(tool) >= 0))
        return null;
    return {kind: state.kind, mode: state.mode, token: state.token, frames: state.frames, tool: state.kind === "tool" ? tool : ""};
}

// Whether a frozen state holds the pictures Draw on Screen asked for (`tool` "draw"): CaptureDraw shows them and lets the helper go.
function drawingsOwn(state, tool) {
    return !!state && state.phase === "frozen" && state.kind === "tool" && tool === "draw";
}

// Whether every display that still exists (`names`) and has a frame has read its picture (`loaded`, {name: true}).
function allLoaded(frames, loaded, names) {
    return frames.every(f => loaded[f.output] === true || names.indexOf(f.output) < 0);
}

// The frame of a display, or null.
function frameOf(frames, name) {
    return (Array.isArray(frames) ? frames : []).find(f => f.output === name) || null;
}

function clampTo(v, low, high) {
    return Math.min(high, Math.max(low, v));
}

function known(size) {
    return !!size && size.w > 0 && size.h > 0;
}

// The device pixel under a point of the display, kept in the picture.
function pixelAt(x, y, bounds, pixels) {
    if (!known(bounds) || !known(pixels))
        return {x: 0, y: 0};
    return {x: clampTo(Math.floor(x * pixels.w / bounds.w), 0, pixels.w - 1), y: clampTo(Math.floor(y * pixels.h / bounds.h), 0, pixels.h - 1)};
}

// The centre of a device pixel, back in the display's logical coordinates.
function pointAt(pixel, bounds, pixels) {
    if (!known(bounds) || !known(pixels))
        return {x: 0, y: 0};
    return {x: (pixel.x + 0.5) * bounds.w / pixels.w, y: (pixel.y + 0.5) * bounds.h / pixels.h};
}

// The point moved by whole device pixels (the arrow keys), kept on the display.
function nudged(x, y, dx, dy, bounds, pixels) {
    const at = pixelAt(x, y, bounds, pixels);
    return pointAt({x: clampTo(at.x + dx, 0, pixels.w - 1), y: clampTo(at.y + dy, 0, pixels.h - 1)}, bounds, pixels);
}

// The device pixels an arrow key moves the point by ({dx, dy}; `step` with Shift), or null for another key.
var FAST = 10;
function arrow(key, shift) {
    const n = shift ? FAST : 1;
    switch (key) {
    case Qt.Key_Left:
        return {dx: -n, dy: 0};
    case Qt.Key_Right:
        return {dx: n, dy: 0};
    case Qt.Key_Up:
        return {dx: 0, dy: -n};
    case Qt.Key_Down:
        return {dx: 0, dy: n};
    }
    return null;
}

// A logical span as whole device pixels, rounded outwards: the helper's own crop (packaging/bin/grassfield-capture device_span),
// so that the readout says the size of the picture that will be saved.
function deviceSpan(start, size, scale, limit) {
    const lo = clampTo(Math.floor(start * scale + 1e-6), 0, limit);
    const hi = clampTo(Math.ceil((start + size) * scale - 1e-6), 0, limit);
    return {lo: lo, hi: Math.max(lo, hi)};
}

// The size in device pixels of the picture a choice {x, y, w, h} (logical, on its display) gives.
function cropSize(r, scale, pixels) {
    const x = deviceSpan(r.x, r.w, scale, pixels.w);
    const y = deviceSpan(r.y, r.h, scale, pixels.h);
    return {w: x.hi - x.lo, h: y.hi - y.lo};
}

function sizeText(size) {
    return size.w + " × " + size.h;
}

// ---- the loupe ----

// How many device pixels the loupe shows across for a side of about `side` logical pixels: an odd number, so that one pixel is in
// the middle, at least 3.
function loupeCount(side, ratio) {
    const n = Math.floor(side * (ratio > 0 ? ratio : 1) / ZOOM);
    return Math.max(3, n % 2 === 1 ? n : n - 1);
}

// The loupe's side in logical pixels: `count` device pixels at ZOOM, whole device pixels on the display.
function loupeSide(count, ratio) {
    return count * ZOOM / (ratio > 0 ? ratio : 1);
}

// The part of the display's picture the loupe magnifies, in the display's logical coordinates: `count` device pixels each way
// round `pixel`. At an edge it reaches past the picture (nothing is drawn there) rather than move: the middle is always the pixel
// under the pointer.
function loupeSource(pixel, count, bounds, pixels) {
    if (!known(bounds) || !known(pixels))
        return {x: 0, y: 0, w: 0, h: 0};
    const half = (count - 1) / 2;
    const kx = bounds.w / pixels.w;
    const ky = bounds.h / pixels.h;
    return {x: (pixel.x - half) * kx, y: (pixel.y - half) * ky, w: count * kx, h: count * ky};
}

// Where the loupe's plate goes: right of and below the point by `offset`; on the other side when it would leave the display (each
// way on its own), and always inside it.
function loupePlace(x, y, size, bounds, offset) {
    const side = (at, length, limit) => {
        const after = at + offset;
        const before = at - offset - length;
        return clampTo(after + length <= limit ? after : before, 0, Math.max(0, limit - length));
    };
    return {x: side(x, size.w, bounds.w), y: side(y, size.h, bounds.h)};
}
