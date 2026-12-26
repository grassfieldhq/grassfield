import QtQuick
import Quickshell
import qs.platform
import qs.switcher

// Audit of 2026-12-25, A3-01: a quick Super+Tab after a rest. The switcher's window is destroyed 30 s after its last use, so the commit has no
// surface to wait for and activates its app at once: the keyboard must not go back to the window just left (FocusReturn.restoreWanted).
// The real Switcher, without a compositor: its session is set as a press of Super+Tab sets it. Prints "switcher-first-use: PASS" or the
// failures.
ShellRoot {
    id: root

    property var failures: []
    property int restored: 0
    property int step: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    Switcher {
        id: switcher
    }

    Connections {
        target: FocusReturn

        function onRestoreWantedChanged(): void {
            if (FocusReturn.restoreWanted)
                root.restored++;
        }
    }

    // A hold of Super with one app to go to, then what ends it.
    function hold(built: bool): void {
        root.restored = 0;
        switcher.surfaceBuilt = built;
        switcher.surfaceUp = built;
        if ("committed" in switcher)
            switcher.committed = false; // as the first press of a hold does
        switcher.apps = [{key: "a", name: "A", icon: "", entry: null, windows: [], stamp: 1}];
        switcher.session = {phase: "pending", selected: 0, count: 1};
    }

    Timer {
        interval: 100
        repeat: true
        running: true
        onTriggered: {
            switch (root.step++) {
            case 0:
                root.hold(false);
                root.check("a session runs", switcher.active);
                switcher.release("");
                break;
            case 1:
                root.check("the commit ended the session", !switcher.active && switcher.target === null);
                root.check("the first use: the window chosen keeps the keyboard", root.restored === 0);
                root.hold(true);
                switcher.release("");
                break;
            case 2:
                root.check("with the surface up: the same", root.restored === 0);
                switcher.activateTarget();
                root.hold(false);
                switcher.cancel();
                break;
            case 3:
                root.check("Escape gives the keyboard back", root.restored === 1);
                console.log(root.failures.length === 0 ? "switcher-first-use: PASS" : "switcher-first-use: FAIL " + root.failures.join(", "));
                Qt.exit(root.failures.length);
            }
        }
    }
}
