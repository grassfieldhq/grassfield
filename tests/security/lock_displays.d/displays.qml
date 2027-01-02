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
    // A display whose lock view comes once its window already has the keyboard.
    Component {
        id: late
        Window {
            id: lateWindow
            readonly property var view: lateLoader.item
            property alias ready: lateLoader.active
            width: 800
            height: 600
            visible: true
            Loader {
                id: lateLoader
                anchors.fill: parent
                active: false
                sourceComponent: LockView {
                    typing: lockTyping
                    userName: "Robin Example"
                    inputEnabled: true
                }
            }
        }
    }
    property var fourth: null

    function key(code: int, letter: string): var {
        return {key: code, text: letter, isAutoRepeat: false};
    }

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
            // As Lock.qml does when the surface goes.
            lockTyping.gone(first.view);
            root.check(lockTyping.view === root.third.view, "a display that did not have the keyboard goes without a word");
            lockTyping.gone(root.third.view);
            root.check(lockTyping.view === null, "the view of a display that goes is forgotten");
            root.third.destroy();
        },
        () => first.requestActivate(),
        () => {
            root.check(root.held(first) === "" && lockTyping.view === first.view, "a display unplugged takes it away, and the next one starts empty");
            root.type(first, "ef");
            root.fourth = late.createObject(root);
        },
        () => root.fourth.requestActivate(),
        () => {
            root.check(root.held(first) === "ef", "a window without its view yet takes nothing");
            root.fourth.ready = true;
        },
        () => {
            root.check(root.held(root.fourth) === "ef" && root.held(first) === "", "a view that comes in a window that has the keyboard takes it");
            first.requestActivate();
        },
        () => {
            root.fourth.destroy();
            root.check(root.held(first) === "ef", "and gives it back");
            first.view.clear();
            // The focus of the other view is on another control, as after a Tab to Change User.
            second.view.forceActiveFocus();
            second.contentItem.forceActiveFocus();
            root.type(first, "gh");
            second.requestActivate();
        },
        () => {
            root.check(root.held(second) === "gh" && second.view.passwordField.activeFocus, "the field that takes it has the focus, so Return is its own");
            second.view.clear();
            first.requestActivate();
        },
        () => {
            // The key that woke the displays was seen on the first display: the next one is the password's, on the second too.
            first.view.displaysOff = true;
            second.view.displaysOff = true;
            root.check(first.view.takesWakeKey(root.key(Qt.Key_Space, " ")), "the key that wakes the displays is taken");
            second.requestActivate();
        },
        () => {
            root.check(!second.view.takesWakeKey(root.key(Qt.Key_Space, " ")), "and the next one is not, on the other display");
            first.view.displaysOff = false;
            second.view.displaysOff = false;
            first.requestActivate();
        },
        () => {
            // A letter that woke the displays, and a field that takes no key: it stays where it is, and leaves as it would have.
            root.type(first, "y");
            first.view.awaitAfterWake();
            second.view.inputEnabled = false;
            second.requestActivate();
        },
        () => root.check(root.held(first) === "y" && root.held(second) === "", "a letter that could not follow stays"),
        () => {},
        () => {},
        () => {
            root.check(root.held(first) === "", "and leaves the field all the same");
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
