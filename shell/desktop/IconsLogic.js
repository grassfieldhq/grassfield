.pragma library

// The desktop's own changes that Undo takes back, the last one last: `change` added to `stack`, at most `max` of them. A new list.
// {kind: "rename", from, to} | {kind: "trash", paths} | {kind: "made", what: "folder" | "copy" | "link" | "archive" | "paste", names}
// | {kind: "move", items: [{from, to}]} (absolute paths).
function recorded(stack, change, max) {
    return stack.concat([change]).slice(-max);
}

// Desktop icons (pure logic, docs/specs/desktop.md): grid placement, rename validation, positions
// file, names, URI lists, icon names. No QML types, no I/O.
// Grid: slot (col, row); col 0 is the right-most column, col grows to the left, row 0 is the top row.
// New icons fill column-first from the top-right corner (the habit kept: icons gather along the right edge).

const VERSION = 1;

// ---- label tone -----------------------------------------------------------------------------------

// A label's ink over the wallpaper under it (ADR-0039 step 25, the menu bar's rule): dark (true) where the darkest of that
// range is at or above `lightBelow` (menubar.toneLightBelow: black text holds 4.5:1 there), white with its halo otherwise,
// and white when the range is unknown ({lumMin, lumMax} or null).
function darkLabelOver(range, lightBelow) {
    return range !== null && range !== undefined && typeof range.lumMin === "number" && range.lumMin >= lightBelow;
}

// The visible label under an icon: two lines at most, wrapped at words, and what does not fit is cut
// in the MIDDLE of the second line, so the end of the name (its extension) stays (Qt's own elide does not cut wrapped text in
// the middle). A first word wider than the label breaks anywhere, as Text.WrapAtWordBoundaryOrAnywhere did. `fits(text)`: the
// text is no wider than the label; `elide(text)`: the text cut in the middle to that width (FontMetrics.elidedText). The same
// rule as the Dock's stack labels (shell/dock/Stacks.js labelLines), for anywhere-breaks. Returns the lines joined by "\n".
const LABEL_EXTENSION = 6;
function labelLines(name, fits, elide) {
    const text = String(name === undefined || name === null ? "" : name).replace(/\s+/g, " ").trim();
    if (text === "" || fits(text))
        return text;
    const words = text.split(" ");
    let first = "";
    let rest = "";
    if (!fits(words[0])) {
        let n = 1;
        while (n < text.length && fits(text.slice(0, n + 1)))
            n++;
        // Never inside the extension ("Économies.cs" over "v"): before its dot.
        const dot = text.lastIndexOf(".");
        if (dot > 0 && dot < n && text.length - dot <= LABEL_EXTENSION && text.indexOf(" ", dot) < 0)
            n = dot;
        first = text.slice(0, n);
        rest = text.slice(n).trim();
    } else {
        let used = 1;
        while (used < words.length && fits(words.slice(0, used + 1).join(" ")))
            used++;
        first = words.slice(0, used).join(" ");
        rest = words.slice(used).join(" ");
    }
    return rest === "" ? first : first + "\n" + (fits(rest) ? rest : elide(rest));
}

// The label of a group: its name over `note` ("12 files"), or, when the name does not fit on one line, the name on two with the number
// after it ("Feuilles de" / "calcul (3)"): the name is never cut to make room for the count.
function groupLabel(name, note, count, fits, elide) {
    return fits(name) && fits(note) ? name + "\n" + note : labelLines(name + " (" + count + ")", fits, elide);
}

// ---- grid ---------------------------------------------------------------------------------------

// {cols, rows} that fit in a work area of w x h px.
function gridSize(w, h, cellW, cellH) {
    return {cols: Math.max(1, Math.floor(w / cellW)), rows: Math.max(1, Math.floor(h / cellH))};
}

// The icon itself in its slot `r`: centred, `top` under the slot's upper edge (DesktopIcon.qml).
function iconBox(r, size, top) {
    return {x: r.x + (r.width - size) / 2, y: r.y + top, w: size, h: size};
}

// Top-left corner (px, relative to the work area) of a slot.
function slotPos(col, row, areaW, cellW, cellH) {
    return {x: areaW - (col + 1) * cellW, y: row * cellH};
}

// Nearest slot for a top-left corner (px), clamped to the grid.
function slotAt(x, y, areaW, cellW, cellH, cols, rows) {
    const col = Math.round((areaW - cellW - x) / cellW);
    const row = Math.round(y / cellH);
    return {col: Math.max(0, Math.min(cols - 1, col)), row: Math.max(0, Math.min(rows - 1, row))};
}

function key(col, row) {
    return col + "," + row;
}

// Maps keyed by file name: a file may be called "__proto__" (a plain assignment would set the map's prototype instead of a
// key) or "toString" (a plain read finds the prototype's member). put() always makes an own key, placed() and own() only see
// own keys, merged() is Object.assign({}, a, b) through put().
function put(map, name, value) {
    if (name === "__proto__")
        Object.defineProperty(map, name, {value: value, enumerable: true, writable: true, configurable: true});
    else
        map[name] = value;
}

function placed(map, name) {
    return !!map && Object.prototype.hasOwnProperty.call(map, name);
}

function own(map, name) {
    return placed(map, name) ? map[name] : undefined;
}

function merged(a, b) {
    const out = {};
    for (const src of [a, b]) {
        for (const n of Object.keys(src || {}))
            put(out, n, src[n]);
    }
    return out;
}

function validSlot(p, cols, rows) {
    return p !== null && typeof p === "object" && Number.isInteger(p.col) && Number.isInteger(p.row)
        && p.col >= 0 && p.row >= 0 && p.col < cols && p.row < rows;
}

// The order of two names, as Files sorts them: by the language's own order (accents and case beside their letter), and a number in
// a name by its value ("Facture 2" before "Facture 10").
function compareNames(a, b) {
    return compareKeys(nameKey(a), nameKey(b));
}

// What two names are compared by, made once for each name: {name, runs: its runs of figures and of other characters}. A run of figures
// is without its leading zeros, any other run in lower case.
function nameKey(name) {
    return {name: name, runs: (String(name).match(/\d+|\D+/g) || []).map(r => isFigures(r) ? r.replace(/^0+(?=\d)/, "") : r.toLowerCase())};
}

function isFigures(run) {
    const c = run.charCodeAt(0);
    return c >= 48 && c <= 57;
}

function compareKeys(x, y) {
    const n = Math.min(x.runs.length, y.runs.length);
    for (let i = 0; i < n; i++) {
        const p = x.runs[i];
        const q = y.runs[i];
        // Most names of a folder of many begin alike, and the language's own order costs far more than this.
        if (p === q)
            continue;
        const d = isFigures(p) && isFigures(q) ? p.length - q.length || (p < q ? -1 : 1) : p.localeCompare(q);
        if (d !== 0)
            return d;
    }
    return x.runs.length - y.runs.length || (x.name < y.name ? -1 : x.name > y.name ? 1 : 0);
}

// Names in that order (stable: two names that sort alike keep a fixed order). Each name is read once, not at each comparison: a desktop
// of 10,000 files held the shell for more than a second each time it was laid out (GF-RQ-205).
function sortNames(names) {
    return names.map(nameKey).sort(compareKeys).map(k => k.name);
}

// First free slot in column-first order from the top-right corner, or null when the grid is full.
function firstFree(taken, cols, rows) {
    for (let c = 0; c < cols; c++) {
        for (let r = 0; r < rows; r++) {
            if (!taken[key(c, r)])
                return {col: c, row: r};
        }
    }
    return null;
}

// Free slot nearest to `want` (Manhattan distance, then column-first), or null.
function nearestFree(taken, want, cols, rows) {
    let best = null;
    let bestD = Infinity;
    for (let c = 0; c < cols; c++) {
        for (let r = 0; r < rows; r++) {
            if (taken[key(c, r)])
                continue;
            const d = Math.abs(c - want.col) + Math.abs(r - want.row);
            if (d < bestD) {
                best = {col: c, row: r};
                bestD = d;
            }
        }
    }
    return best;
}

// Slots ({"col,row": true}) whose cell overlaps one of the widget rects ({x, y, w, h} in view px).
// The grid origin is (margin, topInset); slot geometry as in slotPos.
function blockedSlots(widgetRects, margin, topInset, areaW, cellW, cellH, cols, rows) {
    const out = {};
    for (let c = 0; c < cols; c++) {
        for (let r = 0; r < rows; r++) {
            const s = slotPos(c, r, areaW, cellW, cellH);
            const x = margin + s.x;
            const y = topInset + s.y;
            for (const w of widgetRects) {
                if (x < w.x + w.w && x + cellW > w.x && y < w.y + w.h && y + cellH > w.y) {
                    out[key(c, r)] = true;
                    break;
                }
            }
        }
    }
    return out;
}

// The slot of the "N more" tile: with more items than slots, the last slot in column-first order leads to the ones that have none
// (audit of 2026-12-25: they were nowhere, without a word). `names` as layout() takes them, already sorted or not. Returns
// {lay, more: {col, row, count} | null}: `lay` is layout()'s without the item that held that slot. `kept`: the names come in an order
// that is kept by itself (Align By › Keep This Order), packed from the first slot; the saved slots are then not read, and come back
// when the person ends that order.
function layoutAll(names, saved, cols, rows, blocked, kept) {
    const lay = kept ? arrange(names, cols, rows, blocked) : layout(names, saved, cols, rows, blocked);
    const hidden = names.length - Object.keys(lay).length;
    if (hidden <= 0)
        return {lay: lay, more: null};
    let last = null;
    for (let c = 0; c < cols; c++) {
        for (let r = 0; r < rows; r++) {
            if (!(blocked || {})[key(c, r)])
                last = {col: c, row: r};
        }
    }
    if (last === null)
        return {lay: lay, more: null};
    let out = hidden;
    for (const n of Object.keys(lay)) {
        if (lay[n].col === last.col && lay[n].row === last.row) {
            delete lay[n];
            out++;
        }
    }
    return {lay: lay, more: {col: last.col, row: last.row, count: out}};
}

// Layout for `names`: saved slots are kept when valid and not taken (first name in sort order wins),
// every other name takes the first free slot. Returns {name: {col, row}}; a name that finds no room
// (grid full) is left out.
function layout(names, saved, cols, rows, blocked) {
    const out = {};
    // Blocked slots (under a desktop widget) are never handed out nor kept.
    const taken = Object.assign({}, blocked || {});
    const pending = [];
    const sorted = sortNames(names);
    for (const n of sorted) {
        const p = saved && Object.prototype.hasOwnProperty.call(saved, n) ? saved[n] : null;
        if (validSlot(p, cols, rows) && !taken[key(p.col, p.row)]) {
            put(out, n, {col: p.col, row: p.row});
            taken[key(p.col, p.row)] = true;
        } else {
            pending.push(n);
        }
    }
    for (const n of pending) {
        const p = firstFree(taken, cols, rows);
        if (!p)
            break;
        put(out, n, p);
        taken[key(p.col, p.row)] = true;
    }
    return out;
}

// The slots of `lay` that are to be stored (audit A-19): those of names that have no slot stored yet (a new file, a name whose
// stored slot is not a slot at all). A name whose stored slot is outside the grid right now (a smaller display, the Dock or a
// widget taking room, a transient size during a mode or scale change) or taken keeps its stored slot: it shows elsewhere for
// now and goes back there when the grid allows. User moves store their slots themselves.
function newSlots(lay, saved) {
    const out = {};
    for (const n of Object.keys(lay || {})) {
        const p = own(saved, n);
        const stored = p !== undefined && p !== null && typeof p === "object" && Number.isInteger(p.col) && Number.isInteger(p.row) && p.col >= 0 && p.row >= 0;
        if (!stored)
            put(out, n, lay[n]);
    }
    return out;
}

// The entries of `map` for `names` only (a move stores the slots of the icons the user moved, not the layout of the others).
function pick(map, names) {
    const out = {};
    for (const n of names) {
        if (placed(map, n))
            put(out, n, map[n]);
    }
    return out;
}

// Move `moving` (names) by the slot delta of `anchor` going to `want`; every moved icon keeps its
// offset from the anchor. Icons that would leave the grid or hit a non-moving icon go to the nearest
// free slot. Returns a new layout.
function moveGroup(lay, moving, anchor, want, cols, rows) {
    const next = {};
    const taken = {};
    for (const n of Object.keys(lay)) {
        if (moving.indexOf(n) < 0) {
            put(next, n, lay[n]);
            taken[key(lay[n].col, lay[n].row)] = true;
        }
    }
    if (!placed(lay, anchor))
        return lay;
    const dc = want.col - lay[anchor].col;
    const dr = want.row - lay[anchor].row;
    for (const n of sortNames(moving.filter(m => placed(lay, m)))) {
        const target = {col: lay[n].col + dc, row: lay[n].row + dr};
        const clamped = {col: Math.max(0, Math.min(cols - 1, target.col)), row: Math.max(0, Math.min(rows - 1, target.row))};
        const spot = taken[key(clamped.col, clamped.row)] ? nearestFree(taken, clamped, cols, rows) : clamped;
        const final = spot ? spot : lay[n];
        put(next, n, final);
        taken[key(final.col, final.row)] = true;
    }
    return next;
}

// Arrow-key navigation: from `current` (name or "") towards left|right|up|down. Picks the nearest
// icon in that direction (smallest primary distance, then smallest cross distance); with no current
// icon the first one in column-first order. Returns a name or "" when nothing is there.
function navigate(lay, current, dir) {
    const names = Object.keys(lay);
    if (names.length === 0)
        return "";
    if (!current || !placed(lay, current)) {
        const ordered = names.sort((a, b) => lay[a].col - lay[b].col || lay[a].row - lay[b].row);
        return ordered[0];
    }
    const c = lay[current];
    // Screen direction: left means a higher col.
    const v = {left: [1, 0], right: [-1, 0], up: [0, -1], down: [0, 1]}[dir];
    if (!v)
        return current;
    let best = "";
    let bp = Infinity;
    let bc = Infinity;
    for (const n of names) {
        if (n === current)
            continue;
        const dc = (lay[n].col - c.col) * v[0];
        const dr = (lay[n].row - c.row) * v[1];
        const primary = dc + dr;
        if (primary <= 0)
            continue;
        const cross = v[0] !== 0 ? Math.abs(lay[n].row - c.row) : Math.abs(lay[n].col - c.col);
        if (primary < bp || (primary === bp && cross < bc)) {
            best = n;
            bp = primary;
            bc = cross;
        }
    }
    return best ? best : current;
}

// Names whose rectangle {x, y, w, h} intersects `band`.
function inRect(rects, band) {
    const out = [];
    for (const n of Object.keys(rects)) {
        const r = rects[n];
        if (r.x < band.x + band.w && r.x + r.w > band.x && r.y < band.y + band.h && r.y + r.h > band.y)
            out.push(n);
    }
    return out;
}

// ---- names --------------------------------------------------------------------------------------

function utf8Length(s) {
    let n = 0;
    for (let i = 0; i < s.length; i++) {
        const c = s.charCodeAt(i);
        if (c < 0x80)
            n += 1;
        else if (c < 0x800)
            n += 2;
        else if (c >= 0xd800 && c <= 0xdbff) {
            n += 4;
            i++;
        } else
            n += 3;
    }
    return n;
}

// "" when `next` is a valid new name for `current` among `existing` names; otherwise the reason:
// "empty" | "slash" | "dots" | "control" | "long" | "exists". Renaming to the same name is "same".
function validateName(next, current, existing) {
    if (typeof next !== "string" || next.trim() === "")
        return "empty";
    if (next === current)
        return "same";
    if (next.indexOf("/") >= 0)
        return "slash";
    if (next === "." || next === "..")
        return "dots";
    for (let i = 0; i < next.length; i++) {
        if (next.charCodeAt(i) < 0x20 || next.charCodeAt(i) === 0x7f)
            return "control";
    }
    if (utf8Length(next) > 255)
        return "long";
    if (existing.indexOf(next) >= 0)
        return "exists";
    return "";
}

function splitExt(name) {
    const i = name.lastIndexOf(".");
    return i > 0 ? {base: name.substring(0, i), ext: name.substring(i)} : {base: name, ext: ""};
}

// `name`, or "base 2.ext", "base 3.ext", ... when it is taken. Taken includes a twin of the name that differs only by Unicode
// normalization (NFC "e acute" and NFD "e" + accent): a drop never makes two entries that look alike (GF-105).
function taken(existing, name) {
    if (existing.indexOf(name) >= 0)
        return true;
    const n = name.normalize("NFC");
    return existing.some(e => e.normalize("NFC") === n);
}

function uniqueName(name, existing) {
    if (!taken(existing, name))
        return name;
    const p = splitExt(name);
    for (let i = 2; i < 10000; i++) {
        const candidate = p.base + " " + i + p.ext;
        if (!taken(existing, candidate))
            return candidate;
    }
    return name;
}

// Name of a duplicate ("Report copy.pdf", then "Report copy 2.pdf"; a folder "Projects copy"). `word`: "copy" in the person's
// language, as Files names one: the name stays on the disk.
function copyName(name, existing, isDir, word) {
    const p = isDir ? {base: name, ext: ""} : splitExt(name);
    let candidate = p.base + " " + word + p.ext;
    for (let i = 2; taken(existing, candidate) && i < 10000; i++)
        candidate = p.base + " " + word + " " + i + p.ext;
    return candidate;
}

// Name of a link Make Link makes (the lexicon's Lien / Link, cahier R-4.8.5): "Report.pdf link", then "Report.pdf link 2".
// `pattern`: "%1 link" in the person's language, as Files names one. The function keeps its name (R-4.8.3).
function aliasName(name, existing, pattern) {
    const first = pattern.split("%1").join(name);
    let candidate = first;
    for (let i = 2; taken(existing, candidate) && i < 10000; i++)
        candidate = first + " " + i;
    return candidate;
}

// Name of the archive Compress makes ("Report.pdf.zip" for one item, `several`, "Archive.zip", for more, numbered when taken).
function archiveName(names, existing, several) {
    return uniqueName(names.length === 1 ? names[0] + ".zip" : several, existing);
}

// Clean Up By order: `meta` maps a name to {isDir, size, modified, created} (seconds). Kind: folders first, then by
// extension; size: largest first; dates: newest first; ties by name.
function orderBy(names, key, meta) {
    const byName = sortNames(names);
    const rank = new Map(byName.map((n, i) => [n, i]));
    const m = n => own(meta, n) || {};
    const cmp = {
        name: () => 0,
        kind: (a, b) => (m(b).isDir === true) - (m(a).isDir === true) || extension(a).localeCompare(extension(b)),
        size: (a, b) => (m(b).size || 0) - (m(a).size || 0),
        modified: (a, b) => (m(b).modified || 0) - (m(a).modified || 0),
        created: (a, b) => (m(b).created || 0) - (m(a).created || 0)
    }[key];
    if (!cmp)
        return byName;
    return byName.sort((a, b) => cmp(a, b) || rank.get(a) - rank.get(b));
}

// Clean Up: the icons in the order they are seen now (column-first from the top-right), packed into the first slots.
function visualOrder(lay) {
    return Object.keys(lay).sort((a, b) => lay[a].col - lay[b].col || lay[a].row - lay[b].row || (a < b ? -1 : a > b ? 1 : 0));
}

// Tab / Shift+Tab (GF-106): the icon after (before) `current` in visualOrder, wrapping around; the first (last) one when
// nothing is current. "" for an empty desktop.
function cycle(lay, current, backwards) {
    const order = visualOrder(lay);
    if (order.length === 0)
        return "";
    const at = order.indexOf(current);
    if (at < 0)
        return backwards ? order[order.length - 1] : order[0];
    return order[(at + (backwards ? order.length - 1 : 1)) % order.length];
}

// Slots for `ordered` names, one after the other in column-first order, skipping blocked slots (under a widget).
function arrange(ordered, cols, rows, blocked) {
    const out = {};
    const taken = Object.assign({}, blocked || {});
    for (const n of ordered) {
        const p = firstFree(taken, cols, rows);
        if (!p)
            break;
        put(out, n, p);
        taken[key(p.col, p.row)] = true;
    }
    return out;
}

// stat -c '%F|%s|%Y|%W|%n' lines -> {name: {isDir, size, modified, created}}. The name comes last, so a "|" in it is
// kept; created falls back to modified when the file system records no birth time (%W is 0).
function parseStat(text) {
    const out = {};
    for (const line of String(text).split("\n")) {
        const f = line.split("|");
        if (f.length < 5)
            continue;
        const name = baseName(f.slice(4).join("|"));
        if (name === "")
            continue;
        const modified = parseInt(f[2], 10) || 0;
        const created = parseInt(f[3], 10);
        put(out, name, {
            isDir: f[0] === "directory",
            size: parseInt(f[1], 10) || 0,
            modified: modified,
            created: created > 0 ? created : modified
        });
    }
    return out;
}

// ---- positions file -----------------------------------------------------------------------------

// {ok, positions} from the file text; anything that is not a version 1 file with valid slots gives
// {ok: false, positions: {}} (never throws).
function parse(text) {
    let doc;
    try {
        doc = JSON.parse(text);
    } catch (e) {
        return {ok: false, positions: {}};
    }
    if (doc === null || typeof doc !== "object" || doc.version !== VERSION || doc.positions === null || typeof doc.positions !== "object" || Array.isArray(doc.positions))
        return {ok: false, positions: {}};
    const positions = {};
    for (const n of Object.keys(doc.positions)) {
        const p = doc.positions[n];
        if (p !== null && typeof p === "object" && Number.isInteger(p.col) && Number.isInteger(p.row) && p.col >= 0 && p.row >= 0)
            put(positions, n, {col: p.col, row: p.row});
    }
    return {ok: true, positions: positions};
}

// Positions for files that still exist. The slots of the drives (keys that start with "/": volumeKey) stay, so that a stick comes
// back to its place; the last MAX_VOLUME_SLOTS of them.
const MAX_VOLUME_SLOTS = 32;
function prune(positions, names) {
    const out = {};
    for (const n of Object.keys(positions).filter(k => isVolume(k)).slice(-MAX_VOLUME_SLOTS))
        put(out, n, positions[n]);
    for (const n of names) {
        if (Object.prototype.hasOwnProperty.call(positions, n))
            put(out, n, positions[n]);
    }
    return out;
}

function serialize(positions) {
    const sorted = {};
    for (const n of Object.keys(positions).sort())
        put(sorted, n, {col: positions[n].col, row: positions[n].row});
    return JSON.stringify({version: VERSION, positions: sorted}, null, 2) + "\n";
}

// A rename keeps the position.
function renamed(positions, from, to) {
    const out = merged(positions, null);
    if (Object.prototype.hasOwnProperty.call(out, from)) {
        put(out, to, out[from]);
        delete out[from];
    }
    return out;
}

// ---- URI lists ----------------------------------------------------------------------------------

function percentEncodePath(path) {
    return path.split("/").map(s => encodeURIComponent(s).replace(/[!'()*]/g, c => "%" + c.charCodeAt(0).toString(16).toUpperCase())).join("/");
}

// Path part of a file: URL.
function uriPath(path) {
    return percentEncodePath(path);
}

// text/uri-list (CRLF separated) of absolute local paths.
function uriList(paths) {
    return paths.map(p => "file://" + percentEncodePath(p)).join("\r\n") + "\r\n";
}

// Absolute local paths from a text/uri-list body; comments, other schemes, relative and
// non-decodable entries are dropped (a file: URI with a remote host too).
function parseUriList(text) {
    const out = [];
    for (const line of String(text).split(/\r?\n/)) {
        const l = line.trim();
        if (l === "" || l.startsWith("#") || !/^file:\/\//i.test(l))
            continue;
        let rest = l.substring(7);
        if (!rest.startsWith("/")) {
            const slash = rest.indexOf("/");
            const host = slash < 0 ? rest : rest.substring(0, slash);
            if (host !== "localhost")
                continue;
            rest = slash < 0 ? "" : rest.substring(slash);
        }
        let path;
        try {
            path = decodeURIComponent(rest);
        } catch (e) {
            continue;
        }
        if (path.startsWith("/") && path.indexOf("\0") < 0)
            out.push(path);
    }
    return out;
}

// The same list under a name of our own, in the drags of Files and of the desktop (FilesApp::dragData).
const FILES_LIST = "application/x-grassfield-uri-list";

// The paths of a drag or a drop: our own format first. For text/uri-list Qt asks the documents portal, and gives the portal's key in
// place of the list when it answers late: the file was then let go without a word (A4-48).
function draggedPaths(event) {
    const own = event.formats !== undefined && Array.from(event.formats).indexOf(FILES_LIST) >= 0;
    return parseUriList(event.getDataAsString(own ? FILES_LIST : "text/uri-list"));
}

// The desktop's clipboard probe (DesktopFiles.qml) prints "cut=1" or "cut=0" on its first line, then the text/uri-list
// body; "image" or "text" alone for a clipboard that holds a picture or a text and no files (`content`: what Paste makes a file
// of); an output without such a line holds nothing to paste. `uriText` is the list exactly as
// the clipboard held it, what a later check compares before emptying the clipboard.
function parseClipboardProbe(text) {
    const s = String(text);
    const nl = s.indexOf("\n");
    const head = (nl < 0 ? s : s.substring(0, nl)).trim();
    if (head !== "cut=1" && head !== "cut=0")
        return {cut: false, paths: [], uriText: "", content: head === "image" || head === "text" ? head : ""};
    const body = nl < 0 ? "" : s.substring(nl + 1);
    return {cut: head === "cut=1", paths: parseUriList(body), uriText: body, content: ""};
}

// ---- drives ---------------------------------------------------------------------------------------

// A drive on the desktop is named in the layout, the selection and the positions by its mount point: a file's name never has a "/".
function isVolume(name) {
    return typeof name === "string" && name.startsWith("/") && !isGroup(name);
}

// ---- the files grouped by kind (Group by Kind, desktop.groupKinds) ---------------------------------

// A group's key in the layout: "/group/<kind>" (a drive's key is a path under /run/media, and no file name has a slash).
const GROUP = "/group/";

function groupKey(kind) {
    return GROUP + kind;
}

function isGroup(name) {
    return typeof name === "string" && name.startsWith(GROUP);
}

// A file or a folder of the desktop, and nothing else of its layout.
function isFile(name) {
    return typeof name === "string" && name !== "" && !name.startsWith("/");
}

// The kinds, in the order of their groups on the desktop, with the theme's icon of each (freedesktop's generic names). The words and
// the rules are those of Files (View > Group By > Kind: FileLogic::kindCategoryOf, compared by tests/unit/tst_desktopicons.qml).
const KINDS = ["pdf", "document", "spreadsheet", "presentation", "image", "movie", "music", "application", "archive", "other"];
const KIND_ICONS = {pdf: "application-pdf", document: "x-office-document", spreadsheet: "x-office-spreadsheet", presentation: "x-office-presentation",
    image: "image-x-generic", movie: "video-x-generic", music: "audio-x-generic", application: "application-x-executable",
    archive: "package-x-generic", other: "text-x-generic"};
const KIND_RULES = [
    ["pdf", ["application/pdf"], []],
    ["presentation", ["application/vnd.oasis.opendocument.presentation", "application/vnd.ms-powerpoint", "application/x-iwork-keynote-sffkey"],
        ["application/vnd.openxmlformats-officedocument.presentationml."]],
    ["spreadsheet", ["application/vnd.oasis.opendocument.spreadsheet", "application/vnd.ms-excel", "text/csv", "text/tab-separated-values"],
        ["application/vnd.openxmlformats-officedocument.spreadsheetml."]],
    ["image", [], ["image/"]],
    ["movie", [], ["video/"]],
    ["music", [], ["audio/"]],
    ["application", ["application/x-desktop", "application/x-executable", "application/vnd.appimage", "application/x-pie-executable"], []],
    ["archive", ["application/zip", "application/x-tar", "application/gzip", "application/x-7z-compressed", "application/x-xz", "application/x-bzip2",
        "application/zstd", "application/vnd.rar", "application/x-rar", "application/x-compressed-tar", "application/x-cd-image"], []],
    ["document", ["application/rtf", "application/msword", "application/vnd.oasis.opendocument.text", "application/epub+zip", "text/plain"],
        ["application/vnd.openxmlformats-officedocument.wordprocessingml.", "text/"]]
];

// The kind of a file from its MIME types, its own first, then those it is a kind of.
function kindOf(mimeTypes) {
    for (const type of mimeTypes || []) {
        for (const [kind, exact, prefixes] of KIND_RULES) {
            if (exact.indexOf(type) >= 0 || prefixes.some(p => type.startsWith(p)))
                return kind;
        }
    }
    return "other";
}

// The items of a grouped desktop from its names in their order (`ordered`): the folders, then one item for each kind, in the order of
// KINDS: its group when it has several files, the file itself when it is alone (a group of one would only hide a name). `kind(name)`:
// kindOf's answer; `isDir(name)`. Returns {items: [name or group key], groups: {group key: [names]}}.
function groupItems(ordered, kind, isDir) {
    const items = [];
    const by = {};
    for (const n of ordered) {
        if (isDir(n)) {
            items.push(n);
            continue;
        }
        const k = kind(n);
        (by[k] = by[k] || []).push(n);
    }
    const groups = {};
    for (const k of KINDS) {
        const names = by[k] || [];
        if (names.length > 1) {
            items.push(groupKey(k));
            groups[groupKey(k)] = names;
        } else if (names.length === 1) {
            items.push(names[0]);
        }
    }
    return {items: items, groups: groups};
}

// The layout of a grouped desktop: the items one after the other, the files of the open group (`open`, its key, "" for none) right
// after its own tile. A group with more files than there is room for shows the first ones, then a tile that says how many are not
// shown, so that opening one group never hides the others. Returns layoutAll's {lay, more}, and `run`: the slots of the open group, its
// tile first, for the plate behind it.
function layoutGrouped(items, groups, open, cols, rows, blocked) {
    const count = n => isGroup(n) ? groups[n].length : 1;
    const free = Object.keys(arrange(Array.from({length: cols * rows}, (_, i) => "s" + i), cols, rows, blocked)).length;
    if (items.length > free) {
        // Not even the closed groups have room: the last slot says so, as on a desktop that is not grouped.
        const lay = arrange(items.slice(0, Math.max(0, free - 1)), cols, rows, blocked);
        const at = arrange(items.slice(0, Math.max(0, free - 1)).concat([MORE]), cols, rows, blocked)[MORE];
        const left = items.slice(Math.max(0, free - 1)).reduce((sum, n) => sum + count(n), 0);
        return {lay: lay, more: at ? {col: at.col, row: at.row, count: left} : null, run: []};
    }
    const inside = own(groups, open) || [];
    const room = free - items.length;
    const all = inside.length <= room;
    const shown = all ? inside : inside.slice(0, Math.max(0, room - 1));
    const list = [];
    for (const n of items) {
        list.push(n);
        if (n === open)
            list.push(...shown, ...(all || room < 1 ? [] : [MORE]));
    }
    const lay = arrange(list, cols, rows, blocked);
    const at = lay[MORE];
    const run = inside.length === 0 ? [] : [open].concat(shown, at ? [MORE] : []).map(n => lay[n]);
    delete lay[MORE];
    return {lay: lay, more: at ? {col: at.col, row: at.row, count: inside.length - shown.length} : null, run: run};
}

// The key of the "N more" tile in a layout.
const MORE = "/";

// The columns of slots of a run, unbroken from top to bottom: [{col, row, rows}] (a widget in the way starts another one).
function runColumns(run) {
    const out = [];
    for (const s of run) {
        const last = out[out.length - 1];
        if (last && last.col === s.col && last.row + last.rows === s.row)
            last.rows++;
        else
            out.push({col: s.col, row: s.row, rows: 1});
    }
    return out;
}

// The removable drives in use, from `findmnt --poll -P -o ACTION,TARGET,SOURCE,LABEL` lines or a first `findmnt -P -o
// TARGET,SOURCE,LABEL` list: the mounts right under /run/media/<user>/ (udisks' own folder), [{key, path, label, device}] in the order
// they came. `line` applied to `list`; a new list, or the same one when the line changes nothing.
function withMount(list, line, user, nameOf) {
    const field = k => {
        const m = new RegExp("(?:^|\\s)" + k + '="((?:[^"\\\\]|\\\\.)*)"').exec(line);
        return m ? unescapeMount(m[1]) : "";
    };
    const path = field("TARGET");
    const base = "/run/media/" + user + "/";
    if (user === "" || !path.startsWith(base) || path.length === base.length || path.slice(base.length).indexOf("/") >= 0)
        return list;
    const gone = field("ACTION") === "umount";
    const rest = list.filter(v => v.key !== path);
    if (gone)
        return rest.length === list.length ? list : rest;
    // A stick nobody named is called by its size, as in Files; its folder has only its number.
    const size = Number(field("SIZE"));
    const label = field("LABEL") || (nameOf && size > 0 ? nameOf(size) : "") || baseName(path);
    const made = {key: path, path: path, label: label, device: field("SOURCE")};
    const old = list.find(v => v.key === path);
    if (old)
        return old.label === made.label && old.device === made.device ? list : list.map(v => v.key === path ? made : v);
    return list.concat([made]);
}

// findmnt -P writes a byte it does not print as \xNN.
function unescapeMount(text) {
    let out = "";
    try {
        out = decodeURIComponent(text.replace(/%/g, "%25").replace(/\\x([0-9a-fA-F]{2})/g, "%$1"));
    } catch (e) {
        out = text;
    }
    return out;
}

function baseName(path) {
    const p = path.replace(/\/+$/, "");
    return p.substring(p.lastIndexOf("/") + 1);
}

function dirName(path) {
    const p = path.replace(/\/+$/, "");
    const i = p.lastIndexOf("/");
    return i <= 0 ? "/" : p.substring(0, i);
}

// ---- icons --------------------------------------------------------------------------------------

const IMAGE_EXT = ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif"];

const ICON_BY_EXT = {
    pdf: "application-pdf",
    txt: "text-x-generic", md: "text-x-generic", log: "text-x-generic", json: "text-x-generic",
    zip: "package-x-generic", tar: "package-x-generic", gz: "package-x-generic", xz: "package-x-generic", "7z": "package-x-generic", rar: "package-x-generic",
    mp3: "audio-x-generic", flac: "audio-x-generic", ogg: "audio-x-generic", wav: "audio-x-generic", m4a: "audio-x-generic",
    mp4: "video-x-generic", mkv: "video-x-generic", webm: "video-x-generic", mov: "video-x-generic",
    doc: "x-office-document", docx: "x-office-document", odt: "x-office-document",
    xls: "x-office-spreadsheet", xlsx: "x-office-spreadsheet", ods: "x-office-spreadsheet",
    ppt: "x-office-presentation", pptx: "x-office-presentation", odp: "x-office-presentation",
    sh: "text-x-script", py: "text-x-script", js: "text-x-script", lua: "text-x-script", qml: "text-x-script",
    html: "text-html", htm: "text-html",
    iso: "media-optical", appimage: "application-x-executable"
};

function extension(name) {
    const i = name.lastIndexOf(".");
    return i > 0 ? name.substring(i + 1).toLowerCase() : "";
}

function isImage(name) {
    return IMAGE_EXT.indexOf(extension(name)) >= 0;
}

// A file opened from the desktop often goes to a window that is open already (a tab of a text editor, a document app): no window
// opens, so nothing gives that window the keyboard. The one whose title names the file is followed for a moment (DesktopFiles).
const FOLLOW_STEP_MS = 250;
const FOLLOW_STEPS = 48; // 12 s: a slow app's start included

// The index in `titles` of the window that shows the file `name`, or -1. The whole name with its extension, as apps write it
// ("Notes.txt (~/Desktop) - Text Editor", "Budget.ods — Calc"); a name without an extension is too vague to match a title.
function titleIndexFor(titles, name) {
    if (typeof name !== "string" || extension(name) === "" || isLauncher(name))
        return -1;
    return titles.findIndex(t => typeof t === "string" && t.normalize("NFC").indexOf(name.normalize("NFC")) >= 0);
}

// What one step of the following does. `state`: {name, steps, lost, found}; `holding`: the desktop still has the keyboard; `at`: titleIndexFor.
// "wait"; "letGo": the window is there, the desktop lets the keyboard go; "show": it did, the window gets it; "stop": the person or a new
// window took the keyboard, or nothing came. Two steps without the keyboard: the menu that opened the file gives it back in between.
function followStep(state, holding, at) {
    const next = Object.assign({}, state, {steps: state.steps + 1, lost: holding ? 0 : state.lost + 1});
    if (state.found)
        return {state: next, action: at >= 0 ? "show" : "stop"};
    if (next.lost >= 2 || next.steps > FOLLOW_STEPS)
        return {state: next, action: "stop"};
    if (holding && at >= 0)
        return {state: Object.assign(next, {found: true}), action: "letGo"};
    return {state: next, action: "wait"};
}

function isLauncher(name) {
    return extension(name) === "desktop";
}

// Theme icon name for a file; the caller falls back to "text-x-generic" (`unknown`) when the theme lacks it.
function iconName(name, isDir) {
    if (isDir)
        return "folder";
    const ext = extension(name);
    if (isImage(name))
        return "image-x-generic";
    return Object.prototype.hasOwnProperty.call(ICON_BY_EXT, ext) ? ICON_BY_EXT[ext] : "text-x-generic";
}

// The names a localized key of a .desktop file is looked up by, the best first, for the locale `name` ("fr_CA"): "fr_CA", "fr".
function localeKeys(name) {
    const full = String(name || "").replace(/[.@].*$/, "");
    const lang = full.split("_")[0];
    return full === "" || lang === "C" ? [] : full === lang ? [lang] : [full, lang];
}

// A value of a .desktop file with its escapes read (\s \n \t \r \\), as GLib's key files do; any other one stays as it is written.
function launcherValue(raw) {
    return raw.replace(/\\([sntr\\])/g, (m, c) => ({s: " ", n: "\n", t: "\t", r: "\r"})[c] ?? "\\");
}

// The words of a command line, quoted as in a shell, which is how GLib cuts an Exec: '…' as written, "…" where a backslash protects
// " ` $ \, a backslash before any other character. null for a quote that is not closed.
function commandWords(line) {
    const words = [];
    let word = null;
    for (let i = 0; i < line.length; i++) {
        const c = line[i];
        if (/\s/.test(c)) {
            if (word !== null)
                words.push(word);
            word = null;
        } else if (c === "'") {
            const end = line.indexOf("'", i + 1);
            if (end < 0)
                return null;
            word = (word ?? "") + line.slice(i + 1, end);
            i = end;
        } else if (c === "\"") {
            word = word ?? "";
            for (i++; line[i] !== "\""; i++) {
                if (i >= line.length)
                    return null;
                if (line[i] === "\\" && i + 1 < line.length && "\"`$\\".indexOf(line[i + 1]) >= 0)
                    i++;
                word += line[i];
            }
        } else if (c === "\\") {
            if (++i >= line.length)
                return null;
            word = (word ?? "") + line[i];
        } else {
            word = (word ?? "") + c;
        }
    }
    return word === null ? words : words.concat([word]);
}

// What a .desktop file says, its [Desktop Entry] group alone, for the desktop: `name` (in the language of `at.locale` when the file has
// one), `icon` and `exec` as text, and what opening it starts: `command` (the words of Exec with its field codes filled in: %c the name,
// %k this file, `at.path`, %i the icon, and nothing for the files it is not given), `folder` (Path; "" for none) and `terminal`. This is
// the one reading of the file: the question shows `command` and the same words are started, so nothing else can be.
// `command` is empty for a file that starts nothing: another Type, a command that cannot be cut into words, one too long to be shown
// whole, a first word that the session would read as something else than a program (uwsm: another .desktop file; an option), and a file
// that says something twice (a key, the group), which no two programs would read alike.
const LAUNCHER_SHOWN_MAX = 500;
// The icon of a launcher nobody vouches for: a program, whatever it says it is.
const PROGRAM_ICON = "application-x-executable";

function parseLauncher(text, at) {
    const where = Object.assign({locale: "", path: "", home: "/"}, at || {});
    const values = new Map();
    let groups = 0;
    let inEntry = false;
    let sound = true;
    for (const line of String(text).split(/\r?\n/)) {
        const l = line.trim();
        if (l === "" || l.startsWith("#"))
            continue;
        if (l.startsWith("[")) {
            inEntry = l === "[Desktop Entry]";
            if (inEntry && ++groups > 1)
                sound = false;
            continue;
        }
        if (!inEntry)
            continue;
        const equals = l.indexOf("=");
        const key = l.slice(0, Math.max(0, equals)).trim();
        if (key === "" || values.has(key))
            sound = false;
        if (key !== "" && !values.has(key))
            values.set(key, launcherValue(l.slice(equals + 1).trim()));
    }
    const value = key => values.get(key) ?? "";
    const localized = localeKeys(where.locale).map(k => value("Name[" + k + "]")).find(n => n !== "");
    const out = {name: localized ?? value("Name"), icon: value("Icon"), exec: value("Exec"), command: [],
        folder: value("Path").startsWith("/") ? value("Path") : "", terminal: value("Terminal") === "true"};
    if (!sound || value("Type") !== "Application" || value("Hidden") === "true")
        return out;
    const words = commandWords(out.exec) ?? [];
    const command = [];
    for (const word of words) {
        if (word === "%i" && out.icon !== "")
            command.push("--icon", out.icon);
        else if (!/^%[a-zA-Z]$/.test(word) || word === "%c" || word === "%k")
            command.push(word.replace(/%(.)/g, (m, c) => ({"%": "%", c: out.name, k: where.path})[c] ?? ""));
    }
    let program = command[0] ?? "";
    if (program.indexOf("/") > 0)
        program = cleanPath((out.folder || where.home) + "/" + program);
    if (program === "" || program.startsWith("-") || program.endsWith(".desktop") || program.indexOf(".desktop:") >= 0)
        return out;
    command[0] = program;
    if (commandText(command).length <= LAUNCHER_SHOWN_MAX)
        out.command = command;
    return out;
}

// A command as the question shows it: every word, in quotes when it holds anything but plain letters, so that where one ends is seen; the
// characters that could move or hide the others are written out (`display`: DisplayName.text), and a word with right-to-left letters
// keeps its place in the line (FIRST STRONG ISOLATE … POP DIRECTIONAL ISOLATE).
function commandText(command, display) {
    return command.map(word => {
        const shown = display ? display(word) : word;
        const quoted = /^[\w@%+=:,.\/~-]+$/.test(shown) ? shown : "\"" + shown.replace(/(["\\])/g, "\\$1") + "\"";
        return /[\u0590-\u08ff\ufb1d-\ufdff\ufe70-\ufefc\ud802\ud803\ud83a\ud83b]/.test(quoted) ? String.fromCharCode(0x2068) + quoted + String.fromCharCode(0x2069) : quoted;
    }).join(" ");
}

// What the person allows when they say yes: all that a launcher shows and starts. A launcher that changed in any of it is another one.
function launcherKey(launcher) {
    return JSON.stringify([launcher.name, launcher.icon, launcher.command, launcher.folder, launcher.terminal]);
}

// What opening a launcher of the desktop does: "app" when it runs what an installed app runs (`installed`: that app's own Exec, found by
// the launcher's file name; "" for none): the app itself is started; "start" when the person allowed it before (`allowed`: the keys of
// those they did), "ask" for any other that starts a program, "text" for one that starts none (parseLauncher).
function launcherVerdict(launcher, installed, allowed) {
    const plain = s => String(s || "").replace(/\s+/g, " ").trim();
    if (launcher.command.length === 0)
        return "text";
    if (plain(installed) !== "" && plain(installed) === plain(launcher.exec))
        return "app";
    return (allowed || []).indexOf(launcherKey(launcher)) >= 0 ? "start" : "ask";
}

// Whether the desktop may show its icons: the surface is sized, the settings file was read (the Dock edge and size move the
// grid), the widgets file was read (widgets block slots), the positions file was read and the folder's first complete listing
// is in. Before that nothing is exposed (not a default layout, not an empty or partial folder), so no icon appears and then
// moves or goes. `in` is {width, height, settings, widgets, positions, listed,
// kinds}: `kinds` is false while the files are to be grouped by kind and their types cannot be told yet.
function settledOn(inputs) {
    if (!inputs)
        return false;
    return inputs.width > 0 && inputs.height > 0 && inputs.settings === true && inputs.widgets === true && inputs.positions === true && inputs.listed === true
        && inputs.kinds !== false;
}

// Desktop folder: the configured override, else the XDG desktop dir, else ~/Desktop. An XDG answer
// that is empty, "/" or the home directory itself (no desktop folder configured) falls back too.
function desktopDir(override, xdgAnswer, home) {
    const h = cleanPath(home);
    if (override)
        return cleanPath(override);
    const x = cleanPath(String(xdgAnswer || "").trim());
    if (x !== "" && x !== "/" && x !== h && x.startsWith("/"))
        return x;
    return cleanPath(h + "/Desktop");
}

// The lexical clean form of an absolute path, as the folder model spells its rows: single slashes, no "." and no trailing
// slash, ".." resolved (never above the root). A relative or empty path is returned with its slashes collapsed only
// ("" stays ""); the caller refuses it.
function cleanPath(path) {
    const p = String(path || "");
    if (p === "")
        return "";
    const abs = p.startsWith("/");
    const out = [];
    for (const part of p.split("/")) {
        if (part === "" || part === ".")
            continue;
        if (part === "..") {
            if (out.length > 0 && out[out.length - 1] !== "..")
                out.pop();
            else if (!abs)
                out.push(part);
            continue;
        }
        out.push(part);
    }
    return (abs ? "/" : "") + out.join("/");
}
