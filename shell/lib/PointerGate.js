.pragma library

// Whether the pointer really moved. Search selects the row under the pointer, and the Overview the window under it, when the pointer moves,
// never when a row or a window comes under a pointer at rest: the toolkit also reports a "position changed" on a row that appears, scrolls or is rebuilt under a
// still pointer (the panel opening there, results arriving while typing), and Return would then open that row instead of
// the best result. Pure (tests/unit/tst_searchpointer.qml).

// Less than this in both directions is the same place (positions are mapped through items and may differ by a fraction).
const SLACK = 0.5;

// `last`: the position seen before ({x, y} in the window), or null when none was seen since the panel opened. A first
// position is never a move: it is where the pointer already was.
function moved(last, x, y) {
    if (last === null || last === undefined)
        return false;
    return Math.abs(x - last.x) > SLACK || Math.abs(y - last.y) > SLACK;
}
