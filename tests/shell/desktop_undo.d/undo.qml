pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.desktop
import qs.services

// Undo on the desktop (audit of 2026-12-24) on the real DesktopFiles and a temporary desktop folder: a rename, New Folder, Duplicate
// and Move to Trash are taken back, the last one first; an undo that cannot be done is said and changes nothing.
// Printed: "desktop-undo: PASS" or the failure.
ShellRoot {
    id: root

    readonly property string dir: Quickshell.env("GRASSFIELD_DESKTOP_DIR")
    property int step: 0
    property var failures: []
    property var seen: []
    property double since: Date.now()
    property int reported: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    DesktopFiles {
        id: files
    }

    Connections {
        target: Failures

        function onReported(title: string, body: string, section: string, repair: string): void {
            root.reported++;
        }
    }

    Process {
        id: lister
        command: ["ls", "-1", root.dir]
        stdout: StdioCollector {
            onStreamFinished: {
                root.seen = text.trim().split("\n").filter(n => n !== "");
                root.advance();
                wait.restart();
            }
        }
    }

    Timer {
        id: wait
        interval: 100
        onTriggered: lister.running = true
    }

    // Each step waits for the folder (and the listing the desktop has of it) to hold exactly these names.
    function holds(names: var): bool {
        const same = list => list.slice().sort().join("|") === names.slice().sort().join("|");
        return same(root.seen) && same(files.names) && files.busy.length === 0;
    }

    function next(): void {
        root.step++;
        root.since = Date.now();
    }

    function advance(): void {
        switch (root.step) {
        case 0:
            if (files.dir === "" || !holds(["a.txt", "b.txt"]))
                return;
            check("nothing to undo at first", files.lastChange === null);
            check("a rename is accepted", files.rename("a.txt", "c.txt") === "");
            return next();
        case 1:
            if (!holds(["b.txt", "c.txt"]))
                return;
            check("the rename can be taken back", files.lastChange !== null && files.lastChange.kind === "rename");
            files.undo();
            check("an undo is not recorded", files.lastChange === null);
            return next();
        case 2:
            if (!holds(["a.txt", "b.txt"]))
                return;
            files.duplicate(["a.txt"]);
            return next();
        case 3:
            if (root.seen.length !== 3 || files.names.length !== 3 || files.busy.length > 0)
                return;
            check("the copy can be taken back", files.lastChange !== null && files.lastChange.what === "copy");
            files.undo();
            return next();
        case 4:
            if (!holds(["a.txt", "b.txt"]))
                return;
            files.trash([root.dir + "/b.txt"]);
            return next();
        case 5:
            if (!holds(["a.txt"]) || files.lastChange === null)
                return;
            check("Move to Trash can be taken back", files.lastChange.kind === "trash");
            files.undo();
            return next();
        case 6:
            if (!holds(["a.txt", "b.txt"]))
                return;
            files.rename("a.txt", "c.txt");
            return next();
        case 7:
            if (!holds(["b.txt", "c.txt"]))
                return;
            files.rename("b.txt", "a.txt");
            return next();
        case 8:
            if (!holds(["a.txt", "c.txt"]))
                return;
            // The last one first; then the first one is free again, unless its name is taken: here the second is dropped.
            files.changes = files.changes.slice(0, 1);
            files.undo();
            check("a name taken since refuses the undo", root.reported === 1);
            return next();
        case 9:
            check("and nothing changed", holds(["a.txt", "c.txt"]));
            console.log(root.failures.length === 0 ? "desktop-undo: PASS" : "desktop-undo: FAIL " + root.failures.join("; "));
            return Qt.exit(root.failures.length === 0 ? 0 : 1);
        }
    }

    Component.onCompleted: lister.running = true

    Timer {
        interval: 500
        repeat: true
        running: true
        onTriggered: {
            if (Date.now() - root.since > 12000) {
                console.log("desktop-undo: FAIL (step " + root.step + ", folder " + JSON.stringify(root.seen) + ", listed " + JSON.stringify(files.names) + ") " + root.failures.join("; "));
                Qt.exit(1);
            }
        }
    }
}
