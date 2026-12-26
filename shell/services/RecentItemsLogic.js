.pragma library

// Recent Items of the Grassfield menu: pure logic, unit-tested in
// tests/unit/tst_recentitems.qml. State: {apps: [{id, at}], clearedAt}: the applications the shell launched, newest
// first, with the time of their last launch (ms), and when the menu was last cleared (ms, 0: never).

// The state after `id` was launched at `at`: moved to the front, the list cut to `keep`. Invalid ids leave it as it is.
function withLaunch(state, id, at, keep) {
    const s = normalize(state);
    if (typeof id !== "string" || id === "" || id.length > 255)
        return s;
    const apps = [{id: id, at: at}].concat(s.apps.filter(a => a.id !== id)).slice(0, keep);
    return {apps: apps, clearedAt: s.clearedAt};
}

// The state after Clear Menu at `at`: no applications, and documents used before `at` are hidden.
function cleared(state, at) {
    return {apps: [], clearedAt: at};
}

// A state read from disk (untrusted JSON): unknown or invalid parts dropped.
function normalize(state) {
    const s = state && typeof state === "object" ? state : {};
    const apps = Array.isArray(s.apps) ? s.apps.filter(a => a && typeof a.id === "string" && a.id !== "" && a.id.length <= 255 && Number.isFinite(a.at)) : [];
    const clearedAt = Number.isFinite(s.clearedAt) && s.clearedAt > 0 ? s.clearedAt : 0;
    return {apps: apps, clearedAt: clearedAt};
}

// At most `max` applications that still resolve (`lookup(id)` -> a desktop entry or null): [{id, name}].
function applications(state, max, lookup) {
    const out = [];
    for (const a of normalize(state).apps) {
        const entry = lookup(a.id);
        if (!entry)
            continue;
        out.push({id: a.id, name: entry.name ? String(entry.name) : a.id});
        if (out.length >= max)
            break;
    }
    return out;
}

// At most `max` documents ([{path, modified}], newest first, from the recently-used list) used after the menu was cleared.
function documents(list, state, max) {
    const clearedAt = normalize(state).clearedAt;
    return (Array.isArray(list) ? list : []).filter(d => d && typeof d.path === "string" && d.path !== "" && d.modified > clearedAt).slice(0, max);
}

// Recent documents of one application (listed in the app's Dock menu): the documents, newest
// first, that registered `app` ({name, cmd}: the desktop entry's name and the program of its Exec line, both compared
// without case) when they were used, after the menu was last cleared, at most `max`. A document that no application
// registered is never listed.
function documentsForApp(list, app, state, max) {
    if (!app || (!app.name && !app.cmd))
        return [];
    const name = String(app.name || "").toLowerCase();
    const cmd = String(app.cmd || "").replace(/^.*\//, "").toLowerCase();
    return documents(list, state, Infinity).filter(d => Array.isArray(d.apps) && d.apps.some(a => a && ((cmd !== "" && String(a.cmd || "").toLowerCase() === cmd) || (name !== "" && String(a.name || "").toLowerCase() === name)))).slice(0, max);
}

// The submenu rows: a header and the items of each section that has some, then Clear Menu; with nothing opened yet, one greyed row
// that says so (A4-03: two headings with nothing under them told nobody anything). `t` holds the translated texts.
// The two headers are section titles (MenuHeader), not greyed rows (ADR-0039 step 25, the menu grammar of step 8).
function menu(apps, docs, t) {
    if (apps.length + docs.length === 0)
        return [{id: "recentNone", text: t.none, enabled: false}];
    const rows = [];
    if (apps.length > 0)
        rows.push({id: "recentHeader", text: t.applications, header: true}, ...apps.map(a => ({id: "recentApp", appId: a.id, text: a.name})), {separator: true});
    if (docs.length > 0)
        rows.push({id: "recentHeader", text: t.documents, header: true}, ...docs.map(d => ({id: "recentDocument", path: d.path, text: baseName(d.path)})), {separator: true});
    rows.push({id: "recentClear", text: t.clear, enabled: true});
    return rows;
}

function baseName(path) {
    const parts = String(path).split("/");
    return parts[parts.length - 1] !== "" ? parts[parts.length - 1] : String(path);
}
