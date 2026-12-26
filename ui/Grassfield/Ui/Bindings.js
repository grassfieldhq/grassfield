.pragma library

// Read-only parser for the Grassfield bindings file (config/hypr/grassfield/bindings.lua), shared by the shell's shortcut sheet
// (Super+/) and Settings > Keyboard:
// extracts the literal `bind("KEYS", "Description", ...)` lines (and the `word_key(...)` lines of forwarding.lua). Loops and computed keys are skipped.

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
    // The keys a person may give to an action (OwnShortcuts.js).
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

// Lower case without accents: what the sheet's search compares.
function plain(text) {
    return String(text).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
}

// Every action of the bindings `text`, by its description there: {description: {title, keys: [text]}}, `tr` and `label` as rows() takes
// them. The Help sheet names the actions of its pages with it (shell/overlay/HelpPanel.qml).
function actions(text, tr, label) {
    const list = parse(text);
    const out = {};
    for (const b of list) {
        if (/XF86/.test(b.keys))
            continue;
        const key = label(translateKeys(b.keys, tr).split(" + ").join("+"));
        if (out[b.description])
            out[b.description].keys.push(key);
        else
            out[b.description] = {title: tr(uiName(b.description)), keys: [key]};
    }
    return out;
}

// The rows of the shortcut sheet: the shortcuts of `list` (parse()) by group, in the order of GROUPS, several keys of one action in
// one row, only the rows holding every word of `query` (in the action, its keys or its group, as shown). `tr` translates a
// text of the "Bindings" context, `label` writes a shortcut ("Super+Shift+N") in the device's style. [{group, title, keys: [text]}].
function rows(list, query, tr, label) {
    const words = plain(query).split(/\s+/).filter(w => w !== "");
    const out = [];
    const groups = GROUPS.concat([{id: "other", title: "", items: null}]);
    for (const g of groups) {
        const names = g.items !== null ? g.items : list.map(b => b.description).filter((d, i, all) => DESCRIPTIONS.indexOf(d) < 0 && all.indexOf(d) === i);
        for (const description of names) {
            // The media keys are named by their caps: they are not shortcuts to learn.
            const keys = list.filter(b => b.description === description && !/XF86/.test(b.keys))
                .map(b => label(translateKeys(b.keys, tr).split(" + ").join("+")));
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
