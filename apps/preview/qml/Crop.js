.pragma library

// The part of a picture a crop keeps (CropLayer.qml), pure (tests/unit/tst_previewedit.qml): rectangles {x, y, w, h} in the picture's
// pixels as it is shown, whole numbers, at least 1 pixel, always inside the picture.

// What a press took: "" nothing (a new rectangle starts there), "in" the rectangle, else the sides it holds ("l", "tr", …).
function partAt(r, x, y, reach) {
    const nearX = Math.min(reach, r.w / 3), nearY = Math.min(reach, r.h / 3);
    if (x < r.x - reach || x > r.x + r.w + reach || y < r.y - reach || y > r.y + r.h + reach)
        return "";
    let part = "";
    if (y <= r.y + nearY)
        part += "t";
    else if (y >= r.y + r.h - nearY)
        part += "b";
    if (x <= r.x + nearX)
        part += "l";
    else if (x >= r.x + r.w - nearX)
        part += "r";
    return part === "" ? "in" : part;
}

function clamp(v, low, high) {
    return Math.max(low, Math.min(high, v));
}

// `r` with `part` pulled by (dx, dy): its sides move alone, "in" moves it whole.
function pulled(r, part, dx, dy, width, height) {
    let left = r.x, top = r.y, right = r.x + r.w, bottom = r.y + r.h;
    if (part === "in") {
        left = Math.round(clamp(r.x + dx, 0, width - r.w));
        top = Math.round(clamp(r.y + dy, 0, height - r.h));
        return {x: left, y: top, w: r.w, h: r.h};
    }
    if (part.indexOf("l") >= 0)
        left = clamp(Math.round(left + dx), 0, right - 1);
    if (part.indexOf("r") >= 0)
        right = clamp(Math.round(right + dx), left + 1, width);
    if (part.indexOf("t") >= 0)
        top = clamp(Math.round(top + dy), 0, bottom - 1);
    if (part.indexOf("b") >= 0)
        bottom = clamp(Math.round(bottom + dy), top + 1, height);
    return {x: left, y: top, w: right - left, h: bottom - top};
}

// The rectangle between a press and the pointer.
function between(x0, y0, x1, y1, width, height) {
    const left = clamp(Math.floor(Math.min(x0, x1)), 0, width - 1), top = clamp(Math.floor(Math.min(y0, y1)), 0, height - 1);
    const right = clamp(Math.ceil(Math.max(x0, x1)), left + 1, width), bottom = clamp(Math.ceil(Math.max(y0, y1)), top + 1, height);
    return {x: left, y: top, w: right - left, h: bottom - top};
}

// The keyboard: an arrow moves the rectangle, with Shift its right or bottom side (Down makes it taller).
function keyed(r, dx, dy, resize, width, height) {
    return pulled(r, resize ? (dx !== 0 ? "r" : "b") : "in", dx, dy, width, height);
}

// Where a crop starts: the middle of the picture, four fifths of each side.
function start(width, height) {
    const w = Math.max(1, Math.round(width * 0.8)), h = Math.max(1, Math.round(height * 0.8));
    return {x: Math.round((width - w) / 2), y: Math.round((height - h) / 2), w: w, h: h};
}

// The height that goes with a width of the copy, its shape kept.
function heightFor(width, w, h) {
    return Math.max(1, Math.round(h * width / Math.max(1, w)));
}

// The format a copy starts with: the picture's own when it can be written, else PNG, which loses nothing.
function formatOf(name, formats) {
    const ext = String(name || "").replace(/^.*\./, "").toLowerCase();
    const own = ext === "jpg" || ext === "jpe" || ext === "jfif" ? "jpeg" : ext;
    return formats.indexOf(own) >= 0 ? own : "png";
}
