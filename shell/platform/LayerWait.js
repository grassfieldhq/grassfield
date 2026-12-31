.pragma library

// Waiting for a surface of the shell to be gone (S1-06): while it is mapped it holds the keyboard, and Hyprland refuses to give the
// focus to a window. What was chosen in it runs at the compositor's `closelayer` event; a timer is there for an event that never
// comes, and must not fire while the surface is known to be mapped: on a busy computer a menu takes longer than the timer to go, and
// the window came forward without the keyboard.
// Pure: tests/unit/tst_layerwait.qml.

// Times the timer is started again while the surface is still there, before what waits runs all the same.
var ROUNDS = 12;

// The surfaces mapped after a Hyprland event, namespace -> how many; the same object when nothing changed.
function track(open, event, namespace) {
    if (event !== "openlayer" && event !== "closelayer")
        return open;
    const n = (open[namespace] ?? 0) + (event === "openlayer" ? 1 : -1);
    const next = Object.assign(Object.create(null), open);
    if (n > 0)
        next[namespace] = n;
    else
        delete next[namespace];
    return next;
}

function mapped(open, namespace) {
    return (open[namespace] ?? 0) > 0;
}

// Whether to wait once more when the timer fires for the `round`th time (1, 2, ...). `expected`: the surface was asked for a moment ago
// and the compositor, late, has not said that it is mapped; "not mapped" means nothing yet, and what waits would be refused.
function waitsMore(open, namespace, round, expected) {
    return (expected === true || mapped(open, namespace)) && round < ROUNDS;
}
