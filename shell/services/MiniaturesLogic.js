.pragma library

// Live Miniature (docs/specs/window-tools.md § 2; ADR-0079 section 4.2): the pure rules of services/Miniatures.qml and of the
// shell/miniature surfaces. Rectangles are {x, y, w, h}; a part is one in fractions of its window's box (0 to 1).
//   node -e "$(sed 's/^\.pragma library$//' shell/services/MiniaturesLogic.js); console.log(sizeFor(1600, 900, null, 320, {w: 112, h: 40}))"

// `part` when it is a part of a window ({x, y, w, h} inside 0 to 1, not empty), else null: the whole window.
function validPart(part) {
    if (!part || ![part.x, part.y, part.w, part.h].every(v => typeof v === "number" && isFinite(v)))
        return null;
    const x = Math.max(0, Math.min(1, part.x)), y = Math.max(0, Math.min(1, part.y));
    const w = Math.min(1 - x, part.w), h = Math.min(1 - y, part.h);
    return w > 0 && h > 0 ? {x: x, y: y, w: w, h: h} : null;
}

// The size of a miniature whose longer side is `side`: the shape of the window (`w` x `h`), or of its part, at least `least`
// {w, h}. {w, h}, whole px.
function sizeFor(w, h, part, side, least) {
    const pw = (w > 0 ? w : 16) * (part ? part.w : 1);
    const ph = (h > 0 ? h : 10) * (part ? part.h : 1);
    const scale = side / Math.max(pw, ph);
    return {w: Math.round(Math.max(least.w, pw * scale)), h: Math.round(Math.max(least.h, ph * scale))};
}

// `side` inside [least, most].
function clampSide(side, least, most) {
    return Math.round(Math.max(least, Math.min(most, side)));
}

// Where the window's picture lies in a miniature of `size`: {clip: {x, y, w, h}, view: {x, y, w, h}}, the part as large as it can be
// and centred (`clip`), the whole window's picture around it (`view`, relative to the clip).
function fitted(w, h, part, size) {
    const p = part || {x: 0, y: 0, w: 1, h: 1};
    const cw = w > 0 ? w : size.w, ch = h > 0 ? h : size.h;
    const scale = Math.min(size.w / (cw * p.w), size.h / (ch * p.h));
    const clip = {w: cw * p.w * scale, h: ch * p.h * scale};
    return {
        clip: {x: (size.w - clip.w) / 2, y: (size.h - clip.h) / 2, w: clip.w, h: clip.h},
        view: {x: -p.x * cw * scale, y: -p.y * ch * scale, w: cw * scale, h: ch * scale}
    };
}

// `at` with the whole miniature on the display {w, h}, off its kept edges {left, top, right, bottom} by `gap`. {x, y}.
function clampPlace(at, size, display, kept, gap) {
    const right = display.w - kept.right - gap - size.w;
    const bottom = display.h - kept.bottom - gap - size.h;
    return {x: Math.round(Math.max(kept.left + gap, Math.min(right, at.x))), y: Math.round(Math.max(kept.top + gap, Math.min(bottom, at.y)))};
}

// Where a new miniature rests: the bottom right corner of the display, above the ones already there (`taken`), then the next
// column to the left. {x, y}.
function restPlace(size, display, kept, taken, gap) {
    const right = display.w - kept.right - gap;
    const bottom = display.h - kept.bottom - gap;
    const free = r => !taken.some(t => r.x < t.x + t.w + gap && t.x < r.x + r.w + gap && r.y < t.y + t.h + gap && t.y < r.y + r.h + gap);
    for (let x = right - size.w; x >= kept.left + gap; x -= size.w + gap) {
        for (let y = bottom - size.h; y >= kept.top + gap; y -= gap) {
            if (free({x: x, y: y, w: size.w, h: size.h}))
                return {x: Math.round(x), y: Math.round(y)};
        }
    }
    return clampPlace({x: right - size.w, y: bottom - size.h}, size, display, kept, gap);
}

// The place after a change of size: the corner nearest to the display's keeps its place, so a miniature at the right edge grows to
// the left. {x, y}.
function placeAfterResize(at, before, after, display) {
    return {
        x: at.x + before.w / 2 > display.w / 2 ? at.x + before.w - after.w : at.x,
        y: at.y + before.h / 2 > display.h / 2 ? at.y + before.h - after.h : at.y
    };
}

// ---- the part picker ----

// `frame` inside `bounds`, at least `least` on each side (a window smaller than that is taken whole).
function clampFrame(frame, bounds, least) {
    const w = Math.min(bounds.w, Math.max(least, frame.w)), h = Math.min(bounds.h, Math.max(least, frame.h));
    return {x: Math.max(bounds.x, Math.min(bounds.x + bounds.w - w, frame.x)), y: Math.max(bounds.y, Math.min(bounds.y + bounds.h - h, frame.y)), w: w, h: h};
}

// The frame drawn from (ax, ay) to (bx, by) inside `bounds` (the window).
function frameBetween(ax, ay, bx, by, bounds, least) {
    const inX = v => Math.max(bounds.x, Math.min(bounds.x + bounds.w, v));
    const inY = v => Math.max(bounds.y, Math.min(bounds.y + bounds.h, v));
    const x0 = inX(Math.min(ax, bx)), x1 = inX(Math.max(ax, bx)), y0 = inY(Math.min(ay, by)), y1 = inY(Math.max(ay, by));
    return clampFrame({x: x0, y: y0, w: x1 - x0, h: y1 - y0}, bounds, least);
}

// The frame the picker opens on: the middle half of the window.
function firstFrame(bounds, least) {
    return clampFrame({x: bounds.x + bounds.w / 4, y: bounds.y + bounds.h / 4, w: bounds.w / 2, h: bounds.h / 2}, bounds, least);
}

// `frame` after an arrow ("left", "right", "up", "down"): moved by `step`, or with `resize` its right or bottom edge moved.
function keyed(frame, arrow, resize, step, bounds, least) {
    const by = {left: [-1, 0], right: [1, 0], up: [0, -1], down: [0, 1]}[arrow];
    if (!resize)
        return clampFrame({x: frame.x + by[0] * step, y: frame.y + by[1] * step, w: frame.w, h: frame.h}, bounds, least);
    const size = (from, extent, change, start, room) => Math.max(Math.min(least, room), Math.min(start + room - from, extent + change * step));
    return {x: frame.x, y: frame.y, w: size(frame.x, frame.w, by[0], bounds.x, bounds.w), h: size(frame.y, frame.h, by[1], bounds.y, bounds.h)};
}

// The part of the window (`bounds`) that `frame` covers; null for the whole of it.
function partOf(frame, bounds) {
    const part = validPart({x: (frame.x - bounds.x) / bounds.w, y: (frame.y - bounds.y) / bounds.h, w: frame.w / bounds.w, h: frame.h / bounds.h});
    return part && part.w > 0.999 && part.h > 0.999 ? null : part;
}
