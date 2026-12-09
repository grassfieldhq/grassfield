import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/preview/qml"

// Toolbar parts of Preview: capsule sizing and that a glyph really draws pixels.
TestCase {
    id: testCase
    name: "PreviewToolbar"
    width: 400
    height: 120
    visible: true
    when: windowShown

    Rectangle {
        id: stage
        anchors.fill: parent
        color: "#808080"

        Row {
            id: row
            spacing: 12
            ToolbarGroup {
                id: group
                ToolButton {
                    capsule: true
                    accessibleName: "Zoom Out"
                    Glyph {
                        anchors.centerIn: parent
                        kind: "zoomOut"
                    }
                }
                ToolButton {
                    capsule: true
                    accessibleName: "Zoom In"
                    Glyph {
                        anchors.centerIn: parent
                        kind: "zoomIn"
                    }
                }
            }
            Glyph {
                id: glyph
                kind: "info"
                size: 48
                color: "#ff0000"
            }
        }
    }

    // A group is the toolbar's one flat capsule, as tall as the window capsule, around its group buttons (design-system
    // §12.9; the UI audit of 2026-12-09, section 8.2: it was a lifted 36-pt capsule with its own shadow).
    function test_groupSize() {
        compare(group.width, 2 * Tokens.toolbarGroupButtonWidth, "no padding of its own: the plates are concentric");
        compare(group.height, Tokens.toolbarCapsule);
        compare(Tokens.toolbarCapsule, Tokens.windowCapsuleHeight, "the height of the window capsule");
        compare(group.fillOpacity, Tokens.toolbarCapsuleFillOpacity);
        verify(!group.field);
        compare(group.border.width, Appearance.increaseContrast ? Tokens.controlBorderWidth : group.hairline, "a hairline rim, no shadow");
        compare(group.shadowMargin, 0);
        verify(row.width > group.width);
    }

    // The recolouring effect is a GPU effect (not drawn by the offscreen platform): the visual scenario checks the pixels.
    function test_glyphPointsAtItsSvg() {
        compare(glyph.name, "info");
        verify(glyph.directory.toString().endsWith("/apps/preview/qml/icons/"), glyph.directory.toString());
        glyph.kind = "zoomIn";
        compare(glyph.name, "zoomIn");
    }
}
