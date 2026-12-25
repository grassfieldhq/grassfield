pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.lib
import qs.miniature
import qs.platform
import qs.services

// The live miniatures as the shell runs them (docs/specs/window-tools.md § 2): shell/miniature staged by tests/shell/miniature_service.sh with
// a PanelWindow stand-in, offscreen, a dev session with scratch state. Windows are plain objects: there is no compositor. Steps:
//   a  three open: a surface each, at the bottom right, one above the other
//   b  a drag, the size from the buttons, a part
//   c  locked: none shows, none reads its window; they come back after it
//   d  closed: it stays mapped a moment, then goes; a place freed is taken again
//   e  the part picker opens for no window that is not in view, and not over the lock
// Prints "miniature-service: PASS" or FAIL and the first failure.
ShellRoot {
    id: root

    property string failure: ""
    property int step: 0

    function check(cond: bool, what: string): void {
        console.info("miniature-service: " + (cond ? "ok " : "BAD ") + what);
        if (!cond && root.failure === "")
            root.failure = what;
    }

    function finish(): void {
        console.info("miniature-service: " + (root.failure === "" ? "PASS" : "FAIL " + root.failure));
        Qt.quit();
    }

    function wait(ms: int): void {
        root.step++;
        tick.interval = ms;
        tick.restart();
    }

    component FakeWindow: QtObject {
        property string title: ""
        property string appId: "org.example.app"
    }
    FakeWindow {
        id: one
        title: "One"
    }
    FakeWindow {
        id: two
        title: "Two"
    }
    FakeWindow {
        id: three
    }

    MiniatureHost {
        id: host
    }
    PartPickerHost {
        id: picker
    }

    readonly property real right: 1920 - Tokens.spacingLg

    Timer {
        id: tick
        interval: 600
        running: true
        onTriggered: {
            const items = Miniatures.items;
            const win = host.windows.length > 0 ? host.windows[0] : null;
            switch (root.step) {
            case 0:
                if (!Settings.loaded || Screens.names.length === 0) {
                    tick.restart();
                    return;
                }
                root.check(!Miniatures.paused && host.windows.length === 0, "a: none at first");
                for (const w of [one, two, three])
                    Miniatures.add(w, null);
                break;
            case 1:
                root.check(items.length === 3 && host.windows.length === 3, "a: three surfaces (" + host.windows.length + ")");
                if (host.windows.length !== 3) {
                    root.finish();
                    return;
                }
                root.check(items.every(m => m.screenName === "OFF-1" && m.at.x + m.size.w === root.right), "a: at the right edge " + JSON.stringify(items.map(m => m.at)));
                root.check(items[1].at.y + items[1].size.h < items[0].at.y && items[2].at.y + items[2].size.h < items[1].at.y, "a: one above the other");
                root.check(items[0].at.y + items[0].size.h <= 1080 - Settings.dockFootprintFor("OFF-1", false).bottom - Tokens.spacingLg, "a: above the Dock");
                root.check(win.visible && win.card.opacity === 1 && win.reading, "a: in full view, reading its window");
                root.check(win.implicitWidth === items[0].size.w + 2 * win.edge && win.margins.left === items[0].at.x - win.edge, "a: as small as it is");
                root.check(win.card.Accessible.name === "Live miniature of One", "a: named after its window (" + win.card.Accessible.name + ")");
                Miniatures.ask(one, () => root.check(false, "a: nothing is asked past the limit"));

                win.drag(1700, 900);
                win.drag(700, 400);
                root.check(items[0].at.x < 700 && items[0].at.x + items[0].size.w > 700, "b: it follows the pointer " + JSON.stringify(items[0].at));
                win.drag(-50, -50);
                root.check(items[0].at.x === Tokens.spacingLg && items[0].at.y === Tokens.menubarHeight + Tokens.spacingLg, "b: it stays on the display, under the menu bar");
                const before = items[1].size.w;
                Miniatures.grow(items[1], 1);
                root.check(items[1].size.w === before + Tokens.miniatureSideStep && items[1].at.x + items[1].size.w === root.right, "b: larger, away from its corner");
                Miniatures.grow(items[1], 100);
                root.check(items[1].size.w === Tokens.miniatureSideMax, "b: no larger than the token");
                Miniatures.windowResized(items[2], 900, 1800);
                root.check(items[2].size.h === Tokens.miniatureSide && items[2].size.w === Tokens.miniatureSide / 2, "b: it takes the window's shape");
                Miniatures.add(three, {x: 0, y: 0, w: 1, h: 0.25});
                root.check(Miniatures.items.length === 3 && items[2].size.w === Tokens.miniatureSide && WindowTools.menuOf(three).miniature === "part", "b: a part, in the same miniature");
                break;
            case 2:
                SessionState.locked = true;
                root.check(host.windows.every(w => !w.reading && !w.wanted), "c: locked, none reads its window");
                picker.show(one);
                root.check(!picker.open, "e: no part picker over the lock");
                break;
            case 3:
                root.check(host.windows.every(w => !w.visible), "c: nor shows");
                SessionState.locked = false;
                break;
            case 4:
                root.check(host.windows.every(w => w.visible && w.reading && w.card.opacity === 1), "c: they are back");
                Miniatures.close(items[0]);
                root.check(Miniatures.entryOf(one) === null && Miniatures.open.length === 2 && win.visible && !win.reading, "d: its picture stops first");
                break;
            case 5:
                root.check(Miniatures.items.length === 2 && host.windows.length === 2, "d: then it goes");
                Miniatures.add(one, null);
                picker.show(two);
                root.check(!picker.open, "e: a window that is not in view has no part to draw over");
                break;
            case 6:
                root.check(host.windows.length === 3, "d: another takes its place");
                Miniatures.closeAll();
                break;
            case 7:
                root.check(Miniatures.items.length === 0 && host.windows.length === 0, "d: all closed");
                root.finish();
                return;
            }
            root.wait(700);
        }
    }

    // A run that never ends is a failure, not a hang.
    Timer {
        interval: 40000
        running: true
        onTriggered: {
            root.check(false, "the steps ended in time (stuck at step " + root.step + ")");
            root.finish();
        }
    }
}
