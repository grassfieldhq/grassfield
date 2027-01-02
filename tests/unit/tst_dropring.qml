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

    // A ring that goes keeps what it said: a refusal that turned green as it faded looked like a welcome (audit of file drags, 2027-01-02).
    function test_aRefusalFadesAsARefusal() {
        ring.refused = true;
        const r = find(ring, "dropRing");
        tryCompare(r, "opacity", 1);
        ring.refused = false;
        verify(Qt.colorEqual(r.border.color, Appearance.windowSecondary));
        tryVerify(() => !r.visible);
        ring.active = true;
        verify(Qt.colorEqual(r.border.color, Appearance.colors.accentLine), "the next drag is welcome");
        ring.refused = true;
        verify(Qt.colorEqual(r.border.color, Appearance.windowSecondary));
        ring.refused = false;
        verify(Qt.colorEqual(r.border.color, Appearance.colors.accentLine), "still over it: what it says now");
    }

    // The Dock's tiles use it (no accent fill any more): the ring where the drop lands, the refusal where the app cannot open
    // what is dragged; the refused drag stays in the area with no action, so the mark shows and the source gets a cancel.
    function test_theDockUsesIt() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/dock/Dock.qml"), false);
        xhr.send();
        const src = xhr.responseText;
        verify(src.indexOf("DropRing {") > 0, "the Dock's tiles wear the drop ring");
        verify(src.indexOf("refused: !!tile.drop && tile.drop.refused") > 0, "and its refusal");
        verify(src.indexOf("drag.accept(Qt.IgnoreAction)") > 0, "a refused drag is kept with no action");
        compare(src.indexOf("dockDropHighlightOpacity"), -1, "no accent fill");
    }
}
