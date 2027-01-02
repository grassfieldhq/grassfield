import QtQuick
import QtTest
import Grassfield.Ui

// The text controls of Grassfield.Ui on QtQuick.Templates (GF-085): TextField, SearchField, SpinBox.
TestCase {
    id: tc

    name: "ControlsText"
    width: 400
    height: 300
    visible: true
    when: windowShown

    property int clearedCount: 0
    property int modified: 0
    property int areaAccepted: 0

    Column {
        spacing: 8

        TextField {
            id: field
            accessibleName: "Name"
            placeholderText: "Type"
        }

        TextArea {
            id: area
            width: 160
            accessibleName: "Message"
            placeholderText: "Write"
            acceptsReturn: true
            maximumHeight: 3 * Tokens.typographyBodyLineHeight + 2 * Tokens.spacingSm
            onAccepted: tc.areaAccepted++
        }

        SearchField {
            id: search
            accessibleName: "Find"
            onCleared: tc.clearedCount++
        }

        TextArea {
            id: notes
            width: 200
            minimumHeight: 48
            maximumHeight: 80
            accessibleName: "Notes"
            onAccepted: tc.areaAccepted++
        }

        SpinBox {
            id: spin
            from: 0
            to: 100
            value: 10
            stepSize: 1
            accessibleName: "Count"
            onValueModified: tc.modified++
        }
    }

    function read(path) {
        const x = new XMLHttpRequest();
        x.open("GET", Qt.resolvedUrl("../../" + path), false);
        x.send();
        return x.responseText;
    }

    function init() {
        tc.clearedCount = 0;
        tc.modified = 0;
        field.text = "";
        search.text = "";
        spin.value = 10;
    }

    function test_fieldTypesAndHasTheFieldHeight() {
        compare(field.height, Tokens.controlFieldHeight);
        mouseClick(field);
        verify(field.activeFocus);
        keyClick("a");
        keyClick("b");
        compare(field.text, "ab");
        compare(field.Accessible.name, "Name");
        compare(field.Accessible.role, Accessible.EditableText);
    }

    // One placeholder colour for every field of an app's window (audit of January 2027, VQ-003: the password's was the darker secondary
    // text beside a lighter one). The apps give it: the component's own default is the one the lock's checks hold.
    function test_theAppsGiveThePasswordFieldTheSharedPlaceholder() {
        for (const inWindow of [true, false]) {
            Appearance.windowSurface = inWindow;
            verify(Qt.colorEqual(Appearance.fieldPlaceholder, field.placeholderTextColor), "window " + inWindow);
        }
        Appearance.windowSurface = false;
        for (const file of ["apps/passwords/qml/CodeSheet.qml", "apps/passwords/qml/EditSheet.qml", "apps/passwords/qml/DeviceFileSheet.qml", "apps/preview/qml/PdfView.qml"]) {
            const blocks = read(file).split(/\bPasswordField \{/).slice(1);
            verify(blocks.length > 0, file);
            for (const b of blocks)
                verify(/^[^{}]*\n\s*placeholderColor: Appearance\.fieldPlaceholder\n/.test(b), file);
        }
    }

    function test_fieldNameFallsBackToThePlaceholder() {
        field.accessibleName = "";
        compare(field.Accessible.name, "Type");
        field.accessibleName = "Name";
    }

    function test_fieldShowsTheRingWhileFocused() {
        field.forceActiveFocus();
        const ring = field.background.children[0];
        verify(ring.visible);
        compare(ring.border.width, Tokens.controlFocusOutline);
        search.forceActiveFocus();
        verify(!ring.visible);
    }

    // The FocusRing inside an item's subtree (the one child with a shapeRadius), null for none.
    function ringIn(item) {
        for (const child of item.children) {
            if (child.shapeRadius !== undefined)
                return child;
            const inner = ringIn(child);
            if (inner)
                return inner;
        }
        return null;
    }

    // SearchField.focusRing (ADR-0045 OC-3, docs/specs/ui-api.md "Property changes"): on by default, the ring shows with the
    // focus; off (a host that shows the focus another way), the field keeps the focus and the caret but no ring.
    function test_searchFieldFocusRingOptOut() {
        const ring = ringIn(search.background);
        verify(ring !== null, "SearchField draws a FocusRing");
        compare(search.focusRing, true, "on by default: the existing fields keep their ring");
        search.forceActiveFocus();
        verify(search.activeFocus);
        verify(ring.visible);
        compare(ring.border.width, Tokens.controlFocusOutline);
        search.focusRing = false;
        verify(!ring.visible, "no ring while focused when opted out");
        verify(search.activeFocus, "the field keeps the focus");
        keyClick("x");
        compare(search.text, "x", "and still types");
        search.focusRing = true;
        verify(ring.visible, "back on: the ring shows again");
        field.forceActiveFocus();
        verify(!ring.visible, "never without the focus");
    }

    function test_fieldHonoursIncreaseContrast() {
        Appearance.increaseContrast = false;
        compare((field.background as Rectangle).border.width, 0);
        Appearance.increaseContrast = true;
        compare((field.background as Rectangle).border.width, 1);
        Appearance.increaseContrast = false;
    }

    // SearchField.escapeClears off (Search): the host sees Escape first, with the text still there.
    Item {
        id: escapeHost
        y: 200
        property string seen: ""
        SearchField {
            id: hosted
            accessibleName: "Hosted"
            escapeClears: false
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    escapeHost.seen = hosted.text;
                    event.accepted = true;
                }
            }
        }
    }

    function test_searchEscapeLeftToTheHost() {
        compare(search.escapeClears, true, "on by default: the existing fields clear");
        hosted.text = "abc";
        hosted.forceActiveFocus();
        keyClick(Qt.Key_Escape);
        compare(escapeHost.seen, "abc", "the host has the key, the text is not cleared under it");
        compare(hosted.text, "abc");
        hosted.escapeClears = true;
        keyClick(Qt.Key_Escape);
        compare(hosted.text, "", "back on: it clears");
        hosted.escapeClears = false;
        field.forceActiveFocus();
    }

    function test_searchEscapeClearsFirstThenPropagates() {
        search.forceActiveFocus();
        keyClick("x");
        compare(search.text, "x");
        keyClick(Qt.Key_Escape);
        compare(search.text, "");
        compare(tc.clearedCount, 1);
        compare(search.Accessible.searchEdit, true);
        keyClick(Qt.Key_Escape);
        compare(tc.clearedCount, 1, "a second Escape finds nothing to clear");
    }

    function test_searchClearButtonClears() {
        search.text = "abc";
        let btn = null;
        for (let i = 0; i < search.children.length; i++) {
            if (search.children[i].objectName === "clearButton")
                btn = search.children[i];
        }
        verify(btn !== null);
        verify(btn.visible);
        btn.clicked();
        compare(search.text, "");
        compare(tc.clearedCount, 1);
    }

    function test_spinBoxStepsWithArrowsAndPages() {
        spin.forceActiveFocus();
        keyClick(Qt.Key_Up);
        compare(spin.value, 11);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Down);
        compare(spin.value, 9);
        keyClick(Qt.Key_PageUp);
        compare(spin.value, 19);
        keyClick(Qt.Key_PageDown);
        keyClick(Qt.Key_PageDown);
        compare(spin.value, 0, "clamped at from");
        verify(tc.modified >= 4);
        compare(spin.Accessible.name, "Count");
    }

    // AppKit: a field that becomes hidden or disabled while it is being edited resigns first responder, and ending the edit
    // commits it as on Tab or a click elsewhere; the keyboard is never trapped (Tab, Backtab and Escape always propagate).
    property int escapes: 0
    property int accepted: 0

    FocusScope {
        id: dialog

        y: 150
        width: 300
        height: 140
        Keys.onEscapePressed: tc.escapes++

        Column {
            Button {
                id: before
                text: "Before"
            }

            SpinBox {
                id: dSpin
                from: 0
                to: 100
                value: 10
                accessibleName: "Dialog count"
                onValueModified: tc.modified++
            }

            TextField {
                id: dField
                accessibleName: "Dialog name"
                onAccepted: tc.accepted++
            }

            Button {
                id: after
                text: "After"
            }
        }
    }

    function dReset() {
        dSpin.visible = true;
        dSpin.enabled = true;
        dField.visible = true;
        dField.enabled = true;
        dSpin.value = 10;
        dField.text = "";
        tc.modified = 0;
        tc.escapes = 0;
        tc.accepted = 0;
        before.forceActiveFocus();
    }

    function dInput(): TextInput {
        return dSpin.contentItem as TextInput;
    }

    function test_accessibilityIncreaseNeedsAShownEnabledSpinBox() {
        dReset();
        dSpin.Accessible.increaseAction();
        compare(dSpin.value, 11);
        compare(tc.modified, 1);
        dSpin.Accessible.decreaseAction();
        compare(dSpin.value, 10);
        tc.modified = 0;
        for (const state of ["disabled", "hidden"]) {
            if (state === "disabled")
                dSpin.enabled = false;
            else
                dSpin.visible = false;
            dSpin.Accessible.increaseAction();
            dSpin.Accessible.decreaseAction();
            compare(dSpin.value, 10, state + ": no change on an accessibility increase or decrease");
            compare(tc.modified, 0, state + ": nothing reported");
            dSpin.enabled = true;
            dSpin.visible = true;
        }
        verify(dInput().readOnly === false);
        dSpin.enabled = false;
        verify(dInput().readOnly, "the field of a disabled spin box is read-only (an accessibility insert is refused)");
        dSpin.enabled = true;
    }

    // Hidden in the middle of an edit: the focus goes on (to the next control, through FocusGuard) and the edit commits.
    function test_hidingASpinBoxMidEditHandsTheFocusOnAndCommits() {
        dReset();
        dInput().forceActiveFocus(Qt.TabFocusReason);
        dInput().selectAll();
        keyClick("5");
        compare(dInput().text, "5");
        dSpin.visible = false;
        verify(!dInput().activeFocus, "the focus left the hidden spin box");
        compare(Window.activeFocusItem === after || Window.activeFocusItem === dField, true, "and went to the next control, not to the enclosing scope");
        compare(dSpin.value, 5, "the edit committed, as on any focus-out");
    }

    function test_disablingASpinBoxMidEditHandsTheFocusToTheNextControl() {
        dReset();
        dInput().forceActiveFocus(Qt.TabFocusReason);
        dInput().selectAll();
        keyClick("6");
        dSpin.enabled = false;
        verify(!dInput().activeFocus);
        verify(Window.activeFocusItem === after || Window.activeFocusItem === dField, "the next control has the focus, not the dialog scope: " + Window.activeFocusItem);
        compare(dSpin.value, 6, "the edit committed");
    }

    // Focused by code while hidden: no input, but never a trap: Tab, Backtab and Escape propagate.
    function test_aHiddenSpinBoxOrFieldGivenTheFocusByCodeTrapsNothing() {
        for (const kind of ["spin", "field"]) {
            dReset();
            const target = kind === "spin" ? dInput() : dField;
            if (kind === "spin")
                dSpin.visible = false;
            else
                dField.visible = false;
            target.forceActiveFocus(Qt.TabFocusReason);
            keyClick("9");
            keyClick(Qt.Key_Return);
            keyClick(Qt.Key_Up);
            keyClick(Qt.Key_PageUp);
            compare(dSpin.value, 10, kind + ": no value change");
            compare(dField.text, "", kind + ": no text typed");
            compare(tc.accepted, 0, kind + ": Return did not accept");
            compare(tc.modified, 0, kind + ": nothing reported");
            keyClick(Qt.Key_Escape);
            compare(tc.escapes, 1, kind + ": Escape reached the dialog");
            keyClick(Qt.Key_Tab);
            verify(!target.activeFocus, kind + ": Tab moved the focus on");
            target.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Backtab);
            verify(!target.activeFocus, kind + ": Backtab moved the focus on");
            dReset();
        }
    }

    // A Return that was pressed while the spin box was shown and released after it was hidden commits nothing more: the
    // release of a swallowed key does nothing.
    function test_theReleaseOfAReturnOnAHiddenSpinBoxCommitsNothing() {
        dReset();
        dSpin.visible = false;
        dInput().forceActiveFocus(Qt.TabFocusReason);
        dInput().text = "9";   // typed earlier, never committed
        keyClick(Qt.Key_Return);
        compare(dSpin.value, 10, "neither the press nor the release of Return committed the 9");
        compare(tc.modified, 0);
        dSpin.visible = true;
    }

    function test_hiddenTextFieldTakesNoInputAndDisabledNeither() {
        dReset();
        dField.text = "abc";
        dField.visible = false;
        dField.forceActiveFocus(Qt.TabFocusReason);
        keyClick("d");
        keyClick(Qt.Key_Backspace);
        compare(dField.text, "abc", "a hidden field handed the focus ignores typing");
        verify(dField.readOnly, "and is read-only for the accessibility insert");
        dField.visible = true;
        dField.enabled = false;
        keyClick("e");
        compare(dField.text, "abc", "so does a disabled one");
        dField.enabled = true;
        verify(!dField.readOnly);
    }

    function test_spinBoxStaysInRange() {
        spin.value = 100;
        spin.forceActiveFocus();
        keyClick(Qt.Key_Up);
        compare(spin.value, 100);
    }

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    // One field (UI audit of 2026-12-12, K5: nine fields made by hand, six heights from 22 to 35, three fills): every text entry
    // of the apps and the shell is the shared TextField, SearchField or PasswordField, which bring the one fill (FieldFrame), the
    // field height and the focus ring; none draws a TextInput, a well or an edge of its own.
    function test_theHandMadeFieldsAreTheSharedField_data() {
        return [
            {tag: "Go to Folder", path: "apps/files/qml/GoToFolderPanel.qml", type: "TextField", count: 1},
            {tag: "Customize Folder", path: "apps/files/qml/CustomizeFolderWindow.qml", type: "TextField", count: 2},
            {tag: "the preview's tags", path: "apps/files/qml/PreviewPane.qml", type: "TextField", count: 1},
            {tag: "Files' rename", path: "apps/files/qml/RenameField.qml", type: "TextField", count: 1},
            {tag: "Files' search", path: "apps/files/qml/SearchCapsule.qml", type: "SearchField", count: 1},
            {tag: "a desktop's name", path: "shell/overview/OverviewWindow.qml", type: "TextField", count: 1},
            {tag: "a desktop icon's name", path: "shell/desktop/DesktopIcon.qml", type: "TextField", count: 1},
            {tag: "a Wi-Fi password", path: "shell/overlay/controlcenter/WifiList.qml", type: "PasswordField", count: 1}
        ];
    }

    function test_theHandMadeFieldsAreTheSharedField(data) {
        const text = source(data.path);
        compare((text.match(new RegExp("\\b" + data.type + " \\{", "g")) ?? []).length, data.count, data.path + ": the shared " + data.type);
        verify(!/\bTextInput \{/.test(text), data.path + ": no text input of its own");
        verify(text.indexOf("Accessible.EditableText") < 0, data.path + ": the field's role is the shared field's");
        // Only the desktop's stands on the wallpaper: a whole ground, never the dark appearance's veil (A2, VQ-105).
        compare(/fieldColor: Appearance\.colors\.windowBackground\n/.test(text), data.path === "shell/desktop/DesktopIcon.qml", data.path + ": its ground");
    }

    // The item as an untyped object: FieldFrame, RimmedCapsule and the sheet's leaving image are not types a test can name (the
    // template types `background` as an Item), so their own properties are read through this.
    function untyped(item: var): var {
        return item;
    }

    // The fields sit on the one height and the one fill: a field made with no size of its own is control.fieldHeight tall and
    // draws FieldFrame's fill.
    function test_oneHeightOneFill() {
        compare(field.height, Tokens.controlFieldHeight, "the field height");
        // FieldFrame is internal to the module and the template types `background` as an Item: read its properties by name.
        const frame = tc.untyped(field.background);
        verify(Qt.colorEqual(frame.color, frame.fieldFill), "FieldFrame's fill");
        Appearance.dark = true;
        verify(Qt.colorEqual(frame.color, frame.fieldFill), "in the dark appearance too");
        Appearance.dark = false;
    }

    // TextArea with acceptsReturn (a message): as tall as its text up to a limit, Return is the host's or a line's.
    function test_aFieldOfSeveralLines() {
        const one = area.height;
        verify(one >= Tokens.controlFieldHeight);
        area.editor.forceActiveFocus();
        keyClick(Qt.Key_A);
        keyClick(Qt.Key_Return, Qt.ShiftModifier);
        keyClick(Qt.Key_B);
        compare(area.text, "a\nb");
        verify(area.height > one, "it grows with its text");
        const two = area.height;
        area.text = "1\n2\n3\n4\n5\n6";
        verify(area.height > two && area.height <= 3 * Tokens.typographyBodyLineHeight + 2 * Tokens.spacingSm + 1, "up to its limit: " + area.height);
        area.editor.cursorPosition = area.text.length;
        const c = area.editor.cursorRectangle, shown = area.editor.mapToItem(area, 0, c.y);
        verify(shown.y >= 0 && shown.y + c.height <= area.height, "the cursor stays in sight");
        tc.areaAccepted = 0;
        keyClick(Qt.Key_Return);
        compare(tc.areaAccepted, 1);
        compare(area.text.split("\n").length, 6);
        area.acceptsReturn = false;
        keyClick(Qt.Key_Return);
        compare(tc.areaAccepted, 1);
        compare(area.text.split("\n").length, 7);
        area.acceptsReturn = true;
        compare(area.editor.Accessible.role, Accessible.EditableText);
        compare(area.editor.Accessible.name, "Message");
        verify(area.editor.Accessible.multiLine);
        area.enabled = false;
        verify(area.editor.readOnly, "never written to while disabled");
        area.enabled = true;
        area.text = "";
        compare(area.height, one);
    }

    // The field of several lines: it grows from its least height to its greatest, then scrolls with its text cursor; Return is a
    // line, Tab goes on, Ctrl+Return says the text is ready.
    function test_theFieldOfSeveralLines() {
        const edit = notes.editor;
        tc.areaAccepted = 0;
        notes.text = "";
        compare(notes.height, 48);
        notes.focusField(Qt.TabFocusReason);
        verify(notes.fieldFocused);
        keyClick(Qt.Key_A);
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_B);
        compare(notes.text, "a\nb");
        compare(tc.areaAccepted, 0);
        keyClick(Qt.Key_Return, Qt.ControlModifier);
        compare(tc.areaAccepted, 1);
        compare(notes.text, "a\nb", "no line more");
        notes.text = "1\n2\n3\n4\n5\n6\n7\n8\n9";
        compare(notes.height, 80);
        const flick = edit.parent.parent as Flickable;
        edit.cursorPosition = notes.length;
        verify(flick.contentY > 0, "it scrolled to the text cursor");
        verify(edit.cursorRectangle.y + edit.cursorRectangle.height <= flick.contentY + flick.height + 0.5);
        edit.cursorPosition = 0;
        compare(flick.contentY, 0);
        keyClick(Qt.Key_Tab);
        verify(!notes.fieldFocused);
        verify(spin.activeFocus || spin.contentItem.activeFocus, "the control after it");
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(notes.fieldFocused);
        notes.enabled = false;
        verify(edit.readOnly, "a field that is not enabled only reads");
        notes.enabled = true;
        notes.readOnly = true;
        notes.focusField(Qt.TabFocusReason);
        keyClick(Qt.Key_X);
        compare(notes.length, 17);
        notes.readOnly = false;
    }
}
