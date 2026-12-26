.pragma library

// The apps of last time, reopened at login (Settings > General > Login Items, session.reopenApps, off by default; ADR-0095). Pure
// functions, unit-tested; ReopenApps.qml keeps the file and starts the apps. The file holds desktop entry ids and the session they were
// open in, nothing else: no title, no document, no address.

const MAX_APPS = 24;
const ID = /^[A-Za-z0-9][A-Za-z0-9._@+-]{0,199}$/;

function cleanIds(list) {
    const out = [];
    for (const id of Array.isArray(list) ? list : []) {
        if (typeof id === "string" && ID.test(id) && out.indexOf(id) < 0 && out.length < MAX_APPS)
            out.push(id);
    }
    return out;
}

function serialize(session, ids) {
    return JSON.stringify({v: 1, session: String(session), apps: cleanIds(ids)}) + "\n";
}

// What to start in `session`: the apps of the file when another session wrote it ([] for the same one: the shell only restarted), []
// for anything that is not such a file.
function toReopen(text, session) {
    let j;
    try {
        j = JSON.parse(String(text));
    } catch (e) {
        return [];
    }
    if (j === null || typeof j !== "object" || j.v !== 1 || typeof j.session !== "string" || j.session === "" || String(session) === "" || j.session === String(session))
        return [];
    return cleanIds(j.apps);
}
