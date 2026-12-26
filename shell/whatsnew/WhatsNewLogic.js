.pragma library

// What's New (cahier des charges section 6.11; ADR-0033 d.8 and g; docs/specs/updates.md U40): after an update, one window
// presents the signed notes of the version now running: its title, the version, three new things and Continue. Absent or
// invalid notes: no window. Pure functions (tests/unit/tst_whatsnew.qml); the shell's WhatsNew.qml runs them.
//
// Where the notes come from: grassfield-update-check fetches grassfield-notes.json for an available Grassfield release and
// verifies its signature, schema and sizes (ADR-0033 d.8; it is not changed here, R12); the shell keeps its answer in
// software-update.json (`grassfield.notes`: the releases newer than the installed one, newest first, {version, date, notes:
// {en, fr}}). That answer goes once the release is installed (the next check finds nothing to offer), so while a release is
// offered its notes are kept in the shell's own whats-new.json (0600, state class, ADR-0020):
//   {version: 1, seen: "<version presented>", pending: {version, date, notes: {en, fr?}} | null}
// `pending` holds the notes of the release offered; once that release runs and its notes were not presented yet, the window
// shows them; Continue records the version in `seen` and drops `pending`. The version compared is the one people read
// (SoftwareUpdateLogic.displayVersion: "1.0.1", "1.0.0-rc10"), so a rebuild of the version running (a new pkgrel only)
// brings nothing new to present.

var MAX_ITEMS = 3;
// All of them, once asked for (Show All): far more lines than a release's notes have.
var MAX_LINES = 40;
// ADR-0033 g: at most 8000 characters a text (the checker refuses longer ones); a longer stored text is not ours. Characters
// are counted as the checker counts them, in code points (Python's len()), not in UTF-16 units (an emoji is one).
var MAX_TEXT = 8000;
// The longest whats-new.json this module writes: two texts of MAX_TEXT code points, each escaped by JSON.stringify to at most
// 12 characters ("\ud83c\udf3f" for one astral code point), plus the fields round them. A longer file is not ours.
var MAX_FILE = 2 * 12 * MAX_TEXT + 4096;

// The number of code points of a string (an astral character is one, as in the checker). The string iterator counts them;
// Qt's Array.from(string) does not (it gives UTF-16 units).
function codePoints(s) {
    return [...s].length;
}
// What the checker removes from a notes text before it stores it (grassfield-update-check UNSAFE, ADR-0033 d.8: control
// characters but the line feed, and the bidirectional formatting characters), and the Arabic letter mark it leaves: removed
// again from what whats-new.json holds, which any program of the user can write. Plain text only, always.
var UNSAFE = /[\u0000-\u0009\u000b-\u001f\u007f-\u009f\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]/g;

function safeText(s) {
    return s.replace(UNSAFE, "");
}
// One new thing: a line of the notes. A longer one is cut at a word and ends with an ellipsis (the window shows it whole as
// its accessible text up to this length).
var MAX_ITEM = 400;
// The forms the checker accepts (grassfield-update-check VERSION and DATE).
var VERSION = /^[0-9][0-9A-Za-z.+_]*-[1-9][0-9]*(\.[0-9]+)?$/;
var DATE = /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/;
// A shown version ("1.0.1", "1.0.0-rc10"), as SystemInfo reads it from VERSION.
var SHOWN = /^[0-9][0-9A-Za-z.+_-]{0,63}$/;
// The marks a line of the notes may start with: a dash, a bullet, an asterisk, a number ("1." or "1)").
var MARK = /^(?:[-*•–—]|[0-9]{1,2}[.)])\s+/;

function isObject(v) {
    return v !== null && typeof v === "object" && !Array.isArray(v);
}

function empty() {
    return {version: 1, seen: "", pending: null};
}

// A release's notes as stored: {version, date, notes: {en, fr?}}, or null when anything is off.
function release(r) {
    if (!isObject(r) || typeof r.version !== "string" || !VERSION.test(r.version) || typeof r.date !== "string" || !DATE.test(r.date))
        return null;
    if (!isObject(r.notes) || typeof r.notes.en !== "string" || codePoints(r.notes.en) > MAX_TEXT)
        return null;
    const notes = {en: safeText(r.notes.en)};
    if (notes.en === "")
        return null;
    if (typeof r.notes.fr === "string" && codePoints(r.notes.fr) <= MAX_TEXT && safeText(r.notes.fr) !== "")
        notes.fr = safeText(r.notes.fr);
    return {version: r.version, date: r.date, notes: notes};
}

// whats-new.json read back (its text): a valid state, or the empty one.
function parse(text) {
    if (typeof text !== "string" || text === "" || text.length > MAX_FILE)
        return empty();
    let o;
    try {
        o = JSON.parse(text);
    } catch (e) {
        return empty();
    }
    if (!isObject(o) || o.version !== 1)
        return empty();
    return {
        version: 1,
        seen: typeof o.seen === "string" && SHOWN.test(o.seen) ? o.seen : "",
        pending: release(o.pending)
    };
}

function serialize(state) {
    return JSON.stringify({version: 1, seen: state.seen, pending: state.pending}) + "\n";
}

// The new things of a release's text, up to `max` (three): its first lines that say something, without their list mark.
function items(text, max) {
    if (typeof text !== "string")
        return [];
    const out = [];
    for (const raw of text.split("\n")) {
        let line = raw.replace(/\s+/g, " ").trim().replace(MARK, "").trim();
        if (line === "")
            continue;
        // Cut in code points (never half of a surrogate pair), at the last space of the kept part when there is one far enough.
        const points = [...line];
        if (points.length > MAX_ITEM) {
            const head = points.slice(0, MAX_ITEM - 1).join("");
            const cut = head.lastIndexOf(" ");
            line = (cut > head.length / 2 ? head.substring(0, cut) : head) + "…";
        }
        out.push(line);
        if (out.length === (max || MAX_ITEMS))
            break;
    }
    return out;
}

// The text of the session's language: French when the UI is French and the release has it, English otherwise.
function textFor(notes, language) {
    const french = String(language || "").indexOf("fr") === 0;
    return french && typeof notes.fr === "string" && notes.fr !== "" ? notes.fr : notes.en;
}

// The state once the software-update file says something new. `success`: its last successful answer
// (SoftwareUpdateLogic.lastSuccess). Only an answer that offers a Grassfield release changes it: `pending` becomes that
// release's notes when they are there and valid and were not presented yet, else nothing (absent or invalid notes are never
// shown). An answer that offers none (up to date, which is what a check finds right after the update) keeps `pending`.
// Returns the same object when nothing changes.
function capture(state, success, displayVersion) {
    if (!isObject(success) || !isObject(success.grassfield))
        return state;
    const available = success.grassfield.available;
    if (typeof available !== "string" || available === "")
        return state;
    const list = Array.isArray(success.grassfield.notes) ? success.grassfield.notes : [];
    let found = null;
    for (const r of list) {
        if (isObject(r) && r.version === available) {
            found = release(r);
            break;
        }
    }
    const shown = found ? displayVersion(found.version) : "";
    const next = found && shown !== state.seen && items(found.notes.en).length > 0 ? found : null;
    if (JSON.stringify(next) === JSON.stringify(state.pending))
        return state;
    return {version: 1, seen: state.seen, pending: next};
}

// What the window shows now, or null when it does not show: `running` is the version this session runs (SystemInfo).
// {version: shown version, date, items: [1 to 3 strings], all: [every line, those three first]}.
function due(state, running, language, displayVersion) {
    if (!state || !state.pending || typeof running !== "string" || !SHOWN.test(running) || running === state.seen)
        return null;
    if (displayVersion(state.pending.version) !== running)
        return null;
    const all = items(textFor(state.pending.notes, language), MAX_LINES);
    return all.length > 0 ? {version: running, date: state.pending.date, items: all.slice(0, MAX_ITEMS), all: all} : null;
}

// Continue: the version is presented; its notes are not kept.
function presented(state, running) {
    return {version: 1, seen: running, pending: null};
}
