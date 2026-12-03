.pragma library

// Named desktops (cahier des charges § 6.4 and R-4.8.5; ADR-0070). Pure: tests/unit/tst_desktopnames.qml.
//
// A desktop is a Hyprland workspace of id > 0. The names the person gives live in grassfield.json, `desktops.names`: a list of
// {id, name} in id order (fromStored, toStored; not an object keyed by the id, whose numeric keys would make the whole file one
// the settings refuse to rewrite, JsonSafety.js). In memory they are a map from the id (decimal text) to the name. A desktop
// without a name of its own reads "Desktop N" by its position on its display; a Split View desktop is named after its apps and is
// not renamable. A name follows its desktop (its id), not a position, and goes with it (Desktops.qml drops it when Hyprland
// removes the desktop or makes a new one of that id).

// The most names kept (the lowest ids): a bound on the file, far above the desktops a person keeps.
const MAX_NAMES = 64;

// Control characters (C0, DEL, C1) and the bidirectional formatting characters: never part of a name (one line, read the way it
// is drawn).
const UNWANTED = /[\u0000-\u0008\u000e-\u001f\u007f-\u009f\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]/g;
// White space of any kind (JavaScript's \s: line and paragraph separators included): one space in a name.
const SPACES = /\s+/g;

// A desktop's name as it is kept: one line of plain text, every run of white space one space, trimmed, without control or
// bidirectional formatting characters, at most `max` characters (code points, never half a surrogate pair). "" for nothing.
function clean(text, max) {
    if (typeof text !== "string")
        return "";
    const line = text.replace(UNWANTED, "").replace(SPACES, " ").trim();
    // The string iterator gives code points; Qt's Array.from(string) gives UTF-16 units, and would cut a pair.
    const points = [...line];
    const limit = max > 0 ? Math.floor(max) : points.length;
    return points.length > limit ? points.slice(0, limit).join("").trim() : line;
}

// True for a key that names a desktop: a positive workspace id written in decimal, without a sign or leading zeros.
function isDesktopKey(key) {
    return typeof key === "string" && /^[1-9][0-9]{0,9}$/.test(key) && Number(key) <= 2147483647;
}

// The stored names read back: an object with only desktop keys (isDesktopKey) whose names are clean and not empty, at most
// MAX_NAMES of them (the lowest ids). Anything else (not an object, an array, a bad key or name) reads as no name. A new object,
// keys in id order.
function sanitized(stored, max) {
    const out = {};
    if (stored === null || typeof stored !== "object" || Array.isArray(stored))
        return out;
    const ids = Object.keys(stored).filter(isDesktopKey).map(Number).sort((a, b) => a - b);
    let kept = 0;
    for (const id of ids) {
        if (kept >= MAX_NAMES)
            break;
        const name = clean(stored[String(id)], max);
        if (name === "")
            continue;
        out[String(id)] = name;
        kept++;
    }
    return out;
}

// The name of desktop `id` in `names`, "" when it has none.
function nameOf(names, id) {
    const key = String(id);
    return names && isDesktopKey(key) && typeof names[key] === "string" ? names[key] : "";
}

// The stored list (`desktops.names`: [{id, name}]) as the map the shell uses: only entries whose id is a desktop's (an integer of
// 1 or more) and whose name is clean and not empty, the first entry of an id winning, at most MAX_NAMES (the lowest ids).
// Anything else (not a list, a bad entry) reads as no name.
function fromStored(list, max) {
    const map = {};
    if (!Array.isArray(list))
        return map;
    for (const entry of list) {
        if (entry === null || typeof entry !== "object" || Array.isArray(entry))
            continue;
        const id = entry.id;
        if (typeof id !== "number" || !Number.isInteger(id) || !isDesktopKey(String(id)) || map[String(id)] !== undefined)
            continue;
        map[String(id)] = entry.name;
    }
    return sanitized(map, max);
}

// The map as the stored list: [{id, name}] in id order, cleaned (sanitized).
function toStored(names, max) {
    const clean = sanitized(names, max);
    return Object.keys(clean).map(Number).sort((a, b) => a - b).map(id => ({id: id, name: clean[String(id)]}));
}

// `names` with desktop `id` renamed to `text` (cleaned). Nothing, or the desktop's default label (`defaultLabel`, "Desktop N"),
// clears its name: it takes its default back and follows its position again. A new object; `names` is left as it is. An id
// that is not a desktop's changes nothing.
function renamed(names, id, text, defaultLabel, max) {
    const out = sanitized(names, max);
    const key = String(id);
    if (!isDesktopKey(key))
        return out;
    const name = clean(text, max);
    if (name === "" || name === clean(defaultLabel, max))
        delete out[key];
    else
        out[key] = name;
    return sanitized(out, max);
}

// `names` without desktop `id`'s name (the desktop went, or a new one of that id was made). The same object when it had none,
// so a caller writes only a real change.
function forgotten(names, id) {
    const key = String(id);
    if (!names || !isDesktopKey(key) || names[key] === undefined)
        return names;
    const out = Object.assign({}, names);
    delete out[key];
    return out;
}

// What a desktop is called. `desktop` {id, number, split, appIds}: its own name, else for a Split View desktop the name of its
// pair (`pairLabel`, already translated), else `numbered` ("Desktop %1", translated) with its position.
function label(desktop, names, numbered, pairLabel) {
    if (!desktop)
        return "";
    if (desktop.split === true)
        return pairLabel;
    const own = nameOf(names, desktop.id);
    return own !== "" ? own : String(numbered).replace("%1", String(desktop.number));
}

// Whether a desktop can be renamed: a desktop of id > 0 that is not a Split View desktop (those are named after their apps).
function renamable(desktop) {
    return !!desktop && desktop.split !== true && isDesktopKey(String(desktop.id));
}

// The id in a Hyprland workspace event's data ("ID,NAME" of createworkspacev2 and destroyworkspacev2), 0 for anything that is
// not a desktop (a special workspace has a negative id, a named one an id below -1337).
function eventId(data) {
    const head = String(data === undefined || data === null ? "" : data).split(",")[0].trim();
    return isDesktopKey(head) ? Number(head) : 0;
}
