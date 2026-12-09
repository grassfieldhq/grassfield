pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui

// The one close symbol (ui/Grassfield/Ui/CloseGlyph.qml; cahier des charges R-4.9.2, R-4.1.3, R-5.4.3; the UI audit of
// 2026-12-09, section 8.3): the capsule's cross at two spans and one stroke; a ToolButton named "close-glyph" draws it instead of
// the icon file; no close button of the shell or the apps draws another cross, and the filled disc and the octagon are gone.
TestCase {
    id: tc
    name: "CloseGlyph"
    width: 200
    height: 120
    visible: true
    when: windowShown

    Component {
        id: glyphComponent
        CloseGlyph {}
    }

    Component {
        id: buttonComponent
        ToolButton {
            iconName: "close-glyph"
            accessibleName: "Close"
        }
    }

    function find(item, pred) {
        if (!item)
            return null;
        if (pred(item))
            return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++) {
            const hit = find(kids[i], pred);
            if (hit)
                return hit;
        }
        return null;
    }

    function read(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(path), false);
        xhr.send();
        return xhr.responseText;
    }

    function test_theCapsulesCrossAtTwoSpans() {
        const g = createTemporaryObject(glyphComponent, tc);
        verify(g !== null);
        compare(g.variant, "regular");
        compare(g.span, Tokens.controlCloseSpan);
        compare(Tokens.controlCloseSpan, Tokens.windowCapsuleCloseSpan, "the capsule's cross, reused");
        compare(g.stroke, Tokens.windowCapsuleGlyphStroke);
        compare(g.width, Math.ceil(Tokens.controlCloseSpan + Tokens.windowCapsuleGlyphStroke));
        compare(g.height, g.width);
        verify(g.Accessible.ignored, "the host names the button");
        const shape = find(g, i => i.objectName === "closeSymbol");
        verify(shape);
        const path = shape.data[0];
        compare(path.capStyle, 0x20, "round caps (ShapePath.RoundCap)");
        // Two diagonals of the span, centred.
        fuzzyCompare(path.startX, g.width / 2 - g.span / 2, 0.001);
        fuzzyCompare(path.startY, g.width / 2 - g.span / 2, 0.001);
        g.variant = "field";
        compare(g.span, Tokens.controlCloseSpanField);
        verify(Tokens.controlCloseSpanField < Tokens.controlCloseSpan);
        compare(g.width, Math.ceil(Tokens.controlCloseSpanField + Tokens.windowCapsuleGlyphStroke));
    }

    function test_aToolButtonDrawsTheSymbol() {
        const b = createTemporaryObject(buttonComponent, tc);
        verify(b !== null);
        const glyph = find(b.contentItem, i => i.variant !== undefined && i.span !== undefined);
        verify(glyph, "the button draws CloseGlyph");
        verify(glyph.visible);
        verify(Qt.colorEqual(glyph.ink, b.glyphColor), "in the button's glyph colour");
        const icon = find(b.contentItem, i => i.name !== undefined && i.directory !== undefined);
        verify(icon && !icon.visible, "not the icon file");
        b.closeVariant = "field";
        compare(glyph.span, Tokens.controlCloseSpanField);
    }

    // R-4.9.2: one drawing. No close button draws the icon file's cross, and the two other drawings are gone.
    function test_noOtherCross() {
        const files = ["../../shell/notifications/Feed.qml", "../../shell/notifications/NotificationList.qml", "../../shell/notifications/Banner.qml", "../../shell/notifications/FeedHead.qml", "../../shell/launchpad/AppsCell.qml", "../../shell/capture/CaptureToolbar.qml", "../../shell/capture/CaptureThumbnailCard.qml", "../../apps/files/qml/ProgressWindow.qml", "../../apps/files/qml/SearchCapsule.qml", "../../apps/files/qml/BrowserWindow.qml", "../../apps/files/qml/GoToFolderPanel.qml", "../../apps/files/qml/TabBar.qml", "../../apps/activity/qml/Main.qml", "../../ui/Grassfield/Ui/SearchField.qml"];
        for (const f of files) {
            const src = read(f);
            verify(src.length > 0, f);
            verify(!/name:\s*"close-glyph"/.test(src), f + ": an Icon draws the close symbol from the icon file");
            verify(src.indexOf("xmark-circle-fill") < 0 && src.indexOf("xmark-octagon") < 0, f + ": another close drawing");
        }
        compare(read("../../branding/icons/symbolic/xmark-circle-fill.svg"), "");
        compare(read("../../branding/icons/symbolic/xmark-octagon.svg"), "");
    }
}
