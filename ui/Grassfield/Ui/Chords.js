.pragma library

// The table of shortcuts and the person's own chords, as Settings > Keyboard and the shell read them (cahier des charges
// R-6.14.11; ADR-0079 section 6; docs/specs/settings.md "Shortcuts"). Pure functions, no I/O: the host reads the files.
//
// The table is the literal lines of config/hypr/grassfield/bindings.lua, forwarding.lua and system.lua:
// `bind("KEYS", "Description", ...)`, `keep(...)`, `fixed(...)`, `word_key(...)` and `series("KEYS", first, last, "Description", ...)`
// (config/hypr/grassfield/shortcuts.lua says what each lets the person change). The person's file, shortcuts.lua, is written here and read
// there: both sides hold the same rules (allowed, canonical, readFile, resolve) and answer the same files
// (tests/fixtures/shortcuts-vectors.json; tests/unit/tst_chords.qml, tests/shell/shortcuts.sh).

const LINE = /^\s*(bind|keep|fixed|word_key)\(\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"/;
const SERIES = /^\s*(?:shortcuts\.)?series\(\s*"([^"\\]*)"\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*"([^"\\]*)"/;

// The bounds of the person's file (shortcuts.lua).
const MAX_BYTES = 16384;
const MAX_LINE = 200;
const MAX_ENTRIES = 128;

const MODIFIERS = ["SUPER", "CTRL", "ALT", "SHIFT"];
const LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
// The keys a person's chord may end with, besides the letters, the digits (code:10 to code:19, by their place) and F1 to F12.
const OTHER_KEYS = ["RETURN", "SPACE", "TAB", "ESCAPE", "BACKSPACE", "DELETE", "INSERT", "HOME", "END", "PRIOR", "NEXT", "LEFT", "RIGHT", "UP", "DOWN", "PRINT"];

// What is printed on the key at a keycode Grassfield binds by its place: the digits, and the letters (the same place on QWERTY
// and AZERTY for the ones it binds).
const KEY_AT = (() => {
    const at = {};
    for (let i = 0; i < 10; i++)
        at["code:" + (10 + i)] = String((i + 1) % 10);
    const rows = {24: "QWERTYUIOP", 38: "ASDFGHJKL", 52: "ZXCVBNM"};
    for (const first in rows) {
        for (let i = 0; i < rows[first].length; i++)
            at["code:" + (Number(first) + i)] = rows[first][i];
    }
    return at;
})();

// Key names in English; every surface shows them through qsTranslate("Bindings", name) (text() below). MenuShortcut.js knows the
// French ones, for the symbols of an Apple keyboard.
const NAMES = {
    "SUPER": QT_TRANSLATE_NOOP("Bindings", "Super"), "CTRL": QT_TRANSLATE_NOOP("Bindings", "Ctrl"),
    "ALT": QT_TRANSLATE_NOOP("Bindings", "Alt"), "SHIFT": QT_TRANSLATE_NOOP("Bindings", "Shift"),
    "RETURN": QT_TRANSLATE_NOOP("Bindings", "Return"), "SPACE": QT_TRANSLATE_NOOP("Bindings", "Space"),
    "TAB": QT_TRANSLATE_NOOP("Bindings", "Tab"), "ESCAPE": QT_TRANSLATE_NOOP("Bindings", "Esc"),
    "UP": QT_TRANSLATE_NOOP("Bindings", "Up"), "DOWN": QT_TRANSLATE_NOOP("Bindings", "Down"),
    "LEFT": QT_TRANSLATE_NOOP("Bindings", "Left"), "RIGHT": QT_TRANSLATE_NOOP("Bindings", "Right"),
    "BACKSPACE": QT_TRANSLATE_NOOP("Bindings", "Backspace"), "DELETE": QT_TRANSLATE_NOOP("Bindings", "Delete"),
    "INSERT": QT_TRANSLATE_NOOP("Bindings", "Insert"), "HOME": QT_TRANSLATE_NOOP("Bindings", "Home"), "END": QT_TRANSLATE_NOOP("Bindings", "End"),
    "PRIOR": QT_TRANSLATE_NOOP("Bindings", "Page Up"), "NEXT": QT_TRANSLATE_NOOP("Bindings", "Page Down"),
    "PRINT": QT_TRANSLATE_NOOP("Bindings", "Print Screen"),
    "bracketleft": QT_TRANSLATE_NOOP("Bindings", "["), "bracketright": QT_TRANSLATE_NOOP("Bindings", "]"),
    // The key above Tab, bound by keycode so that it works on every layout (grave on US, a different symbol on AZERTY).
    "code:49": QT_TRANSLATE_NOOP("Bindings", "Key above Tab"),
    // The = and - keys of the screen zoom, by keycode likewise (the digits and letters bound by keycode: KEY_AT).
    "code:21": QT_TRANSLATE_NOOP("Bindings", "="), "code:20": QT_TRANSLATE_NOOP("Bindings", "-"),
    // The digits of the numeric keypad that the capture keys take too: the same digit, named once (texts()).
    "code:88": "2", "code:89": "3", "code:83": "4", "code:84": "5",
    "mouse:272": QT_TRANSLATE_NOOP("Bindings", "Left Mouse Button"),
    "mouse:273": QT_TRANSLATE_NOOP("Bindings", "Right Mouse Button")
};
// A dedicated key of the keyboard (XF86…: volume, brightness, Calculator…) has no name printed the same everywhere.
const DEDICATED = QT_TRANSLATE_NOOP("Bindings", "Dedicated key");

// The descriptions of config/hypr/grassfield/bindings.lua, forwarding.lua and system.lua, listed for translation: a description is shown
// through qsTranslate("Bindings", uiName(description)) (an unlisted one stays in English).
// tests/unit/tst_chords.qml checks that every description of the real files is listed here.
const DESCRIPTIONS = [
    QT_TRANSLATE_NOOP("Bindings", "Terminal"),
    QT_TRANSLATE_NOOP("Bindings", "Close window"),
    QT_TRANSLATE_NOOP("Bindings", "Toggle floating/tiling"),
    QT_TRANSLATE_NOOP("Bindings", "Full screen"),
    QT_TRANSLATE_NOOP("Bindings", "Zoom (fill the screen)"),
    QT_TRANSLATE_NOOP("Bindings", "Tile the window to the left half"),
    QT_TRANSLATE_NOOP("Bindings", "Tile the window to the right half"),
    QT_TRANSLATE_NOOP("Bindings", "Tile the window to the top half"),
    QT_TRANSLATE_NOOP("Bindings", "Tile the window to the bottom half"),
    QT_TRANSLATE_NOOP("Bindings", "Return the window to its previous size"),
    QT_TRANSLATE_NOOP("Bindings", "Tile the window to the top-left quarter"),
    QT_TRANSLATE_NOOP("Bindings", "Tile the window to the top-right quarter"),
    QT_TRANSLATE_NOOP("Bindings", "Tile the window to the bottom-left quarter"),
    QT_TRANSLATE_NOOP("Bindings", "Tile the window to the bottom-right quarter"),
    QT_TRANSLATE_NOOP("Bindings", "Fill the screen with the window"),
    QT_TRANSLATE_NOOP("Bindings", "Center the window"),
    QT_TRANSLATE_NOOP("Bindings", "Arrange the windows left and right"),
    QT_TRANSLATE_NOOP("Bindings", "Arrange the windows right and left"),
    QT_TRANSLATE_NOOP("Bindings", "Arrange the windows top and bottom"),
    QT_TRANSLATE_NOOP("Bindings", "Arrange the windows bottom and top"),
    QT_TRANSLATE_NOOP("Bindings", "Arrange the windows left and in quarters"),
    QT_TRANSLATE_NOOP("Bindings", "Arrange the windows right and in quarters"),
    QT_TRANSLATE_NOOP("Bindings", "Arrange the windows top and in quarters"),
    QT_TRANSLATE_NOOP("Bindings", "Arrange the windows bottom and in quarters"),
    QT_TRANSLATE_NOOP("Bindings", "Move the window to the display on the left"),
    QT_TRANSLATE_NOOP("Bindings", "Move the window to the display on the right"),
    QT_TRANSLATE_NOOP("Bindings", "Show the tiling options of the window"),
    QT_TRANSLATE_NOOP("Bindings", "Arrange the windows in the active layout"),
    QT_TRANSLATE_NOOP("Bindings", "Use the next layout on this desktop"),
    QT_TRANSLATE_NOOP("Bindings", "Use the previous layout on this desktop"),
    QT_TRANSLATE_NOOP("Bindings", "Minimize window"),
    QT_TRANSLATE_NOOP("Bindings", "Hide app"),
    QT_TRANSLATE_NOOP("Bindings", "Next window"),
    QT_TRANSLATE_NOOP("Bindings", "Previous window"),
    QT_TRANSLATE_NOOP("Bindings", "Switch application"),
    QT_TRANSLATE_NOOP("Bindings", "Switch to the previous application"),
    QT_TRANSLATE_NOOP("Bindings", "Next window of the application"),
    QT_TRANSLATE_NOOP("Bindings", "Move window"),
    QT_TRANSLATE_NOOP("Bindings", "Resize window"),
    "Next Space",
    "Previous Space",
    "Switch to Space %d",
    QT_TRANSLATE_NOOP("Bindings", "Overview"),
    QT_TRANSLATE_NOOP("Bindings", "Search"),
    QT_TRANSLATE_NOOP("Bindings", "Clipboard history"),
    QT_TRANSLATE_NOOP("Bindings", "Emoji & Characters"),
    QT_TRANSLATE_NOOP("Bindings", "Previous input source"),
    QT_TRANSLATE_NOOP("Bindings", "Next input source"),
    QT_TRANSLATE_NOOP("Bindings", "Start or stop dictation"),
    QT_TRANSLATE_NOOP("Bindings", "Apps"),
    "Notification Center",
    QT_TRANSLATE_NOOP("Bindings", "Screenshot and recording options"),
    QT_TRANSLATE_NOOP("Bindings", "Screenshot of the screen"),
    QT_TRANSLATE_NOOP("Bindings", "Screenshot of a selection"),
    QT_TRANSLATE_NOOP("Bindings", "Capture text from the screen"),
    QT_TRANSLATE_NOOP("Bindings", "Stop the screen recording"),
    QT_TRANSLATE_NOOP("Bindings", "Lock screen"),
    "Force Quit Applications",
    QT_TRANSLATE_NOOP("Bindings", "Shortcut Sheet"),
    QT_TRANSLATE_NOOP("Bindings", "Focus the menu bar"),
    QT_TRANSLATE_NOOP("Bindings", "Focus the status menus"),
    QT_TRANSLATE_NOOP("Bindings", "Focus the Dock"),
    QT_TRANSLATE_NOOP("Bindings", "Turn Dock hiding on or off"),
    QT_TRANSLATE_NOOP("Bindings", "Show Desktop"),
    QT_TRANSLATE_NOOP("Bindings", "Turn screen zoom on or off"),
    QT_TRANSLATE_NOOP("Bindings", "Zoom in"),
    QT_TRANSLATE_NOOP("Bindings", "Zoom out"),
    QT_TRANSLATE_NOOP("Bindings", "Find the pointer"),
    "Bring Plateau %d forward",
    QT_TRANSLATE_NOOP("Bindings", "Move the window to a plateau of its own"),
    QT_TRANSLATE_NOOP("Bindings", "Focus the plateaus"),
    QT_TRANSLATE_NOOP("Bindings", "Calculator"),
    QT_TRANSLATE_NOOP("Bindings", "Mail"),
    QT_TRANSLATE_NOOP("Bindings", "Web browser"),
    QT_TRANSLATE_NOOP("Bindings", "Files"),
    QT_TRANSLATE_NOOP("Bindings", "Grassfield Settings"),
    QT_TRANSLATE_NOOP("Bindings", "Music"),
    "Activity Monitor",
    QT_TRANSLATE_NOOP("Bindings", "Mute"),
    QT_TRANSLATE_NOOP("Bindings", "Volume up"),
    QT_TRANSLATE_NOOP("Bindings", "Volume down"),
    QT_TRANSLATE_NOOP("Bindings", "Brightness up"),
    QT_TRANSLATE_NOOP("Bindings", "Brightness down"),
    QT_TRANSLATE_NOOP("Bindings", "Keyboard brightness up"),
    QT_TRANSLATE_NOOP("Bindings", "Keyboard brightness down"),
    QT_TRANSLATE_NOOP("Bindings", "Copy"),
    QT_TRANSLATE_NOOP("Bindings", "Paste"),
    QT_TRANSLATE_NOOP("Bindings", "Cut"),
    QT_TRANSLATE_NOOP("Bindings", "Select all"),
    QT_TRANSLATE_NOOP("Bindings", "Undo"),
    QT_TRANSLATE_NOOP("Bindings", "Redo"),
    QT_TRANSLATE_NOOP("Bindings", "Previous word"),
    QT_TRANSLATE_NOOP("Bindings", "Next word"),
    QT_TRANSLATE_NOOP("Bindings", "Select to the previous word"),
    QT_TRANSLATE_NOOP("Bindings", "Select to the next word"),
    QT_TRANSLATE_NOOP("Bindings", "Delete the previous word"),
    QT_TRANSLATE_NOOP("Bindings", "Delete the next word"),
    QT_TRANSLATE_NOOP("Bindings", "Back"),
    QT_TRANSLATE_NOOP("Bindings", "Forward"),
    QT_TRANSLATE_NOOP("Bindings", "Beginning of the line"),
    QT_TRANSLATE_NOOP("Bindings", "End of the line"),
    QT_TRANSLATE_NOOP("Bindings", "Select to the beginning of the line"),
    QT_TRANSLATE_NOOP("Bindings", "Select to the end of the line"),
    QT_TRANSLATE_NOOP("Bindings", "Beginning of the document"),
    QT_TRANSLATE_NOOP("Bindings", "End of the document"),
    QT_TRANSLATE_NOOP("Bindings", "Select to the beginning of the document"),
    QT_TRANSLATE_NOOP("Bindings", "Select to the end of the document"),
    QT_TRANSLATE_NOOP("Bindings", "Delete to the beginning of the line"),
    "Command+%d in the application"
];

// Descriptions of the bindings file that carry an internal feature name (Space, Notification Center) are shown under
// their UI name (renamed 2026-10-18), a numbered series under one line, and those the Grassfield lexicon renames under its word (cahier R-4.8.5,
// docs/design-system.md section 13: The Feed, Stop an App, Activity); the file itself keeps the internal wording.
const UI_NAMES = {
    "Next Space": QT_TRANSLATE_NOOP("Bindings", "Next Desktop"),
    "Previous Space": QT_TRANSLATE_NOOP("Bindings", "Previous Desktop"),
    "Switch to Space %d": QT_TRANSLATE_NOOP("Bindings", "Switch to Desktop 1 to 9"),
    "Bring Plateau %d forward": QT_TRANSLATE_NOOP("Bindings", "Bring Plateau 1 to 4 forward"),
    "Command+%d in the application": QT_TRANSLATE_NOOP("Bindings", "Ctrl and the same digit in the application"),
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

// ---- The table --------------------------------------------------------------------------------------------------------

// The name of a shortcut in the person's file: "Lock screen" is lock_screen (shortcuts.lua, M.id).
function idOf(description) {
    return String(description).toLowerCase().replace(/[^a-z0-9]+/g, "_").replace(/^_/, "").replace(/_$/, "");
}

// The shortcuts of the files' texts, in their order: [{id, description, mode: "bind" | "keep" | "fixed", keys: [chord...],
// series: false | [first chord, last chord], forwarded: whether it is the applications' (`fixedText`, forwarding.lua)}]. Lines with
// one description are one shortcut with several keys.
function table(text, fixedText) {
    const out = [];
    const byId = {};
    const add = (mode, description, keys, series, forwarded) => {
        const id = idOf(description);
        if (byId[id] === undefined) {
            byId[id] = {id: id, description: description, mode: mode, keys: [], series: series, forwarded: forwarded};
            out.push(byId[id]);
        }
        for (const k of keys) {
            if (byId[id].keys.indexOf(k) < 0)
                byId[id].keys.push(k);
        }
    };
    const read = (source, forwarded) => {
        for (const line of String(source || "").split("\n")) {
            const m = LINE.exec(line);
            if (m) {
                add(forwarded || m[1] === "word_key" ? "fixed" : m[1], unescapeLua(m[3]), [unescapeLua(m[2])], false, forwarded);
                continue;
            }
            const s = SERIES.exec(line);
            if (!s)
                continue;
            const keys = [];
            for (let n = Number(s[2]); n <= Number(s[3]) && keys.length < 10; n++)
                keys.push(s[1] + n);
            if (keys.length > 0)
                add("fixed", s[4], keys, [keys[0], keys[keys.length - 1]], forwarded);
        }
    };
    read(text, false);
    read(fixedText, true);
    return out;
}

// What other files bind (Omarchy's own bindings, the person's user.lua): [{keys, description}], the lines with literal keys.
function foreign(text) {
    const out = [];
    for (const line of String(text || "").split("\n")) {
        if (/^\s*--/.test(line))
            continue;
        const m = /(?:^|[^\w])(?:hl|o)\.(?:bind|rebind|bind_toggle|bind_hold)\(\s*"((?:[^"\\]|\\.)*)"(?:\s*,\s*"((?:[^"\\]|\\.)*)")?/.exec(line);
        if (m)
            out.push({keys: unescapeLua(m[1]), description: unescapeLua(m[2] || "")});
    }
    return out;
}

// ---- Chords -----------------------------------------------------------------------------------------------------------

function split(keys) {
    const held = {};
    let key = "";
    for (const part of String(keys).split("+")) {
        const t = part.trim();
        const upper = t.toUpperCase();
        if (MODIFIERS.indexOf(upper) >= 0)
            held[upper] = true;
        else
            key = t;
    }
    return {held: held, key: key};
}

// One name for one physical chord, to compare (shortcuts.lua, M.canonical).
function canonical(keys) {
    const c = split(keys);
    const key = KEY_AT[c.key.toLowerCase()] !== undefined ? KEY_AT[c.key.toLowerCase()] : c.key.toUpperCase();
    return MODIFIERS.filter(m => c.held[m]).concat([key]).join("+");
}

// Why the person may not give a chord to a shortcut: "" when they may, else "key" (not a key a shortcut can use), "modifier"
// (it needs Super, Ctrl or Alt), "apps" (Ctrl and a letter are the applications') or "console" (Ctrl+Alt and a function key).
function refused(chord) {
    if (typeof chord !== "string" || chord.length > 60)
        return "key";
    const parts = chord.split(" + ");
    const key = parts.pop();
    const letter = key.length === 1 && LETTERS.indexOf(key) >= 0;
    const func = /^F([1-9]|1[0-2])$/.test(key);
    if (!letter && !func && !/^code:1[0-9]$/.test(key) && OTHER_KEYS.indexOf(key) < 0)
        return "key";
    let last = -1;
    for (const m of parts) {
        const at = MODIFIERS.indexOf(m);
        if (at <= last)
            return "key";
        last = at;
    }
    const has = m => parts.indexOf(m) >= 0;
    if (!has("SUPER") && !has("CTRL") && !has("ALT") && !func && key !== "PRINT")
        return "modifier";
    if (letter && has("CTRL") && !has("SUPER") && !has("ALT"))
        return "apps";
    if (func && has("CTRL") && has("ALT"))
        return "console";
    return "";
}

// ---- The person's file ------------------------------------------------------------------------------------------------

// The chords of a file's text: {id: chord}, or null when it is not exactly what writeFile writes (it is then ignored whole).
function readFile(text) {
    const t = String(text);
    if (t.length > MAX_BYTES)
        return null;
    const out = {};
    const taken = {};
    let entries = 0;
    let state = "before";
    const lines = t.split("\n");
    for (const line of lines) {
        if (line.length > MAX_LINE)
            return null;
        if (/^[ \t\v\f\r]*$/.test(line) || line.startsWith("--"))
            continue;
        if (state === "before" && line === "return {") {
            state = "inside";
        } else if (state === "inside" && line === "}") {
            state = "after";
        } else if (state === "inside") {
            const m = /^  ([a-z0-9][a-z0-9_]*) = "([A-Za-z0-9:+ ]+)",$/.exec(line);
            if (!m || refused(m[2]) !== "")
                return null;
            const same = canonical(m[2]);
            if (Object.prototype.hasOwnProperty.call(out, m[1]) || taken[same] === true || ++entries > MAX_ENTRIES)
                return null;
            out[m[1]] = m[2];
            taken[same] = true;
        } else {
            return null;
        }
    }
    return state === "after" ? out : null;
}

function writeFile(chords) {
    const lines = Object.keys(chords).sort().map(id => "  " + id + " = \"" + chords[id] + "\",\n");
    return "-- Written by Grassfield Settings (Keyboard > Keyboard Shortcuts). Read as data by grassfield/shortcuts.lua, never run.\n"
        + "-- A line that does not have this exact form makes the whole file ignored.\n"
        + "return {\n" + lines.join("") + "}\n";
}

// ---- What holds together ----------------------------------------------------------------------------------------------

// A default the person's chord takes the place of: never a kept shortcut's, never a dedicated key's (shortcuts.lua, replaceable).
function replaceable(shortcut, keys) {
    return shortcut.mode === "bind" && !keys.startsWith("XF86");
}

// The chords of the person that hold with the table (shortcuts.lua, M.resolve): {id: chord}. One that is taken is left out.
function resolve(list, chords) {
    const accepted = {};
    for (const s of list) {
        if (s.mode !== "fixed" && chords[s.id] !== undefined)
            accepted[s.id] = chords[s.id];
    }
    for (let again = true; again;) {
        again = false;
        const held = {};
        for (const s of list) {
            for (const k of s.keys) {
                if (accepted[s.id] === undefined || !replaceable(s, k))
                    held[canonical(k)] = true;
            }
        }
        for (const id of Object.keys(accepted)) {
            if (held[canonical(accepted[id])]) {
                delete accepted[id];
                again = true;
            }
        }
    }
    return accepted;
}

// The keys a shortcut answers now: the person's chord first, then the defaults that stay.
function keysOf(shortcut, accepted) {
    const own = accepted[shortcut.id];
    return own === undefined ? shortcut.keys : [own].concat(shortcut.keys.filter(k => !replaceable(shortcut, k)));
}

// The shortcut that answers `chord` now, or null. `code` is the keycode that was pressed, when it is known: a key bound by its
// place is then compared by its place, whatever the layout prints on it.
function heldBy(list, accepted, chord, code) {
    const wanted = canonical(chord);
    const mods = MODIFIERS.filter(m => split(chord).held[m]).join("+");
    for (const s of list) {
        for (const k of keysOf(s, accepted)) {
            const c = split(k);
            const place = /^code:(\d+)$/.exec(c.key);
            if (place && code > 0 ? Number(place[1]) === code && MODIFIERS.filter(m => c.held[m]).join("+") === mods : canonical(k) === wanted)
                return s;
        }
    }
    return null;
}

// Why `id` cannot take `chord`, or null: {why: "key" | "modifier" | "apps" | "console"}, {why: "same"} (it has it already),
// {why: "shortcut", description}, {why: "own"} (the person's user.lua) or {why: "omarchy", description}. Omarchy's keys that
// Grassfield takes itself are Grassfield's here, so a default one of its shortcuts left is free.
function conflict(list, chords, id, chord, code, own, omarchy) {
    const why = refused(chord);
    if (why !== "")
        return {why: why};
    const others = Object.assign({}, chords);
    delete others[id];
    const accepted = resolve(list, others);
    const self = list.find(s => s.id === id);
    // The defaults this chord would replace are not in its way.
    const rest = list.map(s => s === self ? Object.assign({}, s, {keys: s.keys.filter(k => !replaceable(s, k))}) : s);
    const by = heldBy(rest, accepted, chord, code);
    if (by)
        return by.id === id ? {why: "same"} : {why: "shortcut", description: by.description};
    const wanted = canonical(chord);
    if ((own || []).some(b => canonical(b.keys) === wanted))
        return {why: "own"};
    if (!list.some(s => s.keys.some(k => canonical(k) === wanted))) {
        const theirs = (omarchy || []).find(b => canonical(b.keys) === wanted);
        if (theirs)
            return {why: "omarchy", description: theirs.description};
    }
    return null;
}

// The shortcut whose own chord is a default of `id`, which can then not take its default back: its description, or "".
function defaultTakenBy(list, chords, id) {
    const accepted = resolve(list, chords);
    const self = list.find(s => s.id === id);
    const defaults = self.keys.filter(k => replaceable(self, k)).map(canonical);
    const by = list.find(s => s !== self && accepted[s.id] !== undefined && defaults.indexOf(canonical(accepted[s.id])) >= 0);
    return by ? by.description : "";
}

// The person's chords once `id` has `chord`: a line of the file that no longer holds and has the same chord goes, a chord that is
// the shortcut's only default is no choice of its own.
function withChord(list, chords, id, chord) {
    const wanted = canonical(chord);
    const next = {};
    for (const other in chords) {
        if (other !== id && canonical(chords[other]) !== wanted)
            next[other] = chords[other];
    }
    const s = list.find(x => x.id === id);
    const defaults = s.keys.filter(k => replaceable(s, k));
    if (defaults.length !== 1 || canonical(defaults[0]) !== wanted)
        next[id] = chord;
    return next;
}

// ---- A key press as a chord -------------------------------------------------------------------------------------------

// The keys by their Qt number; keypad keys are none of them. A letter is known by `label`, what the key types in the session's first
// layout, when that is given: Hyprland looks for it there, whichever layout is in use.
function keyOf(key, code, label) {
    if (code >= 10 && code <= 19)
        return "code:" + code;
    const letter = label !== "" ? label.toUpperCase() : key >= Qt.Key_A && key <= Qt.Key_Z ? LETTERS[key - Qt.Key_A] : "";
    if (letter.length === 1 && LETTERS.indexOf(letter) >= 0)
        return letter;
    if (key >= Qt.Key_0 && key <= Qt.Key_9 && !(code > 0))
        return "code:" + (key === Qt.Key_0 ? 19 : key - Qt.Key_0 + 9);
    if (key >= Qt.Key_F1 && key <= Qt.Key_F12)
        return "F" + (key - Qt.Key_F1 + 1);
    switch (key) {
    case Qt.Key_Return: return "RETURN";
    case Qt.Key_Space: return "SPACE";
    case Qt.Key_Tab:
    case Qt.Key_Backtab: return "TAB";
    case Qt.Key_Escape: return "ESCAPE";
    case Qt.Key_Backspace: return "BACKSPACE";
    case Qt.Key_Delete: return "DELETE";
    case Qt.Key_Insert: return "INSERT";
    case Qt.Key_Home: return "HOME";
    case Qt.Key_End: return "END";
    case Qt.Key_PageUp: return "PRIOR";
    case Qt.Key_PageDown: return "NEXT";
    case Qt.Key_Left: return "LEFT";
    case Qt.Key_Right: return "RIGHT";
    case Qt.Key_Up: return "UP";
    case Qt.Key_Down: return "DOWN";
    case Qt.Key_Print: return "PRINT";
    }
    return "";
}

// A key event of the recording field: {held: [modifiers], chord: "" while only modifiers are down, unusable: the key is none a
// shortcut can use}. `code` is the event's nativeScanCode (the keycode Hyprland's code: counts); `label`, what that key types in the
// session's first layout, when it is known.
function fromKey(key, modifiers, code, label) {
    const down = {
        SUPER: (modifiers & Qt.MetaModifier) !== 0 || key === Qt.Key_Meta || key === Qt.Key_Super_L || key === Qt.Key_Super_R,
        CTRL: (modifiers & Qt.ControlModifier) !== 0 || key === Qt.Key_Control,
        ALT: (modifiers & Qt.AltModifier) !== 0 || key === Qt.Key_Alt,
        SHIFT: (modifiers & Qt.ShiftModifier) !== 0 || key === Qt.Key_Shift
    };
    const held = MODIFIERS.filter(m => down[m]);
    if ([Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Shift, Qt.Key_AltGr, Qt.Key_CapsLock, Qt.Key_Multi_key].indexOf(key) >= 0)
        return {held: held, chord: "", unusable: false};
    const name = (modifiers & Qt.KeypadModifier) !== 0 ? "" : keyOf(key, code, label || "");
    return {held: held, chord: name === "" ? "" : held.concat([name]).join(" + "), unusable: name === ""};
}

// ---- On screen --------------------------------------------------------------------------------------------------------

function keyName(token) {
    const t = token.trim();
    if (KEY_AT[t] !== undefined)
        return KEY_AT[t];
    if (NAMES[t] !== undefined)
        return NAMES[t];
    if (t.startsWith("XF86"))
        return DEDICATED;
    return t.length === 1 ? t.toUpperCase() : t;
}

// A chord as the menus write it ("Ctrl+Maj+N"; MenuShortcut.label gives it the keyboard's style). tr is the host's
// k => qsTranslate("Bindings", k).
function text(keys, tr) {
    return String(keys).split("+").map(k => tr(keyName(k))).join("+");
}

// The keys of a shortcut, one text each: a series as "Ctrl+1–9", its dedicated keys once.
function texts(shortcut, accepted, tr) {
    if (shortcut.series)
        return [text(shortcut.series[0], tr) + "–" + text(shortcut.series[1].split("+").pop(), tr)];
    const out = [];
    for (const k of keysOf(shortcut, accepted)) {
        const t = text(k, tr);
        if (out.indexOf(t) < 0)
            out.push(t);
    }
    return out;
}
