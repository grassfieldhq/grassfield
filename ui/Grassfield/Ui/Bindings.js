.pragma library

// The session's keyboard shortcuts, shared by the shell's shortcut sheet (Super+/) and Settings > Keyboard: the parser of the Grassfield
// bindings file (config/hypr/grassfield/bindings.lua), and the person's own changes to it (shortcuts.lua, ADR-0083), which Settings
// writes and config/hypr/grassfield/shortcuts.lua applies by the same rules (canonical, valid).
// The parser extracts the literal `bind("KEYS", "Description", ...)` lines (and the `word_key(...)` lines of forwarding.lua). Loops and computed keys are skipped.

const BIND = /^\s*(?:bind|word_key)\(\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"/;

// Key names in English; the Keyboard page shows each through qsTranslate("Bindings", name) (translateKeys).
const NAMES = {
    "SUPER": QT_TRANSLATE_NOOP("Bindings", "Super"), "CTRL": QT_TRANSLATE_NOOP("Bindings", "Ctrl"),
    "ALT": QT_TRANSLATE_NOOP("Bindings", "Alt"), "SHIFT": QT_TRANSLATE_NOOP("Bindings", "Shift"),
    "RETURN": QT_TRANSLATE_NOOP("Bindings", "Return"), "SPACE": QT_TRANSLATE_NOOP("Bindings", "Space"),
    "TAB": QT_TRANSLATE_NOOP("Bindings", "Tab"), "ESCAPE": QT_TRANSLATE_NOOP("Bindings", "Esc"),
    "UP": QT_TRANSLATE_NOOP("Bindings", "Up"), "DOWN": QT_TRANSLATE_NOOP("Bindings", "Down"),
    "LEFT": QT_TRANSLATE_NOOP("Bindings", "Left"), "RIGHT": QT_TRANSLATE_NOOP("Bindings", "Right"),
    "BACKSPACE": QT_TRANSLATE_NOOP("Bindings", "Backspace"), "DELETE": QT_TRANSLATE_NOOP("Bindings", "Delete"),
    "comma": QT_TRANSLATE_NOOP("Bindings", ","), "slash": QT_TRANSLATE_NOOP("Bindings", "/"),
    "minus": QT_TRANSLATE_NOOP("Bindings", "-"), "equal": QT_TRANSLATE_NOOP("Bindings", "="), "code:19": QT_TRANSLATE_NOOP("Bindings", "0"),
    "bracketleft": QT_TRANSLATE_NOOP("Bindings", "["), "bracketright": QT_TRANSLATE_NOOP("Bindings", "]"),
    // The key above Tab, bound by keycode so that it works on every layout (grave on US, a different symbol on AZERTY).
    "code:49": QT_TRANSLATE_NOOP("Bindings", "Key above Tab"),
    // The 8, = and - keys of the zoom shortcuts, also by keycode.
    "code:17": QT_TRANSLATE_NOOP("Bindings", "8"), "code:21": QT_TRANSLATE_NOOP("Bindings", "="), "code:20": QT_TRANSLATE_NOOP("Bindings", "-"),
    // The U, I, J and K keys of the tiling quarters, by keycode (the same place on QWERTY and AZERTY).
    "code:30": QT_TRANSLATE_NOOP("Bindings", "U"), "code:31": QT_TRANSLATE_NOOP("Bindings", "I"),
    "code:44": QT_TRANSLATE_NOOP("Bindings", "J"), "code:45": QT_TRANSLATE_NOOP("Bindings", "K"),
    // The L key of the tiling popover, by keycode likewise.
    "code:46": QT_TRANSLATE_NOOP("Bindings", "L"),
    // The 5 key of the capture toolbar (Shift-Super-5), by keycode likewise.
    "code:14": QT_TRANSLATE_NOOP("Bindings", "5"),
    // The other digits, by keycode (AZERTY types them with Shift).
    "code:10": "1", "code:11": "2", "code:12": "3", "code:13": "4", "code:15": "6", "code:16": "7", "code:18": "9",
    "HOME": QT_TRANSLATE_NOOP("Bindings", "Home"), "END": QT_TRANSLATE_NOOP("Bindings", "End"),
    "PAGE_UP": QT_TRANSLATE_NOOP("Bindings", "Page Up"), "PAGE_DOWN": QT_TRANSLATE_NOOP("Bindings", "Page Down"),
    "mouse:272": QT_TRANSLATE_NOOP("Bindings", "Left Mouse Button"),
    "mouse:273": QT_TRANSLATE_NOOP("Bindings", "Right Mouse Button")
};

// The literal descriptions of config/hypr/grassfield/bindings.lua and forwarding.lua, by the group the shortcut sheet shows them in,
// listed for translation: a description is shown through qsTranslate("Bindings", description) (an unlisted one stays in English, at
// the end). A plain string is one that is shown under another name (UI_NAMES).
// tests/unit/tst_settingsstore.qml checks that every literal description of the real files is listed here.
const GROUPS = [
    {id: "apps", title: QT_TRANSLATE_NOOP("Bindings", "Applications"), items: [
        QT_TRANSLATE_NOOP("Bindings", "Quit the application"),
        QT_TRANSLATE_NOOP("Bindings", "Hide app"),
        QT_TRANSLATE_NOOP("Bindings", "Switch application"),
        QT_TRANSLATE_NOOP("Bindings", "Switch to the previous application"),
        QT_TRANSLATE_NOOP("Bindings", "Terminal"),
        QT_TRANSLATE_NOOP("Bindings", "Apps"),
        QT_TRANSLATE_NOOP("Bindings", "Search"),
        QT_TRANSLATE_NOOP("Bindings", "Files"),
        QT_TRANSLATE_NOOP("Bindings", "Grassfield Settings"),
        QT_TRANSLATE_NOOP("Bindings", "Web browser"),
        QT_TRANSLATE_NOOP("Bindings", "Mail"),
        QT_TRANSLATE_NOOP("Bindings", "Calculator"),
        QT_TRANSLATE_NOOP("Bindings", "Music"),
        "Activity Monitor",
        "Force Quit Applications"
    ]},
    {id: "commands", title: QT_TRANSLATE_NOOP("Bindings", "In the Application"), items: [
        QT_TRANSLATE_NOOP("Bindings", "New"),
        QT_TRANSLATE_NOOP("Bindings", "Open"),
        QT_TRANSLATE_NOOP("Bindings", "Save"),
        QT_TRANSLATE_NOOP("Bindings", "New tab"),
        QT_TRANSLATE_NOOP("Bindings", "Find"),
        QT_TRANSLATE_NOOP("Bindings", "Print"),
        QT_TRANSLATE_NOOP("Bindings", "Reload"),
        QT_TRANSLATE_NOOP("Bindings", "Settings of the application"),
        QT_TRANSLATE_NOOP("Bindings", "Zoom in in the application"),
        QT_TRANSLATE_NOOP("Bindings", "Zoom out in the application"),
        QT_TRANSLATE_NOOP("Bindings", "Actual size in the application"),
        QT_TRANSLATE_NOOP("Bindings", "Back"),
        QT_TRANSLATE_NOOP("Bindings", "Forward")
    ]},
    {id: "windows", title: QT_TRANSLATE_NOOP("Bindings", "Windows"), items: [
        QT_TRANSLATE_NOOP("Bindings", "Close window"),
        QT_TRANSLATE_NOOP("Bindings", "Minimize window"),
        QT_TRANSLATE_NOOP("Bindings", "Zoom (fill the screen)"),
        QT_TRANSLATE_NOOP("Bindings", "Full screen"),
        QT_TRANSLATE_NOOP("Bindings", "Next window of the application"),
        QT_TRANSLATE_NOOP("Bindings", "Next window"),
        QT_TRANSLATE_NOOP("Bindings", "Previous window"),
        QT_TRANSLATE_NOOP("Bindings", "Move window"),
        QT_TRANSLATE_NOOP("Bindings", "Resize window"),
        QT_TRANSLATE_NOOP("Bindings", "Show Desktop")
    ]},
    {id: "desktops", title: QT_TRANSLATE_NOOP("Bindings", "Desktops"), items: [
        QT_TRANSLATE_NOOP("Bindings", "Overview"),
        "Previous Space",
        "Next Space",
        "Move the window to the previous Space",
        "Move the window to the next Space",
        QT_TRANSLATE_NOOP("Bindings", "Bring Plateau 1 forward"),
        QT_TRANSLATE_NOOP("Bindings", "Bring Plateau 2 forward"),
        QT_TRANSLATE_NOOP("Bindings", "Bring Plateau 3 forward"),
        QT_TRANSLATE_NOOP("Bindings", "Bring Plateau 4 forward"),
        QT_TRANSLATE_NOOP("Bindings", "Move the window to a plateau of its own"),
        QT_TRANSLATE_NOOP("Bindings", "Focus the plateaus")
    ]},
    {id: "tiling", title: QT_TRANSLATE_NOOP("Bindings", "Tiling"), items: [
        QT_TRANSLATE_NOOP("Bindings", "Show the tiling options of the window"),
        QT_TRANSLATE_NOOP("Bindings", "Tile the window to the left half"),
        QT_TRANSLATE_NOOP("Bindings", "Tile the window to the right half"),
        QT_TRANSLATE_NOOP("Bindings", "Tile the window to the top half"),
        QT_TRANSLATE_NOOP("Bindings", "Tile the window to the bottom half"),
        QT_TRANSLATE_NOOP("Bindings", "Tile the window to the top-left quarter"),
        QT_TRANSLATE_NOOP("Bindings", "Tile the window to the top-right quarter"),
        QT_TRANSLATE_NOOP("Bindings", "Tile the window to the bottom-left quarter"),
        QT_TRANSLATE_NOOP("Bindings", "Tile the window to the bottom-right quarter"),
        QT_TRANSLATE_NOOP("Bindings", "Fill the screen with the window"),
        QT_TRANSLATE_NOOP("Bindings", "Center the window"),
        QT_TRANSLATE_NOOP("Bindings", "Return the window to its previous size"),
        QT_TRANSLATE_NOOP("Bindings", "Toggle floating/tiling"),
        QT_TRANSLATE_NOOP("Bindings", "Arrange the windows left and right"),
        QT_TRANSLATE_NOOP("Bindings", "Arrange the windows right and left"),
        QT_TRANSLATE_NOOP("Bindings", "Arrange the windows top and bottom"),
        QT_TRANSLATE_NOOP("Bindings", "Arrange the windows bottom and top"),
        QT_TRANSLATE_NOOP("Bindings", "Arrange the windows left and in quarters"),
        QT_TRANSLATE_NOOP("Bindings", "Arrange the windows right and in quarters"),
        QT_TRANSLATE_NOOP("Bindings", "Arrange the windows top and in quarters"),
        QT_TRANSLATE_NOOP("Bindings", "Arrange the windows bottom and in quarters"),
        QT_TRANSLATE_NOOP("Bindings", "Move the window to the display on the left"),
        QT_TRANSLATE_NOOP("Bindings", "Move the window to the display on the right")
    ]},
    {id: "text", title: QT_TRANSLATE_NOOP("Bindings", "Text"), items: [
        QT_TRANSLATE_NOOP("Bindings", "Copy"),
        QT_TRANSLATE_NOOP("Bindings", "Paste"),
        QT_TRANSLATE_NOOP("Bindings", "Cut"),
        QT_TRANSLATE_NOOP("Bindings", "Select all"),
        QT_TRANSLATE_NOOP("Bindings", "Undo"),
        QT_TRANSLATE_NOOP("Bindings", "Redo"),
        QT_TRANSLATE_NOOP("Bindings", "Clipboard history"),
        QT_TRANSLATE_NOOP("Bindings", "Emoji & Characters"),
        QT_TRANSLATE_NOOP("Bindings", "Previous word"),
        QT_TRANSLATE_NOOP("Bindings", "Next word"),
        QT_TRANSLATE_NOOP("Bindings", "Select to the previous word"),
        QT_TRANSLATE_NOOP("Bindings", "Select to the next word"),
        QT_TRANSLATE_NOOP("Bindings", "Delete the previous word"),
        QT_TRANSLATE_NOOP("Bindings", "Delete the next word"),
        QT_TRANSLATE_NOOP("Bindings", "Beginning of the line"),
        QT_TRANSLATE_NOOP("Bindings", "End of the line"),
        QT_TRANSLATE_NOOP("Bindings", "Select to the beginning of the line"),
        QT_TRANSLATE_NOOP("Bindings", "Select to the end of the line"),
        QT_TRANSLATE_NOOP("Bindings", "Beginning of the document"),
        QT_TRANSLATE_NOOP("Bindings", "End of the document"),
        QT_TRANSLATE_NOOP("Bindings", "Select to the beginning of the document"),
        QT_TRANSLATE_NOOP("Bindings", "Select to the end of the document"),
        QT_TRANSLATE_NOOP("Bindings", "Delete to the beginning of the line"),
        QT_TRANSLATE_NOOP("Bindings", "Previous input source"),
        QT_TRANSLATE_NOOP("Bindings", "Next input source"),
        QT_TRANSLATE_NOOP("Bindings", "Start or stop dictation")
    ]},
    {id: "system", title: QT_TRANSLATE_NOOP("Bindings", "System"), items: [
        QT_TRANSLATE_NOOP("Bindings", "Keyboard shortcuts"),
        "Notification Center",
        QT_TRANSLATE_NOOP("Bindings", "Screenshot and recording options"),
        QT_TRANSLATE_NOOP("Bindings", "Lock screen"),
        QT_TRANSLATE_NOOP("Bindings", "Focus the menu bar"),
        QT_TRANSLATE_NOOP("Bindings", "Focus the status menus"),
        QT_TRANSLATE_NOOP("Bindings", "Focus the Dock"),
        QT_TRANSLATE_NOOP("Bindings", "Turn Dock hiding on or off"),
        QT_TRANSLATE_NOOP("Bindings", "Turn screen zoom on or off"),
        QT_TRANSLATE_NOOP("Bindings", "Zoom in"),
        QT_TRANSLATE_NOOP("Bindings", "Zoom out"),
        QT_TRANSLATE_NOOP("Bindings", "Mute"),
        QT_TRANSLATE_NOOP("Bindings", "Volume up"),
        QT_TRANSLATE_NOOP("Bindings", "Volume down"),
        QT_TRANSLATE_NOOP("Bindings", "Brightness up"),
        QT_TRANSLATE_NOOP("Bindings", "Brightness down"),
        QT_TRANSLATE_NOOP("Bindings", "Keyboard brightness up"),
        QT_TRANSLATE_NOOP("Bindings", "Keyboard brightness down")
    ]}
];
const DESCRIPTIONS = GROUPS.reduce((all, g) => all.concat(g.items), []);

// Descriptions of the bindings file that carry an internal feature name (Space, Notification Center) are shown under
// their UI name (renamed 2026-10-18), and those the Grassfield lexicon renames under its word (cahier R-4.8.5,
// docs/design-system.md section 13: The Feed, Stop an App, Activity); the file itself keeps the internal wording.
const UI_NAMES = {
    "Next Space": QT_TRANSLATE_NOOP("Bindings", "Next Desktop"),
    "Move the window to the previous Space": QT_TRANSLATE_NOOP("Bindings", "Move the window to the previous Desktop"),
    "Move the window to the next Space": QT_TRANSLATE_NOOP("Bindings", "Move the window to the next Desktop"),
    "Previous Space": QT_TRANSLATE_NOOP("Bindings", "Previous Desktop"),
    "Notification Center": QT_TRANSLATE_NOOP("Bindings", "The Feed"),
    "Force Quit Applications": QT_TRANSLATE_NOOP("Bindings", "Stop an App"),
    "Activity Monitor": QT_TRANSLATE_NOOP("Bindings", "Activity")
};

function uiName(description) {
    return UI_NAMES[description] !== undefined ? UI_NAMES[description] : description;
}

function unescapeLua(s) {
    return s.replace(/\\(["\\])/g, "$1");
}

function prettyKey(token) {
    const t = token.trim();
    if (NAMES[t] !== undefined)
        return NAMES[t];
    return t.length === 1 ? t.toUpperCase() : t;
}

function prettyKeys(keys) {
    return keys.split("+").map(prettyKey).join(" + ");
}

// "Super + Shift + Q" with each key name passed through tr (the page's qsTranslate); other keys stay as they are.
function translateKeys(keys, tr) {
    return String(keys).split(" + ").map(k => tr(k)).join(" + ");
}

// Returns [{keys, description}] in file order; duplicate (keys, description) pairs are dropped.
function parse(text) {
    const out = [];
    const seen = {};
    for (const line of String(text).split("\n")) {
        if (/^\s*--/.test(line))
            continue;
        const m = BIND.exec(line);
        if (!m)
            continue;
        const keys = prettyKeys(unescapeLua(m[1]));
        const description = unescapeLua(m[2]);
        const id = keys + "\u0000" + description;
        if (seen[id])
            continue;
        seen[id] = true;
        out.push({keys: keys, description: description});
    }
    return out;
}

// ---- The person's own shortcuts (ADR-0083) ----

// Actions whose keys stay: held keys (the switchers), the pointer, and every key of the application in front (forwarding.lua: `own`
// false). A media key is a key of its own: the person adds one to it.
const FIXED = ["Switch application", "Switch to the previous application", "Next window", "Previous window", "Move window", "Resize window"];

// The shortcuts of both files with what a change needs: [{keys, description, raw, own}], `raw` as the file writes them.
function entries(text, forwarding) {
    const read = (source, own) => {
        const out = [];
        for (const line of String(source || "").split("\n")) {
            const m = /^\s*--/.test(line) ? null : BIND.exec(line);
            if (m)
                out.push({keys: prettyKeys(unescapeLua(m[1])), description: unescapeLua(m[2]), raw: unescapeLua(m[1]), own: own});
        }
        return out;
    };
    const seen = {};
    return read(text, true).concat(read(forwarding, false)).filter(e => {
        const id = e.raw + "\u0000" + e.description;
        const first = !seen[id];
        seen[id] = true;
        return first;
    });
}

function editable(entry) {
    return entry.own && FIXED.indexOf(entry.description) < 0 && !/mouse:/.test(entry.raw);
}

const MODIFIERS = ["SUPER", "CTRL", "ALT", "SHIFT"];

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

// One spelling for the same keys (shortcuts.lua M.canonical): a key bound by its place by its name.
function canonical(raw) {
    const s = split(raw);
    return s === null ? String(raw) : join(s.held, /^code:/.test(s.key) ? prettyKey(s.key).toUpperCase() : s.key.toUpperCase());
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

const CHANGE = /^\s*\{ "([^"\\]*)", "([^"\\]*)", "([^"\\]*)" \},\s*$/;

// shortcuts.lua: [{description, was, now}], `now` "" for switched off; a line it would pass over is passed over here.
function parseChanges(text) {
    const out = [];
    const given = {};
    for (const line of String(text === undefined || text === null ? "" : text).split("\n")) {
        const m = line.length <= 300 ? CHANGE.exec(line) : null;
        if (!m || (m[3] !== "" && (!valid(m[3]) || given[canonical(m[3])])))
            continue;
        if (m[3] !== "")
            given[canonical(m[3])] = true;
        out.push({description: m[1], was: m[2], now: m[3]});
    }
    return out;
}

function serializeChanges(changes) {
    return "-- Generated by Grassfield Settings (Keyboard Shortcuts): the shortcuts that are not Grassfield's own any more, each with its action,\n"
        + "-- the keys it had and the keys it has (none: switched off). Settings rewrites this file.\n"
        + "return {\n" + changes.map(c => "  { \"" + c.description + "\", \"" + c.was + "\", \"" + c.now + "\" },\n").join("") + "}\n";
}

function changeOf(entry, changes) {
    return changes.find(c => c.was === entry.raw && c.description === entry.description) || null;
}

// The shortcuts as they are with the changes, in the same order: each entry with `now` (its keys as the file would write them, "" for
// none), `keys` for the list ("" for none) and `changed`. A media key stays beside the keys added to it (`now` is then those).
function withChanges(list, changes) {
    const given = {};
    for (const c of changes) {
        if (c.now !== "" && list.some(e => changeOf(e, [c]) !== null))
            given[canonical(c.now)] = true;
    }
    return list.map(e => {
        const change = changeOf(e, changes);
        const media = /^XF86/.test(e.raw);
        const now = change !== null ? change.now : media || given[canonical(e.raw)] ? "" : e.raw;
        return Object.assign({}, e, {now: now, keys: now !== "" ? prettyKeys(now) : "", changed: change !== null});
    });
}

// Keys the session binds without a literal line of the two files: their loops, and the screenshots (system.lua). {description, own:
// false} or null.
function computed(raw) {
    const s = split(canonical(raw));
    if (s === null)
        return null;
    const held = s.held.join(" ");
    if (/^[1-9]$/.test(s.key) && (held === "SUPER CTRL" || held === "SUPER CTRL SHIFT"))
        return {description: held === "SUPER CTRL" ? QT_TRANSLATE_NOOP("Bindings", "Go to a Desktop by its number") : QT_TRANSLATE_NOOP("Bindings", "Move the window to a Desktop by its number"), own: false};
    const shots = {"2": QT_TRANSLATE_NOOP("Bindings", "Copy text from the screen"), "3": QT_TRANSLATE_NOOP("Bindings", "Screenshot of the screen"), "4": QT_TRANSLATE_NOOP("Bindings", "Screenshot of a selection")};
    if (held === "SUPER SHIFT" && shots[s.key] !== undefined)
        return {description: shots[s.key], own: false};
    if (/^[1-4]$/.test(s.key) && held === "SUPER ALT")
        return {description: QT_TRANSLATE_NOOP("Bindings", "Bring a plateau forward by its number"), own: false};
    return null;
}

// Who has the keys `raw` now, other than `entry`: {kind: "", ...} nobody; "taken" an action whose shortcut can be given up (`entry`);
// "fixed" one that keeps them; "app" a command of the application in front that no line names (Super with a letter or a digit).
function holder(list, changes, entry, raw) {
    const wanted = canonical(raw);
    const now = withChanges(list, changes);
    const other = now.find(e => e.now !== "" && canonical(e.now) === wanted && !(e.raw === entry.raw && e.description === entry.description));
    if (other !== undefined)
        return {kind: editable(other) ? "taken" : "fixed", entry: other, description: other.description};
    const loop = computed(raw);
    if (loop !== null)
        return {kind: "fixed", entry: null, description: loop.description};
    const s = split(wanted);
    if (s !== null && s.held[0] === "SUPER" && (s.held.length === 1 || (s.held.length === 2 && s.held[1] === "SHIFT")) && /^[A-Z0-9]$/.test(s.key))
        return {kind: "app", entry: null, description: ""};
    return {kind: "", entry: null, description: ""};
}

// The changes once `entry` has the keys `raw` ("" for none): the action that had them has none; its own keys back are no change.
function change(list, changes, entry, raw) {
    const same = c => c.was === entry.raw && c.description === entry.description;
    let next = changes.filter(c => !same(c));
    if (raw !== "") {
        const other = holder(list, changes, entry, raw);
        if (other.kind === "fixed" || !(valid(raw) || canonical(raw) === canonical(entry.raw)))
            return changes;
        if (other.kind === "taken")
            next = next.filter(c => !(c.was === other.entry.raw && c.description === other.entry.description)).concat([{description: other.entry.description, was: other.entry.raw, now: ""}]);
    }
    const media = /^XF86/.test(entry.raw);
    if (media ? raw === "" : canonical(raw) === canonical(entry.raw))
        return next;
    return next.concat([{description: entry.description, was: entry.raw, now: raw}]);
}

// The key of a key press as the file writes it ("K", "code:14", "F5", "LEFT"), "" for one a shortcut cannot have. `key` is Qt's,
// `place` the key's place (xkb's keycode), which finds a digit on a keyboard that types it with Shift.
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

// The keys an action has now, for a menu that writes them beside it ("Super+Ctrl+Q"), "" for none.
function keysOf(list, description, tr) {
    const e = list.find(b => b.description === description && b.keys !== "" && !/XF86/.test(b.keys));
    return e ? translateKeys(e.keys, tr).split(" + ").join("+") : "";
}

// Lower case without accents: what the sheet's search compares.
function plain(text) {
    return String(text).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
}

// The rows of the shortcut sheet: the shortcuts of `list` (parse()) by group, in the order of GROUPS, several keys of one action in
// one row, only the rows holding every word of `query` (in the action, its keys or its group, as shown). `tr` translates a
// text of the "Bindings" context, `label` writes a shortcut ("Super+Shift+N") in the device's style. [{group, title, keys: [text]}].
// With `editing` (Settings; `list` from withChanges) an action without keys keeps its row, and each row has `entry`, the one shortcut of
// the action that can be changed (null for none).
function rows(list, query, tr, label, editing) {
    const words = plain(query).split(/\s+/).filter(w => w !== "");
    const out = [];
    const groups = GROUPS.concat([{id: "other", title: "", items: null}]);
    for (const g of groups) {
        const names = g.items !== null ? g.items : list.map(b => b.description).filter((d, i, all) => DESCRIPTIONS.indexOf(d) < 0 && all.indexOf(d) === i);
        for (const description of names) {
            // The media keys are named by their caps: they are not shortcuts to learn.
            const all = list.filter(b => b.description === description);
            const entry = editing === true ? all.filter(editable).sort((a, b) => Number(/^XF86/.test(a.raw)) - Number(/^XF86/.test(b.raw)))[0] || null : null;
            const keys = all.filter(b => b.keys !== "" && !/XF86/.test(b.keys))
                .map(b => label(translateKeys(b.keys, tr).split(" + ").join("+")));
            if (keys.length === 0 && entry === null)
                continue;
            const row = {group: tr(g.title), title: tr(uiName(description)), keys: keys};
            if (editing === true)
                row.entry = entry;
            const text = plain([row.group, row.title].concat(keys).join(" "));
            if (words.every(w => text.indexOf(w) >= 0))
                out.push(row);
        }
    }
    return out;
}
