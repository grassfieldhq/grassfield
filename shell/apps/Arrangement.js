.pragma library

// The person's own arrangement of the Apps panel (docs/specs/apps.md A13): apps and folders they placed first, in their order, then every
// other app and folder by name. Pure, tested by tests/unit/tst_appsarrangement.qml; AppsController.qml keeps it in
// ~/.local/state/grassfield/apps-arrangement.json: {"v": 1, "view": "grid" | "list", "placed": [key...], "folders": [{"id", "name",
// "apps": [app id...]}]}. A key is an app's id or a folder's ("folder:3"). Every function returns a new state; an app that is not
// installed (now) keeps its place in the file, so it is back where it was when it is installed again.

const VIEWS = ["grid", "list"];
const FOLDER = /^folder:[1-9][0-9]{0,5}$/;
const MAX_ITEMS = 2000;
const MAX_FOLDERS = 200;
const NAME_MAX = 60;

function empty() {
    return {view: "grid", placed: [], folders: []};
}

function isFolder(key) {
    return FOLDER.test(String(key));
}

function _ids(list) {
    const out = [];
    for (const id of Array.isArray(list) ? list : []) {
        if (typeof id === "string" && id !== "" && id.length <= 255 && !/[\u0000-\u001f]/.test(id) && out.indexOf(id) < 0 && out.length < MAX_ITEMS)
            out.push(id);
    }
    return out;
}

// A folder's name as it is kept: one line, no longer than NAME_MAX.
function cleanName(text) {
    return String(text === undefined || text === null ? "" : text).replace(/[\u0000-\u001f\u007f\u2028\u2029]+/g, " ").trim().slice(0, NAME_MAX);
}

// The file's text as a state; what is malformed is left out, never guessed. An app is in one folder at most, and never also placed.
function parse(text) {
    let data;
    try {
        data = JSON.parse(String(text));
    } catch (e) {
        return empty();
    }
    if (!data || typeof data !== "object" || data.v !== 1)
        return empty();
    const folders = [];
    const inside = new Set();
    for (const f of Array.isArray(data.folders) ? data.folders : []) {
        if (!f || !isFolder(f.id) || folders.some(g => g.id === f.id) || folders.length >= MAX_FOLDERS)
            continue;
        const apps = _ids(f.apps).filter(id => !isFolder(id) && !inside.has(id));
        if (apps.length === 0)
            continue;
        for (const id of apps)
            inside.add(id);
        folders.push({id: f.id, name: cleanName(f.name), apps: apps});
    }
    return {
        view: VIEWS.indexOf(data.view) >= 0 ? data.view : "grid",
        placed: _ids(data.placed).filter(key => isFolder(key) ? folders.some(f => f.id === key) : !inside.has(key)),
        folders: folders
    };
}

function serialize(state) {
    return JSON.stringify({v: 1, view: state.view, placed: state.placed, folders: state.folders});
}

function folder(state, id) {
    return state.folders.find(f => f.id === id) || null;
}

// The folder an app is in, or null.
function folderOf(state, appId) {
    return state.folders.find(f => f.apps.indexOf(appId) >= 0) || null;
}

// The keys of the panel's first level, in order: the placed ones, then the rest by name. `apps`: the installed apps' ids by name;
// `before(a, b)`: whether key a comes before key b by name (folders among the apps). A folder shows while one of its apps is installed.
function topLevel(state, apps, before) {
    const installed = new Set(apps);
    const inside = new Set();
    for (const f of state.folders) {
        for (const id of f.apps)
            inside.add(id);
    }
    const shown = key => isFolder(key) ? (folder(state, key) || {apps: []}).apps.some(id => installed.has(id)) : installed.has(key) && !inside.has(key);
    const placed = state.placed.filter(shown);
    const known = new Set(placed);
    const rest = apps.filter(id => shown(id) && !known.has(id));
    for (const f of state.folders) {
        if (known.has(f.id) || !shown(f.id))
            continue;
        const at = rest.findIndex(key => before(f.id, key));
        rest.splice(at < 0 ? rest.length : at, 0, f.id);
    }
    return placed.concat(rest);
}

// The installed apps of a folder, in its order.
function folderApps(state, id, apps) {
    const installed = new Set(apps);
    const f = folder(state, id);
    return f ? f.apps.filter(app => installed.has(app)) : [];
}

function _copy(state) {
    return {view: state.view, placed: state.placed.slice(), folders: state.folders.map(f => ({id: f.id, name: f.name, apps: f.apps.slice()}))};
}

// Folders left without an app go; a placed key that no longer names anything too.
function _tidy(state) {
    state.folders = state.folders.filter(f => f.apps.length > 0);
    state.placed = state.placed.filter(key => !isFolder(key) || state.folders.some(f => f.id === key));
    return state;
}

function withView(state, view) {
    const next = _copy(state);
    if (VIEWS.indexOf(view) >= 0)
        next.view = view;
    return next;
}

// `key` goes to place `to` among `shown` (the keys of the level as it is seen): what stands before it is placed as it stood, so the
// person finds exactly the order they made. In a folder (`folderId`) the folder's own list changes.
function move(state, shown, key, to, folderId) {
    const from = shown.indexOf(key);
    if (from < 0)
        return state;
    const order = shown.slice();
    order.splice(from, 1);
    const at = Math.max(0, Math.min(order.length, to));
    if (at === from)
        return state;
    order.splice(at, 0, key);
    const next = _copy(state);
    if (folderId) {
        const f = folder(next, folderId);
        if (!f)
            return state;
        // The apps that are not installed stay in the folder, after the others.
        f.apps = order.concat(f.apps.filter(id => order.indexOf(id) < 0));
        return next;
    }
    const placedShown = state.placed.filter(k => shown.indexOf(k) >= 0).length;
    // Moved among the placed ones, or down past them: everything up to the last of the two is placed.
    const until = Math.max(at + 1, from < placedShown ? placedShown : placedShown + 1);
    const head = order.slice(0, Math.min(order.length, until));
    next.placed = head.concat(state.placed.filter(k => head.indexOf(k) < 0 && shown.indexOf(k) < 0));
    return next;
}

function byName(state) {
    const next = _copy(state);
    next.placed = [];
    return next;
}

function _take(state, appId) {
    state.placed = state.placed.filter(k => k !== appId);
    for (const f of state.folders)
        f.apps = f.apps.filter(id => id !== appId);
}

// A new folder with these apps, in the place of the first one, where the person made it: {state, id}, or null when it cannot be made.
// `shown`: the first level as it is seen.
function newFolder(state, shown, name, apps) {
    const ids = _ids(apps).filter(id => !isFolder(id));
    if (ids.length === 0 || state.folders.length >= MAX_FOLDERS)
        return null;
    const next = _copy(state);
    const number = next.folders.reduce((n, f) => Math.max(n, Number(f.id.slice(7))), 0) + 1;
    const id = "folder:" + number;
    const first = shown.indexOf(ids[0]);
    for (const app of ids)
        _take(next, app);
    next.folders.push({id: id, name: cleanName(name), apps: ids});
    if (first >= 0) {
        // What stands before it is placed as it stood; an app that is not shown (in another folder) has no place to give.
        const before = shown.slice(0, first).filter(key => ids.indexOf(key) < 0);
        next.placed = before.concat([id], next.placed.filter(key => before.indexOf(key) < 0));
    }
    return {state: _tidy(next), id: id};
}

function addToFolder(state, id, appId) {
    if (!folder(state, id) || isFolder(appId))
        return state;
    const next = _copy(state);
    _take(next, appId);
    folder(next, id).apps.push(appId);
    return _tidy(next);
}

// Out of its folder: back among the apps by name.
function takeOut(state, appId) {
    if (!folderOf(state, appId))
        return state;
    const next = _copy(state);
    _take(next, appId);
    return _tidy(next);
}

function rename(state, id, name) {
    const clean = cleanName(name);
    if (!folder(state, id) || clean === "")
        return state;
    const next = _copy(state);
    folder(next, id).name = clean;
    return next;
}

// The folder goes, its apps come back by name. Nothing is uninstalled.
function removeFolder(state, id) {
    const next = _copy(state);
    next.folders = next.folders.filter(f => f.id !== id);
    return _tidy(next);
}

// Where a drag at (x, y) of the grid's content would drop, for `n` items `cols` to a row in cells cellW x cellH: {index, onto}: over the
// middle of a cell (`onto`: that app or folder takes it), else between two cells (`index`: the place in the order).
function dropAt(x, y, n, cols, cellW, cellH, list) {
    const row = Math.max(0, Math.floor(y / cellH));
    const col = list ? 0 : Math.max(0, Math.min(cols - 1, Math.floor(x / cellW)));
    const i = row * cols + col;
    if (i >= n)
        return {index: n, onto: -1};
    const part = list ? (y - row * cellH) / cellH : (x - col * cellW) / cellW;
    if (part > 0.25 && part < 0.75)
        return {index: i, onto: i};
    return {index: part >= 0.75 ? i + 1 : i, onto: -1};
}
