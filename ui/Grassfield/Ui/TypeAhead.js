.pragma library

// Type to select (pure functions, unit-tested in tests/unit/tst_typeahead.qml): typing the first letters of a row selects it in a
// menu, a list or a file view (keyboard access, R-8.3; docs/design-system.md section 8, "Type to select"). Keystrokes closer than
// the reset delay (Tokens.controlTypeAheadResetMs) build one prefix; a pause starts a new one. Repeating one letter steps
// through the rows that start with it.

// The prefix after `text` was typed `elapsedMs` after the previous keystroke.
function extend(buffer, text, elapsedMs, resetMs) {
    return elapsedMs > resetMs || buffer === undefined || buffer === null ? text : buffer + text;
}

// Whether a key event's text starts or extends a type-ahead: one printable character, and `chord` false (the caller passes
// whether Ctrl, Alt or Super is held: a shortcut, not a letter). Space only extends a prefix already begun (alone it keeps its
// own meaning: activate, toggle).
function accepts(text, chord, buffering) {
    if (typeof text !== "string" || text.length !== 1 || chord)
        return false;
    if (text === " ")
        return buffering === true;
    return text >= " " && text !== "\u007f";
}

// Without case and without accents, as every search of the session (SearchIndex.fold, ADR-0080): "eg" finds "Égypte", "oe" finds
// "Œuvres".
function fold(s) {
    return String(s).toLocaleLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").normalize("NFC").replace(/œ/g, "oe").replace(/æ/g, "ae");
}

function normalize(s) {
    return fold(s).trim();
}

// The prefix to look for: a run of one letter ("aaa") looks for that letter alone, so repeating it steps through its rows. A space
// typed after a word stays ("new " does not find "Newton").
function needle(buffer) {
    const b = fold(buffer).replace(/^\s+/, "");
    if (b.length > 1 && b.split("").every(c => c === b[0]))
        return b[0];
    return b;
}

// Whether the letters typed look for one letter alone: the search then starts after the current row.
function stepping(buffer) {
    return needle(buffer).length === 1;
}

// Index of the row to select for `buffer`, or -1. `labels`: the rows' texts (null or undefined for a row that cannot be selected:
// a separator, a header, a disabled row); `current`: the selected row (-1: none). A fresh one-letter prefix, or a repeated
// letter, starts after the current row so the same letter moves on; a longer prefix starts at the current row, which keeps the
// selection while it still matches. The search wraps around.
function find(labels, buffer, current) {
    const n = labels ? labels.length : 0;
    const want = needle(buffer);
    if (n === 0 || want === "")
        return -1;
    const start = current < 0 ? 0 : (stepping(buffer) ? current + 1 : current);
    for (let k = 0; k < n; k++) {
        const i = (start + k) % n;
        const label = labels[i];
        if (label === null || label === undefined)
            continue;
        if (normalize(label).startsWith(want))
            return i;
    }
    return -1;
}

// One keystroke against a list, for a host that keeps `state` ({buffer, time}; null to start): returns {taken, buffer, time,
// index}. `taken` false: the key is not a type-ahead (the host handles it); `index` -1: no row begins with the prefix (the host
// keeps its selection). `now` and `resetMs` in ms (Tokens.controlTypeAheadResetMs).
function key(state, text, chord, labels, current, now, resetMs) {
    const buffer = state && typeof state.buffer === "string" ? state.buffer : "";
    const time = state && typeof state.time === "number" ? state.time : 0;
    const buffering = buffer !== "" && now - time <= resetMs;
    if (!accepts(text, chord, buffering))
        return {taken: false, buffer: buffer, time: time, index: -1};
    const next = buffering ? buffer + text : text;
    return {taken: true, buffer: next, time: now, index: find(labels, next, current)};
}
