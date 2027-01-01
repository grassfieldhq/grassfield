.pragma library

// The row of named desktops at the top of the Overview (cahier des charges § 6.4 and R-8.3; docs/design-system.md section 12.13).
// Pure: tests/unit/tst_overviewmotion.qml.

// The relative luminance of a colour: a QML color ({r, g, b} in 0..1), or the text of one, which is what a palette or a token gives
// (Appearance.colors, Tokens.colorBrand: "#27723F"). Read as a color, a text had no luminance at all, so no ratio was ever reached: every ring
// of the Overview fell back (audit of January 2027, VQ-028).
function luminance(colour) {
    const lin = c => c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    const part = i => parseInt(colour.slice(-6).substr(i, 2), 16) / 255;
    const c = typeof colour === "string" ? {r: part(0), g: part(2), b: part(4)} : colour;
    return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

// WCAG contrast ratio of two colours.
function contrast(a, b) {
    const la = luminance(a), lb = luminance(b);
    return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
}

// The selection ring's colour: the horizon line's (`line`, colors.accentLine) where it holds `min` against the Mist under it
// (`tint`), else the text colour (`text`), as every focus ring falls back (docs/design-system.md section 11).
function ringColor(line, tint, text, min) {
    return contrast(line, tint) >= min ? line : text;
}

// The ring of a window lies on the dimmed wallpaper, not on the Mist (audit of 2026-12-24: on the night hills the ring of a light
// appearance was dark on dark). `span` is the wallpaper's luminance range there ({lumMin, lumMax}, null when unknown: any), `dim` the
// opacity of the black over it. {ring, edge}: the horizon line's colour (`line`) where it holds `min` against both ends, else the better of
// the two grounds the Dock's line takes (`light`, `deep`); where neither holds (a picture that goes from the sun to the night: every light
// appearance's), the two together, the light line and the deep one round it (`edge`, null otherwise): one of them shows on anything
// (audit of 2026-12-25, A3-34: nearly white on a pale sky, 1.6:1).
function windowRing(line, span, dim, light, deep, min) {
    const kept = Math.pow(1 - dim, 2.2);
    const lo = (span ? span.lumMin : 0) * kept, hi = (span ? span.lumMax : 1) * kept;
    const worst = c => {
        const l = luminance(c);
        return l > hi ? (l + 0.05) / (hi + 0.05) : l < lo ? (lo + 0.05) / (l + 0.05) : 1;
    };
    if (worst(line) >= min)
        return {ring: line, edge: null};
    if (worst(light) >= min || worst(deep) >= min)
        return {ring: worst(light) >= worst(deep) ? light : deep, edge: null};
    return {ring: light, edge: deep};
}

// One arrow key in the row (R-8.3). The keyboard is on a desktop's miniature (`row` "thumb": Return goes to that desktop) or on its
// name under it ("name": Return renames it). `canName` says whether the desktop under the keyboard has a name to edit (not "+" nor
// a Split View desktop). Returns {row, leave}: Down goes from the miniature to its name, then out of the row to the windows
// (`leave`); Up goes from the name back to the miniature; Left and Right keep the row, the miniature where there is no name.
function step(row, dir, canName) {
    if (dir === "down") {
        if (row === "thumb" && canName)
            return {row: "name", leave: false};
        return {row: "thumb", leave: true};
    }
    if (dir === "up")
        return {row: "thumb", leave: false};
    return {row: row === "name" && canName ? "name" : "thumb", leave: false};
}
