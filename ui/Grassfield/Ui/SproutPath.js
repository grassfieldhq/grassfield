.pragma library

// Sprout from the source (owner decision Q-54, cahier des charges section 13 and R-7.2; docs/design-system.md section 8): what is
// born from a place grows from that place. A menu from its title, a popover from its anchor, a Dock folder's panel from its tile,
// a window from its Dock tile: the thing grows from motion.sproutFrom of its size, rises past it to 1 + motion.sproutOvershoot and
// settles, in motion.sproutDuration on motion.curveSprout (the fixed-length cubic that stands for the spring
// motion.sproutStiffness / motion.sproutDamping), about the point of its own box nearest the source's centre. With no visible
// source it fades alone; under Reduce Motion it fades in within motion.reducedMax and never scales. Pure functions for the
// shell's popups (SproutScale); the compositor's core holds the same geometry for a window opened from its Dock tile
// (compositor/src/core/Sprout.hpp). tests/unit/tst_sprout.qml.

// A source rectangle {x, y, w, h} is usable: finite numbers, a size of zero or more, and not the empty rectangle at the origin
// (what a host passes when it has none).
function hasSource(source) {
    if (!source)
        return false;
    const n = [source.x, source.y, source.w, source.h];
    if (n.some(v => typeof v !== "number" || !isFinite(v)))
        return false;
    if (source.w < 0 || source.h < 0)
        return false;
    return !(source.x === 0 && source.y === 0 && source.w === 0 && source.h === 0);
}

// "sprout" (from a visible source), "fade" (no visible source) or "reduced" (Reduce Motion: a short fade, no scale).
function form(reduceMotion, source) {
    if (reduceMotion)
        return "reduced";
    return hasSource(source) ? "sprout" : "fade";
}

// The point the thing grows about, in its own coordinates: the source's centre brought inside its box {x, y, w, h} (the box and
// the source in the same coordinates). A menu under its title grows from its top edge, under the title's middle.
function origin(source, box) {
    if (!hasSource(source) || !box)
        return {x: box ? box.w / 2 : 0, y: box ? box.h / 2 : 0};
    const cx = source.x + source.w / 2 - box.x;
    const cy = source.y + source.h / 2 - box.y;
    return {x: Math.max(0, Math.min(box.w, cx)), y: Math.max(0, Math.min(box.h, cy))};
}

// The box as drawn at `scale` about `o` (its own coordinates): what a blur region or a shadow follows while it grows.
function drawnRect(box, o, scale) {
    return {x: box.x + o.x * (1 - scale), y: box.y + o.y * (1 - scale), w: box.w * scale, h: box.h * scale};
}

// The scale it starts from: motion.sproutFrom for a sprout, whole for a fade.
function startScale(f, tokens) {
    return f === "sprout" ? tokens.motionSproutFrom : 1;
}

// How long its ink takes to reach full: sprout.fadeDuration (it is drawn and takes input from the first frame), within
// motion.reducedMax under Reduce Motion.
function fadeDuration(f, tokens) {
    return f === "reduced" ? Math.min(tokens.sproutFadeDuration, tokens.motionReducedMax) : tokens.sproutFadeDuration;
}

// The cubic bezier from (0, 0) to (1, 1) with control points p = [x1, y1, x2, y2] at the parameter t.
function bezierPoint(p, t) {
    const u = 1 - t;
    return {x: 3 * u * u * t * p[0] + 3 * u * t * t * p[2] + t * t * t, y: 3 * u * u * t * p[1] + 3 * u * t * t * p[3] + t * t * t};
}

// The curve p at the time t (0 to 1), as an Easing.BezierSpline runs it.
function easeAt(p, t) {
    if (t <= 0)
        return 0;
    if (t >= 1)
        return 1;
    // The bezier's x grows with its parameter (x1, x2 in [0, 1]): bisect for the parameter whose x is `t`.
    let lo = 0, hi = 1;
    for (let i = 0; i < 40; i++) {
        const mid = (lo + hi) / 2;
        if (bezierPoint(p, mid).x < t)
            lo = mid;
        else
            hi = mid;
    }
    return bezierPoint(p, (lo + hi) / 2).y;
}

// The scale at a share `time` (0 to 1) of motion.sproutDuration: the sprout's curve from motion.sproutFrom to 1 (the compositor
// samples the same curve; the shell's animation runs it as an Easing.BezierSpline).
function scaleAt(time, tokens) {
    const from = tokens.motionSproutFrom;
    return from + (1 - from) * easeAt(tokens.motionCurveSprout, time);
}
