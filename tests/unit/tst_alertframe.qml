import QtQuick
import QtTest
import Grassfield.Ui

// The one form of every alert (Grassfield.Ui's AlertFrame, AlertButtons and AlertDetails: docs/design-system.md sections 8 and
// 12.10; the UI audit of 2026-12-09, section 10.5) and the one field style (FieldFrame under TextField and PasswordField).
TestCase {
    id: test

    name: "AlertFrame"
    visible: true
    when: windowShown
    width: 600
    height: 600

    Component {
        id: frameC

        AlertFrame {
            property alias buttons: row

            Text {
                width: parent.width
                textFormat: Text.PlainText
                text: "Title"
            }

            footer: AlertButtons {
                id: row
                width: parent.width

                Button {
                    objectName: "first"
                    text: "Cancel"
                }

                Button {
                    objectName: "second"
                    primary: true
                    text: "OK"
                }
            }
        }
    }

    // Where the alert is drawn while it grows, for the blur under it: a region that follows the item itself keeps the size the alert had
    // when it began to enter (audit of January 2027, VQ-063).
    function test_theAlertSaysWhereItIsDrawnAsItGrows() {
        const frame = createTemporaryObject(frameC, test, {x: 40, y: 30, entrance: false});
        for (const scale of [Tokens.motionAlertFrom, 0.98, 1]) {
            frame.scale = scale;
            const at = frame.mapToItem(test, 0, 0);
            const end = frame.mapToItem(test, frame.width, frame.height);
            fuzzyCompare(frame.drawn.x, at.x, 0.01, "x at " + scale);
            fuzzyCompare(frame.drawn.y, at.y, 0.01, "y at " + scale);
            fuzzyCompare(frame.drawn.x + frame.drawn.width, end.x, 0.01, "right at " + scale);
            fuzzyCompare(frame.drawn.y + frame.drawn.height, end.y, 0.01, "bottom at " + scale);
        }
    }

    Component {
        id: symbolC

        Rectangle {
            property alias symbol: mark
            width: 2 * Tokens.panelAlertIconFrame
            height: Tokens.panelAlertIconFrame
            color: "white"

            Item {
                x: Tokens.spacingXl
                width: Tokens.panelAlertIconFrame
                height: Tokens.panelAlertIconFrame

                AlertSymbol {
                    id: mark
                    name: "info"
                    color: "black"
                }
            }
        }
    }

    Component {
        id: buttonsC

        AlertButtons {
            width: Tokens.panelAlertWidth - 2 * Tokens.spacingLg

            Button {
                objectName: "first"
                text: "Cancel"
            }

            Button {
                objectName: "second"
                text: "OK"
            }
        }
    }

    Component {
        id: detailsC

        AlertDetails {
            width: Tokens.panelAlertWidth
        }
    }

    Component {
        id: fieldsC

        Column {
            property alias name: nameField
            property alias password: passwordField
            property alias lockFace: lockField

            TextField {
                id: nameField
                width: 200
            }

            PasswordField {
                id: passwordField
                width: 200
            }

            PasswordField {
                id: lockField
                width: 200
                focusRing: false
                radius: Tokens.lockFieldRadius
            }
        }
    }

    function child(item, name) {
        if (item.objectName === name)
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const found = child(item.children[i], name);
            if (found)
                return found;
        }
        return null;
    }

    function frameOf(field) {
        for (let i = 0; i < field.children.length; i++) {
            if (field.children[i].fieldRadius !== undefined)
                return field.children[i];
        }
        return null;
    }

    function cleanup() {
        Appearance.textScale = 1;
        Appearance.reduceMotion = false;
    }

    // The alert's shape: panel.alertWidth, radius.alert, the panel Mist with an alert's elevation; its height holds the text and
    // the footer.
    function test_theShape() {
        const frame = createTemporaryObject(frameC, test);
        compare(frame.width, Tokens.panelAlertWidth);
        compare(frame.cornerRadius, Tokens.radiusAlert);
        compare(frame.surface.radius, Tokens.radiusAlert);
        compare(frame.surface.mistClass, "panel");
        compare(frame.surface.elevation, "alert");
        verify(frame.surface.shadowEnabled, "a shell alert draws its own shadow");
        compare(frame.height, frame.buttons.parent.y + frame.buttons.height + frame.pad);
        verify(frame.buttons.height > 0);
    }

    // An app window's alert: the window's paper under the Mist, the compositor's shadow.
    function test_paper() {
        const frame = createTemporaryObject(frameC, test, {paper: true});
        verify(!frame.surface.shadowEnabled, "no shadow inside the window");
        let paper = null;
        for (let i = 0; i < frame.children.length; i++) {
            if (frame.children[i].color !== undefined && frame.children[i].radius === Tokens.radiusAlert && frame.children[i].visible)
                paper = frame.children[i];
        }
        verify(paper !== null, "the paper under the Mist");
        verify(Qt.colorEqual(paper.color, Appearance.colors.windowBackground));
    }

    // The entrance: from motion.alertFrom while it fades in, motion.normal; under Reduce Motion a fade in place.
    function test_entrance() {
        const frame = createTemporaryObject(frameC, test);
        verify(frame.scale < 1 || frame.opacity < 1, "it enters");
        tryCompare(frame, "scale", 1, Tokens.motionNormal * 4);
        tryCompare(frame, "opacity", 1, Tokens.motionNormal * 4);
        Appearance.reduceMotion = true;
        const still = createTemporaryObject(frameC, test);
        compare(still.scale, 1, "no growth under Reduce Motion");
        tryCompare(still, "opacity", 1, Tokens.motionReducedMax * 4);
        const off = createTemporaryObject(frameC, test, {entrance: false});
        compare(off.scale, 1);
        compare(off.opacity, 1);
    }

    // Two capsules of one width side by side when they fit.
    function test_sideBySide() {
        const row = createTemporaryObject(buttonsC, test);
        const a = child(row, "first");
        const b = child(row, "second");
        verify(!row.stacked);
        compare(a.width, b.width);
        compare(a.y, b.y);
        verify(a.x + a.width <= b.x);
        compare(b.x + b.width, row.width);
        verify(a.capsule && b.capsule, "capsules");
        compare(row.height, Tokens.controlAlertButtonHeight);
    }

    // Long labels (French) stack at the row's width, the default (last) on top; defaultOnTop false keeps the order given.
    function test_longLabelsStack() {
        const row = createTemporaryObject(buttonsC, test);
        const a = child(row, "first");
        const b = child(row, "second");
        a.text = "Ne pas autoriser cette demande";
        b.text = "Autoriser cette demande";
        verify(row.stacked);
        compare(a.width, row.width);
        compare(b.width, row.width);
        verify(b.y < a.y, "the default on top");
        compare(row.height, a.height + b.height + Tokens.controlAlertButtonGap);
        row.defaultOnTop = false;
        verify(a.y < b.y, "the order given");
    }

    // Text size 1.3 alone can stack two labels that fit at 1.
    function test_textSizeStacks() {
        const row = createTemporaryObject(buttonsC, test);
        const a = child(row, "first");
        const b = child(row, "second");
        a.text = "Se déconnecter";
        b.text = "Réessayer";
        const wasStacked = row.stacked;
        Appearance.textScale = 1.3;
        verify(a.implicitWidth > 0);
        compare(row.stacked, 2 * Math.max(a.implicitWidth, b.implicitWidth) + row.gap > row.width);
        verify(row.stacked || !wasStacked);
        verify(a.x + a.width <= row.width + 0.5 && b.x + b.width <= row.width + 0.5, "inside the row");
    }

    // A button the host hides leaves the row (the other fills it); a hidden row keeps the layout of all its buttons.
    function test_hiddenButtons() {
        const row = createTemporaryObject(buttonsC, test);
        const a = child(row, "first");
        const b = child(row, "second");
        b.visible = false;
        compare(a.width, row.width, "one button fills the row");
        b.visible = true;
        const height = row.height;
        row.visible = false;
        compare(row.height, height, "a hidden row keeps its height");
    }

    // Details: none without a line; closed at first; Space, Return or a click open and close it; its lines are plain text;
    // disabled, it takes no focus.
    function test_details() {
        const details = createTemporaryObject(detailsC, test);
        verify(!details.visible, "nothing to show");
        details.lines = [{key: "action", label: "Action", value: "org.example.do"}, {key: "program", label: "Program", value: ""}];
        verify(details.visible);
        const toggle = child(details, "alertDetailsToggle");
        verify(toggle.height >= Tokens.densityMinHit, "a hit target");
        compare(child(details, "alertDetail_action"), null, "closed at first");
        toggle.forceActiveFocus();
        keyClick(Qt.Key_Space);
        const action = child(details, "alertDetail_action");
        verify(action !== null);
        compare(action.text, "Action: org.example.do");
        compare(action.textFormat, Text.PlainText);
        compare(child(details, "alertDetail_program"), null, "an empty value is left out");
        keyClick(Qt.Key_Return);
        verify(!details.expanded);
        mouseClick(toggle);
        verify(details.expanded, "a click opens it");
        details.expanded = false;
        details.enabled = false;
        toggle.forceActiveFocus();
        verify(!toggle.activeFocus, "disabled: no focus");
    }

    // One field style: TextField and PasswordField draw the same box (fill, edge, corner) and one height in an alert; the lock
    // face's form keeps its own (no edge, no ring).
    function test_oneFieldStyle() {
        const fields = createTemporaryObject(fieldsC, test);
        const nameBox = fields.name.background;
        const passwordBox = frameOf(fields.password);
        verify(nameBox !== null && passwordBox !== null);
        verify(Qt.colorEqual(nameBox.color, passwordBox.color), "one fill");
        compare(nameBox.border.width, passwordBox.border.width, "one edge");
        compare(nameBox.radius, passwordBox.radius, "one corner");
        compare(fields.password.implicitHeight, Tokens.panelAlertFieldHeight);
        const lockBox = frameOf(fields.lockFace);
        compare(lockBox.border.width, 0, "the lock face's field has no edge");
        compare(lockBox.radius, Tokens.lockFieldRadius);
    }

    // VQ-059: under every alert's symbol stand its title and its text; the symbol's drawing begins where they do, in the middle
    // of its frame's height. Its box starts before, by what the grid leaves empty at a symbol's edge.
    function test_symbolBeginsWhereTheTextDoes() {
        const box = createTemporaryObject(symbolC, test);
        compare(box.symbol.size, Tokens.panelAlertIconGlyph);
        compare(box.symbol.y, (Tokens.panelAlertIconFrame - box.symbol.height) / 2);
        waitForRendering(box);
        const image = grabImage(box);
        let first = -1;
        for (let x = 0; x < image.width && first < 0; x++) {
            for (let y = 0; y < image.height; y++) {
                if (image.red(x, y) < 128) {
                    first = x;
                    break;
                }
            }
        }
        const ratio = image.width / box.width;
        verify(Math.abs(first / ratio - Tokens.spacingXl) <= 1, "the circle's first pixel is at " + first / ratio);
    }
}
