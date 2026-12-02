.pragma library

// The Overview's opening motion (cahier des charges R-7.7; docs/design-system.md section 8, Overview and New desktop). Pure:
// tests/unit/tst_overviewmotion.qml.
//
// One progress drives the open and the close (0: the windows where they are, 1: laid out), so that the three-finger swipe can
// hold it: the time of the opening is `progress` times the timeline. While opening, the desktops row comes down, each window
// glides to its place one after another (`stagger` apart, in reading order), and the minimized strip rises; every element
// moves over `duration` on the enter curve, and the whole opening ends within `ceiling` (the windows past the one that would end
// later start with it). Closing plays every element together over `duration`, the same curve played back. Reduce Motion is the
// caller's: nothing moves, the surface fades in at most motion.reducedMax.

// y of a cubic Bézier easing curve (the four control values of QML's Easing.BezierSpline, from (0, 0) to (1, 1)) at x, found by
// bisection on x (the curve is monotonic in x for control x values in [0, 1]). x is clamped to [0, 1].
function ease(curve, x) {
    const t0 = Math.max(0, Math.min(1, x));
    if (!Array.isArray(curve) || curve.length < 4)
        return t0;
    const x1 = curve[0], y1 = curve[1], x2 = curve[2], y2 = curve[3];
    const at = (a, b, t) => 3 * a * t * (1 - t) * (1 - t) + 3 * b * t * t * (1 - t) + t * t * t;
    let lo = 0, hi = 1, t = t0;
    for (let i = 0; i < 32; i++) {
        t = (lo + hi) / 2;
        if (at(x1, x2, t) < t0)
            lo = t;
        else
            hi = t;
    }
    return at(y1, y2, (lo + hi) / 2);
}

// The start of window `rank` (0 the first in reading order) in ms: rank times `stagger`, never later than `ceiling - duration`
// (and never below 0).
function delay(rank, stagger, duration, ceiling) {
    const latest = Math.max(0, ceiling - duration);
    return Math.max(0, Math.min(Math.max(0, rank) * stagger, latest));
}

// The length of the opening of `count` windows in ms: the last window's start plus `duration`, at least `duration`.
function timeline(count, stagger, duration, ceiling) {
    return duration + delay(Math.max(0, count - 1), stagger, duration, ceiling);
}

// The linear progress of an element that starts at `start` ms and lasts `duration` ms, at time `now` ms, in [0, 1].
function local(now, start, duration) {
    if (!(duration > 0))
        return now >= start ? 1 : 0;
    return Math.max(0, Math.min(1, (now - start) / duration));
}

// The eased progress of one element: `progress` the Overview's (0..1), `staggered` whether the opening's timeline applies (from an
// open that started closed until it is fully open; a close from fully open plays every element together), `rank` the element's
// place in the order (0 for the desktops row and the minimized strip), `count` the windows, `t` {stagger, duration, ceiling,
// curve}.
function elementProgress(progress, staggered, rank, count, t) {
    const p = Math.max(0, Math.min(1, progress));
    if (!staggered)
        return ease(t.curve, p);
    const total = timeline(count, t.stagger, t.duration, t.ceiling);
    return ease(t.curve, local(p * total, delay(rank, t.stagger, t.duration, t.ceiling), t.duration));
}

// The ranks of laid-out windows in reading order (`order`, ids from V2.readingOrder): {id: rank}.
function ranks(order) {
    const out = {};
    (order || []).forEach((id, i) => {
        out[id] = i;
    });
    return out;
}
