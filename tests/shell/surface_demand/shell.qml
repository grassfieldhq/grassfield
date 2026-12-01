import QtQuick
import Quickshell
import qs.lib

// Stability audit 2026-11-30, 4.3: shell.qml builds Search, Overview, Apps, the OSD window and the app switcher's window on first
// use and destroys them SurfaceDemand.lingerMs after their last use. This drives a real LazyLoader bound the way shell.qml binds
// it (activeAsync: demand.wanted) with a 300 ms linger:
//   - nothing is built before the first use;
//   - a request (want) builds it; left closed, it is destroyed once the linger has passed, and not before;
//   - while in use (open) it stays however long; closed, it lingers from the close;
//   - a use within the linger keeps it (the same object), a request after the linger builds a new one.
// Prints "surface-demand: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int step: 0
    property real at: 0
    property var first: null
    property bool open: false

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    function finish(): void {
        if (root.failures.length === 0) {
            console.log("surface-demand: PASS");
            Qt.exit(0);
        } else {
            console.log("surface-demand: FAIL " + root.failures.join(", "));
            Qt.exit(1);
        }
    }

    SurfaceDemand {
        id: demand
        inUse: root.open
        lingerMs: 300
    }

    LazyLoader {
        id: loader
        activeAsync: demand.wanted

        QtObject {
            property string name: "surface"
        }
    }

    Timer {
        interval: 60000
        running: true
        onTriggered: {
            root.check("finished in time (step " + root.step + ")", false);
            root.finish();
        }
    }

    Timer {
        interval: 25
        repeat: true
        running: true
        onTriggered: {
            const t = Date.now() - root.at;
            switch (root.step) {
            case 0:
                if (t < 200)
                    return;
                root.check("nothing is built before the first use", !demand.wanted && loader.item === null);
                demand.want();
                root.at = Date.now();
                root.step = 1;
                return;
            case 1:
                if (loader.item === null) {
                    if (t > 5000) {
                        root.check("a request builds the surface", false);
                        root.finish();
                    }
                    return;
                }
                root.first = loader.item;
                root.step = 2;
                return;
            case 2:
                // Left closed after the request: still built well within the linger.
                if (t < 150)
                    return;
                root.check("a surface left closed stays built within the linger", loader.item === root.first);
                root.step = 3;
                return;
            case 3:
                if (loader.item !== null) {
                    if (t > 5000) {
                        root.check("a surface left closed is destroyed after the linger", false);
                        root.finish();
                    }
                    return;
                }
                root.check("destroyed no sooner than the linger (" + t + " ms)", t >= 300);
                // Opened: built again, kept while open for longer than the linger.
                root.open = true;
                root.at = Date.now();
                root.step = 4;
                return;
            case 4:
                if (t < 900)
                    return;
                root.check("a surface in use stays built past the linger", demand.wanted && loader.item !== null);
                root.first = loader.item;
                root.open = false;
                root.at = Date.now();
                root.step = 5;
                return;
            case 5:
                // Used again within the linger: the same surface, the linger counted from this close.
                if (t < 150)
                    return;
                root.open = true;
                root.open = false;
                root.at = Date.now();
                root.step = 6;
                return;
            case 6:
                if (t < 200)
                    return;
                root.check("a use within the linger keeps the same surface", loader.item === root.first && loader.item !== null);
                root.step = 7;
                return;
            case 7:
                if (loader.item !== null) {
                    if (t > 5000) {
                        root.check("destroyed after the last use's linger", false);
                        root.finish();
                    }
                    return;
                }
                root.check("the linger is counted from the last use (" + t + " ms)", t >= 300);
                demand.want();
                root.at = Date.now();
                root.step = 8;
                return;
            case 8:
                if (loader.item === null) {
                    if (t > 5000) {
                        root.check("a request after the linger builds it again", false);
                        root.finish();
                    }
                    return;
                }
                root.check("a request after the linger builds a new surface", loader.item !== root.first);
                root.finish();
                return;
            }
        }
    }
}
