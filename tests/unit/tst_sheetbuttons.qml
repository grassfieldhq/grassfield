import QtQuick
import QtTest
import Grassfield.Ui

// Sheets and alerts (ADR-0039 step 10; docs/audits/design-polish-2026-10-29.md § 3.8, measured on the
// 512 Pixels release captures): a sheet has the window's corner (radius.sheet 17, Q2 (a): the window's 16.7 circle-equivalent, ADR-0024 C-1), an alert a rounder one
// (radius.alert 26, the owner's choice of 2026-10-31); a sheet's buttons are 24-pt rounded rectangles with a 7-pt corner,
// not capsules, the Cancel and default pair one width, 20 from the sheet's right and bottom edges; an alert keeps its 28-pt
// capsules. The shared Sheet is built here, and so is the shell's Dialog (Grassfield.Ui only), in both shapes.
TestCase {
    id: tc

    name: "SheetButtons"
    width: 640
    height: 480
    visible: true
    when: windowShown

    Item {
        id: host
        width: 640
        height: 480

        Sheet {
            id: sheet
            title: "Replace the file?"
            message: "A file with this name already exists."
            confirmText: "Replace"
            extraButtons: [{id: "both", text: "Keep Both"}]
        }
    }

    // A window's page with a control before its sheet and one after it, both behind the veil; the sheet has a field, a box, a radio
    // button, a switch of each kind, and buttons.
    Item {
        id: page
        width: 640
        height: 480

        property int acts: 0

        Button {
            text: "Behind"
            onClicked: page.acts++
        }

        Sheet {
            id: form
            title: "Join"
            confirmText: "Join"
            withField: true

            CheckBox {
                id: formBox
                text: "Show password"
            }
            RadioButton {
                id: formRadio
                text: "Always"
            }
            Toggle {
                id: formToggle
                onToggled: value => formToggle.checked = value
            }
            Switch {
                id: formSwitch
            }
        }

        Button {
            y: 440
            text: "Behind too"
            onClicked: page.acts++
        }
    }

    SignalSpy {
        id: acceptedSpy
        target: form
        signalName: "accepted"
    }

    // The keys that reach the sheet's surroundings: a control that takes Return itself lets none through.
    Item {
        id: around
        property int returns: 0
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Return)
                around.returns++;
        }
        CheckBox {
            id: looseBox
            text: "Loose"
        }
        Toggle {
            id: looseToggle
            onToggled: value => looseToggle.checked = value
        }
    }

    Component {
        id: buttonComponent
        Button {}
    }

    Component {
        id: dialogButton
        Button {
            text: "Force Quit"
        }
    }

    function cleanup() {
        if (sheet.visible)
            sheet.close();
        if (form.visible)
            form.close();
        formBox.checked = false;
        formToggle.checked = false;
        formSwitch.checked = false;
    }

    // Whether `item` is inside `outer`.
    function inside(item, outer) {
        for (let it = item; it; it = it.parent) {
            if (it === outer)
                return true;
        }
        return false;
    }

    // R-8.3, docs/specs/system-dialogs.md common rule 3: Tab goes round the controls of a sheet, both ways, and reaches nothing of
    // the page behind it; Escape and Return answer wherever it stopped.
    function test_tabStaysInTheSheet_data() {
        return [
            {tag: "question", which: sheet, key: Qt.Key_Tab, stops: 3},
            {tag: "question, back", which: sheet, key: Qt.Key_Backtab, stops: 3},
            {tag: "form", which: form, key: Qt.Key_Tab, stops: 7},
            {tag: "form, back", which: form, key: Qt.Key_Backtab, stops: 7}
        ];
    }

    function test_tabStaysInTheSheet(data) {
        data.which.open();
        const seen = [];
        for (let i = 0; i < 2 * data.stops + 1; i++) {
            keyClick(data.key);
            const at = tc.Window.activeFocusItem;
            verify(at !== null && inside(at, data.which), "stop " + i + " is in the sheet: " + at);
            verify(at.width > 0 && at.visible, "stop " + i + " is a control one sees");
            if (seen.indexOf(at) < 0)
                seen.push(at);
        }
        compare(seen.length, data.stops, "every control of the sheet, and nothing else");
        keyClick(Qt.Key_Space);
        compare(page.acts, 0, "nothing behind acted");
        if (data.which.visible) {
            keyClick(Qt.Key_Escape);
            compare(data.which.visible, false, "Escape closes it wherever the keyboard is");
        }
    }

    // Every button disabled or hidden: the sheet keeps the keyboard, and Escape.
    function test_tabWithNothingToReach() {
        const s = createTemporaryQmlObject("import Grassfield.Ui; Sheet { title: 'Wait'; showCancel: false; confirmEnabled: false }", page);
        s.open();
        for (let i = 0; i < 3; i++) {
            keyClick(Qt.Key_Tab);
            verify(inside(tc.Window.activeFocusItem, s));
        }
        keyClick(Qt.Key_Escape);
        compare(s.visible, false);
    }

    // Return is the default button's wherever the keyboard is (common rule 3): never a box's, a radio button's or a switch's, whose
    // templates take it in a real session (the platform theme lists it among the keys that press a button). Space is theirs.
    function test_returnOnABoxIsTheSheets_data() {
        return [
            {tag: "box", item: formBox},
            {tag: "radio button", item: formRadio},
            {tag: "toggle", item: formToggle},
            {tag: "switch", item: formSwitch}
        ];
    }

    function test_returnOnABoxIsTheSheets(data) {
        formRadio.checked = false;
        form.open();
        data.item.forceActiveFocus();
        keyClick(Qt.Key_Space);
        compare(data.item.checked, true, "Space is the control's");
        acceptedSpy.clear();
        keyClick(Qt.Key_Return);
        compare(data.item.checked, true, "Return leaves it as it was");
        compare(acceptedSpy.count, 1, "and presses the default button, once");
        compare(form.visible, false);
    }

    // Outside a sheet the box keeps Return from its template and does nothing with it; the host-owned switch of a page flips.
    function test_returnOutsideASheet() {
        around.returns = 0;
        looseBox.forceActiveFocus();
        keyClick(Qt.Key_Return);
        compare(looseBox.checked, false);
        compare(around.returns, 0, "the box took the key before its template");
        looseToggle.forceActiveFocus();
        keyClick(Qt.Key_Return);
        compare(looseToggle.checked, true);
    }

    // Every Button under `item` (by its own flags, so that no type name is needed).
    function buttonsIn(item) {
        const out = [];
        const stack = [item];
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.sheet !== undefined && it.push !== undefined && it.capsule !== undefined && it.visible)
                out.push(it);
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return out;
    }

    function byText(buttons, text) {
        const found = buttons.filter(b => b.text === text);
        verify(found.length === 1, "one button " + text);
        return found[0];
    }

    // The Material under `item` (the panel's Mist).
    function materialIn(item) {
        const stack = [item];
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.mistClass !== undefined && it.radius !== undefined)
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }

    function test_theTokens() {
        compare(Tokens.radiusSheet, 17, "a sheet has the window's corner (rounding 17 at power 2.6: 16.7 circle-equivalent)");
        compare(Tokens.radiusAlert, 26, "an alert is rounder (radius.alert)");
        compare(Tokens.controlSheetButtonRadius, Tokens.radiusControl, "a sheet's buttons have every push button's corner");
        compare(Tokens.controlButtonHeight, 24);
        compare(Tokens.controlAlertButtonHeight, 28);
    }

    function test_aSheetButtonIsARoundedRectangle() {
        const b = createTemporaryObject(buttonComponent, tc, {text: "Cancel", sheet: true});
        compare(b.height, Tokens.controlButtonHeight);
        compare(b.background.radius, Tokens.controlSheetButtonRadius, "not a capsule");
        verify(b.background.radius < b.height / 2);
        compare(b.shapeRadius, Tokens.controlSheetButtonRadius, "its focus ring follows the same corner");
        compare(b.implicitWidth, Math.ceil(b.contentItem.implicitWidth + 2 * Tokens.controlPushPadding), "as wide as its label");
        // The other shapes are unchanged: a push button and an alert's are capsules.
        const push = createTemporaryObject(buttonComponent, tc, {text: "Details…", push: true});
        compare(push.background.radius, push.height / 2);
        const alert = createTemporaryObject(buttonComponent, tc, {text: "OK", capsule: true});
        compare(alert.height, Tokens.controlAlertButtonHeight);
        compare(alert.background.radius, alert.height / 2);
    }

    function test_theSharedSheet() {
        sheet.open();
        tryCompare(sheet, "visible", true);
        wait(50);
        const glass = materialIn(sheet);
        verify(glass !== null);
        compare(glass.radius, Tokens.radiusSheet);
        const buttons = buttonsIn(sheet);
        const cancel = byText(buttons, "Cancel");
        const confirm = byText(buttons, "Replace");
        const extra = byText(buttons, "Keep Both");
        for (const b of [cancel, confirm, extra]) {
            verify(b.sheet && !b.push && !b.capsule, b.text + " is a sheet button");
            compare(b.height, Tokens.controlButtonHeight, b.text);
        }
        compare(cancel.width, confirm.width, "the pair has one width");
        compare(confirm.width, Math.max(cancel.implicitWidth, confirm.implicitWidth), "the wider label's");
        compare(extra.width, extra.implicitWidth, "a leading button is as wide as its label");
        compare(confirm.mapToItem(cancel, 0, 0).x, cancel.width + Tokens.spacingSm, "8 apart");
        // 20 from the panel's right and bottom edges (the panel is the glass's parent).
        const panel = glass.parent;
        const corner = confirm.mapToItem(panel, confirm.width, confirm.height);
        compare(panel.width - corner.x, Tokens.panelSheetPadding, "20 from the right edge");
        compare(panel.height - corner.y, Tokens.panelSheetPadding, "20 from the bottom edge");
        compare(Tokens.panelSheetPadding, 20);
    }

    // The pair takes the wider label's width whichever button has it (the review of #88: with "Replace" wider than "Cancel",
    // a pair sized to the default button alone passed).
    function test_thePairTakesTheWiderLabelEitherWay() {
        const was = sheet.confirmText;
        try {
            sheet.confirmText = "OK";
            sheet.open();
            tryCompare(sheet, "visible", true);
            wait(50);
            const buttons = buttonsIn(sheet);
            const cancel = byText(buttons, "Cancel");
            const confirm = byText(buttons, "OK");
            verify(cancel.implicitWidth > confirm.implicitWidth, "Cancel is the wider label here");
            compare(confirm.width, cancel.implicitWidth, "the default button takes Cancel's width");
            compare(cancel.width, cancel.implicitWidth);
        } finally {
            sheet.close();
            sheet.confirmText = was;
        }
    }

    // A sheet never exceeds its window: in a narrow one it narrows to the window less the side margins, its text wraps and its
    // buttons stay whole inside the panel; in a wide one it keeps its width (Get Info's Change All... sheet, rc9 feedback).
    function test_aSheetNeverExceedsItsWindow() {
        const was = host.width;
        const wasMessage = sheet.message;
        try {
            sheet.message = "Do you want to change all documents like this one to open with this application?";
            sheet.open();
            tryCompare(sheet, "visible", true);
            wait(50);
            const glass = materialIn(sheet);
            const panel = glass.parent;
            compare(panel.width, Tokens.controlSheetWidth, "a normal window keeps the sheet's width");
            host.width = 300;
            wait(50);
            compare(panel.width, 300 - 2 * Tokens.spacingLg, "the window less the side margins");
            const origin = panel.mapToItem(host, 0, 0);
            verify(origin.x >= Tokens.spacingLg, "inside the window on the left");
            verify(origin.x + panel.width <= host.width - Tokens.spacingLg, "inside the window on the right");
            const buttons = buttonsIn(sheet);
            for (const b of [byText(buttons, "Cancel"), byText(buttons, "Replace")]) {
                const tl = b.mapToItem(panel, 0, 0);
                verify(tl.x >= 0 && tl.x + b.width <= panel.width, b.text + " is whole inside the panel");
            }
            host.width = 100;
            wait(50);
            const confirm = byText(buttonsIn(sheet), "Replace");
            const c = confirm.mapToItem(panel, 0, 0);
            verify(c.x >= 0 && c.x + confirm.width <= panel.width, "even a tiny window keeps the buttons whole");
        } finally {
            sheet.close();
            host.width = was;
            sheet.message = wasMessage;
        }
    }

    function test_theShellsDialog_data() {
        return [
            {tag: "sheet", sheet: true, radius: Tokens.radiusSheet},
            {tag: "alert", sheet: false, radius: Tokens.radiusAlert}
        ];
    }

    function test_theShellsDialog(data) {
        const component = Qt.createComponent(Qt.resolvedUrl("../../shell/overlay/Dialog.qml"));
        compare(component.status, Component.Ready, component.errorString());
        const dialog = createTemporaryObject(component, tc, {sheet: data.sheet, title: "Force Quit Applications"});
        verify(dialog !== null);
        const cancel = createTemporaryObject(dialogButton, null, {text: "Cancel"});
        const quit = createTemporaryObject(dialogButton, null, {text: "Force Quit", primary: true});
        dialog.buttons = [cancel, quit];
        wait(50);
        compare(dialog.cornerRadius, data.radius);
        compare(dialog.surface.radius, data.radius);
        for (const b of [cancel, quit]) {
            compare(b.sheet, data.sheet, b.text);
            compare(b.capsule, !data.sheet, b.text);
            verify(!b.push, b.text + " is no push capsule");
            compare(b.height, data.sheet ? Tokens.controlButtonHeight : Tokens.controlAlertButtonHeight);
            compare(b.background.radius, data.sheet ? Tokens.controlSheetButtonRadius : b.height / 2);
        }
        compare(cancel.width, quit.width, "one width");
        if (data.sheet) {
            const corner = quit.mapToItem(dialog, quit.width, quit.height);
            compare(dialog.width - corner.x, Tokens.panelSheetPadding, "20 from the right edge");
            compare(dialog.height - corner.y, Tokens.panelSheetPadding, "20 from the bottom edge");
        }
    }

    // UI audit 2026-11-05 U2: alert buttons that do not fit side by side stack full width, the default (last) one on top.
    function test_theShellsAlertStacks() {
        const component = Qt.createComponent(Qt.resolvedUrl("../../shell/overlay/Dialog.qml"));
        compare(component.status, Component.Ready, component.errorString());
        const dialog = createTemporaryObject(component, tc, {title: "Voulez-vous vraiment fermer la session ?"});
        const cancel = createTemporaryObject(dialogButton, null, {text: "Annuler"});
        const quit = createTemporaryObject(dialogButton, null, {text: "Fermer la session maintenant", primary: true});
        dialog.buttons = [cancel, quit];
        wait(50);
        const room = dialog.width - 2 * dialog.pad;
        compare(cancel.width, room, "full width");
        compare(quit.width, room, "full width");
        compare(cancel.x, quit.x, "one column");
        verify(quit.y < cancel.y, "the default button on top");
        const bottom = cancel.mapToItem(dialog, 0, cancel.height).y;
        compare(dialog.height - bottom, dialog.pad, "the stack ends one padding above the bottom edge");
    }

    // The grain never moves (docs/design-system.md section 8; UI audit 2026-12-09 T5.7): while the panel travels as an image, its
    // own grain is held and the grain is drawn beside the image (MistGrain, in window coordinates), then the panel's comes back.
    function named(item, name) {
        const stack = [item];
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.objectName === name)
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }

    function test_theGrainStaysStillWhileTheSheetSlides() {
        Appearance.reduceMotion = false;
        // The last test's sheet may still be leaving: a sheet opened over its leaving image takes its place without motion.
        tryVerify(() => sheet.leaving === null, 3000);
        sheet.open();
        const m = materialIn(sheet);
        verify(m && m.grainShown);
        tryVerify(() => m.grainHeld, 1000, "the panel's grain is held while it enters");
        const still = named(sheet, "sheetStillGrain");
        verify(still && still.visible, "the grain is drawn beside the entering image");
        compare(still.radius, m.radius);
        tryVerify(() => !m.grainHeld, 3000, "back on the panel once it rests");
        verify(named(m, "mistGrain").visible);
        sheet.close();
        verify(m.grainHeld, "held again while the leaving image goes");
        tryVerify(() => !m.grainHeld, 3000);
    }

    // The item as an untyped object: FieldFrame, RimmedCapsule and the sheet's leaving image are not types a test can name (the
    // template types `background` as an Item), so their own properties are read through this.
    function untyped(item: var): var {
        return item;
    }

    // ADR-0059 (the finish plan of 2026-12-12, J5): closed during its drop-in, the sheet's image leaves from where it is on screen,
    // above its place, never from its place at rest (it jumped down to it first).
    function test_closedDuringItsDropInItLeavesFromWhereItIs() {
        Appearance.reduceMotion = false;
        tryVerify(() => sheet.leaving === null, 3000);
        // At rest first: where the panel's image leaves from when the sheet is closed after its drop-in.
        sheet.open();
        wait(Tokens.motionPanel + 200);
        sheet.close();
        verify(sheet.leaving !== null);
        const atRest = tc.untyped(sheet.leaving).panelY;
        tryVerify(() => sheet.leaving === null, 3000);
        sheet.open();
        wait(Tokens.motionPanel / 4);
        sheet.close();
        verify(sheet.leaving !== null, "a leaving image");
        verify(tc.untyped(sheet.leaving).panelY < atRest - 1, "it leaves from above the place at rest, where it was: " + tc.untyped(sheet.leaving).panelY + " < " + atRest);
        tryVerify(() => sheet.leaving === null, 3000);
    }
}
