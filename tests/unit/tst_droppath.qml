import QtQuick
import QtTest
import Grassfield.Ui
import "../../ui/Grassfield/Ui/DropPath.js" as Drop

// The shape of the In Progress capsule's drop (owner decisions Q-190 and Q-191; ADR-0126; docs/design-system.md section 8): it comes
// from under its item, falls a little past its place on a neck, lets go once, and ends as the capsule, exactly.
TestCase {
    name: "DropPath"

    readonly property var to: ({x: 300, y: 40, w: 220, h: 36, r: 12})
    readonly property var from: ({x: 330, y: 32})
    readonly property var curves: ({rise: Tokens.motionCurveDropRise, grow: Tokens.motionCurveDropGrow})

    function at(place, neck, aside) {
        return Drop.shapeAt(to, aside ? {x: 304, y: 58} : from, place, curves, neck !== false, aside === true);
    }
    function inside(x, y, box) {
        return x >= box.x - 0.01 && x <= box.x + box.w + 0.01 && y >= box.y - 0.01 && y <= box.y + box.h + 0.01;
    }

    function test_rest() {
        const s = at(1);
        compare(s.body, {x: 300, y: 40, w: 220, h: 36, r: 12});
        compare(s.necks.length, 0);
        compare(s.foot.r, 0);
        compare(s.ink, 1);
        // Just before the end it is there too: nothing jumps.
        const near = at(0.999);
        for (const k of ["x", "y", "w", "h", "r"])
            verify(Math.abs(near.body[k] - s.body[k]) < 1, k + " " + near.body[k]);
    }

    function test_start() {
        const s = at(0);
        verify(s.body.w <= Drop.SEED + 1 && s.body.h <= Drop.SEED + 1, "a small drop");
        verify(Math.abs(s.body.x + s.body.w / 2 - from.x) < 1, "under its item");
        verify(s.body.y + s.body.h <= from.y + 1, "behind the bar's edge");
        compare(s.ink, 0);
    }

    // It never jumps, never turns inside out, and its corners stay corners.
    function test_smooth_data() {
        return [{tag: "falls", aside: false}, {tag: "aside", aside: true}];
    }
    function test_smooth(data) {
        let last = at(0, true, data.aside).body;
        for (let i = 1; i <= 200; i++) {
            const s = at(i / 200, true, data.aside);
            const b = s.body;
            for (const k of ["x", "y", "w", "h", "r"]) {
                verify(isFinite(b[k]), k);
                verify(Math.abs(b[k] - last[k]) < 14, data.tag + " " + k + " at " + i / 200 + ": " + last[k] + " then " + b[k]);
            }
            verify(b.w > 0 && b.h > 0);
            verify(b.r <= Math.min(b.w, b.h) / 2 + 0.01, "corners at " + i / 200);
            verify(s.ink >= 0 && s.ink <= 1);
            last = b;
        }
    }

    function test_fallsPastItsPlace() {
        let lowest = 0, lowestAside = 0;
        for (let i = 0; i <= 100; i++) {
            lowest = Math.max(lowest, at(i / 100).body.y + at(i / 100).body.h / 2);
            const aside = at(i / 100, true, true).body;
            lowestAside = Math.max(lowestAside, Math.abs(aside.y + aside.h / 2 - 58));
        }
        verify(lowest > 40 + 18 + 2, "it falls past its place: " + lowest);
        verify(lowest < 40 + 18 + Drop.FALL + 2, "but not far: " + lowest);
        verify(lowestAside < 2, "the one beside does not fall: " + lowestAside);
    }

    // One neck, then two ends that go back, then none; each foot is in what it holds.
    function test_neck() {
        const seen = [];
        for (let i = 0; i < 200; i++) {
            const s = at(i / 200);
            // Until then the drop is still behind the bar.
            if (i >= 20 && seen[seen.length - 1] !== s.necks.length)
                seen.push(s.necks.length);
            if (s.necks.length > 0)
                verify(s.necks.length === 1 ? inside(s.necks[0].bx, s.necks[0].by, s.body) : inside(s.necks[1].ax, s.necks[1].ay, s.body), "the neck's foot is in the drop at " + i / 200);
            for (const n of s.necks)
                verify(n.ra >= 0 && n.rb >= 0 && n.pinch >= 0 && n.pinch <= (n.ra + n.rb) / 2, "a neck that is one at " + i / 200);
        }
        compare(seen, [1, 2, 0], "it lets go once: " + seen);
        // Low Power Mode: the drop alone.
        for (let i = 0; i <= 20; i++)
            compare(at(i / 20, false).necks.length, 0);
    }

    // What it says comes when there is room for it.
    function test_ink() {
        for (let i = 0; i <= 100; i++) {
            const s = at(i / 100);
            if (s.ink > 0.05)
                verify(s.body.w > to.w * 0.6, "words in a drop of " + s.body.w + " at " + i / 100);
        }
    }

    function test_place() {
        const back = Tokens.motionCurveDropIn;
        compare(Drop.placeAt(true, 0, back), 0);
        compare(Drop.placeAt(true, 1, back), 1);
        compare(Drop.placeAt(false, 0, back), 1);
        fuzzyCompare(Drop.placeAt(false, 1, back), 0, 0.001);
        compare(Drop.placeAt(true, 4, back), 1);
        let last = 1;
        for (let i = 1; i <= 50; i++) {
            const now = Drop.placeAt(false, i / 50, back);
            verify(now <= last + 0.001, "it only goes back");
            last = now;
        }
    }

    function test_between() {
        const small = {x: 300, y: 40, w: 200, h: 36, r: 12}, large = {x: 250, y: 40, w: 300, h: 180, r: 16};
        compare(Drop.between(small, large, 1, curves.grow), large);
        compare(Drop.between(null, large, 0.2, curves.grow), large);
        compare(Drop.between(small, large, 0, curves.grow), small);
        const half = Drop.between(small, large, 0.4, curves.grow);
        verify(half.w > 200 && half.h > 36);
        // It passes by a little, and a capsule that shrinks keeps a size.
        for (let i = 0; i <= 100; i++) {
            const b = Drop.between(large, {x: 0, y: 0, w: 4, h: 4, r: 2}, i / 100, curves.grow);
            verify(b.w >= 1 && b.h >= 1);
        }
    }
}
