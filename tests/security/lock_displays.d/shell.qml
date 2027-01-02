pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.security.lock

// tests/security/lock_displays.sh: the lock's real view (LockView) twice, each in a window of its own as on two displays, with the one
// LockTyping that Lock.qml gives every surface. The keyboard goes from one window to the other (requestActivate), keys are typed in the
// field that has it, and what each would hand over is recorded. Nothing here locks, and no PAM exists. Prints "displays: PASS|FAIL <what>"
// and "displays: DONE".
ShellRoot {
    id: root

    property var sent: []
    property int step: 0

    LockTyping {
        id: lockTyping
    }

    component Display: Window {
        id: display
        property alias view: lockView
        property string name
        width: 800
        height: 600
        visible: true
        LockView {
            id: lockView
            anchors.fill: parent
            typing: lockTyping
            userName: "Robin Example"
            inputEnabled: true
            onSubmitted: password => root.sent = root.sent.concat([display.name + ":" + password])
        }
    }

    Display {
        id: first
        name: "first"
    }
    Display {
        id: second
        name: "second"
    }
    Component {
        id: plugged
        Display {
            name: "third"
        }
    }
    property var third: null

    function check(ok: bool, what: string): void {
        console.info("displays: " + (ok ? "PASS " : "FAIL ") + what);
    }
    // What a field holds, read as the text input holds it (the test's own words, never a person's).
    function held(display: var): string {
        const field = display.view.passwordField;
        for (const child of field.children)
            if (child.objectName === "passwordText")
                return child.text;
        return "?";
    }
    function text(display: var): var {
        return display.view.passwordField.children.find(c => c.objectName === "passwordText");
    }
    function type(display: var, letters: string): void {
        for (const letter of letters)
            display.view.passwordField.type(letter);
    }

    readonly property var steps: [
        () => first.requestActivate(),
        () => {
            root.check(first.view.keyboardHere && !second.view.keyboardHere, "the first display has the keyboard");
            root.type(first, "horse");
            root.text(first).cursorPosition = 2;
            second.requestActivate();
        },
        () => {
            root.check(second.view.keyboardHere && root.held(second) === "horse", "what was typed follows the keyboard to the other display");
            root.check(root.held(first) === "", "one field alone holds it");
            root.check(root.text(second).cursorPosition === 5, "the caret is after it");
            root.type(second, "shoe");
            second.view.passwordField.submit();
            root.check(root.sent.join() === "second:horseshoe", "Return hands over the whole password, once");
            root.check(root.held(first) === "" && root.held(second) === "", "and both fields are empty");
            first.requestActivate();
        },
        () => {
            root.check(root.held(first) === "" && root.sent.length === 1, "an empty field gives nothing, and crossing over sends nothing");
            root.type(first, "ab");
            second.view.inputEnabled = false;
            second.requestActivate();
        },
        () => {
            root.check(root.held(second) === "" && root.held(first) === "ab", "a field that takes no key gets nothing, and nothing is lost");
            second.view.inputEnabled = true;
            first.requestActivate();
        },
        () => {
            root.check(root.held(first) === "ab", "the first display still holds it");
            first.view.clear();
            second.view.clear();
            // A letter that woke the displays leaves the field when nothing follows: on the display it went to as well.
            root.type(first, "x");
            first.view.awaitAfterWake();
            second.requestActivate();
        },
        () => root.check(root.held(second) === "x", "a letter that woke the displays goes along"),
        () => {},
        () => {},
        () => {
            root.check(root.held(second) === "", "and leaves the field when nothing follows");
            root.type(second, "cd");
            root.third = plugged.createObject(root);
        },
        () => root.third.requestActivate(),
        () => {
            root.check(root.held(root.third) === "cd" && root.held(second) === "", "a display plugged in while locked takes it too");
            root.third.destroy();
        },
        () => first.requestActivate(),
        () => {
            root.check(root.held(first) === "" && lockTyping.view === first.view, "a display unplugged takes it away, and the next one starts empty");
            console.info("displays: DONE");
            Qt.quit();
        }
    ]

    Timer {
        interval: 400
        repeat: true
        running: true
        onTriggered: {
            if (root.step < root.steps.length)
                root.steps[root.step++]();
        }
    }
}
