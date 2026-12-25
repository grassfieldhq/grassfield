.pragma library
.import "DesktopNames.js" as DesktopNames

// The person's own window layouts (cahier des charges R-6.14.2, R-6.14.3; ADR-0079 section 2; docs/specs/tiling.md TL36-TL38).
// Pure: tests/unit/tst_windowlayouts.qml.
//
// A layout is {id, name, zones}: `id` "user-<n>", `zones` a list of [x, y, w, h] in 1/120 of the work area (a twelfth of the
// built-in catalogue is 10) that tile it: no overlap, no hole. The list lives in grassfield.json, `windows.layouts`; the
// compositor plugin gets the ids and the zones, never the names (payload), and checks them again itself (core parseLayouts).
//
// The Layout Editor works on a session: a copy of the whole list with one of them shown, changed only by the functions below, so
// a layout that does not tile the work area cannot be drawn. Nothing is written before Save (saved).

var GRID = 120;
var TWELFTH = 10;
var MAX_LAYOUTS = 16;
var MAX_ZONES = 8;
var MAX_ID = 9999;

// ---- a layout ----

function idOk(id) {
    return typeof id === "string" && /^user-[1-9][0-9]{0,3}$/.test(id);
}

// The zones tile the work area: 1 to MAX_ZONES rectangles of whole 1/120, none smaller than `minSpan`, inside it, without an
// overlap, together as large as it (so without a hole). The rule of the plugin's core tilesArea.
function tilesArea(zones, minSpan) {
    if (!Array.isArray(zones) || zones.length < 1 || zones.length > MAX_ZONES)
        return false;
    let cells = 0;
    for (let i = 0; i < zones.length; i++) {
        const z = zones[i];
        if (!Array.isArray(z) || z.length !== 4 || !z.every(n => typeof n === "number" && Number.isInteger(n)))
            return false;
        if (z[0] < 0 || z[1] < 0 || z[2] < minSpan || z[3] < minSpan || z[0] + z[2] > GRID || z[1] + z[3] > GRID)
            return false;
        for (let j = 0; j < i; j++) {
            const o = zones[j];
            if (z[0] < o[0] + o[2] && o[0] < z[0] + z[2] && z[1] < o[1] + o[3] && o[1] < z[1] + z[3])
                return false;
        }
        cells += z[2] * z[3];
    }
    return cells === GRID * GRID;
}

function copyZones(zones) {
    return zones.map(z => [z[0], z[1], z[2], z[3]]);
}

// The stored list read back: only entries with an id of ours, a name (DesktopNames.clean: one line of plain text of at most
// `nameMax` characters, not empty) and zones that tile the work area, the first entry of an id winning, at most MAX_LAYOUTS.
// Anything else reads as no layout. New objects.
function fromStored(list, nameMax, minSpan) {
    const out = [];
    if (!Array.isArray(list))
        return out;
    for (const entry of list) {
        if (out.length >= MAX_LAYOUTS)
            break;
        if (entry === null || typeof entry !== "object" || Array.isArray(entry) || !idOk(entry.id) || out.some(l => l.id === entry.id))
            continue;
        const name = DesktopNames.clean(entry.name, nameMax);
        if (name === "" || !tilesArea(entry.zones, minSpan))
            continue;
        out.push({id: entry.id, name: name, zones: copyZones(entry.zones)});
    }
    return out;
}

// The set as the plugin takes it (verb `layouts`, docs/specs/tiling.md TL36): ids and zones only.
function payload(layouts) {
    return JSON.stringify({layouts: (layouts || []).map(l => ({id: l.id, zones: l.zones}))});
}

function find(layouts, id) {
    return (layouts || []).find(l => l.id === id) || null;
}

// An id no layout of `layouts` nor of `others` has: the one after the largest, so that the id of a layout removed in this
// session never comes back for another one (its windows would move into it); the smallest free one once 9999 is taken.
function nextId(layouts, others) {
    const used = {};
    let last = 0;
    for (const l of (layouts || []).concat(others || [])) {
        const n = idOk(l.id) ? Number(l.id.slice(5)) : 0;
        used[n] = true;
        last = Math.max(last, n);
    }
    if (last < MAX_ID)
        return "user-" + (last + 1);
    for (let n = 1; n <= MAX_ID; n++) {
        if (!used[n])
            return "user-" + n;
    }
    return "";
}

// ---- units ----

// Zones in twelfths, the unit of the tiling.layout* tokens, of TileGlyph and of the plugin's names of zones ("1.5,0,4.8,12").
function twelfths(zones) {
    return zones.map(z => z.map(n => n / TWELFTH));
}

function fromTwelfths(zones) {
    return zones.map(z => z.map(n => Math.round(n * TWELFTH)));
}

function percent(span) {
    return Math.round(span * 100 / GRID);
}

// ---- the editor's moves (each gives new zones, or null when it may not be done) ----

// Splits zone `index` in two equal parts, side by side ("columns") or stacked ("rows"); the first part keeps its place in the
// list, the second comes right after it. Not under `minSpan`, not past MAX_ZONES.
function split(zones, index, into, minSpan) {
    const z = zones[index];
    if (!z || zones.length >= MAX_ZONES || (into !== "columns" && into !== "rows"))
        return null;
    const size = into === "columns" ? z[2] : z[3];
    const first = Math.round(size / 2);
    if (first < minSpan || size - first < minSpan)
        return null;
    const out = copyZones(zones);
    const parts = into === "columns" ? [[z[0], z[1], first, z[3]], [z[0] + first, z[1], size - first, z[3]]]
        : [[z[0], z[1], z[2], first], [z[0], z[1] + first, z[2], size - first]];
    out.splice(index, 1, parts[0], parts[1]);
    return out;
}

// The dividers: each the shortest stretch of an edge between zones that can move alone, the zones of both sides ending
// together at its two ends. {vertical: true for a line between columns (it moves across), at, from, to, before: [indices of the
// zones on its left or above], after: [those on its right or below]}, columns' first, from the left and the top.
function dividers(zones) {
    const out = [];
    for (const vertical of [true, false]) {
        const p = vertical ? 0 : 1; // the axis it moves along
        const q = 1 - p;
        const lines = [];
        zones.forEach(z => {
            if (z[p] > 0 && lines.indexOf(z[p]) < 0)
                lines.push(z[p]);
        });
        lines.sort((a, b) => a - b);
        for (const at of lines) {
            const along = (a, b) => zones[a][q] - zones[b][q];
            const before = zones.map((z, i) => i).filter(i => zones[i][p] + zones[i][p + 2] === at).sort(along);
            const after = zones.map((z, i) => i).filter(i => zones[i][p] === at).sort(along);
            let b = 0;
            let a = 0;
            while (b < before.length && a < after.length) {
                const divider = {vertical: vertical, at: at, from: zones[before[b]][q], to: 0, before: [before[b]], after: [after[a]]};
                let endB = zones[before[b]][q] + zones[before[b]][q + 2];
                let endA = zones[after[a]][q] + zones[after[a]][q + 2];
                b++;
                a++;
                // Both sides start together (the zones tile the area); the shorter one goes on until they end together.
                while (endB !== endA) {
                    if (endB < endA) {
                        divider.before.push(before[b]);
                        endB = zones[before[b]][q] + zones[before[b]][q + 2];
                        b++;
                    } else {
                        divider.after.push(after[a]);
                        endA = zones[after[a]][q] + zones[after[a]][q + 2];
                        a++;
                    }
                }
                divider.to = endB;
                out.push(divider);
            }
        }
    }
    return out;
}

// How far a divider can go: {min, max}, no zone beside it smaller than `minSpan`.
function reach(zones, divider, minSpan) {
    const p = divider.vertical ? 0 : 1;
    return {
        min: Math.max.apply(null, divider.before.map(i => zones[i][p] + minSpan)),
        max: Math.min.apply(null, divider.after.map(i => zones[i][p] + zones[i][p + 2] - minSpan))
    };
}

// The zones with `divider` (one of dividers(zones)) moved to `to`, kept in its reach; the same zones when it does not move.
function moveDivider(zones, divider, to, minSpan) {
    const range = reach(zones, divider, minSpan);
    const at = Math.max(range.min, Math.min(range.max, Math.round(to)));
    if (at === divider.at)
        return zones;
    const p = divider.vertical ? 0 : 1;
    const out = copyZones(zones);
    divider.before.forEach(i => out[i][p + 2] = at - out[i][p]);
    divider.after.forEach(i => {
        out[i][p + 2] += out[i][p] - at;
        out[i][p] = at;
    });
    return out;
}

// Where a dragged divider stops (ADR-0079 section 2.2): the halves, thirds and quarters of the work area, and the other dividers of
// its direction, within `snap`; else the nearest 1/120.
function stopFor(zones, divider, to, snap) {
    const stops = [30, 40, 60, 80, 90];
    dividers(zones).forEach(d => {
        if (d.vertical === divider.vertical && (d.at !== divider.at || d.from !== divider.from))
            stops.push(d.at);
    });
    // The nearest one; of two as near, a fixed stop before another divider's.
    const best = stops.reduce((near, s) => Math.abs(s - to) < Math.abs(near - to) ? s : near);
    return Math.abs(best - to) <= snap ? best : Math.round(to);
}

// The divider of `zones` that `divider` became after a move to `at` (the same direction and stretch), its index or -1.
function dividerAt(zones, vertical, at, from) {
    return dividers(zones).findIndex(d => d.vertical === vertical && d.at === at && d.from === from);
}

// Merging is taking a divider away: two neighbours whose union is a rectangle are exactly a divider with one zone on each side.
function canMerge(divider) {
    return !!divider && divider.before.length === 1 && divider.after.length === 1;
}

function merge(zones, divider) {
    if (!canMerge(divider))
        return null;
    const a = zones[divider.before[0]];
    const b = zones[divider.after[0]];
    const keep = Math.min(divider.before[0], divider.after[0]);
    const gone = Math.max(divider.before[0], divider.after[0]);
    const out = copyZones(zones);
    out[keep] = divider.vertical ? [a[0], a[1], a[2] + b[2], a[3]] : [a[0], a[1], a[2], a[3] + b[3]];
    out.splice(gone, 1);
    return out;
}

// ---- the editor's session ----

// {layouts, current: the index of the one shown (-1: none), saved: the list the session started from, past: earlier states for
// Undo}. Every function gives a new session; one that may not act gives the session back.
function openSession(layouts, id) {
    const list = (layouts || []).map(l => ({id: l.id, name: l.name, zones: copyZones(l.zones)}));
    const at = list.findIndex(l => l.id === id);
    return {layouts: list, current: at >= 0 ? at : list.length > 0 ? 0 : -1, saved: layouts || [], past: []};
}

// The most steps Undo goes back.
var MAX_PAST = 100;

function step(session, layouts, current) {
    return {
        layouts: layouts,
        current: current,
        saved: session.saved,
        past: session.past.concat([{layouts: session.layouts, current: session.current}]).slice(-MAX_PAST)
    };
}

function shown(session) {
    return session.current >= 0 ? session.layouts[session.current] : null;
}

function withShown(session, change) {
    return session.layouts.map((l, i) => i === session.current ? Object.assign({}, l, change) : l);
}

function canAdd(session) {
    return session.layouts.length < MAX_LAYOUTS;
}

// A name no layout of the session has: `wanted`, then `wanted` 2, 3… (`numbered`: "%1 %2", translated), within `nameMax`.
function freeName(session, wanted, numbered, nameMax) {
    const taken = name => session.layouts.some(l => l.name === name);
    let name = DesktopNames.clean(wanted, nameMax);
    for (let n = 2; taken(name); n++) {
        const tail = String(numbered).replace("%1", "").replace("%2", String(n));
        name = String(numbered).replace("%2", String(n)).replace("%1", DesktopNames.clean(wanted, Math.max(1, nameMax - tail.length)));
    }
    return name;
}

// A new layout with these zones, shown (New, from a built-in layout or one zone; Duplicate). `name` is made free.
function added(session, name, zones, numbered, nameMax) {
    const id = nextId(session.layouts, session.saved);
    if (!canAdd(session) || id === "")
        return session;
    const layout = {id: id, name: freeName(session, name, numbered, nameMax), zones: copyZones(zones)};
    return step(session, session.layouts.concat([layout]), session.layouts.length);
}

function removed(session) {
    if (session.current < 0)
        return session;
    const list = session.layouts.filter((l, i) => i !== session.current);
    return step(session, list, Math.min(session.current, list.length - 1));
}

function select(session, index) {
    return index === session.current || !session.layouts[index] ? session
        : {layouts: session.layouts, current: index, saved: session.saved, past: session.past};
}

function renamed(session, text, nameMax) {
    const layout = shown(session);
    const name = DesktopNames.clean(text, nameMax);
    return !layout || name === "" || name === layout.name ? session : step(session, withShown(session, {name: name}), session.current);
}

// The shown layout takes `zones` (split, merge, moveDivider; null: nothing). `joined`: the same move goes on (a divider under the
// pointer, an arrow held), so one Undo takes it back whole.
function rezoned(session, zones, joined) {
    const layout = shown(session);
    if (!layout || !zones || JSON.stringify(zones) === JSON.stringify(layout.zones))
        return session;
    const layouts = withShown(session, {zones: zones});
    return joined === true ? {layouts: layouts, current: session.current, saved: session.saved, past: session.past} : step(session, layouts, session.current);
}

// Reset: the shown layout as it was saved; a new one goes back to one zone.
function reset(session) {
    const layout = shown(session);
    if (!layout)
        return session;
    const before = find(session.saved, layout.id);
    return rezoned(session, before ? copyZones(before.zones) : [[0, 0, GRID, GRID]], false);
}

function undone(session) {
    if (session.past.length === 0)
        return session;
    const last = session.past[session.past.length - 1];
    return {layouts: last.layouts, current: last.current, saved: session.saved, past: session.past.slice(0, -1)};
}

function dirty(session) {
    return JSON.stringify(session.layouts) !== JSON.stringify(session.saved);
}

// ---- the active layout (TL38) ----

// `windows.activeLayouts` read back: {displays: {identity: layout id}, desktops: {workspace id: layout id}} from the stored
// {displays: [{display, layout}], desktops: [{id, layout}]}. `known(id)` says an id is a layout of the catalogue or of the
// person's; an entry of another is absent (its layout was removed). At most MAX_ACTIVE entries of each.
var MAX_ACTIVE = 64;
var MAX_IDENTITY = 512;

function activeFromStored(displays, desktops, known) {
    const out = {displays: {}, desktops: {}};
    let kept = 0;
    for (const e of Array.isArray(displays) ? displays : []) {
        if (kept >= MAX_ACTIVE)
            break;
        if (e === null || typeof e !== "object" || typeof e.display !== "string" || e.display === "" || e.display.length > MAX_IDENTITY || !known(e.layout) || out.displays[e.display] !== undefined)
            continue;
        out.displays[e.display] = e.layout;
        kept++;
    }
    kept = 0;
    for (const e of Array.isArray(desktops) ? desktops : []) {
        if (kept >= MAX_ACTIVE)
            break;
        if (e === null || typeof e !== "object" || !Number.isInteger(e.id) || !DesktopNames.isDesktopKey(String(e.id)) || !known(e.layout) || out.desktops[String(e.id)] !== undefined)
            continue;
        out.desktops[String(e.id)] = e.layout;
        kept++;
    }
    return out;
}

function activeDisplaysToStored(displays) {
    return Object.keys(displays).sort().slice(0, MAX_ACTIVE).map(d => ({display: d, layout: displays[d]}));
}

function activeDesktopsToStored(desktops) {
    return Object.keys(desktops).filter(DesktopNames.isDesktopKey).map(Number).sort((a, b) => a - b).slice(0, MAX_ACTIVE).map(id => ({id: id, layout: desktops[String(id)]}));
}

// The active layout of a desktop: the desktop's own, else its display's, else the first of the output class (`fallback`).
function activeFor(active, workspaceId, identity, fallback) {
    return active.desktops[String(workspaceId)] || (identity !== "" ? active.displays[identity] : "") || fallback;
}

// The next of `ids` after `id` (the first when it is not among them), or the one before it with `back`.
function cycled(ids, id, back) {
    if (ids.length === 0)
        return "";
    const at = ids.indexOf(id);
    return at < 0 ? ids[0] : ids[(at + (back === true ? ids.length - 1 : 1)) % ids.length];
}

// ---- several zones at once (TL39: Shift near a boundary) ----

// The union of the zones `indices` when it is a rectangle [x, y, w, h], else null.
function unionOf(zones, indices) {
    const list = indices.map(i => zones[i]);
    if (list.length === 0 || list.some(z => !z))
        return null;
    const x = Math.min.apply(null, list.map(z => z[0]));
    const y = Math.min.apply(null, list.map(z => z[1]));
    const w = Math.max.apply(null, list.map(z => z[0] + z[2])) - x;
    const h = Math.max.apply(null, list.map(z => z[1] + z[3])) - y;
    return list.reduce((sum, z) => sum + z[2] * z[3], 0) === w * h ? [x, y, w, h] : null;
}

// ---- where the zones lie (the compositor plugin's own arithmetic: core gridStep, gridMargin, zoneEdge, zoneFrame) ----

// The step of an output's grid: the least number of whole logical pixels that is a whole number of device pixels at `scale`.
function gridStep(scale) {
    if (!(scale > 0) || !Number.isFinite(scale))
        return 1;
    let a = Math.round(scale * 120);
    let b = 120;
    while (b !== 0) {
        const r = a % b;
        a = b;
        b = r;
    }
    const step = a > 0 ? 120 / a : 1;
    return step <= 4 ? step : 1; // core kMaxGridStep
}

function gridMargin(margin, step) {
    return margin > 0 ? step * Math.max(1, Math.round(margin / step)) : 0;
}

// The frame {x, y, w, h} of a zone ([x, y, w, h] in 1/120) in the work area `area` ({x, y, w, h} on an output whose top-left corner
// is the origin): one margin at the outer edges and between two zones, every edge on the grid of `step`.
function frameOf(zone, area, margin, step) {
    const slack = 1e-6;
    const m = gridMargin(margin, step);
    const edge = (k, start, lo, hi) => {
        const outer0 = step * Math.ceil((lo + m) / step - slack);
        const outer1 = step * Math.floor((hi - m) / step + slack);
        if (k <= 0)
            return outer0;
        if (k >= GRID)
            return outer1;
        const boundary = step * Math.round((outer0 + (outer1 - outer0) * k / GRID) / step);
        const before = step * Math.floor(m / step / 2);
        return start ? boundary + (m - before) : boundary - before;
    };
    const left = edge(zone[0], true, area.x, area.x + area.w);
    const right = edge(zone[0] + zone[2], false, area.x, area.x + area.w);
    const top = edge(zone[1], true, area.y, area.y + area.h);
    const bottom = edge(zone[1] + zone[3], false, area.y, area.y + area.h);
    return {x: left, y: top, w: Math.max(1, right - left), h: Math.max(1, bottom - top)};
}
