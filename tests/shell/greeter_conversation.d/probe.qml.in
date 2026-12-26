import QtQuick
import Quickshell
import "GREETER_UI"

// The login screen's conversation (packaging/greetd/ui/Login.qml) with a greetd that answers the cancel of a failed attempt with an
// error, as the real one does (A10-12). Run by tests/shell/greeter_conversation.sh with GREETD_SOCK on tests/shell/fake_greetd.py;
// GREETER_UI is the greeter's folder (a link beside this file). Prints what the screen would say after each step, one line each.
ShellRoot {
    id: root

    property var steps: ["wrong", "wrong", "wrong", "right"]
    property int step: -1

    Login {
        id: login
        user: "ada"
    }

    function next(): void {
        root.step++;
        if (root.step >= root.steps.length) {
            Qt.quit();
            return;
        }
        login.begin(root.steps[root.step] === "right" ? "correct-horse-7" : "wrong-pass-42");
    }

    Timer {
        interval: 700
        repeat: true
        running: true
        onTriggered: {
            if (root.step >= 0)
                console.log("greeter-conversation: " + root.steps[root.step] + " | " + login.message + " | " + login.details + " | busy " + login.busy + " | launching " + login.launching);
            root.next();
        }
    }
}
