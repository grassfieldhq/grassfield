pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.menubar

// `barInstances` is the staging's own property of MenuBar (tests/shell/menubar_displays.sh): qmllint reads the shipped module.
// qmllint disable unqualified missing-property

// The real menu bar on two displays, offscreen: a bar on each, and the Search item lit only where Search is open.
// Prints "menubar-displays: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property bool done: false
    property int step: 0

    MenuBar {
        id: bar
    }

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    function find(item: Item, name: string): var {
        for (const c of item.children) {
            if (c.objectName === name)
                return c;
            const hit = root.find(c, name);
            if (hit)
                return hit;
        }
        return null;
    }

    // The displays whose Search item is lit, in order.
    function lit(): string {
        return (bar.barInstances ?? []).filter(w => root.find(w.contentItem, "menubar-search").active).map(w => w.modelData.name).sort().join(" ");
    }

    function finish(): void {
        if (root.done)
            return;
        root.done = true;
        console.log(root.failures.length === 0 ? "menubar-displays: PASS" : "menubar-displays: FAIL " + root.failures.join("; "));
        Qt.quit();
    }

    Timer {
        interval: 30000
        running: true
        onTriggered: {
            root.check("finished in time (step " + root.step + ")", false);
            root.finish();
        }
    }

    Timer {
        interval: 200
        running: !root.done
        repeat: true
        onTriggered: {
            if (root.step === 0) {
                const bars = bar.barInstances ?? [];
                if (bars.length < 2 || bars.some(w => !root.find(w.contentItem, "menubar-search")))
                    return;
                root.check("nothing lit at first: " + root.lit(), root.lit() === "");
                bar.searchActive = true;
                bar.searchScreenName = "OFF-2";
            } else if (root.step === 1) {
                root.check("open on the second display, lit: " + root.lit(), root.lit() === "OFF-2");
                bar.searchScreenName = "OFF-1";
            } else if (root.step === 2) {
                root.check("open on the first display, lit: " + root.lit(), root.lit() === "OFF-1");
                bar.searchActive = false;
            } else {
                root.check("closed, lit: " + root.lit(), root.lit() === "");
                root.finish();
            }
            root.step++;
        }
    }
}
