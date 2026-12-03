.pragma library

// The row of named desktops at the top of the Overview (cahier des charges § 6.4 and R-8.3; docs/design-system.md section 12.13).
// Pure: tests/unit/tst_overviewmotion.qml.

// WCAG contrast ratio of two colours given as {r, g, b} in 0..1 (a QML color reads so).
function contrast(a, b) {
    const lin = c => c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    const lum = c => 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
    const la = lum(a), lb = lum(b);
    return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
}

// The selection ring's colour: the horizon line's (`line`, colors.accentLine) where it holds `min` against the Mist under it
// (`tint`), else the text colour (`text`), as every focus ring falls back (docs/design-system.md section 11).
function ringColor(line, tint, text, min) {
    return contrast(line, tint) >= min ? line : text;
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
