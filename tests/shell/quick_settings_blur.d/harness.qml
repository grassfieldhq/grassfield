pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import qs.overlay
import qs.services

// The region the Overlay asks the compositor to blur behind Quick Settings is the panel, wherever it is (VQ-063). The window is
// mapped anew at each opening and learns its width after the panel was placed; under Reduce Motion nothing else moves the panel, and
// a region that follows an item does not hear the item's parent move: the blur stayed at the screen's left edge, and the icons of
// the desktop were read through the panel from the second opening on. Here the window gets its width late on purpose:
//   - Reduce Motion: the region is the panel's place, says that it changed when the window gets its width, and is right again;
//   - opened a second time: the same;
//   - with the motion: the region follows the panel frame by frame to its place.
// Prints "quick-settings-blur: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int step: 0
    property int told: 0
    property var heard: null
    property int followed: 0
    property string astray: ""

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    Overlay {
        id: overlay
    }

    readonly property var win: overlay.instances.length > 0 ? overlay.instances[0] : null

    function panelOf(item: Item): var {
        for (const c of item.children) {
            if (c.objectName === "quickSettingsPanel")
                return c;
            const found = root.panelOf(c);
            if (found !== null)
                return found;
        }
        return null;
    }

    function region(): var {
        return root.win.BackgroundEffect.blurRegion;
    }

    // "" when the region is the panel as drawn, else what it is.
    function wrong(): string {
        const panel = root.panelOf(root.win.contentItem);
        const r = root.region();
        if (panel === null || r === null)
            return panel === null ? "no panel" : "no region";
        const at = panel.mapToItem(null, 0, 0);
        return Math.abs(r.x - at.x) <= 0.5 && Math.abs(r.y - at.y) <= 0.5 && Math.abs(r.width - panel.width) <= 0.5 && Math.abs(r.height - panel.height) <= 0.5
            ? "" : r.x + "," + r.y + " " + r.width + "x" + r.height + " for " + at.x + "," + at.y + " " + panel.width + "x" + panel.height;
    }

    function open(): void {
        Popups.open("controlcenter", "OFF-1", 0, 0, "right", {});
    }

    // The compositor gives the window another width, as it does after each mapping.
    function resize(width: int): void {
        root.told = 0;
        const r = root.region();
        if (r !== null && r !== root.heard) {
            root.heard = r;
            r.changed.connect(() => root.told++);
        }
        root.win.maximumSize = Qt.size(width, root.win.height);
    }

    function finish(): void {
        console.log(root.failures.length === 0 ? "quick-settings-blur: PASS (" + root.followed + " frames on the way)" : "quick-settings-blur: FAIL " + root.failures.join("; "));
        Qt.quit();
    }

    FrameAnimation {
        running: root.step === 7
        onTriggered: {
            if (root.region() === null)
                return;
            const w = root.wrong();
            if (w !== "")
                root.astray = w;
            root.followed++;
        }
    }

    Timer {
        id: tick
        interval: 600
        repeat: true
        running: true
        onTriggered: {
            switch (root.step) {
            case 0:
                if (root.win === null)
                    return;
                Appearance.reduceMotion = true;
                root.open();
                break;
            case 1:
            case 4:
                root.check("opening " + (root.step === 1 ? 1 : 2) + ": the blur is the panel's place (" + root.wrong() + ")", root.wrong() === "");
                root.resize(root.step === 1 ? 1500 : 1400);
                break;
            case 2:
            case 5:
                root.check("the window took its width (" + root.win.width + ")", root.win.width === (root.step === 2 ? 1500 : 1400));
                root.check("the region says that it changed", root.told > 0);
                root.check("and is the panel's place again (" + root.wrong() + ")", root.wrong() === "");
                Popups.close();
                if (root.step === 5)
                    Appearance.reduceMotion = false;
                break;
            case 3:
                root.check("closed, no blur", root.region() === null);
                root.open();
                break;
            case 6:
                // The exit has ended; the entrance with the motion is followed by the FrameAnimation above.
                root.open();
                break;
            case 7:
                root.check("the blur goes with the panel as it slides (" + root.astray + ")", root.astray === "" && root.followed > 2);
                root.check("to its place (" + root.wrong() + ")", root.wrong() === "");
                root.finish();
                return;
            }
            root.step++;
        }
    }

    // A run that never ends is a failure, not a hang.
    Timer {
        interval: 60000
        running: true
        onTriggered: {
            root.check("the steps ended in time (stuck at step " + root.step + ")", false);
            root.finish();
        }
    }
}
