import QtQuick
import QtTest
import Grassfield.Ui

// The one drop target (docs/design-system.md section 12, Drop target; the UI audit of 2026-12-10, 10.6): the selection ring
// outside the target, in the horizon line's colour; a refusal in the secondary colour with a no-entry mark (shape, not colour
// alone).
TestCase {
    id: tc
    name: "DropRing"
    width: 200
    height: 200
    visible: true
    when: windowShown

    Rectangle {
        id: target
        x: 50
        y: 50
        width: 80
        height: 60
        radius: Tokens.radiusControl

        DropRing {
            id: ring
            shapeRadius: target.radius
        }
    }

    function find(root, name) {
        for (let i = 0; i < root.children.length; i++) {
            const c = root.children[i];
            if (c.objectName === name)
                return c;
            const r = find(c, name);
            if (r)
                return r;
        }
        return null;
    }

    function init() {
        ring.active = false;
        ring.refused = false;
    }

    function test_hiddenAtRest() {
        const r = find(ring, "dropRing");
        tryVerify(() => !r.visible);
        verify(!find(ring, "dropRefusedMark").visible);
    }

    function test_theRingOutsideTheTarget() {
        ring.active = true;
        const r = find(ring, "dropRing");
        tryCompare(r, "opacity", 1);
        compare(r.border.width, Tokens.dropRingWidth);
        compare(r.anchors.margins, -(Tokens.dropRingWidth + Tokens.dropRingGap), "outside: the target keeps its size");
        compare(r.radius, target.radius + Tokens.dropRingWidth + Tokens.dropRingGap, "concentric");
        verify(Qt.colorEqual(r.border.color, Appearance.colors.accentLine));
        verify(!find(ring, "dropRefusedMark").visible);
    }

    function test_aRefusalIsAShape() {
        ring.refused = true;
        const r = find(ring, "dropRing");
        tryCompare(r, "opacity", 1);
        verify(Qt.colorEqual(r.border.color, Appearance.windowSecondary));
        const mark = find(ring, "dropRefusedMark");
        verify(mark.visible, "the no-entry mark");
        compare(mark.width, Tokens.dropMarkSize);
        verify(mark.Accessible.name !== "");
    }
}
