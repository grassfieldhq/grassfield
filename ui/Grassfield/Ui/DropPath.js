.pragma library
.import "SproutPath.js" as Sprout

// The drop of the In Progress capsule (owner decisions Q-190 and Q-191; ADR-0126; docs/design-system.md section 8): it swells under
// the bar where its item is, falls a little past its place on a neck of Mist, lets go, and spreads into the capsule. It gathers and
// goes back up the same way. Pure functions, in the window's logical pixels; the windows' drop is compositor/src/core/Drop.hpp.
// tests/unit/tst_droppath.qml.

// Shares of the path: 0 under the bar, 1 the capsule at rest.
const SPREAD = 0.2; // it falls as a drop to here, then spreads
const LET_GO = 0.6; // the neck thins to here, and breaks
const NECK_GONE = 0.82; // its two ends are back in the bar and in the drop
const SEED_GONE = 0.78; // nothing is left under the bar
const ROUND_UNTIL = 0.8; // the drop has the capsule's corners from this share of its width
const INK_FROM = 0.58; // what the capsule says comes in
const INK_WHOLE = 0.9;
// Pixels.
const SEED = 20; // the drop as it comes, and its foot under the bar
const FALL = 20; // how far past its place it falls
const THREAD = 1; // half the neck's width when it breaks
const FOOT_MOST = 22; // the neck's widest foot on the drop
const MELT = 12; // how far two parts reach to melt into each other

function mix(a, b, t) {
    return a + (b - a) * t;
}

// 0 until `from`, 1 from `to`, smooth between.
function ramp(from, to, x) {
    const t = Math.max(0, Math.min(1, (x - from) / (to - from)));
    return t * t * (3 - 2 * t);
}

function clamp(x, lo, hi) {
    return Math.max(lo, Math.min(Math.max(lo, hi), x));
}

// The shape at `place`. `to`: the capsule {x, y, w, h, r}; `from`: the middle of its item and the edge it hangs from {x, y}; `curves`:
// {rise, grow} (motion.curveDropRise, motion.curveDropGrow). Without `neck` (Low Power Mode) nothing joins the two. `aside`: the small
// drop that comes out of the capsule's side, from a point in it: it does not fall.
// {body: {x, y, w, h, r}, foot: {x, y, r}, necks: [{ax, ay, bx, by, ra, rb, pinch}], ink}
function shapeAt(to, from, place, curves, neck, aside) {
    if (!(place < 1))
        return {body: {x: to.x, y: to.y, w: to.w, h: to.h, r: Math.min(to.r, to.w / 2, to.h / 2)}, foot: {x: from.x, y: from.y, r: 0}, necks: [], ink: 1};
    const p = Math.max(0, place);
    const rise = Sprout.easeAt(curves.rise, p);
    const size = Sprout.easeAt(curves.grow, (p - SPREAD) / (1 - SPREAD));
    const seed = Math.min(SEED, to.w, to.h);
    const w = Math.max(1, mix(seed, to.w, size));
    const h = Math.max(1, mix(seed, to.h, size));
    const cx = mix(from.x, to.x + to.w / 2, aside ? rise : size);
    const fall = aside ? 0 : FALL * Math.sin(Math.PI * Math.min(1, p / 0.85)) * (1 - 0.5 * size);
    const cy = mix(aside ? from.y : from.y - seed / 2, to.y + to.h / 2, rise) + fall;
    const wide = to.w > seed ? clamp((w - seed) / (to.w - seed), 0, 1) : 1;
    const round = Math.min(w, h) / 2;
    const body = {x: cx - w / 2, y: cy - h / 2, w: w, h: h, r: Math.min(round, mix(round, to.r, ramp(0, ROUND_UNTIL, wide)))};
    const swell = ramp(0, 0.14, p) * (1 - ramp(LET_GO, SEED_GONE, p));
    const foot = {x: from.x, y: from.y, r: seed * 0.62 * swell};
    const necks = [];
    const thin = ramp(0.1, LET_GO, p);
    const cut = ramp(LET_GO, NECK_GONE, p);
    const ra = mix(seed * 0.5, seed * 0.3, thin);
    const rb = Math.min(mix(1, 0.55, thin) * Math.min(FOOT_MOST, seed * 0.4 + w * 0.12), round);
    const bx = clamp(from.x, body.x + rb, body.x + w - rb);
    const by = clamp(from.y, body.y + Math.min(rb * 0.7, h / 2), body.y + h - Math.min(rb * 0.7, h / 2));
    if (neck && Math.hypot(bx - from.x, by - from.y) > 1 && cut < 1) {
        if (cut <= 0) {
            necks.push({ax: from.x, ay: from.y, bx: bx, by: by, ra: ra, rb: rb, pinch: Math.max(0, (ra + rb) / 2 - THREAD) * mix(0.1, 1, thin)});
        } else {
            const k = (1 - cut) / 2;
            const q = 1 - cut * cut * 0.7;
            necks.push({ax: from.x, ay: from.y, bx: mix(from.x, bx, k), by: mix(from.y, by, k), ra: ra * q, rb: THREAD * (1 - cut), pinch: ra * q * 0.25});
            necks.push({ax: bx, ay: by, bx: mix(bx, from.x, k), by: mix(by, from.y, k), ra: rb * q, rb: THREAD * (1 - cut), pinch: rb * q * 0.25});
        }
    }
    return {body: body, foot: foot, necks: necks, ink: ramp(INK_FROM, INK_WHOLE, p)};
}

// Where the drop is `share` of its time after it started on its way: out it runs on the shape's own curves, in it gathers on
// motion.curveDropIn.
function placeAt(out, share, curveIn) {
    const t = Math.max(0, Math.min(1, share));
    return out ? t : 1 - Sprout.easeAt(curveIn, t);
}

// The capsule between two of its sizes, `t` from 0 to 1 on motion.curveDropGrow (it passes the second by a little).
function between(a, b, t, curve) {
    if (!a || !(t < 1))
        return b;
    const e = Sprout.easeAt(curve, Math.max(0, t));
    const out = {};
    for (const k of ["x", "y", "w", "h", "r"])
        out[k] = mix(a[k], b[k], e);
    out.w = Math.max(1, out.w);
    out.h = Math.max(1, out.h);
    return out;
}
