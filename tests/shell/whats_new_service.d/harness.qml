pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Grassfield.Ui
import qs.lib
import qs.services
import qs.whatsnew

// What's New (cahier des charges section 6.11; docs/specs/updates.md U40) as the shell runs it: shell/whatsnew staged by
// tests/shell/whats_new_service.sh with a PanelWindow stand-in, offscreen, a dev session with scratch state. The software-update
// answer is the one the checker would have given while 1.0.1 was offered, with its verified notes (SoftwareUpdate.file, set
// once the service has read its own file); the version running is 1.0.1 (the test seam WhatsNew.running). Steps:
//   a  locked: the notes are due, no window is built (never over the lock)
//   s  unlocked while a security sheet holds the keyboard (a polkit or secret sheet): still no window, past the settle time
//   b  the sheet gone: once the session has settled again, the window is up with 1.0.1 and three new things
//   c  Continue: the version is presented, the window fades out, gives the keyboard back and goes (it reported gone);
//      whats-new.json is 0600 and holds {version 1, seen 1.0.1, no notes}
//   d  a shell started again (a second WhatsNew reading the same state): nothing shows, though the software-update answer
//      still offers 1.0.1 with its notes
// Prints "whats-new-service: PASS" or FAIL and the first failure.
ShellRoot {
    id: root

    property string failure: ""
    property int step: 0
    property var again: null
    readonly property var offer: ({
            version: 1, state: "available", channel: "stable", checkedAt: "2026-12-01T10:00:00Z", announced: ["grassfield 1.0.1-1"],
            grassfield: {installed: "1.0.0-1", available: "1.0.1-1", notesError: null, notes: [{version: "1.0.1-1", date: "2026-12-01",
                        notes: {en: "Windows sprout as they open.\n- Alerts ring with Grassfield's own sounds.\n2. What's New shows once after an update.\nA fourth line.",
                            fr: "Les fenêtres poussent à l'ouverture."}}]},
            omarchy: {installed: "4.0.6-1", available: null}, others: 0, otherPackages: []
        })

    function check(cond: bool, what: string): void {
        console.info("whats-new-service: " + (cond ? "ok " : "BAD ") + what);
        if (!cond && root.failure === "")
            root.failure = what;
    }

    function finish(): void {
        console.info("whats-new-service: " + (root.failure === "" ? "PASS" : "FAIL " + root.failure));
        Qt.quit();
    }

    WhatsNew {
        id: first
        language: "en"
        locked: true
        running: "1.0.1"
    }

    Component {
        id: secondShell

        WhatsNew {
            language: "en"
            locked: false
            running: "1.0.1"
        }
    }

    Process {
        id: mode
        command: ["stat", "-c", "%a", Mode.stateDir + "/whats-new.json"]
        stdout: StdioCollector {
            id: modeOut
        }
    }

    FileView {
        id: stateFile
        path: Mode.stateDir + "/whats-new.json"
        blockLoading: true
        printErrors: false
    }

    Timer {
        id: tick
        interval: 1500
        running: true
        onTriggered: {
            switch (root.step) {
            case 0:
                if (!SoftwareUpdate.loaded || !first.loaded) {
                    tick.restart();
                    return;
                }
                SoftwareUpdate.file = root.offer;
                root.check(first.view !== null && first.view.version === "1.0.1", "a: the notes of 1.0.1 are due");
                root.check(!first.shown && !first.built, "a: no window while the session is locked");
                first.securitySheet = true;
                first.locked = false;
                tick.interval = 3000;
                break;
            case 1:
                root.check(!first.shown && !first.built, "s: no window while a security sheet may hold the keyboard");
                first.securitySheet = false;
                break;
            case 2:
                root.check(first.shown && first.built, "b: the window is up once the session is unlocked and settled");
                root.check(first.window !== null && first.window.visible && first.window.settled, "b: its panel sprouted in and settled");
                root.check(root.blurWrong === "" && root.blurWhole > 0, "b: the blur is the alert as drawn (" + root.blurGrowing + " frames while it grew, " + root.blurWhole + " after" + (root.blurWrong === "" ? "" : "; " + root.blurWrong) + ")");
                root.check(first.view !== null && first.view.items.length === 3 && first.view.items[0] === "Windows sprout as they open."
                    && first.view.items[2] === "What's New shows once after an update.", "b: three new things, the first lines without their marks");
                first.continued();
                break;
            case 3:
                root.check(!first.shown && !first.built && first.window === null, "c: Continue: the window faded out and went");
                root.check(first.record.seen === "1.0.1" && first.record.pending === null, "c: 1.0.1 is recorded as presented");
                stateFile.reload();
                root.check(stateFile.text().trim() === "{\"version\":1,\"seen\":\"1.0.1\",\"pending\":null}", "c: whats-new.json: " + stateFile.text().trim());
                mode.running = true;
                root.again = secondShell.createObject(root);
                break;
            case 4:
                root.check(modeOut.text.trim() === "600", "c: whats-new.json is the user's alone (mode " + modeOut.text.trim() + ")");
                root.check(root.again !== null && root.again.loaded, "d: the next shell read the state");
                root.check(root.again !== null && root.again.view === null && !root.again.shown && !root.again.built, "d: and shows nothing again");
                root.finish();
                return;
            }
            root.step++;
            tick.restart();
        }
    }

    // The blur behind the alert as it enters (VQ-063): none before the middle of its fade, then the alert as it is drawn, in numbers, at
    // every size it takes.
    property int blurGrowing: 0
    property string blurWrong: ""
    property int blurWhole: 0
    function alertOf(item: Item): var {
        for (const c of item.children) {
            if (c.drawnRadius !== undefined && c.footerY !== undefined)
                return c;
            const found = root.alertOf(c);
            if (found !== null)
                return found;
        }
        return null;
    }

    FrameAnimation {
        running: root.step <= 2
        onTriggered: {
            const w = first.window;
            const frame = w ? root.alertOf(w.contentItem) : null;
            if (frame === null)
                return;
            const region = w.BackgroundEffect.blurRegion;
            // As drawn: the frame's fade in, in a panel that is transparent until it is shown.
            const drawn = frame.opacity * frame.parent.opacity;
            if (drawn < Tokens.materialBlurThreshold) {
                if (region !== null)
                    root.blurWrong = "a blur under an alert drawn at " + drawn.toFixed(2);
                return;
            }
            const at = frame.mapToItem(null, 0, 0);
            const width = frame.width * frame.scale;
            if (region === null || region.item !== null || Math.abs(region.x - at.x) > 1 || Math.abs(region.y - at.y) > 1 || Math.abs(region.width - width) > 1)
                root.blurWrong = region === null ? "no blur under an alert drawn at " + drawn.toFixed(2) : region.x + "+" + region.width + " for " + at.x.toFixed(1) + "+" + width.toFixed(1);
            if (frame.scale < 1)
                root.blurGrowing++;
            else
                root.blurWhole++;
        }
    }

    // A run that never ends is a failure, not a hang.
    Timer {
        interval: 60000
        running: true
        onTriggered: {
            root.check(false, "the steps ended in time (stuck at step " + root.step + ")");
            root.finish();
        }
    }
}
