.pragma library

// How far a ring (FocusRing, SelectionRing, DropRing) goes past the views that hold it, in logical pixels: a ring is drawn outside its
// control, so a view that cuts what goes out of it (`clip`, a layer) cuts the ring as well when it leaves no room for it. 0 when the
// ring is whole.
function cut(ring) {
    let most = 0;
    for (let view = ring.parent; view; view = view.parent) {
        if (!view.clip)
            continue;
        const box = ring.mapToItem(view, 0, 0, ring.width, ring.height);
        most = Math.max(most, -box.x, -box.y, box.x + box.width - view.width, box.y + box.height - view.height);
    }
    return most;
}

// The rings shown under an item: what draws one is a Rectangle with an `outset` and a `shapeRadius`.
function shown(item, found) {
    const all = found || [];
    for (const child of item.children) {
        if (!child.visible || child.opacity === 0)
            continue;
        // A DropRing is always there, and says itself when it is drawn.
        if (child.outset !== undefined && child.shapeRadius !== undefined && child.active !== false)
            all.push(child);
        shown(child, all);
    }
    return all;
}

// What is wrong with the one ring that should show under `item`: "" when it is there and whole.
function wrong(item) {
    const rings = shown(item);
    if (rings.length !== 1)
        return rings.length + " rings";
    const out = cut(rings[0]);
    return out > 0.1 ? "cut by " + Math.round(out * 10) / 10 : "";
}
