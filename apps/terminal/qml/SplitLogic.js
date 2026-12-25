.pragma library

// The panes of a tab as a tree, pure functions (docs/specs/terminal.md TM3; unit tested in tests/unit/tst_terminallogic.qml). A tree is
// a pane {id} (its session) or a split {direction: "row" (side by side) or "column" (one above the other), ratio, first, second};
// null has no pane. Nothing here changes a tree: each function gives a new one.

function pane(id) {
    return {id: id};
}

// The panes from the first to the last, in reading order.
function ids(tree) {
    if (!tree)
        return [];
    return tree.direction ? ids(tree.first).concat(ids(tree.second)) : [tree.id];
}

// Pane `id` cut in two: `added` takes the right or the lower half.
function split(tree, id, direction, added) {
    if (!tree)
        return pane(added);
    if (tree.direction)
        return withParts(tree, split(tree.first, id, direction, added), split(tree.second, id, direction, added));
    return tree.id === id ? {direction: direction, ratio: 0.5, first: tree, second: pane(added)} : tree;
}

// Without pane `id`: what shared its split takes its place.
function remove(tree, id) {
    if (!tree)
        return null;
    if (!tree.direction)
        return tree.id === id ? null : tree;
    const first = remove(tree.first, id), second = remove(tree.second, id);
    return first && second ? withParts(tree, first, second) : first || second;
}

function withParts(tree, first, second) {
    return first === tree.first && second === tree.second ? tree : {direction: tree.direction, ratio: tree.ratio, first: first, second: second};
}

// Where each pane and each divider goes in `area` {x, y, width, height}. `line`: a divider's thickness; `least`: {width, height}
// of a pane, held while there is room for it; `snap`: rounds a length to whole device pixels. A divider's `path` ("1", "12"…:
// first or second at each step from the root) names it for setRatio.
function layout(tree, area, line, least, snap) {
    const out = {panes: [], dividers: []};
    place(tree, area, line, least, snap, "", out);
    return out;
}

function place(tree, area, line, least, snap, path, out) {
    if (!tree)
        return;
    if (!tree.direction) {
        out.panes.push({id: tree.id, x: area.x, y: area.y, width: area.width, height: area.height});
        return;
    }
    const row = tree.direction === "row";
    const room = Math.max(0, (row ? area.width : area.height) - line);
    const firstLeast = need(tree.first, tree.direction, line, least), secondLeast = need(tree.second, tree.direction, line, least);
    let size = room * tree.ratio;
    if (firstLeast + secondLeast <= room)
        size = Math.max(firstLeast, Math.min(room - secondLeast, size));
    size = snap(size);
    const first = row ? {x: area.x, y: area.y, width: size, height: area.height} : {x: area.x, y: area.y, width: area.width, height: size};
    const second = row ? {x: area.x + size + line, y: area.y, width: room - size, height: area.height}
                       : {x: area.x, y: area.y + size + line, width: area.width, height: room - size};
    out.dividers.push({
        path: path, direction: tree.direction, start: row ? area.x : area.y, room: room,
        x: row ? area.x + size : area.x, y: row ? area.y : area.y + size, width: row ? line : area.width, height: row ? area.height : line
    });
    place(tree.first, first, line, least, snap, path + "1", out);
    place(tree.second, second, line, least, snap, path + "2", out);
}

// The least room a tree needs along `direction`.
function need(tree, direction, line, least) {
    if (!tree.direction)
        return direction === "row" ? least.width : least.height;
    const first = need(tree.first, direction, line, least), second = need(tree.second, direction, line, least);
    return tree.direction === direction ? first + line + second : Math.max(first, second);
}

// The split at `path` with its first part at `ratio`.
function setRatio(tree, path, ratio) {
    if (!tree || !tree.direction)
        return tree;
    if (path === "")
        return {direction: tree.direction, ratio: Math.max(0, Math.min(1, ratio)), first: tree.first, second: tree.second};
    return path[0] === "1" ? withParts(tree, setRatio(tree.first, path.slice(1), ratio), tree.second)
                           : withParts(tree, tree.first, setRatio(tree.second, path.slice(1), ratio));
}

// The path of the closest split of `direction` round pane `id`, null for none.
function splitRound(tree, id, direction) {
    if (!tree || !tree.direction)
        return null;
    const inFirst = ids(tree.first).indexOf(id) >= 0;
    if (!inFirst && ids(tree.second).indexOf(id) < 0)
        return null;
    const inner = splitRound(inFirst ? tree.first : tree.second, id, direction);
    if (inner !== null)
        return (inFirst ? "1" : "2") + inner;
    return tree.direction === direction ? "" : null;
}

// The resize keys: the divider closest to pane `id` moves `step` towards `side` ("left", "right", "up", "down"). `placed`: the
// layout on screen, so that a divider held by a pane's least size starts from where it is.
function resized(tree, id, side, step, placed) {
    const across = side === "left" || side === "right";
    const path = splitRound(tree, id, across ? "row" : "column");
    const divider = path === null ? undefined : placed.dividers.find(d => d.path === path);
    if (!divider || divider.room <= 0)
        return tree;
    const at = (across ? divider.x : divider.y) - divider.start;
    return setRatio(tree, path, (at + (side === "right" || side === "down" ? step : -step)) / divider.room);
}

// Every pane of a run of splits in one direction as large as the others.
function equalized(tree) {
    if (!tree || !tree.direction)
        return tree;
    const first = share(tree.first, tree.direction), second = share(tree.second, tree.direction);
    return {direction: tree.direction, ratio: first / (first + second), first: equalized(tree.first), second: equalized(tree.second)};
}

function share(tree, direction) {
    return tree.direction === direction ? share(tree.first, direction) + share(tree.second, direction) : 1;
}

// The pane next to `id` on `side`, among those `placed` on screen: the one that faces most of it, the first of equals; null for none.
function neighbour(placed, id, side) {
    const from = placed.panes.find(p => p.id === id);
    if (!from)
        return null;
    const across = side === "left" || side === "right";
    let best = null, faces = 0, gap = 0;
    for (const p of placed.panes) {
        const distance = side === "left" ? from.x - (p.x + p.width) : side === "right" ? p.x - (from.x + from.width)
                       : side === "up" ? from.y - (p.y + p.height) : p.y - (from.y + from.height);
        if (p.id === id || distance < 0)
            continue;
        const shared = across ? Math.min(from.y + from.height, p.y + p.height) - Math.max(from.y, p.y)
                              : Math.min(from.x + from.width, p.x + p.width) - Math.max(from.x, p.x);
        if (shared > 0 && (best === null || distance < gap || (distance === gap && shared > faces))) {
            best = p.id;
            faces = shared;
            gap = distance;
        }
    }
    return best;
}

// Whether pane `id` can be cut in two parts of the least size.
function canSplit(placed, id, direction, line, least) {
    const p = placed.panes.find(q => q.id === id);
    return p !== undefined && (direction === "row" ? p.width >= 2 * least.width + line : p.height >= 2 * least.height + line);
}

// The tree with `leaf(id)` in the place of each pane (what is written for the next session), and back: `make(leaf)` gives an id.
function describe(tree, leaf) {
    if (!tree)
        return null;
    return tree.direction ? {direction: tree.direction, ratio: tree.ratio, first: describe(tree.first, leaf), second: describe(tree.second, leaf)} : leaf(tree.id);
}

function rebuild(described, make) {
    return described.direction ? {direction: described.direction, ratio: described.ratio, first: rebuild(described.first, make), second: rebuild(described.second, make)}
                               : pane(make(described));
}
