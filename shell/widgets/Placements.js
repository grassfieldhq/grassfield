.pragma library
.import "Registry.js" as Registry

// Widget placements (pure logic): the persisted state, grid snapping and collision handling.
// State: {version: 1, center: [{uid, id, size}], desktop: [{uid, id, size, screen, display, col, row, away}]}. `screen` is the
// connector the entry shows on now; `display` the display's identity (WallpaperConfig.displayKey of DisplayScope.identity,
// the key the wallpaper and the Dock use), so a widget follows its monitor to another port (audit 10.1; relink below).
// `col` and `row` are the cell the person chose on that display, whatever its grid is now; `away` ({display, col, row}, absent
// for most) the cell they chose on another display while the widget was its guest. Where a widget is drawn is computed from
// these (layout below) and never written over them: a smaller grid or an unplugged display changes nothing in the file.
// Every function returns a new state; the input is never modified.

const VERSION = 1;

function empty() {
    return {version: VERSION, center: [], desktop: []};
}

// The state of an account that never edited its widgets (no widgets.json, or an empty one): the Calendar widget is
// in the Feed from the first day (docs/specs/widgets.md). Not the Clock: the Feed opens from the menu bar's clock, which says the time
// and the date just above, and the Calendar says the date again (audit of 2026-12-24). Held in memory only until the first
// change, which writes the whole state. A file that exists with a state (even "center": []) is the user's.
function firstRun() {
    return addCenter(empty(), "calendar", "medium");
}

function clone(state) {
    return JSON.parse(JSON.stringify(state));
}

// Footprint in grid cells.
function cells(size) {
    switch (size) {
    case "medium":
        return {w: 2, h: 1};
    case "large":
        return {w: 2, h: 2};
    }
    return {w: 1, h: 1};
}

// Footprint in px for a cell edge and gap.
function px(size, cell, gap) {
    const c = cells(size);
    return {w: c.w * cell + (c.w - 1) * gap, h: c.h * cell + (c.h - 1) * gap};
}

function validSize(id, size) {
    const m = Registry.find(id);
    return m !== null && m.sizes.indexOf(size) >= 0;
}

function isUid(value) {
    return typeof value === "string" && /^[a-z0-9]+-[0-9]+$/.test(value);
}

function nextUid(state, id) {
    const used = {};
    state.center.concat(state.desktop).forEach(e => used[e.uid] = true);
    let n = 1;
    while (used[id + "-" + n])
        n++;
    return id + "-" + n;
}

function toInt(value, fallback) {
    const n = Number(value);
    return isFinite(n) ? Math.max(0, Math.min(1000, Math.round(n))) : fallback;
}

// Limits against a hostile or corrupt widgets.json (mirrored by Tokens.widgetMaxEntries and
// Tokens.widgetMaxFileBytes, which the callers may override).
const MAX_ENTRIES = 64;
const MAX_BYTES = 262144;

// Text of widgets.json to a valid state. Unknown ids, sizes the widget does not offer and
// malformed entries are dropped; at most `maxEntries` entries are kept per list (the rest is
// ignored); a text that is larger than `maxBytes` or not a version 1 object gives
// {state: empty, ok: false}. Linear in the number of entries kept.
function parse(text, maxEntries, maxBytes) {
    const cap = maxEntries > 0 ? maxEntries : MAX_ENTRIES;
    if (typeof text !== "string" || text.length > (maxBytes > 0 ? maxBytes : MAX_BYTES))
        return {state: empty(), ok: false};
    let raw;
    try {
        raw = text.trim() === "" ? null : JSON.parse(text);
    } catch (e) {
        return {state: empty(), ok: false};
    }
    if (raw === null)
        return {state: empty(), ok: true};
    if (typeof raw !== "object" || Array.isArray(raw) || raw.version !== VERSION)
        return {state: empty(), ok: false};
    const state = empty();
    const used = {};
    const counters = {};
    const accept = (entry, target) => {
        if (entry === null || typeof entry !== "object" || typeof entry.id !== "string" || !validSize(entry.id, entry.size))
            return null;
        const e = {uid: isUid(entry.uid) && !used[entry.uid] ? entry.uid : "", id: entry.id, size: entry.size};
        if (e.uid === "") {
            let n = counters[e.id] || 1;
            while (used[e.id + "-" + n])
                n++;
            counters[e.id] = n + 1;
            e.uid = e.id + "-" + n;
        }
        used[e.uid] = true;
        target.push(e);
        return e;
    };
    const center = Array.isArray(raw.center) ? raw.center : [];
    for (let i = 0; i < center.length && state.center.length < cap; i++)
        accept(center[i], state.center);
    const desktop = Array.isArray(raw.desktop) ? raw.desktop : [];
    for (let i = 0; i < desktop.length && state.desktop.length < cap; i++) {
        const entry = desktop[i];
        if (entry === null || typeof entry !== "object" || typeof entry.screen !== "string" || entry.screen === "")
            continue;
        const e = accept(entry, state.desktop);
        if (e) {
            e.screen = entry.screen;
            e.display = typeof entry.display === "string" ? entry.display : "";
            e.col = toInt(entry.col, 0);
            e.row = toInt(entry.row, 0);
            const away = entry.away;
            if (away !== null && typeof away === "object" && typeof away.display === "string" && away.display !== "")
                e.away = {display: away.display, col: toInt(away.col, 0), row: toInt(away.row, 0)};
        }
    }
    return {state: state, ok: true};
}

// The desktop entries put on the displays connected now. `screens`: [{name, key}] (connector and display identity); `main`: the
// main display's connector. An entry whose display is connected shows there, under whatever connector it has now; an entry
// saved before identities were kept (no `display`) stays on its connector when that one is connected; an entry whose display
// is not connected shows on the main display and keeps its identity, so it goes back when its display returns. An entry
// without an identity takes that of the display it shows on. Returns the state unchanged (the same object) when nothing moved.
function relink(state, screens, main) {
    const byKey = {};
    const names = [];
    for (const s of screens) {
        byKey[s.key] = s.name;
        names.push(s.name);
    }
    const keyOf = name => {
        const s = screens.find(x => x.name === name);
        return s ? s.key : "";
    };
    const home = names.indexOf(main) >= 0 ? main : (names.length > 0 ? names[0] : "");
    let changed = false;
    const desktop = state.desktop.map(e => {
        const display = e.display || "";
        let screen = display !== "" && byKey[display] !== undefined ? byKey[display] : (display === "" && names.indexOf(e.screen) >= 0 ? e.screen : home);
        if (screen === "")
            screen = e.screen;
        const key = display !== "" ? display : keyOf(screen);
        if (screen === e.screen && key === display)
            return e;
        changed = true;
        return Object.assign({}, e, {screen: screen, display: key});
    });
    if (!changed)
        return state;
    const s = clone(state);
    s.desktop = desktop;
    return s;
}

function serialize(state) {
    return JSON.stringify(state, null, 2) + "\n";
}

function addCenter(state, id, size) {
    const s = clone(state);
    if (!validSize(id, size) || s.center.length >= MAX_ENTRIES)
        return s;
    s.center.push({uid: nextUid(s, id), id: id, size: size});
    return s;
}

function remove(state, uid) {
    const s = clone(state);
    s.center = s.center.filter(e => e.uid !== uid);
    s.desktop = s.desktop.filter(e => e.uid !== uid);
    return s;
}

// The other widgets drawn on the display of `uid`: what its new cell must avoid. `shown` is the layout (above).
function othersOf(shown, uid) {
    const me = shown.find(x => x.uid === uid);
    return me ? shown.filter(x => x.screen === me.screen && x.uid !== uid) : [];
}

// Writes the cell the person chose for `e` on the display `key` (its own, or the one it is a guest of).
function settle(e, key, spot) {
    if (key && e.display && e.display !== key) {
        e.away = {display: key, col: spot.col, row: spot.row};
        return;
    }
    e.col = spot.col;
    e.row = spot.row;
}

// A new size. On the desktop `shown` (the layout), `grid` ({key, cols, rows} of its display) find it the nearest free cell when
// the larger tile does not fit where it is; a cell that still fits is not written again.
function setSize(state, uid, size, shown, grid) {
    const s = clone(state);
    const e = s.center.concat(s.desktop).find(x => x.uid === uid);
    if (!e || !validSize(e.id, size))
        return s;
    e.size = size;
    const now = grid ? (shown || []).find(x => x.uid === uid) : null;
    if (now) {
        const spot = nearestFree(othersOf(shown, uid), size, now, grid.cols, grid.rows);
        if (spot && (spot.col !== now.col || spot.row !== now.row))
            settle(e, grid.key, spot);
    }
    return s;
}

function moveCenter(state, uid, toIndex) {
    const s = clone(state);
    const from = s.center.findIndex(e => e.uid === uid);
    if (from < 0)
        return s;
    const item = s.center.splice(from, 1)[0];
    s.center.splice(Math.max(0, Math.min(s.center.length, toIndex)), 0, item);
    return s;
}

// ---- grid -------------------------------------------------------------------------------------

// Column/row count of the grid on a screen of the given size.
function gridSize(width, height, cell, gap, margin) {
    const pitch = cell + gap;
    return {
        cols: Math.max(1, Math.floor((width - 2 * margin + gap) / pitch)),
        rows: Math.max(1, Math.floor((height - 2 * margin + gap) / pitch))
    };
}

// Grid of a screen: the usable area is the screen minus the menu bar on top and the Dock's
// reserved height at the bottom, then `margin` on every side. Returns {cols, rows, x0, y0}
// (origin in screen px).
function gridFor(width, height, cell, gap, margin, top, bottom, left, right) {
    const l = left || 0;
    const g = gridSize(width - l - (right || 0), height - top - bottom, cell, gap, margin);
    return {cols: g.cols, rows: g.rows, x0: margin + l, y0: top + margin};
}

// Nearest grid cell for a top-left position in px relative to the grid origin; clamped so that
// a widget of `size` stays inside cols x rows.
function snap(x, y, size, cell, gap, cols, rows) {
    const pitch = cell + gap;
    const c = cells(size);
    return {
        col: Math.max(0, Math.min(cols - c.w, Math.round(x / pitch))),
        row: Math.max(0, Math.min(rows - c.h, Math.round(y / pitch)))
    };
}

function overlaps(a, sizeA, b, sizeB) {
    const ca = cells(sizeA);
    const cb = cells(sizeB);
    return a.col < b.col + cb.w && b.col < a.col + ca.w && a.row < b.row + cb.h && b.row < a.row + ca.h;
}

function isFree(others, size, spot, cols, rows) {
    const c = cells(size);
    if (spot.col < 0 || spot.row < 0 || spot.col + c.w > cols || spot.row + c.h > rows)
        return false;
    return !others.some(o => overlaps(spot, size, o, o.size));
}

// The free cell closest to `want` (Euclidean in cells; ties go to the top row), or null.
function nearestFree(others, size, want, cols, rows) {
    let best = null;
    let bestD = Infinity;
    for (let row = 0; row < rows; row++) {
        for (let col = 0; col < cols; col++) {
            const spot = {col: col, row: row};
            if (!isFree(others, size, spot, cols, rows))
                continue;
            const d = (col - want.col) * (col - want.col) + (row - want.row) * (row - want.row);
            if (d < bestD) {
                bestD = d;
                best = spot;
            }
        }
    }
    return best;
}

// Add to the desktop of `screen` at the first free cell, scanning columns from the left edge, each from the
// top (widgets start top-left, the desktop icons take the right column: F1 gap 16). Without room the widget
// is not added. `shown`: the layout, what is drawn there now.
function addDesktop(state, id, size, screen, shown, cols, rows) {
    const s = clone(state);
    if (!validSize(id, size) || screen === "" || s.desktop.length >= MAX_ENTRIES)
        return s;
    const others = shown.filter(e => e.screen === screen);
    const c = cells(size);
    for (let col = 0; col <= cols - c.w; col++) {
        for (let row = 0; row <= rows - c.h; row++) {
            if (isFree(others, size, {col: col, row: row}, cols, rows)) {
                s.desktop.push({uid: nextUid(s, id), id: id, size: size, screen: screen, display: "", col: col, row: row});
                return s;
            }
        }
    }
    return s;
}

// Move to the snapped cell, or the nearest free one when it is taken. `shown`: the layout; `grid`: {key, cols, rows}.
function moveDesktop(state, uid, spot, shown, grid) {
    const s = clone(state);
    const e = s.desktop.find(x => x.uid === uid);
    const now = shown.find(x => x.uid === uid);
    if (!e || !now)
        return s;
    const target = nearestFree(othersOf(shown, uid), e.size, spot, grid.cols, grid.rows);
    // Dropped where it already is: nothing was chosen, a widget shown out of its own cell for now keeps that one.
    if (target && (target.col !== now.col || target.row !== now.row))
        settle(e, grid.key, target);
    return s;
}

// The cell one step from the widget in `dir` (left | right | up | down), or null when that cell is off the grid or
// taken: the keyboard move of GF-106 moves one cell and never hops over a neighbour.
function stepSpot(shown, uid, dir, cols, rows) {
    const e = shown.find(x => x.uid === uid);
    const d = {left: [-1, 0], right: [1, 0], up: [0, -1], down: [0, 1]}[dir];
    if (!e || !d)
        return null;
    const spot = {col: e.col + d[0], row: e.row + d[1]};
    return isFree(othersOf(shown, uid), e.size, spot, cols, rows) ? spot : null;
}

// Moves a desktop widget one cell in `dir`; unchanged when stepSpot finds no room.
function stepDesktop(state, uid, dir, shown, grid) {
    const spot = stepSpot(shown, uid, dir, grid.cols, grid.rows);
    return spot ? moveDesktop(state, uid, spot, shown, grid) : clone(state);
}

// The cell `entry` asks for on the display `key`: its own on its display, the one chosen there while it is a guest, else its
// own cell again (the nearest free one is then found from it).
function wantedCell(entry, key) {
    if (entry.away && entry.display !== key && entry.away.display === key)
        return {col: entry.away.col, row: entry.away.row};
    return {col: entry.col, row: entry.row};
}

// Where the desktop widgets are drawn now: the entries that have a cell, `col` and `row` being that cell. `screens`:
// [{name, key, cols, rows}]. On each display the widgets that live there come first, then the guests of a display that is
// away; a widget keeps its wanted cell when that cell is on the grid and free, the others take the nearest free one, and one
// that finds no room is left out until there is room again. The state itself is not touched, so the arrangement comes
// back by itself with the larger grid or the missing display.
function layout(state, screens) {
    const at = {};
    for (const s of screens) {
        const here = state.desktop.filter(e => e.screen === s.name);
        const native = here.filter(e => !e.display || e.display === s.key);
        const guests = here.filter(e => e.display && e.display !== s.key);
        const placed = [];
        for (const group of [native, guests]) {
            const waiting = [];
            const put = (e, spot) => {
                const shown = Object.assign({}, e, {col: spot.col, row: spot.row});
                delete shown.away;
                at[e.uid] = shown;
                placed.push(shown);
            };
            for (const e of group) {
                const want = wantedCell(e, s.key);
                if (isFree(placed, e.size, want, s.cols, s.rows))
                    put(e, want);
                else
                    waiting.push(e);
            }
            for (const e of waiting) {
                const spot = nearestFree(placed, e.size, wantedCell(e, s.key), s.cols, s.rows);
                if (spot)
                    put(e, spot);
            }
        }
    }
    return state.desktop.filter(e => at[e.uid] !== undefined).map(e => at[e.uid]);
}

// True when a single window {x, y, w, h} contains the whole rectangle {x, y, w, h} (a widget tile
// under it is invisible, so the widget can stop).
function coveredBy(rect, windows) {
    return windows.some(w => w.x <= rect.x && w.y <= rect.y && w.x + w.w >= rect.x + rect.w && w.y + w.h >= rect.y + rect.h);
}
