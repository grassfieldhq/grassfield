.pragma library

// Search's detail view (ADR-0067 P11, ADR-0094 slice 1; docs/specs/command-palette.md section 3.7): a text a row opened, shown
// beside the results. The levels form a stack: a level opened from another one covers it, Esc and Backspace in the empty field go
// back one level. Pure functions, unit-tested (tests/unit/tst_searchdetails.qml); Search.qml holds the stack and runs the actions,
// DetailPane.qml draws the top level.
//
// A level: {id, title, subtitle, picture, text, state, message, quotesTitle, quotes, actions}.
//   picture  a PNG held in memory, in base64, "" for none: shown over the text;
//   state    "waiting" (nothing to show yet: the horizon line runs), "done" or "failed";
//   text     what is read, always drawn as plain text (PV-8);
//   message  a sentence of Grassfield's own under the text ("Waiting for an answer…", why it failed), "" for none;
//   quotes   [{head, text}]: passages of a file under the text, each under the line that says where it is; quotesTitle: a sentence of
//            Grassfield's own over them;
//   actions  [{id, text}], the first one is what Return does; "copy" is run by Search.qml itself.

// Qt.Key_* and Qt.*Modifier values (a .pragma library sees no QML enums).
var KEY = {
    escape: 0x01000000,
    tab: 0x01000001,
    backtab: 0x01000002,
    backspace: 0x01000003,
    ret: 0x01000004,
    enter: 0x01000005,
    home: 0x01000010,
    end: 0x01000011,
    up: 0x01000013,
    down: 0x01000015,
    pageUp: 0x01000016,
    pageDown: 0x01000017,
    space: 0x20,
    c: 0x43
};
var SHIFT = 0x02000000;
var CTRL = 0x04000000;
var ALT = 0x08000000;
var META = 0x10000000;

var STATES = ["waiting", "done", "failed"];

// The longest text a level holds, in UTF-16 units: a longer one is cut there (a pane of text is read, not a file; the whole of it
// is laid out by one Text item). The same 64 KiB as the clipboard's preview (docs/specs/clipboard.md CB-11).
var MAX_TEXT = 65536;

// A text cut to MAX_TEXT, never between the two halves of a surrogate pair. Line breaks and tabs are kept, a carriage return ends
// a line like a line feed, every other control character and the bidirectional overrides are dropped: they draw nothing or
// reorder what is read. So are the signs that never show, with which a whole sentence can hide in a text: spaces of no width, tags,
// the variants beyond the two of the emoji. The two joiners stay: scripts and emoji are written with them.
function cleanText(text) {
    let s = typeof text === "string" ? text : "";
    s = s.replace(/\r\n?/g, "\n").replace(/[\u0000-\u0008\u000b-\u001f\u007f-\u009f\u00ad\u180e\u200b\u200e\u200f\u202a-\u202e\u2060-\u206f\ufe00-\ufe0d\ufeff\ufff9-\ufffb]|\udb40[\udc00-\udfff]/g, "");
    if (s.length <= MAX_TEXT)
        return s;
    const last = s.charCodeAt(MAX_TEXT - 1);
    return s.slice(0, last >= 0xd800 && last <= 0xdbff ? MAX_TEXT - 1 : MAX_TEXT);
}

function _line(s) {
    return cleanText(s).replace(/\s+/g, " ").trim();
}

function _actions(list) {
    return (Array.isArray(list) ? list : []).filter(a => !!a && typeof a.id === "string" && a.id !== "" && typeof a.text === "string" && a.text !== "")
        .map(a => ({id: a.id, text: a.text}));
}

// `v` when it is a PNG in base64, else "". Never an address: a level cannot make the shell open a file or a page. `was`: the one the level
// has already, which is not read again.
function picture(v, was) {
    return typeof v === "string" && (v === was || v.startsWith("iVBORw0KGgo") && /^[A-Za-z0-9+\/]+={0,2}$/.test(v)) ? v : "";
}

// The same list again is not read again: the text over it can grow many times a second.
function _quotes(list, was) {
    if (was && list === was.quotes)
        return list;
    return (Array.isArray(list) ? list : []).map(q => ({head: _line(q ? q.head : ""), text: cleanText(q ? q.text : "")})).filter(q => q.text !== "");
}

function _level(raw, was) {
    return {
        id: raw.id,
        title: _line(raw.title),
        subtitle: _line(raw.subtitle),
        picture: picture(raw.picture, was ? was.picture : ""),
        text: cleanText(raw.text),
        state: STATES.indexOf(raw.state) >= 0 ? raw.state : "done",
        message: _line(raw.message),
        quotesTitle: _line(raw.quotesTitle),
        quotes: _quotes(raw.quotes, was),
        actions: _actions(raw.actions)
    };
}

function _valid(raw) {
    return !!raw && typeof raw === "object" && typeof raw.id === "string" && raw.id !== "" && _line(raw.title) !== "";
}

// The level shown, null when none is open.
function top(stack) {
    return Array.isArray(stack) && stack.length > 0 ? stack[stack.length - 1] : null;
}

// The stack with `raw` on top. A level whose id is already open takes that level's place and closes what covered it, so asking
// again never piles up. A level without an id or a title leaves the stack as it is.
function push(stack, raw) {
    const list = Array.isArray(stack) ? stack : [];
    if (!_valid(raw))
        return list;
    const at = list.findIndex(l => l.id === raw.id);
    return (at < 0 ? list : list.slice(0, at)).concat([_level(raw)]);
}

// The stack without its top level.
function pop(stack) {
    return Array.isArray(stack) ? stack.slice(0, -1) : [];
}

// The stack with `patch` applied to the level `id`. An id that is not open changes nothing (the same array comes back): an answer
// that arrives after its level closed is dropped.
function update(stack, id, patch) {
    const list = Array.isArray(stack) ? stack : [];
    const at = list.findIndex(l => l.id === id);
    if (at < 0 || !patch || typeof patch !== "object")
        return list;
    const next = _level(Object.assign({}, list[at], patch, {id: id}), list[at]);
    if (next.title === "")
        next.title = list[at].title;
    return list.slice(0, at).concat([next], list.slice(at + 1));
}

// The key of the field while a detail view is open. `ringed`: the keyboard ring is on one of the level's buttons. Returns:
//   "back"                   Esc; Backspace in the empty field: one level back (Esc on a button goes back to the field first);
//   "field"                  Esc while a button is ringed;
//   "primary"                Return: the level's first action (none while it is waiting);
//   "press"                  Return or Space on the ringed button;
//   "next", "previous"       Tab, Shift+Tab: the level's buttons, then the field again;
//   "copy"                   Ctrl+C with nothing selected in the field;
//   "up", "down", "pageUp", "pageDown", "start", "end"   the arrows, Page Up/Down, Ctrl+Home/End: the text scrolls;
//   ""                       not a key of this table: it belongs to the field (typing closes the view: Search.setQuery).
function keyAction(key, modifiers, fieldEmpty, fieldSelection, ringed) {
    const mods = Number(modifiers) & (SHIFT | CTRL | ALT | META);
    if (key === KEY.backtab)
        return mods === 0 || mods === SHIFT ? "previous" : "";
    if (key === KEY.tab)
        return mods === 0 ? "next" : mods === SHIFT ? "previous" : "";
    if (mods === CTRL) {
        switch (key) {
        case KEY.c:
            return fieldSelection ? "" : "copy";
        case KEY.home:
            return "start";
        case KEY.end:
            return "end";
        }
        return "";
    }
    if (mods !== 0)
        return "";
    switch (key) {
    case KEY.escape:
        return ringed ? "field" : "back";
    case KEY.backspace:
        return fieldEmpty ? "back" : "";
    case KEY.ret:
    case KEY.enter:
        return ringed ? "press" : "primary";
    case KEY.space:
        return ringed ? "press" : "";
    case KEY.up:
        return "up";
    case KEY.down:
        return "down";
    case KEY.pageUp:
        return "pageUp";
    case KEY.pageDown:
        return "pageDown";
    }
    return "";
}

// The ringed button after Tab (`dir` 1) or Shift+Tab (-1) among `count`: the field (-1), then the buttons in order, then the field.
function stepAction(index, count, dir) {
    const n = Math.max(0, Math.floor(Number(count)) || 0) + 1;
    return ((Number(index) + 1 + dir) % n + n) % n - 1;
}

// Where the text goes for a scroll action: `y` the view's place, `view` its height, `content` the text's, `line` one line's.
function scrollTo(action, y, view, content, line) {
    const last = Math.max(0, content - view);
    let to = y;
    switch (action) {
    case "up":
        to = y - line;
        break;
    case "down":
        to = y + line;
        break;
    case "pageUp":
        to = y - Math.max(line, view - line);
        break;
    case "pageDown":
        to = y + Math.max(line, view - line);
        break;
    case "start":
        to = 0;
        break;
    case "end":
        to = last;
        break;
    }
    return Math.max(0, Math.min(last, to));
}
