.pragma library

// What José does, as a list of poses (ADR-0128, docs/design-system.md section 12.30; owner decision Q-192). Pure: JosePortrait.qml plays them (tests/unit/tst_joseportrait.qml).
//   lean   her head on one side, degrees; negative towards the knot of her headscarf
//   lift   her head up (negative) or down, gazeX and gazeY where she looks, brow her eyebrows: in units of the drawing, 104 to a side (branding/jose/build.py)
//   smile, blink
//   ms     how long before the next pose; 0 keeps this one
var REST = {lean: 0, lift: 0, gazeX: 0, gazeY: 0, brow: 0, smile: false, blink: false, ms: 0};

function pose(p) {
    return Object.assign({}, REST, p);
}

// `t`: the tokens. `toward`: what she is offered, from her face, -1 to 1 each way. The last pose of a gesture that ends is followed by the rest; "waiting" begins again.
function poses(gesture, t, toward) {
    switch (gesture) {
    // She comes into view: once the panel has arrived, she looks up.
    case "greeting":
        return [pose({ms: t.motionSlow}), pose({lean: t.joseListenAngle / 3, lift: -0.75, smile: true, blink: true, ms: t.joseGestureMs})];
    // An answer came: a nod and a smile.
    case "nodding":
        return [pose({lift: 1.2, smile: true, blink: true, ms: t.motionNormal}), pose({brow: -0.5, smile: true, ms: t.joseGestureMs})];
    case "listening":
        return [pose({lean: -t.joseListenAngle, brow: -0.75, blink: true})];
    // Something is brought to her: her eyes go with it, and her head leans after them.
    case "offered":
        return [pose({lean: t.joseListenAngle * 0.75 * toward.x, lift: 0.75 * toward.y, gazeX: 1.1 * toward.x, gazeY: 0.6 * toward.y, brow: -0.5, smile: true})];
    case "waiting":
        return [
            pose({lean: t.joseListenAngle / 2, gazeX: 0.85, gazeY: -0.45, brow: -0.35, ms: t.joseLookMs}),
            pose({lean: -t.joseListenAngle / 2, gazeX: -0.85, gazeY: -0.45, brow: -0.35, blink: true, ms: t.joseLookMs}),
            pose({blink: true, ms: t.joseLookRestMs})
        ];
    }
    return [];
}
