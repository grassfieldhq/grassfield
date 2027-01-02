.pragma library

// The device pixel grid, one place for the shell and the apps (ADR-0073; docs/specs/ui.md "Pixel grid"; UI audit of
// 2026-12-12, C2 and P). A logical pixel is `ratio` device pixels: 1 at scale 1, 1.25 on a 1.25 output, 2 at 2x. A line, an edge
// or a stroke is sharp only when it covers whole device pixels and starts on one; these functions turn a logical value into the
// nearest one that does. Every hairline, seam, stroke width and snapped position in QML comes from here
// (tests/ci/pixel_grid.py fails on a local formula or on a read of Screen.devicePixelRatio outside `ratio`).
//
// The ratio is the WINDOW's (QQuickWindow.devicePixelRatio, what its surface is drawn at): on Wayland the screen's ratio
// (Screen.devicePixelRatio) is wl_output's integer scale, 2 on a 1.25 output, while a window that uses fractional scaling is
// drawn at 1.25. A component binds its ratio once:
//     property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
// The screen's ratio is only the fallback before the item is in a window. A host whose window cannot report the output's scale
// (a shell layer, if the live check of ADR-0073 shows it at 2 on a 1.25 output) sets the component's pixelRatio itself.

// The device pixels per logical pixel of a window; `fallback` (the screen's) while there is no window; 1 when neither is known.
function ratio(window, fallback) {
    if (window && window.devicePixelRatio > 0)
        return window.devicePixelRatio;
    return fallback > 0 ? fallback : 1;
}

// The device pixels per logical pixel along one side of a window. A window's surface has whole device pixels: 690 logical pixels at
// 1.25 are 862.5, the surface is 863, and the scene is stretched to it by 863 / 862.5. A thing placed far from the window's
// corner is on the device grid only when it is snapped with this ratio, not with `ratio`. `extent` is the window's width or
// height in logical pixels; `r` alone while it is not known.
function axisRatio(extent, r) {
    const k = r > 0 ? r : 1;
    return extent > 0 ? Math.max(1, Math.round(extent * k)) / extent : k;
}

// One device pixel, in logical pixels: a hairline, a seam, the matt edge of the Mist.
function hairline(r) {
    return 1 / (r > 0 ? r : 1);
}

// A logical width as whole device pixels, never under one: a border or a stroke that a design token gives in logical pixels
// (control.borderWidth 1 is 1 px at 1x, 1 px at 1.25 rather than 1.25, 2 px at 2x).
function stroke(width, r) {
    const k = r > 0 ? r : 1;
    return Math.max(1, Math.round(width * k)) / k;
}

// How far a ring drawn outside a control reaches from it, its gap included (FocusRing.outset): the room a view that clips leaves round
// what it holds, or the view cuts the ring (docs/design-system.md section 11). `line` and `gap` are the ring's two tokens.
function ringRoom(line, gap, r) {
    return stroke(line, r) + stroke(gap, r);
}

// A logical length as a whole count of device pixels, never under one (a raster decoded for its drawn size, a stroke's width in
// device pixels).
function devicePixels(v, r) {
    return Math.max(1, Math.round(v * (r > 0 ? r : 1)));
}

// The symbols are drawn three times, their straight edges on the pixels of 24, 20 and 16 px (branding/glyphs, ADR-0122): the
// drawing for a symbol of `pixels` device pixels is the largest one that goes into it a whole number of times (32 px is the
// drawing of 16 twice as large), else the nearest.
function symbolDrawing(pixels) {
    const drawings = [24, 20, 16];
    return drawings.find(d => pixels % d === 0) ?? drawings.reduce((a, b) => Math.abs(b - pixels) < Math.abs(a - pixels) ? b : a);
}

// A logical position or size on the nearest device pixel edge.
function snap(v, r) {
    const k = r > 0 ? r : 1;
    return Math.round(v * k) / k;
}

// The device pixel edge at or below / at or above a logical value (a box that must not shrink rounds up).
function snapDown(v, r) {
    const k = r > 0 ? r : 1;
    return Math.floor(v * k + 1e-6) / k;
}

function snapUp(v, r) {
    const k = r > 0 ? r : 1;
    return Math.ceil(v * k - 1e-6) / k;
}

// Where a stroke's centre line goes so that the stroke covers whole device pixels: a pixel's centre for an odd width in device
// pixels, a pixel edge for an even one (docs/design-system.md section 12.3). `width` is the stroke's logical width.
function strokeCentre(v, width, r) {
    const k = r > 0 ? r : 1;
    const d = v * k;
    const odd = Math.max(1, Math.round(width * k)) % 2 === 1;
    return (odd ? Math.floor(d) + 0.5 : Math.round(d)) / k;
}

// A whole ratio for a texture drawn without smoothing (the Mist's grain): each texel covers whole device pixels, 1 at scales
// under 1.5 (one texel per device pixel), 2 from 1.5 to 2.
function wholeRatio(r) {
    return Math.max(1, Math.round(r > 0 ? r : 1));
}

// True when a logical value lies on a device pixel edge (tests and assertions).
function onGrid(v, r) {
    const d = v * (r > 0 ? r : 1);
    return Math.abs(d - Math.round(d)) < 0.01;
}
