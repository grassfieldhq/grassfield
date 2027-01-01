.pragma library
.import "DesktopNames.js" as DesktopNames

// Mise en place (cahier des charges R-6.14.9; ADR-0079 section 4.3; docs/specs/window-tools.md § 3): the person's sets of apps and
// where each one goes. Pure: tests/unit/tst_windowsets.qml.
//
// A set is {id, name, windows}: `id` "set-<n>", `windows` a list of places, the one at the back first:
//   {app, display, desktop, frame}  and  {place}  or  {layout, zone}  when the window was tiled, or  {joined}  when it was joined to others
//   (docs/specs/tiling.md TL43): the same number for the windows of one group.
// `app` is a desktop entry id, `display` the identity of a display (ADR-0044), `desktop` its number on that display (1 is the
// first), `frame` [x, y, w, h] in thousandths of the display below the menu bar. Nothing else is ever kept: no title, no document,
// no address, no command line. The list lives in grassfield.json, `windows.sets`.

var UNIT = 1000;
var MAX_SETS = 16;
var MAX_WINDOWS = 24;
var MAX_ID = 9999;
var MAX_DESKTOP = 64;
var MAX_ZONE = 7;
var MAX_JOINED = 9;
var MAX_TEXT = 255;

// ---- a stored set read back ----

function idOk(id) {
    return typeof id === "string" && /^set-[1-9][0-9]{0,3}$/.test(id);
}

// One line of plain text exactly as it is kept, not empty.
function plain(text) {
    return typeof text === "string" && text !== "" && DesktopNames.clean(text, MAX_TEXT) === text;
}

// A display's identity as it is, whatever its maker wrote in it: some text, no control character.
function identityOk(text) {
    return typeof text === "string" && text !== "" && text.length <= MAX_TEXT && !/[\u0000-\u001f\u007f-\u009f]/.test(text);
}

function isWhole(n, min, max) {
    return typeof n === "number" && Number.isInteger(n) && n >= min && n <= max;
}

// A frame inside the display: at least one thousandth each way.
function frameOk(f) {
    return Array.isArray(f) && f.length === 4 && f.every(n => isWhole(n, 0, UNIT)) && f[2] > 0 && f[3] > 0 && f[0] + f[2] <= UNIT && f[1] + f[3] <= UNIT;
}

// One place, only with the keys above; null for anything else. A tile that does not read leaves the frame.
function placeOf(raw) {
    if (raw === null || typeof raw !== "object" || Array.isArray(raw))
        return null;
    if (!plain(raw.app) || raw.app.indexOf("/") >= 0 || !identityOk(raw.display) || !isWhole(raw.desktop, 1, MAX_DESKTOP) || !frameOk(raw.frame))
        return null;
    const out = {app: raw.app, display: raw.display, desktop: raw.desktop, frame: raw.frame.slice()};
    if (typeof raw.place === "string" && /^[a-z]+(-[a-z]+)?$/.test(raw.place) && raw.place.length <= 24) {
        out.place = raw.place;
    } else if (typeof raw.layout === "string" && /^[a-z]+(-[a-z0-9]+)*$/.test(raw.layout) && raw.layout.length <= 32 && isWhole(raw.zone, 0, MAX_ZONE)) {
        out.layout = raw.layout;
        out.zone = raw.zone;
    } else if (isWhole(raw.joined, 1, MAX_WINDOWS)) {
        out.joined = raw.joined;
    }
    return out;
}

// The stored list read back: an entry needs an id of ours, a name and one good place; the first entry of an id wins, at most
// MAX_SETS of MAX_WINDOWS places. New objects.
function fromStored(list, nameMax) {
    const out = [];
    if (!Array.isArray(list))
        return out;
    for (const entry of list) {
        if (out.length >= MAX_SETS)
            break;
        if (entry === null || typeof entry !== "object" || Array.isArray(entry) || !idOk(entry.id) || out.some(s => s.id === entry.id) || !Array.isArray(entry.windows))
            continue;
        const name = DesktopNames.clean(entry.name, nameMax);
        const windows = entry.windows.map(placeOf).filter(w => w !== null).slice(0, MAX_WINDOWS);
        if (name !== "" && windows.length > 0)
            out.push({id: entry.id, name: name, windows: windows});
    }
    return out;
}

// ---- the list ----

function find(sets, id) {
    return (sets || []).find(s => s.id === id) || null;
}

function canAdd(sets) {
    return (sets || []).length < MAX_SETS;
}

function freeId(sets) {
    for (let n = 1; n <= MAX_ID; n++) {
        if (!find(sets, "set-" + n))
            return "set-" + n;
    }
    return "";
}

// A name no set has: `format` ("Mise en Place %1") with the first free number.
function freeName(sets, format) {
    for (let n = 1; n <= MAX_SETS + 1; n++) {
        const name = format.replace("%1", String(n));
        if (!(sets || []).some(s => s.name === name))
            return name;
    }
    return format.replace("%1", "1");
}

// The list with a new set at its end; the same list when it is full, or without a name or a place. No two sets have the same name
// (`numbered`: "%1 %2", translated): the menu and Search show nothing else of them.
function added(sets, name, windows, numbered, nameMax) {
    const own = typeof name === "string" ? DesktopNames.free(name, sets.map(s => s.name), numbered, nameMax) : "";
    const made = canAdd(sets) ? fromStored([{id: freeId(sets), name: own, windows: windows}], nameMax) : [];
    return made.length > 0 ? sets.concat(made) : sets;
}

function renamed(sets, id, name, numbered, nameMax) {
    const clean = DesktopNames.free(name, sets.filter(s => s.id !== id).map(s => s.name), numbered, nameMax);
    return clean === "" ? sets : sets.map(s => s.id === id ? {id: s.id, name: clean, windows: s.windows} : s);
}

function removed(sets, id) {
    return sets.filter(s => s.id !== id);
}

// The list once the layouts `gone` (their ids) are no more: a window that had a zone of one keeps its frame only. The same list when
// none had.
function withoutLayouts(sets, gone) {
    const had = w => w.layout !== undefined && gone.indexOf(w.layout) >= 0;
    if (!sets.some(s => s.windows.some(had)))
        return sets;
    return sets.map(s => ({id: s.id, name: s.name, windows: s.windows.map(w => had(w) ? {app: w.app, display: w.display, desktop: w.desktop, frame: w.frame} : w)}));
}

// ---- frames ----

// `box` ({x, y, w, h}, px) in thousandths of `area`, kept inside it.
function frameOf(box, area) {
    const span = (length, whole) => Math.max(1, Math.min(UNIT, Math.round(length / whole * UNIT)));
    const w = span(box.w, area.w), h = span(box.h, area.h);
    const at = (offset, whole, size) => Math.max(0, Math.min(UNIT - size, Math.round(offset / whole * UNIT)));
    return [at(box.x - area.x, area.w, w), at(box.y - area.y, area.h, h), w, h];
}

// The same frame in `area`, whole pixels.
function boxOf(frame, area) {
    const x = Math.round(area.x + frame[0] / UNIT * area.w), y = Math.round(area.y + frame[1] / UNIT * area.h);
    return {x: x, y: y, w: Math.max(1, Math.round(frame[2] / UNIT * area.w)), h: Math.max(1, Math.round(frame[3] / UNIT * area.h))};
}

// ---- joined windows ----

// The number of the joined group that window `key` is in, for its place: {joined: n}, or {}. `groups`: WindowTiling.parseJoined's.
function joinedPlace(groups, key) {
    const at = (groups || []).findIndex(g => g.members.some(m => m.address === key));
    return at < 0 || at >= MAX_WINDOWS ? {} : {joined: at + 1};
}

// The groups of an opening whose windows are all where they go: [[step]]. `steps` as services/WindowSets keeps them; those of a group
// that brought no window are left aside, and one of fewer than two windows is none.
function joinedReady(steps) {
    const out = [];
    for (const n of steps.map(s => s.place.joined).filter((n, i, all) => n !== undefined && all.indexOf(n) === i)) {
        const own = steps.filter(s => s.place.joined === n && s.state !== "left");
        const together = own.every(s => s.goal.desktop === own[0].goal.desktop);
        if (own.length >= 2 && own.length <= MAX_JOINED && together && own.every(s => s.state === "done" && s.toplevel))
            out.push(own);
    }
    return out;
}

// ---- opening ----

// Which open window takes each place, by its key ("" for a place that needs its app started). `open`: [{key, app, display, desktop}].
// A window already on the place's desktop comes first, then one on its display, then any; none serves twice.
function matched(windows, open) {
    const taken = {};
    const keys = windows.map(() => "");
    const fits = [
        (w, o) => o.display === w.display && o.desktop === w.desktop,
        (w, o) => o.display === w.display,
        () => true
    ];
    for (const fit of fits) {
        windows.forEach((w, i) => {
            if (keys[i] !== "")
                return;
            const o = open.find(c => c.app === w.app && !taken[c.key] && fit(w, c));
            if (o) {
                keys[i] = o.key;
                taken[o.key] = true;
            }
        });
    }
    return keys;
}

// Where the places go: [{screen, desktop, fresh}] by place, `desktop` a workspace id. `screens`: [{name, identity, desktops: [workspace id,
// in their order]}], the main one first: a display that is not there gives its places to it. A desktop number beyond those there are
// is a new desktop (`fresh`), its id from `nextId` on, in the order of the numbers.
function targets(windows, screens, nextId) {
    if (screens.length === 0)
        return windows.map(() => null);
    const screenOf = w => screens.find(s => s.identity === w.display) || screens[0];
    const made = {};
    let next = nextId;
    for (const s of screens) {
        const numbers = windows.filter(w => screenOf(w) === s && w.desktop > s.desktops.length).map(w => w.desktop);
        for (const n of numbers.filter((n, i) => numbers.indexOf(n) === i).sort((a, b) => a - b))
            made[s.name + "|" + n] = next++;
    }
    return windows.map(w => {
        const s = screenOf(w);
        const fresh = w.desktop > s.desktops.length;
        return {screen: s.name, desktop: fresh ? made[s.name + "|" + w.desktop] : s.desktops[w.desktop - 1], fresh: fresh};
    });
}

// The desktops to show, one for each display that has a place: that of its front place, the front one of all last.
function shownFirst(goals) {
    const out = [];
    for (let i = goals.length - 1; i >= 0; i--) {
        const g = goals[i];
        if (g && !out.some(o => o.screen === g.screen))
            out.unshift(g);
    }
    return out;
}
