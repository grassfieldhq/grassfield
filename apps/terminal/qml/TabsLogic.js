.pragma library

// Pure helpers of the Terminal's tab strip (docs/specs/terminal.md TM2; unit tested in tests/unit/tst_terminallogic.qml): the same slots
// as Files' (apps/files/qml/TabsLogic.js), whose strip this one is a copy of until the family has one.

// The MIME type of a dragged tab: "<process id>:<tab id>". A drop from another process is refused: its panes are that process's.
const tabMimeType = "application/x-grassfield-terminal-tab";

// The current index after closing tab `closed` of `count` tabs (the left neighbour takes over).
function indexAfterClose(current, closed, count) {
    const remaining = count - 1;
    if (remaining <= 0)
        return 0;
    const next = current >= closed && current > 0 ? current - 1 : current;
    return Math.min(next, remaining - 1);
}

// Width of one tab when `slots` equal tabs share `trackWidth`.
function tabWidth(trackWidth, slots) {
    return slots > 0 ? Math.max(0, trackWidth / slots) : trackWidth;
}

// The slot (0 .. slots - 1) under `x` in a track of `slots` equal tabs of `width`.
function slotAt(x, width, slots) {
    if (slots <= 0 || width <= 0)
        return 0;
    return Math.max(0, Math.min(slots - 1, Math.floor(x / width)));
}

// The slot tab `index` is drawn in while a tab is dragged. `from`: the dragged tab of this strip (-1: none); `to`: the slot a
// dragged tab hovers in this strip (-1: none).
function visualSlot(index, from, to) {
    if (to < 0)
        return from >= 0 && index > from ? index - 1 : index;
    if (from < 0)
        return index >= to ? index + 1 : index;
    if (index === from)
        return to;
    if (from < to && index > from && index <= to)
        return index - 1;
    if (to < from && index >= to && index < from)
        return index + 1;
    return index;
}

// `list` with the item at `from` moved to `to` (indices of the result).
function moved(list, from, to) {
    const out = list.slice();
    if (from < 0 || from >= out.length)
        return out;
    const item = out.splice(from, 1)[0];
    out.splice(Math.max(0, Math.min(to, out.length)), 0, item);
    return out;
}

// The panes of several tabs, in their order (Qt's JavaScript has no flatMap).
function sessionsOf(tabs) {
    return tabs.reduce((all, t) => all.concat(t.sessions), []);
}

// "<pid>:<id>" -> the tab id, or -1 when the text is not a tab of process `pid`.
function tabIdFrom(text, pid) {
    const m = /^(\d+):(\d+)$/.exec(String(text));
    if (!m || Number(m[1]) !== pid)
        return -1;
    return Number(m[2]);
}
