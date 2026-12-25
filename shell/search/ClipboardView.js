.pragma library

// Search's Clipboard view (ADR-0034, docs/specs/clipboard.md CB-5 to CB-12 and CB-15): which items a query shows, the kind a
// row names, the keys, the row menu and where the selection goes after a delete. Pure functions, unit-tested
// (tests/unit/tst_clipboard.qml); Search.qml and SearchPanel.qml run them and translate what the user reads.

// Qt.Key_* and Qt.*Modifier values (a .pragma library sees no QML enums).
var KEY = {
    escape: 0x01000000,
    tab: 0x01000001,
    backtab: 0x01000002,
    backspace: 0x01000003,
    ret: 0x01000004,
    enter: 0x01000005,
    up: 0x01000013,
    down: 0x01000015,
    f10: 0x01000039,
    menu: 0x01000055,
    space: 0x20,
    four: 0x34,
    c: 0x43,
    p: 0x50,
    y: 0x59
};
var SHIFT = 0x02000000;
var CTRL = 0x04000000;
var ALT = 0x08000000;
var META = 0x10000000;

// The items a query shows, in the order the helper keeps them (pinned first, newest pin first, then newest copy first).
// matchIds: null for every item (an empty query), else the ids of the helper's search (the order of `items` is kept).
function visible(items, matchIds) {
    const list = Array.isArray(items) ? items : [];
    if (matchIds === null || matchIds === undefined)
        return list.slice();
    const wanted = {};
    for (const id of matchIds)
        wanted[id] = true;
    return list.filter(it => wanted[it.id] === true);
}

// What a row says its item is: "formatted" (text with HTML or RTF), "text", "image", "files" (one) or "items" (several
// files, "%1 Items").
function kindKey(item) {
    if (!item)
        return "text";
    if (item.kind === "image")
        return "image";
    if (item.kind === "files")
        return (Number(item.files) || 0) > 1 ? "items" : "files";
    return item.formatted === true ? "formatted" : "text";
}

// The image format a row names ("PNG image"), from the item's MIME types; "" when none is known.
function imageFormat(item) {
    const mimes = item && Array.isArray(item.mimes) ? item.mimes : [];
    if (mimes.indexOf("image/png") >= 0)
        return "PNG";
    if (mimes.indexOf("image/jpeg") >= 0)
        return "JPEG";
    if (mimes.indexOf("image/webp") >= 0)
        return "WebP";
    return "";
}

// Whether "Paste as Plain Text" means something for the item: text that has a formatted part.
function hasPlainVariant(item) {
    return !!item && item.kind === "text" && item.formatted === true;
}

// The forms Paste As › offers for the item (ADR-0079 section 3.3), as ClipboardLogic.FORMS names them; none for an image or files.
// Markdown needs the HTML part it is made from. Indented JSON is offered for a text that begins as an object or a list: the
// helper, which has the whole text, says when it is not JSON after all.
function forms(item) {
    if (!item || item.kind !== "text")
        return [];
    const out = ["one-line", "upper", "lower"];
    if (Array.isArray(item.mimes) && item.mimes.indexOf("text/html") >= 0)
        out.push("markdown");
    if (/^[{\[]/.test(String(item.excerpt || "")))
        out.push("json");
    return out;
}

// A key in the field while the Clipboard view is shown (the keyboard table of docs/specs/clipboard.md). Returns the action:
// paste, pastePlain, copy, pin, menu, delete, preview, leave, up, down, escape, more, or "" (the field handles the key: typing,
// a selected query text copied with Ctrl+C, the caret).
function keyAction(key, modifiers, fieldEmpty, fieldHasSelection) {
    const mods = Number(modifiers) & (SHIFT | CTRL | ALT | META);
    const shift = (mods & SHIFT) !== 0;
    switch (key) {
    case KEY.ret:
    case KEY.enter:
        if (mods === 0)
            return "paste";
        return mods === SHIFT ? "pastePlain" : "";
    case KEY.up:
        return mods === 0 ? "up" : "";
    case KEY.down:
        return mods === 0 ? "down" : "";
    case KEY.escape:
        return "escape";
    case KEY.tab:
        return shift ? "" : "more";
    case KEY.c:
        return mods === CTRL && !fieldHasSelection ? "copy" : "";
    case KEY.p:
        return mods === CTRL ? "pin" : "";
    case KEY.y:
        return mods === CTRL ? "preview" : "";
    case KEY.menu:
        return mods === 0 ? "menu" : "";
    case KEY.f10:
        return mods === SHIFT ? "menu" : "";
    case KEY.space:
        return mods === 0 && fieldEmpty ? "preview" : "";
    case KEY.backspace:
        if (!fieldEmpty)
            return "";
        if (mods === CTRL)
            return "delete";
        return mods === 0 ? "leave" : "";
    }
    return "";
}

// The 4 key's place on the keyboard (its xkb keycode, evdev KEY_4 + 8, what forwarding.lua names `code:13`).
var FOUR_SCAN_CODE = 13;

// Whether a key opens the Clipboard view from Search's results view: ⌘4 (Super+4, forwarded as Ctrl+4) in the field. The key
// is matched by its place as well as by its symbol, so that one key opens the view on every layout (R-7.6: the shortcut follows
// Super, whatever the layout): forwarding.lua sends the physical key, which types an apostrophe on a French AZERTY layout (Qt
// then reports Key_Apostrophe with scan code 13).
function opensView(key, modifiers, scanCode) {
    const mods = Number(modifiers) & (SHIFT | CTRL | ALT | META);
    return (key === KEY.four || Number(scanCode) === FOUR_SCAN_CODE) && (mods === CTRL || mods === META);
}

// The selection after the row at `index` was deleted from a list of `count` rows (before the delete): the next row, or the
// new last one; -1 when the list is empty.
function selectionAfterRemove(count, index) {
    const left = Math.max(0, Number(count) - 1);
    if (left === 0)
        return -1;
    return Math.max(0, Math.min(Number(index), left - 1));
}

// The row menu (docs/specs/clipboard.md: Paste, Copy, Delete Item, Paste as Plain Text for formatted text, Paste As › for any
// text, and Pin or Unpin). Ids only: SearchPanel.qml names them.
function menuIds(item) {
    if (!item)
        return [];
    const ids = ["paste"];
    if (hasPlainVariant(item))
        ids.push("pastePlain");
    if (forms(item).length > 0)
        ids.push("pasteAs");
    ids.push("copy", "-", item.pinned === true ? "unpin" : "pin", "-", "delete");
    return ids;
}

// Where the item preview (CB-11) stands: never over the results panel (UI audit 2026-12-09, 10.4; R-8.5). Beside the panel on
// its right, `gap` from it and `edge` from the window's edge, at most `maxWidth` wide, narrowed to the room there; when that
// room is under `minWidth`, under the panel, as wide as it, down to `edge` from the window's bottom (at most `maxWidth` tall).
// `panel` is {x, y, w, h} in the window; `minHeight` is the least height beside the panel. Returns {x, y, w, h, beside}.
// (1366 wide: a 520 panel at 423 leaves 1366 - 16 - 954 = 396 beside it.)
function previewPlace(winWidth, winHeight, panel, gap, edge, maxWidth, minWidth, minHeight) {
    const right = panel.x + panel.w + gap;
    const room = Number(winWidth) - edge - right;
    if (room >= minWidth)
        return {x: right, y: panel.y, w: Math.min(maxWidth, room), h: Math.max(panel.h, minHeight), beside: true};
    const top = panel.y + panel.h + gap;
    const height = Math.max(0, Math.min(maxWidth, Number(winHeight) - edge - top));
    return {x: panel.x, y: top, w: panel.w, h: height, beside: false};
}
