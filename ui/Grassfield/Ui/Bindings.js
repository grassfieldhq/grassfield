.pragma library

// The keyboard shortcuts of the session, for the shell's shortcut sheet (Super+/) and Settings > Keyboard: read from the compositor
// (`hyprctl binds -j`, the binds that are really there: config/hypr/grassfield's bindings.lua, forwarding.lua and system.lua, and the
// person's own), named by the keys of the person's keyboard (keysigns.lua, scripts/dev/gen-key-signs.py).

// Key names in English; the Keyboard page shows each through qsTranslate("Bindings", name) (translateKeys).
const NAMES = {
    "SUPER": QT_TRANSLATE_NOOP("Bindings", "Super"), "CTRL": QT_TRANSLATE_NOOP("Bindings", "Ctrl"),
    "ALT": QT_TRANSLATE_NOOP("Bindings", "Alt"), "SHIFT": QT_TRANSLATE_NOOP("Bindings", "Shift"),
    "RETURN": QT_TRANSLATE_NOOP("Bindings", "Return"), "SPACE": QT_TRANSLATE_NOOP("Bindings", "Space"),
    "TAB": QT_TRANSLATE_NOOP("Bindings", "Tab"), "ESCAPE": QT_TRANSLATE_NOOP("Bindings", "Esc"),
    "UP": QT_TRANSLATE_NOOP("Bindings", "Up"), "DOWN": QT_TRANSLATE_NOOP("Bindings", "Down"),
    "LEFT": QT_TRANSLATE_NOOP("Bindings", "Left"), "RIGHT": QT_TRANSLATE_NOOP("Bindings", "Right"),
    "BACKSPACE": QT_TRANSLATE_NOOP("Bindings", "Backspace"), "DELETE": QT_TRANSLATE_NOOP("Bindings", "Delete"),
    "comma": QT_TRANSLATE_NOOP("Bindings", ","), "semicolon": QT_TRANSLATE_NOOP("Bindings", ";"), "slash": QT_TRANSLATE_NOOP("Bindings", "/"),
    "minus": QT_TRANSLATE_NOOP("Bindings", "-"), "equal": QT_TRANSLATE_NOOP("Bindings", "="),
    "bracketleft": QT_TRANSLATE_NOOP("Bindings", "["), "bracketright": QT_TRANSLATE_NOOP("Bindings", "]"),
    // The key above Tab, bound by keycode so that it works on every layout (grave on US, a different symbol on AZERTY).
    "code:49": QT_TRANSLATE_NOOP("Bindings", "Key above Tab"),
    "plus": "+", "colon": ":", "period": ".", "semicolon": ";", "grave": "`", "apostrophe": "'",
    "PRINT": QT_TRANSLATE_NOOP("Bindings", "Print Screen"),
    // The keys a person may give to an action (OwnShortcuts.js).
    "HOME": QT_TRANSLATE_NOOP("Bindings", "Home"), "END": QT_TRANSLATE_NOOP("Bindings", "End"),
    "PAGE_UP": QT_TRANSLATE_NOOP("Bindings", "Page Up"), "PAGE_DOWN": QT_TRANSLATE_NOOP("Bindings", "Page Down"),
    "mouse:272": QT_TRANSLATE_NOOP("Bindings", "Left Mouse Button"),
    "mouse:273": QT_TRANSLATE_NOOP("Bindings", "Right Mouse Button")
};

// The descriptions of the binds of config/hypr/grassfield (bindings.lua, forwarding.lua and system.lua), by the group the shortcut sheet shows them in,
// listed for translation: a description is shown through qsTranslate("Bindings", description) (an unlisted one stays in English, at
// the end). A plain string is one that is shown under another name (UI_NAMES).
// tests/unit/tst_settingsstore.qml checks that every description of the real session's binds is listed here.
const GROUPS = [
    {id: "apps", title: QT_TRANSLATE_NOOP("Bindings", "Apps"), items: [
        "Quit the application",
        QT_TRANSLATE_NOOP("Bindings", "Hide app"),
        "Switch application",
        "Switch to the previous application",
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
    {id: "commands", title: QT_TRANSLATE_NOOP("Bindings", "In the App"), items: [
        QT_TRANSLATE_NOOP("Bindings", "New"),
        QT_TRANSLATE_NOOP("Bindings", "Open"),
        QT_TRANSLATE_NOOP("Bindings", "Save"),
        QT_TRANSLATE_NOOP("Bindings", "New tab"),
        QT_TRANSLATE_NOOP("Bindings", "Find"),
        QT_TRANSLATE_NOOP("Bindings", "Print"),
        QT_TRANSLATE_NOOP("Bindings", "Reload"),
        "Settings of the application",
        "Zoom in in the application",
        "Zoom out in the application",
        "Actual size in the application",
        "Tab or view 1 to 9 in the application",
        QT_TRANSLATE_NOOP("Bindings", "Back"),
        QT_TRANSLATE_NOOP("Bindings", "Forward")
    ]},
    {id: "windows", title: QT_TRANSLATE_NOOP("Bindings", "Windows"), items: [
        QT_TRANSLATE_NOOP("Bindings", "Close window"),
        QT_TRANSLATE_NOOP("Bindings", "Minimize window"),
        QT_TRANSLATE_NOOP("Bindings", "Zoom (fill the screen)"),
        QT_TRANSLATE_NOOP("Bindings", "Full screen"),
        "Next window of the application",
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
        QT_TRANSLATE_NOOP("Bindings", "Go to Desktop 1 to 9"),
        QT_TRANSLATE_NOOP("Bindings", "Move the window to Desktop 1 to 9"),
        QT_TRANSLATE_NOOP("Bindings", "Bring plateau 1 to 4 forward"),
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
        "Center the window",
        QT_TRANSLATE_NOOP("Bindings", "Return the window to its previous size"),
        "Toggle floating/tiling",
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
        QT_TRANSLATE_NOOP("Bindings", "Screenshot of the screen"),
        QT_TRANSLATE_NOOP("Bindings", "Screenshot of a selection"),
        QT_TRANSLATE_NOOP("Bindings", "Screenshot and recording options"),
        QT_TRANSLATE_NOOP("Bindings", "Capture text from the screen"),
        QT_TRANSLATE_NOOP("Bindings", "Stop the screen recording"),
        QT_TRANSLATE_NOOP("Bindings", "Lock screen"),
        QT_TRANSLATE_NOOP("Bindings", "Focus the menu bar"),
        QT_TRANSLATE_NOOP("Bindings", "Focus the status menus"),
        QT_TRANSLATE_NOOP("Bindings", "Focus the Dock"),
        QT_TRANSLATE_NOOP("Bindings", "Turn Dock hiding on or off"),
        QT_TRANSLATE_NOOP("Bindings", "Turn the screen reader on or off"),
        QT_TRANSLATE_NOOP("Bindings", "Turn screen zoom on or off"),
        QT_TRANSLATE_NOOP("Bindings", "Zoom in"),
        QT_TRANSLATE_NOOP("Bindings", "Zoom out"),
        QT_TRANSLATE_NOOP("Bindings", "Turn the colour filter on or off"),
        QT_TRANSLATE_NOOP("Bindings", "Mute"),
        QT_TRANSLATE_NOOP("Bindings", "Volume up"),
        QT_TRANSLATE_NOOP("Bindings", "Volume down"),
        QT_TRANSLATE_NOOP("Bindings", "Brightness up"),
        QT_TRANSLATE_NOOP("Bindings", "Brightness down"),
        QT_TRANSLATE_NOOP("Bindings", "Keyboard brightness up"),
        QT_TRANSLATE_NOOP("Bindings", "Keyboard brightness down"),
        QT_TRANSLATE_NOOP("Bindings", "Displays"),
        // The caps of a keyboard or of the computer: not in the list (below), named here for a screen reader's sake and the tests'.
        QT_TRANSLATE_NOOP("Bindings", "Mute the microphone"),
        QT_TRANSLATE_NOOP("Bindings", "Play or pause"),
        QT_TRANSLATE_NOOP("Bindings", "Next track"),
        QT_TRANSLATE_NOOP("Bindings", "Previous track"),
        QT_TRANSLATE_NOOP("Bindings", "Keyboard light"),
        QT_TRANSLATE_NOOP("Bindings", "Turn the trackpad on or off"),
        QT_TRANSLATE_NOOP("Bindings", "Power button")
    ]}
];
const DESCRIPTIONS = GROUPS.reduce((all, g) => all.concat(g.items), []);

// Descriptions of the bindings file that carry an internal feature name (Space, Notification Center) are shown under
// their UI name (renamed 2026-10-18), and those the Grassfield lexicon renames under its word (cahier R-4.8.5,
// docs/design-system.md section 13: The Feed, Stop an App, Activity, app for application); the file itself keeps the internal wording.
const UI_NAMES = {
    "Next Space": QT_TRANSLATE_NOOP("Bindings", "Next Desktop"),
    "Move the window to the previous Space": QT_TRANSLATE_NOOP("Bindings", "Move the window to the previous Desktop"),
    "Move the window to the next Space": QT_TRANSLATE_NOOP("Bindings", "Move the window to the next Desktop"),
    "Previous Space": QT_TRANSLATE_NOOP("Bindings", "Previous Desktop"),
    "Notification Center": QT_TRANSLATE_NOOP("Bindings", "The Feed"),
    "Force Quit Applications": QT_TRANSLATE_NOOP("Bindings", "Stop an App"),
    "Activity Monitor": QT_TRANSLATE_NOOP("Bindings", "Activity"),
    "Center the window": QT_TRANSLATE_NOOP("Bindings", "Centre the window"),
    "Toggle floating/tiling": QT_TRANSLATE_NOOP("Bindings", "Switch between floating and tiled"),
    "Quit the application": QT_TRANSLATE_NOOP("Bindings", "Quit the app"),
    "Switch application": QT_TRANSLATE_NOOP("Bindings", "Switch app"),
    "Switch to the previous application": QT_TRANSLATE_NOOP("Bindings", "Switch to the previous app"),
    "Settings of the application": QT_TRANSLATE_NOOP("Bindings", "Settings of the app"),
    "Zoom in in the application": QT_TRANSLATE_NOOP("Bindings", "Zoom in in the app"),
    "Zoom out in the application": QT_TRANSLATE_NOOP("Bindings", "Zoom out in the app"),
    "Actual size in the application": QT_TRANSLATE_NOOP("Bindings", "Actual size in the app"),
    "Tab or view 1 to 9 in the application": QT_TRANSLATE_NOOP("Bindings", "Tab or view 1 to 9 in the app"),
    "Next window of the application": QT_TRANSLATE_NOOP("Bindings", "Next window of the app")
};

function uiName(description) {
    return UI_NAMES[description] !== undefined ? UI_NAMES[description] : description;
}

// The keys of the layouts, from the text of keysigns.lua: {"fr": {"15": ["-", "6"], ...}} for the layouts asked, [the sign alone, the
// one with Shift] by X keycode. A layout it does not know is left out (Bindings then names the keys as on a US keyboard).
function signs(text, layouts) {
    const out = {};
    const head = /codes = \{ ([0-9, ]+) \}/.exec(String(text));
    if (!head)
        return out;
    const codes = head[1].split(", ");
    for (const line of String(text).split("\n")) {
        const m = /^\{ "([^"]*)", "((?:[^"\\]|\\.)*)", "((?:[^"\\]|\\.)*)" \},$/.exec(line);
        if (!m)
            continue;
        const names = m[1].split(" ");
        for (const layout of layouts) {
            if (names.indexOf(layout) < 0)
                continue;
            const plain = Array.from(m[2].replace(/\\(.)/g, "$1")), shifted = Array.from(m[3].replace(/\\(.)/g, "$1"));
            const keys = {};
            codes.forEach((code, i) => keys[code] = [plain[i] ?? " ", shifted[i] ?? " "]);
            out[layout] = keys;
        }
    }
    return out;
}

// The name of a layout in keysigns.lua: "fr", "fr:bepo".
function layoutName(source) {
    return source && source.layout ? source.layout + (source.variant ? ":" + source.variant : "") : "";
}

// What is printed on the key `code` that a shortcut names: the digit on a digit key, though it takes Shift on some keyboards; the
// letter or the sign on any other.
function printed(code, keys) {
    const name = "code:" + code;
    if (NAMES[name] !== undefined)
        return NAMES[name];
    const pair = keys ? keys[String(code)] : undefined;
    if (!pair)
        return code >= 10 && code <= 19 ? String((code - 9) % 10) : name;
    const digit = pair.find(sign => /^[0-9]$/.test(sign));
    const sign = digit ?? (pair[0] !== " " ? pair[0] : pair[1]);
    return sign === " " ? name : sign.toUpperCase();
}

const SIGNS = {"minus": "-", "equal": "=", "plus": "+", "slash": "/", "comma": ",", "bracketleft": "[", "bracketright": "]", "colon": ":",
    "period": ".", "semicolon": ";"};
const MODIFIERS = [[64, "SUPER"], [4, "CTRL"], [8, "ALT"], [1, "SHIFT"]];
// The keypad's twins of the digit keys and of + and -: the same shortcut twice.
const KEYPAD = [79, 80, 81, 83, 84, 85, 87, 88, 89, 90];

// The shortcuts among the binds of the compositor (`reply`: the text of `hyprctl binds -j`): [{keys: "Super + Shift + Q", description}] in their
// order, each once. `keys`: the signs of the layout in use (signs()), null for an unknown one. Left out: what has no description (the application's
// own letters: the sheet says it in one sentence), releases (but Super alone, which opens Apps), the keypad's twins, and a sign that
// this layout does not give on a key alone (the key of the other layout, when there are two).
function fromBinds(reply, keys) {
    let list = [];
    try {
        list = JSON.parse(reply);
    } catch (e) {
        return [];
    }
    const out = [];
    const seen = {};
    const plain = keys ? Object.keys(keys).map(code => keys[code][0]) : null;
    for (const b of (Array.isArray(list) ? list : [])) {
        const description = typeof b.description === "string" ? b.description : "";
        const key = typeof b.key === "string" ? b.key : "";
        const code = b.keycode > 0 ? b.keycode : 0;
        if (description === "" || b.submap || (key === "" && code === 0) || /^(switch:|KP_)/.test(key) || KEYPAD.indexOf(code) >= 0)
            continue;
        const alone = /^Super_[LR]$/i.test(key) && description === "Apps";
        if (b.release === true && !alone)
            continue;
        const sign = SIGNS[key.toLowerCase()] ?? (/^[a-z]$/i.test(key) ? key.toLowerCase() : "");
        if (sign !== "" && plain !== null && plain.indexOf(sign) < 0)
            continue;
        const held = alone ? [] : MODIFIERS.filter(m => (b.modmask & m[0]) !== 0).map(m => NAMES[m[1]]);
        const name = held.concat([alone ? NAMES.SUPER : code > 0 ? printed(code, keys) : prettyKey(key)]).join(" + ");
        const id = name + "\u0000" + description;
        if (seen[id])
            continue;
        seen[id] = true;
        out.push({keys: name, description: description});
    }
    return out;
}

function prettyKey(token) {
    const t = token.trim();
    const name = NAMES[t] ?? NAMES[t.toUpperCase()] ?? NAMES[t.toLowerCase()];
    if (name !== undefined)
        return name;
    return t.length === 1 ? t.toUpperCase() : t;
}

// Keys that differ by their digit alone, as one: ["Super + 1", ... "Super + 9"] is "Super + 1…9", and a digit reached another way
// stays beside it. Runs of three or more.
function runs(keys) {
    const out = [];
    let at = 0;
    while (at < keys.length) {
        const m = /^(.*)([0-9])$/.exec(keys[at]);
        let end = at;
        while (m && end + 1 < keys.length && keys[end + 1] === m[1] + (Number(m[2]) + end + 1 - at))
            end++;
        if (end - at >= 2) {
            out.push({first: keys[at], last: keys[end].slice(m[1].length)});
            at = end + 1;
        } else {
            out.push({first: keys[at], last: ""});
            at++;
        }
    }
    return out;
}

// "Super + Shift + Q" with each key name passed through tr (the page's qsTranslate); other keys stay as they are.
function translateKeys(keys, tr) {
    return String(keys).split(" + ").map(k => tr(k)).join(" + ");
}

// Lower case without accents: what the sheet's search compares.
function plain(text) {
    return String(text).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
}

// The keys of one action of `list` (fromBinds()), as shown. The media keys are named by their caps: they are not shortcuts to learn.
function keysOf(list, description, tr, label) {
    return runs(list.filter(b => b.description === description && !/XF86/.test(b.keys)).map(b => b.keys)).map(k => shownKeys(k, tr, label));
}

// One of runs() as it is shown: "Super+1…9".
function shownKeys(run, tr, label) {
    return label(translateKeys(run.first, tr).split(" + ").join("+")) + (run.last !== "" ? "…" + run.last : "");
}

// Every action of `list` that has a key, by its description: {description: {title, keys: [text]}}, `tr` and `label` as rows() takes
// them. The Help sheet names the actions of its pages with it (shell/overlay/HelpPanel.qml).
function actions(list, tr, label) {
    const out = {};
    for (const b of list) {
        const keys = out[b.description] ? [] : keysOf(list, b.description, tr, label);
        if (keys.length > 0)
            out[b.description] = {title: tr(uiName(b.description)), keys: keys};
    }
    return out;
}

// The rows of the shortcut sheet: the shortcuts of `list` (fromBinds()) by group, in the order of GROUPS, several keys of one action in
// one row, only the rows holding every word of `query` (in the action, its keys or its group, as shown). `tr` translates a
// text of the "Bindings" context, `label` writes a shortcut ("Super+Shift+N") in the device's style. [{group, title, keys: [text]}].
function rows(list, query, tr, label) {
    const words = plain(query).split(/\s+/).filter(w => w !== "");
    const out = [];
    const groups = GROUPS.concat([{id: "other", title: "", items: null}]);
    for (const g of groups) {
        const names = g.items !== null ? g.items : list.map(b => b.description).filter((d, i, all) => DESCRIPTIONS.indexOf(d) < 0 && all.indexOf(d) === i);
        for (const description of names) {
            const keys = keysOf(list, description, tr, label);
            if (keys.length === 0)
                continue;
            const row = {group: tr(g.title), title: tr(uiName(description)), keys: keys};
            const text = plain([row.group, row.title].concat(keys).join(" "));
            if (words.every(w => text.indexOf(w) >= 0))
                out.push(row);
        }
    }
    return out;
}
