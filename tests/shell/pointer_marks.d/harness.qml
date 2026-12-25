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

    PointerMarksWindow {
        id: marks
    }

    readonly property var win: marks.windows.length > 0 ? marks.windows[0] : null

    function rings(): var {
        const found = [];
        const walk = item => {
            for (const c of item.children) {
                if (c.cx !== undefined && c.stroke !== undefined)
                    found.push(c);
                else
                    walk(c);
            }
        };
        if (root.win)
            walk(root.win.contentItem);
        return found;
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
            const r = root.rings()[0];
            return !!r && Math.abs(r.x + r.width / 2 - 300) < 0.01 && Math.abs(r.y + r.height / 2 - 200) < 0.01;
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
        ["and off when it ends", () => root.record(false), () => !PointerReports.clicks]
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
