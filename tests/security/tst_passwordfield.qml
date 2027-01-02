import QtQuick
import QtQuick.Window
import QtTest
import Grassfield.Ui

// PasswordField's copy rules (ui/Grassfield/Ui/PasswordField.qml, in Grassfield.Ui since the login screen shares it, ADR-0071;
// the opus review of step 9c, MINOR, from its reviewer's probe):
// hidden, Qt's password echo copies nothing; shown (reveal) with copyable false (a secret sheet's Show password), nothing
// can be selected, copied or cut, by keys or the mouse; shown with the default copyable true (the polkit sheet's visible
// answers), the field keeps Qt's own behaviour.
Item {
    id: stage
    width: 400
    height: 200

    PasswordField {
        id: secret
        y: 0
        width: 300
    }
    PasswordField {
        id: second
        y: 40
        width: 300
        accessibleName: "Verify the new password"
    }
    Button {
        id: button
        y: 140
        text: "OK"
    }
    TextInput {
        id: other
        y: 100
        width: 300
        height: 30
    }

    LockMessage {
        id: line
        y: 180
        hint: "Or touch the reader"
    }

    // A window that never gets the keyboard (a sheet's, before the click that gives it).
    Component {
        id: heldWindow
        Window {
            property alias held: heldField
            width: 100
            height: 40
            flags: Qt.WindowDoesNotAcceptFocus
            visible: true
            PasswordField {
                id: heldField
                width: 100
            }
        }
    }

    TestCase {
        name: "PasswordField"
        when: windowShown

        function inner() {
            for (let i = 0; i < secret.children.length; i++) {
                if (secret.children[i].echoMode !== undefined)
                    return secret.children[i];
            }
            return null;
        }

        // The clipboard holds "marker"; returns what it holds after `act`.
        function clipboardAfter(act) {
            other.text = "marker";
            other.selectAll();
            other.copy();
            act();
            other.text = "";
            other.paste();
            return other.text;
        }

        function typeSecret() {
            secret.clear();
            secret.forceActiveFocus();
            for (const c of "sec")
                keyClick(c);
        }

        function init() {
            secret.reveal = false;
            secret.copyable = true;
        }

        // R-8.3: Tab goes through the fields and the buttons in the reading order and comes back, both ways.
        function test_tabReachesEveryField() {
            secret.forceActiveFocus();
            keyClick(Qt.Key_Tab);
            verify(second.activeFocus, "the second field");
            keyClick("x");
            compare(second.length, 1, "and what is typed goes there");
            second.clear();
            keyClick(Qt.Key_Tab);
            verify(button.activeFocus);
            keyClick(Qt.Key_Tab);
            verify(secret.activeFocus, "round to the first field");
            keyClick(Qt.Key_Backtab);
            verify(button.activeFocus);
            keyClick(Qt.Key_Backtab);
            verify(second.activeFocus);
        }

        // Qt drops the name of a password text: the description says which field it is.
        function test_theFieldSaysWhichItIs() {
            verify(second.Accessible.passwordEdit);
            compare(second.Accessible.description, "Verify the new password");
            second.reveal = true;
            compare(second.Accessible.description, "", "shown as typed, its name is enough");
            compare(second.Accessible.name, "Verify the new password");
            second.reveal = false;
        }

        // The keyboard is in its text input, which assistive technologies do not see, so Qt tells them nothing when it comes: the field
        // does. Untold, a screen reader stays on the field before, and says each letter of the password aloud (VQ-057).
        function test_theFieldSaysItHasTheKeyboard() {
            other.forceActiveFocus();
            verify(!secret.Accessible.focused);
            secret.forceActiveFocus();
            verify(secret.Accessible.focused);
            second.forceActiveFocus();
            verify(second.Accessible.focused);
            verify(!secret.Accessible.focused, "one field at a time");
            other.forceActiveFocus();
            verify(!second.Accessible.focused);
        }

        // The lock face's form (no ring) has an outline under Increase Contrast, in its host's text colour, and none otherwise.
        function test_theLockFacesOutline() {
            const outline = findChild(second, "passwordOutline");
            verify(outline !== null);
            second.focusRing = false;
            second.textColor = "#FFFFFF";
            Appearance.increaseContrast = false;
            verify(!outline.visible);
            Appearance.increaseContrast = true;
            verify(outline.visible);
            verify(outline.border.width > 0);
            compare(outline.border.color.r, 1);
            verify(outline.border.color.a >= 0.5, "3:1 on the dark inset");
            second.focusRing = true;
            verify(!outline.visible, "the shared field has its own edge");
            Appearance.increaseContrast = false;
        }

        // The ring and the caret show only while the window has the keyboard: a sheet shown without it gives its field the focus
        // inside the window first, and must not look ready to be typed into.
        function test_theCaretWaitsForTheKeyboard() {
            secret.forceActiveFocus();
            tryCompare(secret, "keyboardHere", true);
            verify(inner().cursorVisible);
            secret.busy = true;
            verify(!inner().cursorVisible, "read-only while an attempt is checked");
            secret.busy = false;
            verify(inner().cursorVisible);
            const held = createTemporaryObject(heldWindow, stage);
            const field = held.held;
            field.forceActiveFocus();
            verify(field.activeFocus || field.focus);
            verify(!field.keyboardHere);
            const text = findChild(field, "passwordText");
            verify(!text.cursorVisible, "no caret in a window without the keyboard");
            verify(!findChild(field, "passwordBox").ringShown, "nor a ring");
        }

        function test_hiddenCopiesNothing() {
            compare(clipboardAfter(() => {
                typeSecret();
                keySequence(StandardKey.SelectAll);
                keySequence(StandardKey.Copy);
            }), "marker");
        }

        function test_shownGuardedCopiesNothing() {
            secret.reveal = true;
            secret.copyable = false;
            verify(secret.guarded);
            compare(inner().echoMode, TextInput.Normal);
            compare(inner().selectByMouse, false, "no mouse selection (it would fill the primary selection)");
            compare(clipboardAfter(() => {
                typeSecret();
                keySequence(StandardKey.SelectAll);
                keySequence(StandardKey.Copy);
                keySequence(StandardKey.Cut);
                keyClick(Qt.Key_Left, Qt.ShiftModifier);
                keySequence(StandardKey.Copy);
            }), "marker", "neither Select All nor a Shift selection, Copy nor Cut reaches the clipboard");
            compare(secret.length, 3, "Cut took nothing away");
            compare(inner().selectedText, "");
        }

        function test_aSelectionGoesWhenTheTextShows() {
            typeSecret();
            keySequence(StandardKey.SelectAll);
            compare(inner().selectedText.length, 3, "hidden, a selection is possible (password echo copies nothing)");
            secret.copyable = false;
            secret.reveal = true;
            compare(inner().selectedText, "", "dropped as the text shows");
        }

        // A1-14, A11-44: the lock looks at a key first (the one that woke the displays), and its Change User passes on a letter.
        function test_theHostLooksAtAKeyFirst() {
            secret.clear();
            secret.forceActiveFocus();
            secret.keyFilter = event => event.key === Qt.Key_Space;
            keyClick(Qt.Key_Space);
            compare(secret.length, 0, "taken by the host");
            keyClick(Qt.Key_A);
            compare(secret.length, 1);
            secret.keyFilter = null;
            keyClick(Qt.Key_Space);
            compare(secret.length, 2);
        }

        function test_aLetterFromAnotherControl() {
            secret.clear();
            secret.type("m");
            secret.type("\u001b");
            secret.type("\r");
            secret.type("");
            compare(secret.length, 1);
            secret.busy = true;
            secret.type("o");
            compare(secret.length, 1, "nothing while the password is being checked");
            secret.busy = false;
        }

        function test_theLastLineIsTheHint() {
            compare(line.text, "Or touch the reader");
            line.capsLock = true;
            verify(line.text !== "Or touch the reader");
            line.message = "Wrong";
            compare(line.text, "Wrong");
        }

        function test_defaultRevealKeepsQtBehaviour() {
            secret.reveal = true;
            verify(!secret.guarded);
            compare(inner().selectByMouse, true, "the TextInput's default, unchanged");
        }
    }
}
