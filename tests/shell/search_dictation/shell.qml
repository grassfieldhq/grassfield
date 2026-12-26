pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.search

// Dictation in Search (scripts/dev/test.sh: `qs -p tests/shell/search_dictation`, offscreen; prints "search-dictation: PASS" or the
// failures): the real Dictation.qml on a real state file, written as Voxtype writes it. Return is held while the tool types and a
// moment after, and never when Search is closed, when the tool is not there or when its file goes away.
ShellRoot {
    id: root

    readonly property string dir: Quickshell.env("GRASSFIELD_TEST_TMP") + "/dictation"
    property var failures: []

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    Dictation {
        id: dictation
        runtimeDir: root.dir
    }

    // Each step: the shell command that changes the file, how long to wait, what is checked.
    readonly property var plan: [
        {sh: "true", active: true, wait: 200, holds: false, name: "no file: Return is the person's"},
        {sh: "mkdir -p \"$1/voxtype\" && printf idle > \"$1/voxtype/state\"", active: false, wait: 200, holds: false, name: "Search closed"},
        {sh: "true", active: true, wait: 200, holds: false, name: "the tool is there and waits"},
        {sh: "printf recording > \"$1/voxtype/state\"", active: true, wait: 200, holds: false, name: "the person speaks"},
        {sh: "printf transcribing > \"$1/voxtype/state\"", active: true, wait: 200, holds: true, name: "the tool types"},
        {sh: "printf idle > \"$1/voxtype/state\"", active: true, wait: 60, holds: true, name: "just after its last key"},
        {sh: "true", active: true, wait: 600, holds: false, name: "a moment later"},
        {sh: "printf transcribing > \"$1/voxtype/state\"", active: true, wait: 200, holds: true, name: "a second sentence"},
        {sh: "true", active: false, wait: 60, holds: false, name: "closing Search forgets it"},
        {sh: "true", active: true, wait: 200, holds: true, name: "opened again while it types"},
        {sh: "rm -r \"$1/voxtype\"", active: true, wait: 900, holds: false, name: "the tool stopped and took its file away"}
    ]
    property int at: -1

    function next(): void {
        at++;
        if (at === plan.length) {
            console.log(failures.length === 0 ? "search-dictation: PASS" : "search-dictation: FAIL: " + failures.join("; "));
            Qt.exit(failures.length === 0 ? 0 : 1);
            return;
        }
        dictation.active = plan[at].active;
        change.command = ["sh", "-c", plan[at].sh, "sh", dir];
        change.running = true;
    }

    Process {
        id: change
        onExited: { // qmllint disable signal-handler-parameters
            wait.interval = root.plan[root.at].wait;
            wait.start();
        }
    }

    Timer {
        id: wait
        onTriggered: {
            root.check(root.plan[root.at].name, dictation.holdsReturn() === root.plan[root.at].holds);
            root.next();
        }
    }

    Component.onCompleted: next()
}
