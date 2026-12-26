.pragma library
.import "Bindings.js" as Bindings

// The person's own keyboard shortcuts (ADR-0097): which ones can change, who has a key already, and the file that holds the changes
// (shortcuts.lua beside keyboard.lua), which Settings writes and config/hypr/grassfield/shortcuts.lua applies by the same rules
// (canonical, valid). Pure functions, tested in tests/unit/tst_ownshortcuts.qml.
//
// An entry is one shortcut of the session: {description, raw, own, now, keys, changed}. `raw`: Grassfield's own keys, as the bindings
// write them ("SUPER + CTRL + code:30"); `now`: the ones it has, "" for none; `keys`: those in words for the list ("Super + K").
// `signs` is what each key of the keyboard in use types, {code: [alone, with Shift]}, null when it is not known: two names of one key
// are then told apart by their names alone.

// Actions whose keys stay: held keys (the switchers), the pointer, the runs of digits, what system.lua binds.
const FIXED = ["Switch application", "Switch to the previous application", "Next window", "Previous window", "Move window", "Resize window",
    "Go to Desktop 1 to 9", "Move the window to Desktop 1 to 9", "Bring plateau 1 to 4 forward", "Screenshot of the screen", "Screenshot of a selection", "Capture text from the screen",
    "Copy text from the screen", "Stop the screen recording"];
// The session's among the group of the text (the others are commands of the application in front, as the whole group of commands).
const IN_TEXT = ["Clipboard history", "Emoji & Characters", "Previous input source", "Next input source", "Start or stop dictation"];

function ownAction(description) {
    if (FIXED.indexOf(description) >= 0)
        return false;
    const group = Bindings.GROUPS.find(g => g.items !== null && g.items.indexOf(description) >= 0);
    return group !== undefined && group.id !== "commands" && (group.id !== "text" || IN_TEXT.indexOf(description) >= 0);
}

// Super alone opens Apps: a key let go, with a switch of its own in Keyboard, so it is listed and not changed.
const ALONE = "Super_L";

function editable(entry) {
    return entry.own && entry.raw !== ALONE && !/mouse:/.test(entry.raw);
}

const MODIFIERS = ["SUPER", "CTRL", "ALT", "SHIFT"];
const MASKS = {SUPER: 64, CTRL: 4, ALT: 8, SHIFT: 1};
const SIGNS = {MINUS: "-", EQUAL: "=", PLUS: "+", SLASH: "/", COMMA: ",", BRACKETLEFT: "[", BRACKETRIGHT: "]", COLON: ":", PERIOD: ".", SEMICOLON: ";"};

// {held: ["SUPER"], key: "K"}, or null when it is not modifiers and one key.
function split(raw) {
    const tokens = String(raw).split("+").map(t => t.trim());
    const held = MODIFIERS.filter(m => tokens.indexOf(m) >= 0);
    const rest = tokens.filter(t => MODIFIERS.indexOf(t) < 0);
    return rest.length === 1 && rest[0] !== "" ? {held: held, key: rest[0]} : null;
}

function join(held, key) {
    return MODIFIERS.filter(m => held.indexOf(m) >= 0).concat([key]).join(" + ");
}

// Keys bound by their place, by the name they have on most keyboards (shortcuts.lua PLACES).
const PLACES = {"30": "U", "31": "I", "44": "J", "45": "K", "46": "L"};

// The key in words: the digit of a digit key, what the keyboard has on another key bound by its place, else its name.
function keyName(key, signs) {
    if (key === ALONE)
        return Bindings.NAMES.SUPER;
    const m = /^code:(\d+)$/.exec(key);
    if (!m)
        return Bindings.prettyKey(key);
    const printed = Bindings.printed(Number(m[1]), signs);
    return printed !== key ? printed : PLACES[m[1]] ?? Bindings.prettyKey(key);
}

// "Super + K", "" for none.
function words(raw, signs) {
    const s = split(raw);
    return s === null ? "" : s.held.map(m => Bindings.NAMES[m]).concat([keyName(s.key, signs)]).join(" + ");
}

// One spelling for the same keys (shortcuts.lua M.canonical): by the key's place where the keyboard is known, else by its name.
function canonical(raw, signs) {
    const s = split(raw);
    if (s === null)
        return String(raw);
    const upper = s.key.toUpperCase();
    if (signs) {
        const sign = SIGNS[upper] ?? (upper.length === 1 ? upper.toLowerCase() : "");
        const code = sign !== "" ? Object.keys(signs).find(c => signs[c][0] === sign) : undefined;
        return join(s.held, code !== undefined ? "CODE:" + code : upper);
    }
    return join(s.held, keyName(s.key, null).toUpperCase());
}

// Keys a person may choose (shortcuts.lua M.valid): with Super, or Ctrl and Alt (or one of them with Shift), or a function key.
function valid(raw) {
    const s = split(raw);
    if (s === null || String(raw).length > 64 || !/^(\w+|code:\d{1,3})$/.test(s.key) || /^XF86/.test(s.key))
        return false;
    if (/^F\d\d?$/.test(s.key))
        return true;
    const has = m => s.held.indexOf(m) >= 0;
    return has("SUPER") || ((has("CTRL") || has("ALT")) && s.held.length >= 2);
}

const LINE = /^\s*\{ "([^"\\]*)", "([^"\\]*)", "([^"\\]*)" \},\s*$/;

// shortcuts.lua: [{description, was, now}], `now` "" for switched off; a line the session passes over is passed over here.
function parse(text) {
    const out = [];
    const given = {};
    for (const line of String(text === undefined || text === null ? "" : text).split("\n")) {
        const m = line.length <= 300 ? LINE.exec(line) : null;
        if (!m || (m[3] !== "" && (!valid(m[3]) || given[canonical(m[3])])))
            continue;
        if (m[3] !== "")
            given[canonical(m[3])] = true;
        out.push({description: m[1], was: m[2], now: m[3]});
    }
    return out;
}

function serialize(changes) {
    return "-- Generated by Grassfield Settings (Keyboard Shortcuts): the shortcuts that are not Grassfield's own any more, each with its action,\n"
        + "-- the keys it had and the keys it has (none: switched off). Settings rewrites this file.\n"
        + "return {\n" + changes.map(c => "  { \"" + c.description + "\", \"" + c.was + "\", \"" + c.now + "\" },\n").join("") + "}\n";
}

function changeOf(entry, changes, signs) {
    return changes.find(c => c.description === entry.description && canonical(c.was, signs) === canonical(entry.raw, signs)) || null;
}

// The session's shortcuts as Grassfield has them, from the compositor's answer (`reply`: `hyprctl binds -j`) and the changes in force when it
// was asked: an action that has the person's keys goes under its own first ones again, one switched off comes back. [] for no answer.
// Left out: releases (but Super alone), the key maps, what has no name (the applications' own letters), the keypad's twins, and a sign that
// the keyboard does not give on a key alone (the key of the other layout, when there are two): as Bindings.fromBinds.
function entries(reply, changes, signs) {
    let binds = [];
    try {
        binds = JSON.parse(reply);
    } catch (e) {
        return [];
    }
    const out = [];
    const seen = {};
    const add = (description, raw) => {
        const id = description + "\u0000" + canonical(raw, signs);
        if (seen[id])
            return;
        seen[id] = true;
        out.push({description: description, raw: raw, own: ownAction(description)});
    };
    for (const b of (Array.isArray(binds) ? binds : [])) {
        const description = typeof b.description === "string" ? b.description : "";
        const code = b.keycode > 0 ? b.keycode : 0;
        const key = code > 0 ? "code:" + code : typeof b.key === "string" ? b.key : "";
        if (description === "Apps" && !b.submap && /^Super_[LR]$/i.test(key)) {
            add(description, ALONE);
            continue;
        }
        if (description === "" || b.submap || b.release === true || key === "" || /^(switch:|KP_)/.test(key) || Bindings.KEYPAD.indexOf(code) >= 0)
            continue;
        const sign = SIGNS[key.toUpperCase()] ?? (/^[a-z]$/i.test(key) ? key.toLowerCase() : "");
        if (sign !== "" && signs && !Object.keys(signs).some(c => signs[c][0] === sign))
            continue;
        const raw = join(MODIFIERS.filter(m => (b.modmask & MASKS[m]) !== 0), key);
        const own = changes.find(c => c.now !== "" && c.description === description && canonical(c.now, signs) === canonical(raw, signs));
        add(description, own ? own.was : raw);
    }
    for (const c of changes) {
        if (Bindings.DESCRIPTIONS.indexOf(c.description) >= 0 && split(c.was) !== null)
            add(c.description, c.was);
    }
    return out;
}

// The entries as they are with the changes, in the same order. A media key stays beside the keys added to it (`now` is then those).
function withChanges(list, changes, signs) {
    const given = {};
    for (const c of changes) {
        if (c.now !== "" && list.some(e => changeOf(e, [c], signs) !== null))
            given[canonical(c.now, signs)] = true;
    }
    return list.map(e => {
        const change = changeOf(e, changes, signs);
        const media = /^XF86/.test(e.raw);
        const now = change !== null ? change.now : media || given[canonical(e.raw, signs)] ? "" : e.raw;
        return {description: e.description, raw: e.raw, own: e.own, now: now, keys: words(now, signs), changed: change !== null};
    });
}

// Who has the keys `raw` now, other than `entry`: {kind, entry, description}. "": nobody; "taken": an action whose shortcut can be given up
// (`entry`); "fixed": one that keeps them; "app": a command of the application in front that no list names (Super with a letter or a digit).
function holder(list, changes, entry, raw, signs) {
    const wanted = canonical(raw, signs);
    const other = withChanges(list, changes, signs).find(e => e.now !== "" && canonical(e.now, signs) === wanted && !(e.raw === entry.raw && e.description === entry.description));
    if (other !== undefined)
        return {kind: editable(other) ? "taken" : "fixed", entry: other, description: other.description};
    const s = split(raw);
    if (s !== null && s.held[0] === "SUPER" && (s.held.length === 1 || (s.held.length === 2 && s.held[1] === "SHIFT")) && /^[A-Z0-9]$/.test(keyName(s.key, signs).toUpperCase()))
        return {kind: "app", entry: null, description: ""};
    return {kind: "", entry: null, description: ""};
}

// The changes once `entry` has the keys `raw` ("" for none): the action that had them has none; its own keys back are no change.
function change(list, changes, entry, raw, signs) {
    const without = (all, e) => all.filter(c => changeOf(e, [c], signs) === null);
    const back = canonical(raw, signs) === canonical(entry.raw, signs);
    let next = without(changes, entry);
    if (raw !== "") {
        const other = holder(list, changes, entry, raw, signs);
        if (other.kind === "fixed" || !(valid(raw) || back))
            return changes;
        if (other.kind === "taken")
            next = without(next, other.entry).concat([{description: other.entry.description, was: other.entry.raw, now: ""}]);
    }
    if (/^XF86/.test(entry.raw) ? raw === "" : back)
        return next;
    return next.concat([{description: entry.description, was: entry.raw, now: raw}]);
}

// The key of a key press as the file writes it ("K", "code:14", "F5", "LEFT"), "" for one a shortcut cannot have. `key` is Qt's, `place` the
// key's place (xkb's keycode), which finds a digit on a keyboard that types it with Shift.
const PRESSED = {0x01000004: "RETURN", 0x01000005: "RETURN", 0x20: "SPACE", 0x01000001: "TAB", 0x01000003: "BACKSPACE", 0x01000007: "DELETE",
    0x01000010: "HOME", 0x01000011: "END", 0x01000012: "LEFT", 0x01000013: "UP", 0x01000014: "RIGHT", 0x01000015: "DOWN", 0x01000016: "PAGE_UP", 0x01000017: "PAGE_DOWN"};

function pressedKey(key, place) {
    if (key >= 0x41 && key <= 0x5a)
        return String.fromCharCode(key);
    if (place >= 10 && place <= 19)
        return "code:" + place;
    if (key >= 0x30 && key <= 0x39)
        return "code:" + (key === 0x30 ? 19 : key - 0x31 + 10);
    if (key >= 0x01000030 && key <= 0x0100003b)
        return "F" + (key - 0x01000030 + 1);
    return PRESSED[key] || "";
}

// The rows of the list to change (ShortcutList with `editing`): one for each action by group, as Bindings.rows makes them, an action without
// keys included; `entry` is the shortcut its Change… changes, null for none: the changed one first, a media key last.
function rows(list, query, tr, label) {
    const plain = text => String(text).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    const wanted = plain(query).split(/\s+/).filter(w => w !== "");
    const rank = e => (e.changed ? 0 : /^XF86/.test(e.raw) ? 2 : 1);
    const out = [];
    for (const g of Bindings.GROUPS) {
        for (const description of g.items) {
            const all = list.filter(e => e.description === description);
            const entry = all.filter(editable).map((e, i) => ({e: e, i: i})).sort((a, b) => rank(a.e) - rank(b.e) || a.i - b.i).map(x => x.e)[0] ?? null;
            const keys = Bindings.runs(all.filter(e => e.keys !== "" && !/XF86/.test(e.now)).map(e => e.keys)).map(k => Bindings.shownKeys(k, tr, label));
            if (keys.length === 0 && entry === null)
                continue;
            const row = {group: tr(g.title), title: tr(Bindings.uiName(description)), keys: keys, entry: entry};
            const text = plain([row.group, row.title].concat(keys).join(" "));
            if (wanted.every(w => text.indexOf(w) >= 0))
                out.push(row);
        }
    }
    return out;
}

// What a menu writes beside an action of the session whose first keys are `was`: null while it has them, else its keys in words, "" for
// none. The action tells the change, not its first keys, which are others on some keyboards (/ is Shift+: on a French one).
function menuKeys(changes, action, was) {
    const change = changes.find(c => c.description === action && !/XF86/.test(c.was));
    if (change)
        return words(change.now, null);
    return changes.some(c => c.now !== "" && canonical(c.now, null) === canonical(was, null)) ? "" : null;
}
