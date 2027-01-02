.pragma library
.import "GlassTint.js" as GlassTint
.import "HillsSeen.js" as Seen

// The Grassfield hills as pictures (ADR-0129, GrassfieldHills.qml): where the picture stands on an output, which file it takes, and how
// light it is there, from what branding/wallpapers/ship.py measured once (HillsSeen.js). Pure: tests/unit/tst_hills.qml.

// The pictures' own sizes (hills/): a whole screen, and a tile. The large one is decoded at the smallest of SIZES that holds the output.
const ASPECT = 16 / 9;
const SMALL = 640;
const SIZES = [1280, 1920, 2560];
// Under the horizon the clouds are behind the land (branding/wallpapers/scene.py).
const HORIZON = 0.7;

function known(variant) {
    return Object.prototype.hasOwnProperty.call(Seen.SEEN, variant);
}

// The picture over an output of w x h: it covers it, centred, and its foot stands on the output's: what is cut is sky, never the land.
function frame(w, h) {
    const width = Math.max(w, h * ASPECT);
    return {x: (w - width) / 2, y: h - width / ASPECT, width: width, height: width / ASPECT};
}

// The file and the width it is decoded at for a picture `width` pixels wide (device pixels).
function file(variant, width) {
    if (width <= SMALL)
        return {name: "hills/" + variant.replace(".", "-") + "-small.webp", width: SMALL};
    return {name: "hills/" + variant.replace(".", "-") + ".webp", width: SIZES.find(s => s >= width) ?? SIZES[SIZES.length - 1]};
}

// What the layers' shader has to know of an hour: {fog, shadows, dark}.
function look(variant) {
    return known(variant) ? Seen.SEEN[variant] : null;
}

// The luminance of a grey written as two hexadecimal digits at `at` of `text`.
function lum(text, at) {
    const grey = parseInt(text.substr(at, 2), 16) / 255;
    return GlassTint.luminance([grey, grey, grey]);
}

// The lowest and highest luminance of a rectangle of the picture (fractions of it). `moved`: the clouds, the mist and the shadows may
// be anywhere on their way, so a cell may take any value of its row, and the sky's rows any cloud's.
function rangeIn(seen, x0, y0, x1, y1, moved) {
    const cell = (v, n) => Math.max(0, Math.min(n - 1, v));
    const e = 1e-6;
    const r0 = cell(Math.floor(y0 * Seen.ROWS + e), Seen.ROWS), r1 = cell(Math.ceil(y1 * Seen.ROWS - e) - 1, Seen.ROWS);
    const c0 = moved ? 0 : cell(Math.floor(x0 * Seen.COLS + e), Seen.COLS), c1 = moved ? Seen.COLS - 1 : cell(Math.ceil(x1 * Seen.COLS - e) - 1, Seen.COLS);
    let lo = 1, hi = 0;
    for (let r = r0; r <= r1; r++) {
        for (let c = c0; c <= c1; c++) {
            const at = (r * Seen.COLS + c) * 4;
            lo = Math.min(lo, lum(seen.cells, at) * (moved ? seen.shade : 1));
            hi = Math.max(hi, lum(seen.cells, at + 2));
        }
        if (moved && r < HORIZON * Seen.ROWS) {
            lo = Math.min(lo, lum(seen.lapCells, r * 4));
            hi = Math.max(hi, lum(seen.lapCells, r * 4 + 2));
        }
    }
    return {lumMin: lo, lumMax: hi};
}

// The luminance grid (GlassTint.gridOf's form) of the picture on an output of outW x outH; null for a variant without a picture.
function grid(variant, cols, rows, outW, outH, moved) {
    const seen = look(variant);
    if (seen === null || !(cols > 0) || !(rows > 0) || !(outW > 0) || !(outH > 0))
        return null;
    const f = frame(outW, outH);
    const min = [], max = [];
    for (let r = 0; r < rows; r++) {
        for (let c = 0; c < cols; c++) {
            const q = rangeIn(seen, (c * outW / cols - f.x) / f.width, (r * outH / rows - f.y) / f.height, ((c + 1) * outW / cols - f.x) / f.width, ((r + 1) * outH / rows - f.y) / f.height, moved);
            min.push(q.lumMin);
            max.push(q.lumMax);
        }
    }
    return {cols: cols, rows: rows, width: outW, height: outH, min: min, max: max};
}

// The strip of `height` under the top edge of an output of outW x outH, as the helper measures a photograph's (BarTone.reportStrip):
// {all: {mean, p5, p95}}; null for a variant without a picture.
function strip(variant, outW, outH, height, moved) {
    const seen = look(variant);
    if (seen === null || !(outW > 0) || !(outH > 0) || !(height > 0))
        return null;
    const f = frame(outW, outH);
    const last = seen.strips.length / 6 - 1;
    const row = y => Math.max(0, Math.min(last, Math.floor((y - f.y) / f.height * Seen.STRIPS)));
    const from = row(0), to = Math.max(from, row(height - 1e-6));
    let low = 1, high = 0, mean = 0;
    for (let r = from; r <= to; r++) {
        for (const s of moved ? [seen.strips, seen.lapStrips] : [seen.strips]) {
            low = Math.min(low, lum(s, r * 6));
            high = Math.max(high, lum(s, r * 6 + 2));
        }
        mean += lum(seen.strips, r * 6 + 4) / (to - from + 1);
    }
    return {all: {mean: mean, p5: low, p95: high}};
}

// Everything the desktop asks of a picture at once: its range over the whole output and the menu bar's strip, and that strip's darkest
// and lightest as colours (a crossfade between two artworks, BarTone.reportArtFade).
function seenOn(variant, outW, outH, barHeight, moved) {
    const whole = grid(variant, 1, 1, outW, outH, moved);
    const bar = strip(variant, outW, outH, barHeight, moved);
    if (whole === null || bar === null)
        return null;
    return {range: {lumMin: whole.min[0], lumMax: whole.max[0]}, strip: bar, low: greyOf(bar.all.p5), high: greyOf(bar.all.p95)};
}

// The grey of a luminance, "#RRGGBB".
function greyOf(l) {
    const c = l <= 0.0031308 ? l * 12.92 : 1.055 * Math.pow(l, 1 / 2.4) - 0.055;
    const two = Math.round(Math.max(0, Math.min(1, c)) * 255).toString(16).toUpperCase().padStart(2, "0");
    return "#" + two + two + two;
}
