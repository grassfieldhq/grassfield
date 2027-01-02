.pragma library

// The Dock's forms, line indicators, hover veil and attention (cahier des charges R-4.2.1, R-4.2.2, R-4.2.4, R-4.2.6, R-4.2.8;
// docs/design-system.md section 12.4). Pure: tests/unit/tst_dockindicators.qml.
//
// Horizon line (the default form): no shelf is drawn; the icons rest on a `dock.lineThickness` line along the whole Dock, and
// under an open app the line thickens to `dock.indicatorThickness` over a share of the icon's width that says how many windows
// it has. Mist shelf: a Mist shelf with the same thick lines under the icons, without the long line. Open air (owner decision
// Q-58): nothing is drawn under the icons, neither shelf nor long line; the same thick lines stand alone under the open apps and
// the hovered icon raises the same veil as with the horizon line. Never a dot.

// "horizon", "shelf" or "open"; anything else reads as the default, the horizon line.
function form(value) {
    return value === "shelf" || value === "open" ? value : "horizon";
}

// Does a hovered icon raise the Mist veil behind it? With the horizon line and in open air (R-4.2.1); the shelf lifts it instead.
function hasVeil(formName) {
    return formName === "horizon" || formName === "open";
}

// Is the long horizon line drawn along the Dock? With the horizon line only: it is that form.
function hasHorizonLine(formName) {
    return formName === "horizon";
}

// What an app's line says. windows: its windows, minimized ones included; minimized: how many of them are minimized;
// launching: a launch from the Dock is waiting for its first window.
//   "open"       at least one window not minimized: the full line;
//   "minimized"  only minimized windows: a pale line that does not move;
//   "launching"  no window yet: a pale line that pulses;
//   "none"       no line.
function state(windows, minimized, launching) {
    const n = windows > 0 ? windows : 0;
    if (n === 0)
        return launching ? "launching" : "none";
    return minimized >= n ? "minimized" : "open";
}

// The share of the icon's width the line takes (R-4.2.4): one window `t.one`, two `t.two`, three or more `t.many`; a launch
// the share of one window; no line 0.
function share(lineState, windows, t) {
    if (lineState === "none")
        return 0;
    if (lineState === "launching" || windows <= 1)
        return t.one;
    return windows === 2 ? t.two : t.many;
}

// The line's opacity in `lineState`: open 1, only minimized windows `t.minimized`, launching `t.launching` (the top of its
// pulse; the bottom is `t.launchingLow`), none 0.
function opacity(lineState, t) {
    switch (lineState) {
    case "open":
        return 1;
    case "minimized":
        return t.minimized;
    case "launching":
        return t.launching;
    default:
        return 0;
    }
}

// The launching line pulses unless Reduce Motion is on or the "Animate opening applications" setting is off: then it stays pale.
function pulses(lineState, reduceMotion, animateOpening) {
    return lineState === "launching" && !reduceMotion && animateOpening;
}

// The relative luminance of an sRGB "#rrggbb" colour (WCAG).
function luminance(hex) {
    const ch = i => {
        const c = parseInt(String(hex).substr(i, 2), 16) / 255;
        return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * ch(1) + 0.7152 * ch(3) + 0.0722 * ch(5);
}

// The ink of the lines: of the two ground colours, `light` (the light ground) and `deep` (the deep one), the one that stands out
// most from the surface under the icons (`luma`, its relative luminance: the wallpaper with the horizon line, the Mist over it with
// the shelf; the Dock's own reading of it). By contrast ratio, not by the icons' tone threshold: the ratio holds 3:1 for an opaque
// line over any uniform surface (tests/unit/tst_dockindicators.qml). With no reading (luma < 0) the one for the appearance.
function ink(luma, appearanceDark, light, deep) {
    return inkOver(luma, luma, appearanceDark, light, deep);
}

// The worst contrast ratio of an ink of relative luminance `inkLum` over any luminance of [lo, hi]: 1 when the ink's own
// luminance lies in the span, else the ratio against its nearer end.
function worstRatio(inkLum, lo, hi) {
    if (inkLum >= lo && inkLum <= hi)
        return 1;
    const near = inkLum < lo ? lo : hi;
    return (Math.max(inkLum, near) + 0.05) / (Math.min(inkLum, near) + 0.05);
}

// The ink of the lines over a surface whose luminance spans [lo, hi] (cahier des charges R-4.2.4, R-4.2.6, R-8.4): of the two
// ground colours, the one with the better worst-case contrast over the whole span. The span is the strip the lines are drawn
// on (Dock.qml lineSpan: from the icons' edge to the screen's edge), never the whole shelf: a dark band under light hills
// takes the light ground although the shelf's middle luminance is light (2026-12-09 audit: the deep ground there gave the
// default wallpaper's line 1.05:1). With no reading (lo < 0, or no span) the one for the appearance.
function inkOver(lo, hi, appearanceDark, light, deep) {
    if (!(lo >= 0) || !(hi >= lo))
        return appearanceDark ? light : deep;
    return worstRatio(luminance(light), lo, hi) >= worstRatio(luminance(deep), lo, hi) ? light : deep;
}

// The distance from the icon's edge to the middle of the lines: `gap` (dock.indicatorGap), then half the thick line, so the thin
// horizon line and the thick indicator share a middle and the indicator reads as the line thickening.
function across(gap, thickness) {
    return gap + thickness / 2;
}

// A line `length` x `thickness` under the icon of a tile, in the tile's box (the icon at its origin, `iconSize` square), on the
// screen-edge side of the icon, its middle `middle` beyond the icon's edge (across()), centred on the icon along the Dock.
// Whole pixels.
function lineRect(edge, iconSize, middle, length, thickness) {
    const len = Math.round(length);
    const along = Math.round((iconSize - len) / 2);
    const off = Math.round(middle - thickness / 2);
    if (edge === "left")
        return {x: -off - thickness, y: along, w: thickness, h: len};
    if (edge === "right")
        return {x: iconSize + off, y: along, w: thickness, h: len};
    return {x: along, y: iconSize + off, w: len, h: thickness};
}

// The horizon line along the whole shelf, in the shelf's box (`shelfW` x `shelfH`, the icons `padding` in from its edges):
// `thickness` across, its middle `middle` beyond the icons on the screen-edge side.
function horizonRect(edge, shelfW, shelfH, padding, iconSize, middle, thickness) {
    const off = Math.round(middle - thickness / 2);
    if (edge === "left")
        return {x: padding - off - thickness, y: 0, w: thickness, h: shelfH};
    if (edge === "right")
        return {x: padding + iconSize + off, y: 0, w: thickness, h: shelfH};
    return {x: 0, y: padding + iconSize + off, w: shelfW, h: thickness};
}

// The veil behind a hovered icon (the horizon line form) and the attention plate (both forms): the icon's box grown by half of
// `inset` on every side, so the icon sits `inset` / 2 inside it and the veil reaches its neighbours' edges, not over them.
function veilRect(iconX, iconY, iconSize, inset) {
    const half = Math.round(inset / 2);
    return {x: iconX - half, y: iconY - half, w: iconSize + 2 * half, h: iconSize + 2 * half};
}

// The veil's corner at `iconSize`: the token is the one at the default size, and it follows the icon as the icon's own corner does
// (Geometry.metrics), so a small Dock's veil is not a disc nor a large one's nearly square.
function veilRadius(radius, iconSize, defaultSize) {
    return radius * iconSize / defaultSize;
}

// Remove from Dock (docs/design-system.md section 8: the icon dissolves into Mist, 220 ms on the exit curve; UI audit 2026-12-09
// T5.4): the icon fades out over `normal` while a Mist veil rises behind it and goes with it (`veil`: its half to rise, its half to
// go). Under Reduce Motion a fade of the icon alone within `reducedMax`, no veil. Nothing moves or grows: no burst, no "poof".
function dissolvePlan(reduceMotion, normal, reducedMax) {
    return reduceMotion ? {duration: Math.min(normal, reducedMax), veil: false} : {duration: normal, veil: true};
}

// How far a hovered icon rises (the shelf form, R-4.2.1): `lift` away from the screen edge, none with the horizon line or in
// open air (they have the veil) or under Reduce Motion (it would jump).
function hoverLift(formName, hovered, reduceMotion, lift) {
    return formName === "shelf" && hovered && !reduceMotion ? lift : 0;
}

// A translated pattern with %1 and %2 filled in one pass (a name holding "%2" stays as it is).
function fill(pattern, first, second) {
    return String(pattern).replace(/%([12])/g, (m, d) => (d === "1" ? String(first) : String(second)));
}

// What an app is for, beside its name in the Dock's label: its generic name, or "" when there is none or the name already says it
// ("Calculator", "Text Editor" for "GNOME Text Editor").
function trade(name, generic) {
    const kind = String(generic || "").trim();
    return kind === "" || String(name).toLowerCase().indexOf(kind.toLowerCase()) >= 0 ? "" : kind;
}

// The label of an app tile: its name, then how many windows it has (R-4.2.1), as one translated sentence (R-0.6, UI audit
// 2026-12-09 § 10.2): `pattern` "%1 · %2" (the name, then the count), `count` the count already worded by the caller ("1 window",
// or the %n plural "3 windows"). No window: the name alone.
function label(name, windows, pattern, count) {
    if (!(windows > 0))
        return name;
    return fill(pattern, name, count);
}

// A Dock item's accessible name: `base` (the name with its state, one translated sentence) and then each detail ("3 updates",
// "needs attention"), joined by the translated `joiner` "%1, %2" so a translation orders and punctuates them.
function spoken(base, details, joiner) {
    let out = String(base);
    for (const d of details || []) {
        if (d)
            out = fill(joiner, out, d);
    }
    return out;
}

// What an app's line and window count tell (R-4.2.4, R-4.2.5): {windows, minimized} of `infos` ([{minimized, here}], one per
// window: `here` whether it is on the desktop the focused display shows, or on none, as a minimized or hidden window that comes
// back there). With `currentOnly` (dock.currentDesktopOnly) only the windows here count; otherwise every window does.
function counted(infos, currentOnly) {
    const list = (Array.isArray(infos) ? infos : []).filter(w => w && (!currentOnly || w.here !== false));
    return {windows: list.length, minimized: list.filter(w => w.minimized === true).length};
}
