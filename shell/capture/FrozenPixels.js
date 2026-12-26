.pragma library

// The pixels of a frozen picture, for Pick Color and Ruler (ADR-0079 section 3.2, R-6.14.7; spec docs/specs/capture-suite.md
// § 3.1): the helper's frame (a binary PPM) read as it is, the colour of a device pixel, that colour as text, and the edges round
// a pixel. Pure functions (tests/unit/tst_frozenpixels.qml).

// The largest picture read, in pixels (the largest display supported is 8K, 33 million).
var MAX_PIXELS = 50000000;

// A binary PPM (P6, 8 bits a channel) as {w, h, offset, bytes}, or null. `data` is an ArrayBuffer or a Uint8Array.
function read(data) {
    const bytes = data instanceof Uint8Array ? data : data ? new Uint8Array(data) : new Uint8Array(0);
    if (bytes.length < 11 || bytes[0] !== 0x50 || bytes[1] !== 0x36)
        return null;
    const space = c => c === 0x20 || (c >= 0x09 && c <= 0x0d);
    let i = 2;
    const numbers = [];
    while (numbers.length < 3) {
        const from = i;
        while (i < bytes.length && space(bytes[i]))
            i++;
        if (i === from)
            return null;
        let n = 0, digits = 0;
        while (i < bytes.length && bytes[i] >= 0x30 && bytes[i] <= 0x39 && digits < 6) {
            n = n * 10 + bytes[i] - 0x30;
            digits++;
            i++;
        }
        if (digits === 0)
            return null;
        numbers.push(n);
    }
    // One white-space character, then the pixels.
    if (i >= bytes.length || !space(bytes[i]))
        return null;
    const [w, h, max] = numbers;
    if (w < 1 || h < 1 || max !== 255 || w * h > MAX_PIXELS || bytes.length - i - 1 < 3 * w * h)
        return null;
    return {w: w, h: h, offset: i + 1, bytes: bytes};
}

// The colour of a device pixel, [r, g, b] from 0 to 255 (null outside the picture).
function colourAt(picture, x, y) {
    if (!picture || x < 0 || y < 0 || x >= picture.w || y >= picture.h)
        return null;
    const i = picture.offset + 3 * (y * picture.w + x);
    return [picture.bytes[i], picture.bytes[i + 1], picture.bytes[i + 2]];
}

// ---- the colour as text ----

// The forms Pick Color copies (capture.colorFormat), in the bar's order.
var FORMATS = ["hex", "rgb", "hsl", "oklch"];

function hue(r, g, b, max, span) {
    if (span === 0)
        return 0;
    const h = max === r ? (g - b) / span : max === g ? (b - r) / span + 2 : (r - g) / span + 4;
    return (h * 60 + 360) % 360;
}

// `rgb` as {h, s, l}: degrees and percents, whole numbers.
function hsl(rgb) {
    const [r, g, b] = rgb.map(v => v / 255);
    const max = Math.max(r, g, b);
    const min = Math.min(r, g, b);
    const l = (max + min) / 2;
    const s = max === min ? 0 : (max - min) / (1 - Math.abs(2 * l - 1));
    return {h: Math.round(hue(r, g, b, max, max - min)) % 360, s: Math.round(s * 100), l: Math.round(l * 100)};
}

// `rgb` (sRGB) as {l, c, h} in OKLCH (Björn Ottosson's OKLab, the matrices of CSS Color 4). A grey has no hue: 0.
function oklch(rgb) {
    const [r, g, b] = rgb.map(v => v / 255).map(v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4));
    const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    const a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
    const bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
    const c = Math.hypot(a, bb);
    return {l: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, c: c, h: c < 0.0005 ? 0 : (Math.atan2(bb, a) * 180 / Math.PI + 360) % 360};
}

// A number with at most `digits` decimals and no zeros after them ("0.5", "12", "0").
function short(v, digits) {
    return String(Number(v.toFixed(digits)));
}

// The colour in a form a style sheet, a design tool or a program reads (never the language's decimal comma).
function colourText(rgb, format) {
    if (!rgb)
        return "";
    if (format === "rgb")
        return "rgb(" + rgb.join(", ") + ")";
    if (format === "hsl") {
        const c = hsl(rgb);
        return "hsl(" + c.h + ", " + c.s + "%, " + c.l + "%)";
    }
    if (format === "oklch") {
        const c = oklch(rgb);
        return "oklch(" + short(c.l, 3) + " " + short(c.c, 3) + " " + short(c.h, 1) + ")";
    }
    return "#" + rgb.map(v => v.toString(16).padStart(2, "0")).join("").toUpperCase();
}

// ---- the edges ----

// Two pixels are on both sides of an edge when one of their channels differs by more than this (of 255): a gradient's step or an
// image's noise is none, a hairline on a panel is one.
var EDGE = 16;

function differs(picture, a, b) {
    const p = picture.bytes;
    return Math.abs(p[a] - p[b]) > EDGE || Math.abs(p[a + 1] - p[b + 1]) > EDGE || Math.abs(p[a + 2] - p[b + 2]) > EDGE;
}

function at(picture, x, y) {
    return picture.offset + 3 * (y * picture.w + x);
}

// The room round a device pixel, up to the first pixel each way that differs from it (or the picture's edge): {x, y, w, h} in
// device pixels, the pixel's own row and column.
function roomAt(picture, x, y) {
    if (!picture || x < 0 || y < 0 || x >= picture.w || y >= picture.h)
        return null;
    const own = at(picture, x, y);
    let left = x, right = x + 1, top = y, bottom = y + 1;
    while (left > 0 && !differs(picture, own, at(picture, left - 1, y)))
        left--;
    while (right < picture.w && !differs(picture, own, at(picture, right, y)))
        right++;
    while (top > 0 && !differs(picture, own, at(picture, x, top - 1)))
        top--;
    while (bottom < picture.h && !differs(picture, own, at(picture, x, bottom)))
        bottom++;
    return {x: left, y: top, w: right - left, h: bottom - top};
}

// The nearest edge to `v` (a real device coordinate, 0 to `limit`) at most `reach` away, or `v` rounded when there is none.
// `edge(line, across)` says whether the pixels on both sides of `line` differ; `lines` are the rows (or columns) looked along.
function nearest(v, limit, reach, lines, edge) {
    const from = Math.min(limit, Math.max(0, Math.round(v)));
    for (let d = 0; d <= reach; d++) {
        for (const line of d === 0 ? [from] : [from - d, from + d]) {
            if (line === 0 || line === limit || (line > 0 && line < limit && lines.some(l => edge(line, l))))
                return line;
        }
    }
    return from;
}

// A point (real device coordinates) brought to the edges near it, each way on its own: the row and the column it is on are looked
// along, and those `reach` pixels beside them, so that a point just outside a corner still finds both of its edges.
function snapped(picture, x, y, reach) {
    const rows = [y, y - reach, y + reach].map(v => Math.min(picture.h - 1, Math.max(0, Math.floor(v))));
    const columns = [x, x - reach, x + reach].map(v => Math.min(picture.w - 1, Math.max(0, Math.floor(v))));
    return {
        x: nearest(x, picture.w, reach, rows, (line, row) => differs(picture, at(picture, line - 1, row), at(picture, line, row))),
        y: nearest(y, picture.h, reach, columns, (line, column) => differs(picture, at(picture, column, line - 1), at(picture, column, line)))
    };
}

// The rectangle between two points of the picture.
function between(a, b) {
    return {x: Math.min(a.x, b.x), y: Math.min(a.y, b.y), w: Math.abs(a.x - b.x), h: Math.abs(a.y - b.y)};
}
