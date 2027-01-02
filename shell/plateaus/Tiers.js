.pragma library

// Pure logic of Plateaus (cahier des charges section 6.5 and R-4.8.2; docs/design-system.md 12.14; docs/specs/stages.md
// "Shell side"): the window groups other than the current one stand on plates staged in tiers, the most recent group on the
// front tier (the lowest and largest), each tier behind it raised and a little smaller. This file places the tiers in layout
// coordinates, says when they are shown and what a click, a drop or a key asks of the compositor plugin. No QML types;
// unit-tested in tests/unit/tst_plateaus.qml.
// `t` below is the metrics object filled from Tokens: {tileWidth, tileHeight, tierScale, minTierScale, tierGap, treadDepth,
// plateHeight, platePad, edgeMargin, maxTiers, revealZone, labelRoom, ringRoom (what a ring takes outside its tier)}. A tier is a tile (the box where the plugin draws the
// group's live windows) standing on its plateau: the tread (the flat top, seen from the front as a trapezoid from the tile's
// width to the plate's) and the plate under it (the Mist band, its front face, that carries the group's icon and name).

// The scale of tier `k` (0 = the front tier): tierScale per step back, never under minTierScale.
function tierScale(k, t) {
    return Math.max(t.minTierScale, Math.pow(t.tierScale, Math.max(0, k)));
}

// The tile of tier `k`: {w, h}, whole pixels.
function tileSize(k, t) {
    const s = tierScale(k, t);
    return {w: Math.round(t.tileWidth * s), h: Math.round(t.tileHeight * s)};
}

// Depth of the tread of tier `k`: shallower on each tier behind, as the tiles (at least 1 px).
function treadDepth(k, t) {
    return Math.max(1, Math.round(t.treadDepth * tierScale(k, t)));
}

// Height of tier `k`: its tile, its tread and its plate.
function tierHeight(k, t) {
    return tileSize(k, t).h + treadDepth(k, t) + t.plateHeight;
}

// Height of `n` tiers stacked with their gaps.
function stackHeight(n, t) {
    let h = 0;
    for (let k = 0; k < n; k++)
        h += tierHeight(k, t) + (k > 0 ? t.tierGap : 0);
    return h;
}

// How many tiers fit in `availableHeight` (at least 1, at most t.maxTiers).
function capacity(availableHeight, t) {
    let n = 1;
    while (n < t.maxTiers && stackHeight(n + 1, t) <= availableHeight)
        n++;
    return n;
}

// Height of the line "and N more" above the last tier, with its gap (moreCount).
function moreHeight(t) {
    return t.plateHeight + t.tierGap;
}

// Number of tiles to ask for: one per group other than the current one, capped by what fits (at least 1: the plugin takes a
// strip of 1..8 tiles; a tile with no group draws nothing). When some do not fit, the line that says so has its place too.
function tileCount(groupCount, availableHeight, t) {
    const n = capacity(availableHeight, t);
    if (groupCount <= n)
        return Math.max(1, groupCount);
    return Math.max(1, capacity(availableHeight - moreHeight(t), t));
}

// How many groups have no tier (0: every one has): the plugin keeps their windows off the display, and nothing else said that
// they exist (audit of 2026-12-25, S1-28).
function moreCount(groupCount, tiles) {
    return Math.max(0, groupCount - tiles);
}

function bounds(rects) {
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    for (const r of rects) {
        x0 = Math.min(x0, r.x);
        y0 = Math.min(y0, r.y);
        x1 = Math.max(x1, r.x + r.w);
        y1 = Math.max(y1, r.y + r.h);
    }
    return {x: x0, y: y0, w: x1 - x0, h: y1 - y0};
}

function relative(r, origin) {
    return {x: r.x - origin.x, y: r.y - origin.y, w: r.w, h: r.h};
}

// Geometry of the tiers of a screen {x, y, width, height} (logical, layout coordinates) with insets {left, top, bottom} (the
// Dock when it is on the left or at the bottom, the menu bar), for `count` tiers. The front tier stands at the bottom of the
// free height, the left edge of its plate edgeMargin from the left inset; every tier is centred on the front plate's axis, so
// the tiers narrow as they rise: plates staged in depth (docs/design-system.md 12.14), not a column of equal thumbnails.
// Returns {surface: {x, y, w, h}, tiles: [{x, y, w, h}] (layout, slot 0 = the front tier first: what the plugin is asked
// for), tiers: [{tile, tread, plate, outline}] (relative to the surface; the tread spans the plate's width at its foot and the
// tile's at its top; outline = the whole tier), more (the line "and N more" over the last tier, null when `more` is 0), box (the input region while shown), edge (the reveal zone), hideShift (how far
// left the plates slide to leave the surface)}.
function geometry(screen, insets, count, t, more) {
    const top = insets.top + t.edgeMargin;
    const bottomInset = Math.max(insets.bottom, t.edgeMargin);
    const availH = Math.max(0, screen.height - top - bottomInset);
    const n = Math.max(1, Math.min(count, t.maxTiers));
    const sx = screen.x + insets.left;
    const frontPlate = tileSize(0, t).w + 2 * t.platePad;
    const axis = sx + t.edgeMargin + frontPlate / 2;
    // The front tier stands at the foot of the surface: the ring outside it needs its room under it (A3-09: its lower side was cut).
    const surface = {x: sx, y: screen.y + top, w: frontPlate + 2 * t.edgeMargin + t.labelRoom, h: availH + Math.min(bottomInset, t.ringRoom || 0)};
    const tiles = [];
    const tiers = [];
    let bottom = screen.y + screen.height - bottomInset;
    for (let k = 0; k < n; k++) {
        const size = tileSize(k, t);
        const pw = size.w + 2 * t.platePad;
        const depth = treadDepth(k, t);
        const plate = {x: Math.round(axis - pw / 2), y: bottom - t.plateHeight, w: pw, h: t.plateHeight};
        const tread = {x: plate.x, y: plate.y - depth, w: pw, h: depth};
        const tile = {x: Math.round(axis - size.w / 2), y: tread.y - size.h, w: size.w, h: size.h};
        tiles.push(tile);
        tiers.push({
            tile: relative(tile, surface),
            tread: relative(tread, surface),
            plate: relative(plate, surface),
            outline: relative(bounds([tile, plate]), surface)
        });
        bottom = tile.y - t.tierGap;
    }
    const last = tiers[tiers.length - 1].plate;
    const line = more > 0 ? relative({x: surface.x + last.x, y: bottom - t.plateHeight, w: last.w, h: t.plateHeight}, surface) : null;
    const all = bounds(tiers.map(x => x.outline).concat(line ? [line] : []));
    const half = t.edgeMargin / 2;
    const bx = Math.max(0, all.x - half);
    const by = Math.max(0, all.y - half);
    const box = {x: bx, y: by, w: Math.min(surface.w, all.x + all.w + half) - bx, h: Math.min(surface.h, all.y + all.h + half) - by};
    return {
        surface: surface,
        tiles: tiles,
        tiers: tiers,
        more: line,
        box: box,
        edge: {x: 0, y: 0, w: t.revealZone, h: surface.h},
        hideShift: -(box.x + box.w)
    };
}

// Whether the tiers are drawn: Plateaus is on, there is a group to show, and no window overlaps them (unless the pointer or
// the keyboard revealed them); never under a surface that draws on the whole display (`covered`: the Layout Editor).
function shown(on, groupCount, overlap, revealed, covered) {
    return on && !covered && groupCount > 0 && (!overlap || revealed);
}

// The input region is the tiers' box while they are shown, else the thin edge zone (reveal on hover): never empty while
// Plateaus is on, so the plugin's check (the surface owns an input region) always has one to look at.
function edgeActive(on, isShown) {
    return on && !isShown;
}

// Request for the plugin: Plateaus on or updated for the screens in `strips` ([{monitor, hidden, tiles}]; the gfc/1 wire keeps
// the name "strips", docs/specs/stages.md contract 3).
function onRequest(strips, durationMs, curve) {
    return {op: "on", durationMs: durationMs, curve: curve, strips: strips};
}

// Whether a change of the shell's side is worth an `op:on`. `known`: the shell has the plugin's state; `sent`: the last request
// sent, as text ("": none since Stages came on, or the plugin asked for it again); `next`: the one to send now. A state that is
// not known says nothing of the groups: a request made from it would take every tier away, the plugin would announce that, and
// on a compositor slower than the fetch's deadline the shell and the plugin answered each other for ever (seen on the bench of
// 2026-12-30: the generation grew by one every few seconds with nobody at the computer).
function worthSending(known, sent, next) {
    return sent === "" || (known && next !== sent);
}

// Click on tier `slot` of a monitor state (StagesState.parse monitors entry): its group comes forward; Shift merges it into
// the current group.
function clickRequest(monitor, slot, shift) {
    const s = monitor ? monitor.stages.find(x => x.slot === slot && slot >= 0) : null;
    if (!s)
        return null;
    return {op: shift ? "merge" : "activate", stage: s.id};
}

// Where a drag that started on a tier ends: x, y relative to the surface (the pointer stays grabbed by it outside the box).
// Right of the tiers' box is the current group in front; a tier is that tier's group; anything else is nothing.
function dropTarget(x, y, geo) {
    if (x >= geo.box.x + geo.box.w)
        return {kind: "front"};
    for (let i = 0; i < geo.tiers.length; i++) {
        const r = geo.tiers[i].outline;
        if (x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h)
            return {kind: "tier", slot: i};
    }
    return {kind: "none"};
}

// The window a drag of tier `slot` carries: its group's front window (the last of the list, which is back to front).
function draggedWindow(monitor, slot) {
    const s = monitor ? monitor.stages.find(x => x.slot === slot && slot >= 0) : null;
    return s && s.windows.length > 0 ? s.windows[s.windows.length - 1].address : "";
}

// Request for a drop: the dragged tier's front window joins the current group (a drop in front) or the group of another
// tier; a drop on its own tier or elsewhere does nothing (null).
function dropRequest(monitor, slot, target) {
    const address = draggedWindow(monitor, slot);
    if (address === "" || !monitor)
        return null;
    if (target.kind === "front")
        return monitor.active >= 0 ? {op: "move", address: "0x" + address, stage: monitor.active} : null;
    if (target.kind === "tier" && target.slot !== slot) {
        const s = monitor.stages.find(x => x.slot === target.slot);
        return s ? {op: "move", address: "0x" + address, stage: s.id} : null;
    }
    return null;
}

// Number of windows of the group on tier `slot`.
function windowCount(monitor, slot) {
    const s = monitor ? monitor.stages.find(x => x.slot === slot && slot >= 0) : null;
    return s ? s.windows.length : 0;
}

// Distinct app ids of a group, front window first (the plate shows the first one's icon and names them in that order).
function appIds(group, appIdOf) {
    const out = [];
    if (!group)
        return out;
    for (let i = group.windows.length - 1; i >= 0; i--) {
        const id = appIdOf(group.windows[i].address);
        if (id !== "" && out.indexOf(id) < 0)
            out.push(id);
    }
    return out;
}

// The parts of a group's name from its apps' names (front first): {first, second, more}, `more` the number of apps after the
// first. The caller words it: the first alone, "first and second", or "first and N more" (translated there).
function nameParts(names) {
    const list = (names || []).filter(n => typeof n === "string" && n !== "");
    const distinct = list.filter((n, i) => list.indexOf(n) === i);
    return {first: distinct.length > 0 ? distinct[0] : "", second: distinct.length > 1 ? distinct[1] : "", more: Math.max(0, distinct.length - 1)};
}

// Keyboard (R-8.3): the tier a key moves to from tier `index` among `count`. "back" (Up, Tab) goes to the tier behind,
// "front" (Down, Shift+Tab) to the tier in front, "first" (Home) to the front tier, "last" (End) to the backmost; never past
// either end.
function keyStep(index, step, count) {
    if (count <= 0)
        return -1;
    const at = Math.max(0, Math.min(count - 1, index));
    switch (step) {
    case "back":
        return Math.min(count - 1, at + 1);
    case "front":
        return Math.max(0, at - 1);
    case "first":
        return 0;
    case "last":
        return count - 1;
    case "stay":
        return at;
    }
    return at;
}
