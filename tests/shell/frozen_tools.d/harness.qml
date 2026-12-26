pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.capture
import qs.lib
import qs.services

// See tests/shell/frozen_tools.sh. A dev session without a helper: what would be run is only logged, and CaptureFrozen.answered says
// which frozen screen was answered.
ShellRoot {
    id: root

    property var failures: []

    Capture {
        id: capture
        locked: SessionState.locked
    }

    readonly property var frozen: capture.frozen

    function token(n: int): string {
        return String(n).repeat(32);
    }

    // The helper's state file as it writes it.
    function state(fields: var): void {
        file.setText(JSON.stringify(Object.assign({v: 1, phase: "idle"}, fields)));
    }

    function freeze(kind: string, n: int): void {
        root.state({phase: "frozen", kind: kind, mode: "selection", token: root.token(n),
            frames: [{output: "OFF-1", name: "0.ppm", rect: {x: 0, y: 0, w: 1920, h: 1080}, scale: 1}]});
    }

    FileView {
        id: file
        path: CaptureState.path
        atomicWrites: true
        printErrors: false
    }

    Process {
        id: frame
        command: ["python3", "-I", "-c", "import os,sys\nd=sys.argv[1]+'/frozen'\nos.makedirs(d,0o700,exist_ok=True)\nopen(d+'/0.ppm','wb').write(b'P6\\n1920 1080\\n255\\n'+bytes((47,111,212))*1920*1080)", CaptureState.folder]
        running: true
        onExited: root.next()
    }

    // Each step does something, then waits until its condition holds (5 s at most).
    readonly property var plan: [
        ["the helper's state is read", () => root.state({phase: "selecting", kind: "shot"}), () => CaptureState.phase === "selecting"],
        ["idle", () => root.state({}), () => CaptureState.phase === "idle"],
        ["a tool opens on its frozen screen", () => {
            capture.tool = "ruler";
            root.freeze("tool", 1);
        }, () => root.frozen.open && root.frozen.tooling && root.frozen.tool === "ruler"],
        ["it lets the helper go once its frames are read", () => {}, () => root.frozen.released && root.frozen.answered === root.token(1)],
        ["it stays when the helper is idle", () => root.state({}), () => CaptureState.phase === "idle" && root.frozen.open],
        ["a screenshot's frozen screen takes its place", () => root.freeze("shot", 2), () => root.frozen.open && !root.frozen.tooling && !root.frozen.released],
        ["it waits for the choice", () => {}, () => root.frozen.answered === root.token(1)],
        ["a cancel answers it and closes it", () => root.frozen.answer(""), () => !root.frozen.open && root.frozen.answered === root.token(2)],
        ["idle after it", () => root.state({}), () => CaptureState.phase === "idle"],
        ["a tool, before a picture of the screen", () => root.freeze("tool", 6), () => root.frozen.open && root.frozen.released && !CaptureState.frozenReady],
        ["it goes, and the picture waits for that", () => root.state({phase: "shooting", kind: "shot", seq: "a1"}), () => !root.frozen.open && CaptureState.frozenReady && CaptureState.ackedSeq === "a1"],
        ["idle again", () => root.state({}), () => CaptureState.phase === "idle"],
        ["a tool nobody asked for is cancelled", () => {
            capture.tool = "";
            root.freeze("tool", 3);
        }, () => root.frozen.answered === root.token(3) && !root.frozen.open],
        ["a tool again", () => {
            capture.tool = "color";
            root.freeze("tool", 4);
        }, () => root.frozen.open && root.frozen.released],
        ["the lock closes it", () => {
            SessionState.locked = true;
        }, () => !root.frozen.open],
        ["nothing opens under the lock", () => root.freeze("tool", 5), () => CaptureState.state.token === root.token(5) && !root.frozen.open],
        ["the unlock opens nothing by itself", () => {
            root.state({});
            SessionState.locked = false;
        }, () => CaptureState.phase === "idle" && !root.frozen.open]
    ]
    property int at: -1
    property real since: 0

    function next(): void {
        at++;
        if (at >= plan.length) {
            console.info(failures.length === 0 ? "frozen-tools: PASS (" + plan.length + " steps)" : "frozen-tools: FAIL " + failures.join("; "));
            Qt.quit();
            return;
        }
        since = Date.now();
        plan[at][1]();
        poll.restart();
    }

    Timer {
        id: poll
        interval: 50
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
