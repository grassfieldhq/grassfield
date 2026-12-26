pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import qs.osd
import qs.platform
import qs.services

// See tests/shell/pointer_marks.sh.
ShellRoot {
    id: root

    property var failures: []
    property real widest: 0
    property int askedThen: 0

    PointerMarksWindow {
        id: marks
    }

    readonly property var win: marks.windows.length > 0 ? marks.windows[0] : null

    function rings(): var {
        const found = [];
        const walk = item => {
            for (const c of item.children) {
                if (c.stroke !== undefined && c.visible)
                    found.push(c);
                else
                    walk(c);
            }
        };
        if (root.win)
            walk(root.win.contentItem);
        return found;
    }

    // Hyprland's request socket: it answers j/cursorpos with `pointer`.
    property var pointer: ({x: 640, y: 360})
    property int asked: 0
    property real askedAt: 0

    SocketServer {
        active: true
        path: Quickshell.env("GF_HARNESS_SOCKET")
        handler: Socket {
            id: answer

            parser: SplitParser {
                splitMarker: ""
                onRead: data => {
                    if (data !== "j/cursorpos")
                        return;
                    root.asked++;
                    root.askedAt = Date.now();
                    answer.write(JSON.stringify(root.pointer));
                    answer.flush();
                    answer.connected = false;
                }
            }
        }
    }

    function centred(r: var, x: real, y: real): bool {
        return !!r && Math.abs(r.x + r.width / 2 - x) < 0.01 && Math.abs(r.y + r.height / 2 - y) < 0.01;
    }

    function press(x: real, y: real): void {
        PointerReports.clicked(x, y);
    }

    FileView {
        id: file
        path: CaptureState.path
        atomicWrites: true
        printErrors: false
    }

    function record(on: bool): void {
        file.setText(JSON.stringify(on ? {v: 1, phase: "recording", kind: "recording", started: Date.now()} : {v: 1, phase: "idle"}));
    }

    readonly property var plan: [
        ["the helper's state is read", () => root.record(true), () => CaptureState.recording],
        ["a window for the display", () => {}, () => root.win !== null],
        ["without the plugin nothing is asked", () => {
            Settings.setShowClicks(true);
            Settings.setCaptureOption("showClicks", true);
        }, () => Settings.showClicks && Settings.captureShowClicks && !PointerMarks.clicksOn && !PointerReports.clicks],
        ["with it, the plugin is asked", () => {
            Capabilities.pluginPresent = true;
            Capabilities.features = ["decorations", "config", "pointer-clicks"];
        }, () => PointerMarks.clicksOn && PointerReports.clicks],
        ["nothing is mapped before a click", () => {}, () => !root.win.visible && root.rings().length === 0],
        ["a click marks its place", () => root.press(300, 200), () => root.win.visible && root.rings().length === 1 && root.rings()[0].cx === 300 && root.rings()[0].cy === 200],
        ["the ring is centred on it", () => {}, () => {
            return root.centred(root.rings()[0], 300, 200);
        }],
        ["it goes, and the surface with it", () => {}, () => root.rings().length === 0 && !root.win.visible],
        ["two clicks, two rings", () => {
            root.press(10, 10);
            root.press(400, 10);
        }, () => root.rings().length === 2],
        ["both end", () => {}, () => root.rings().length === 0 && !root.win.visible],
        ["a click on another display is not this one's", () => root.press(2500, 10), () => root.rings().length === 0 && !root.win.visible],
        ["Reduce Motion: a still ring", () => {
            Appearance.reduceMotion = true;
            root.press(300, 200);
        }, () => root.rings().length === 1 && root.rings()[0].width === Tokens.presentationClickSize && root.rings()[0].opacity === 1],
        ["which goes too", () => {}, () => root.rings().length === 0],
        ["the lock ends what shows", () => {
            root.press(300, 200);
            SessionState.locked = true;
        }, () => root.rings().length === 0 && !PointerReports.clicks],
        ["nothing shows under it", () => root.press(300, 200), () => root.rings().length === 0 && !root.win.visible],
        ["for a recording alone", () => {
            SessionState.locked = false;
            Settings.setShowClicks(false);
        }, () => PointerReports.clicks],
        ["and off when it ends", () => root.record(false), () => !PointerReports.clicks],
        ["Find Pointer: the key asks Hyprland, without the plugin", () => {
            Appearance.reduceMotion = false;
            Capabilities.features = [];
            PointerReports.socketPath = Quickshell.env("GF_HARNESS_SOCKET");
            PointerMarks.find();
        }, () => root.asked > 0 && root.win.visible && root.rings().length === 1 && root.centred(root.rings()[0], 640, 360)],
        ["it closes on the pointer", () => root.widest = root.rings()[0]?.width ?? 0, () => root.widest > Tokens.presentationFindSize * 2
                && root.rings()[0]?.width === Tokens.presentationFindSize],
        ["and goes with it", () => root.pointer = {x: 700, y: 410}, () => root.centred(root.rings()[0], 700, 410)],
        ["then fades and leaves no surface", () => {}, () => !PointerMarks.finding && !root.win.visible && root.rings().length === 0],
        ["nothing is asked once it is gone", () => root.askedAt = Date.now(), () => Date.now() - root.askedAt > 300],
        ["a shake, with the plugin", () => {
            Capabilities.features = ["decorations", "config", "pointer-clicks", "pointer-shake"];
        }, () => PointerReports.shake],
        ["finds it too", () => PointerReports.shaken(700, 410), () => root.rings().length === 1],
        ["Reduce Motion: a still ring, there at its size", () => {
            PointerMarks.findEnded();
            Appearance.reduceMotion = true;
            PointerReports.shaken(700, 410);
        }, () => root.rings()[0]?.width === Tokens.presentationFindSize && root.rings()[0].opacity > 0],
        ["the lock ends it", () => SessionState.locked = true, () => !PointerMarks.finding && !root.win.visible && !PointerReports.shake],
        ["the key finds nothing under the lock", () => {
            root.askedThen = root.asked;
            PointerMarks.find();
            PointerReports.shaken(700, 410);
        }, () => Date.now() - root.since > 200 && root.asked === root.askedThen && !PointerMarks.finding]
    ]
    property int at: -1
    property real since: 0

    Component.onCompleted: root.next()

    function next(): void {
        at++;
        if (at >= plan.length) {
            console.info(failures.length === 0 ? "pointer-marks: PASS (" + plan.length + " steps)" : "pointer-marks: FAIL " + failures.join("; "));
            Qt.quit();
            return;
        }
        since = Date.now();
        plan[at][1]();
        poll.restart();
    }

    Timer {
        id: poll
        interval: 30
        repeat: true
        onTriggered: {
            const ok = root.plan[root.at][2]();
            if (!ok && Date.now() - root.since < 5000)
                return;
            stop();
            if (!ok)
                root.failures.push(root.plan[root.at][0]);
            root.next();
        }
    }
}
