import QtQuick
import QtTest
import Grassfield.Ui

// The one selection ring (docs/design-system.md section 12.13; UI audit of 2026-12-09, T4): outside the item's shape by the gap,
// concentric, as wide as the focus ring, in the horizon line's colour with the text colour as its fallback; inside a row on its
// own edge. The Overview, the Switcher and Search wear it, never a hand-drawn copy (tests/ci/rings.py).
TestCase {
    id: tc
    name: "SelectionRing"
    width: 240
    height: 200
    visible: true
    when: windowShown

    Rectangle {
        id: item
        x: 60
        y: 50
        width: 100
        height: 60
        radius: Tokens.radiusGroup

        SelectionRing {
            id: ring
            shapeRadius: item.radius
        }
    }

    Rectangle {
        id: row
        x: 20
        y: 140
        width: 200
        height: Tokens.searchRowHeight
        radius: Tokens.searchRowRadius

        SelectionRing {
            id: rowRing
            inside: true
            shapeRadius: row.radius
        }
    }

    function init() {
        Appearance.dark = false;
        ring.surface = Appearance.colors.materialTint;
    }

    function cleanup() {
        Appearance.dark = true;
    }

    function test_theTokens() {
        compare(Tokens.selectionRingWidth, Tokens.controlFocusOutline, "as firm as the focus ring");
        compare(Tokens.overviewSelectionWidth, Tokens.selectionRingWidth, "the Overview's ring is this one");
        compare(Tokens.switcherRingWidth, Tokens.selectionRingWidth, "the Switcher's");
        compare(Tokens.searchSelectionRingWidth, Tokens.selectionRingWidth, "Search's");
        compare(Tokens.dropRingWidth, Tokens.selectionRingWidth, "the drop ring's");
        compare(Tokens.dropRingGap, Tokens.selectionRingGap);
        verify(Tokens.selectionRingGap > 0, "outside the shape, never touching it");
    }

    function test_outsideTheShape() {
        compare(ring.outset, Tokens.selectionRingWidth + Tokens.selectionRingGap);
        compare(ring.width, item.width + 2 * ring.outset, "the item keeps its size; the ring grows outwards");
        compare(ring.height, item.height + 2 * ring.outset);
        compare(ring.x, -ring.outset);
        compare(ring.radius, item.radius + ring.outset, "concentric with the item's corner");
        compare(ring.border.width, Tokens.selectionRingWidth);
        compare(String(ring.color), String(Qt.rgba(0, 0, 0, 0)), "a ring, not a plate");
        verify(!ring.enabled, "the item under it keeps every click");
    }

    function test_aSquareItemGetsASquareRing() {
        ring.shapeRadius = 0;
        compare(ring.radius, 0);
        ring.shapeRadius = Qt.binding(() => item.radius);
    }

    function test_insideARow() {
        compare(rowRing.outset, 0, "on the row's own edge, so it never covers its neighbours");
        compare(rowRing.width, row.width);
        compare(rowRing.height, row.height);
        compare(rowRing.radius, row.radius, "the row's corner");
        verify(Tokens.selectionRingWidth * 2 < row.height);
    }

    function test_theHorizonLineColourOrTheText() {
        for (const dark of [false, true]) {
            Appearance.dark = dark;
            ring.surface = Appearance.colors.materialTint;
            const want = Accent.focusRing(Appearance.colors.accentLine, Appearance.colors.materialTint, Appearance.colors.text, Tokens.controlFocusRingMinContrast);
            verify(Qt.colorEqual(ring.border.color, want), (dark ? "dark" : "light") + ": " + ring.border.color + " vs " + want);
        }
        // Where the horizon line's colour falls short on the surface (a pale line on a pale surface), the text colour.
        ring.surface = Appearance.colors.accentLine;
        verify(Qt.colorEqual(ring.border.color, Appearance.colors.text), "the fallback");
    }

    function test_aHostMayGiveItsOwnColour() {
        ring.ringColor = "#123456";
        verify(Qt.colorEqual(ring.border.color, "#123456"));
        ring.ringColor = Qt.binding(() => Accent.focusRing(Appearance.colors.accentLine, ring.surface, Appearance.colors.text, Tokens.controlFocusRingMinContrast));
    }
}
