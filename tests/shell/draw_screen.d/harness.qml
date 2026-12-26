pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.capture
import qs.services

// See tests/shell/draw_screen.sh. A dev session without a helper: what would be run is only logged.
ShellRoot {
    id: root

    property var failures: []

    Capture {
        id: capture
        locked: SessionState.locked
    }

    TestEvent {
        id: events
    }

    readonly property var drawing: capture.drawing
    readonly property var win: root.drawing !== null && root.drawing.windows.length > 0 ? root.drawing.windows[0] : null

    // The one item with this objectName in the display's window.
    function part(name: string): var {
        const find = item => {
            for (const c of item.children) {
                if (c.objectName === name)
                    return c;
                const inside = find(c);
                if (inside)
                    return inside;
            }
            return null;
        };
        return root.win ? find(root.win.contentItem) : null;
    }

    // The shapes on the screen: -1 while the drawing is not shown.
    function shapes(): int {
        const scene = root.part("shapeRepeater");
        return scene && scene.parent.visible ? scene.count : -1;
    }

    function drag(x1: real, y1: real, x2: real, y2: real): void {
        const sheet = root.part("sheet");
        events.mousePress(sheet, x1, y1, Qt.LeftButton, Qt.NoModifier, -1);
        for (let i = 1; i <= 8; i++)
            events.mouseMove(sheet, x1 + (x2 - x1) * i / 8, y1 + (y2 - y1) * i / 8 + (i % 2) * 6, -1, Qt.LeftButton, Qt.NoModifier);
        events.mouseRelease(sheet, x2, y2, Qt.LeftButton, Qt.NoModifier, -1);
    }

    function click(name: string): void {
        const button = root.part(name);
        events.mouseClick(button, button.width / 2, button.height / 2, Qt.LeftButton, Qt.NoModifier, -1);
    }

    function token(n: int): string {
        return String(n).repeat(32);
    }

    // The helper's state file as it writes it.
    function state(fields: var): void {
        file.setText(JSON.stringify(Object.assign({v: 1, phase: "idle"}, fields)));
    }

    function frozenState(kind: string, n: int): void {
        root.state({phase: "frozen", kind: kind, mode: "selection", token: root.token(n),
            frames: [{output: "OFF-1", name: "0.ppm", rect: {x: 0, y: 0, w: 1920, h: 1080}, scale: 1}]});
    }

    function shooting(seq: string): void {
        root.state({phase: "shooting", kind: "shot", seq: seq});
    }

    FileView {
        id: file
        path: CaptureState.path
        atomicWrites: true
        printErrors: false
    }

    Process {
        command: ["python3", "-I", "-c", "import os,sys\nd=sys.argv[1]+'/frozen'\nos.makedirs(d,0o700,exist_ok=True)\nopen(d+'/0.ppm','wb').write(b'P6\\n1920 1080\\n255\\n'+bytes((47,111,212))*1920*1080)", CaptureState.folder]
        running: true
        onExited: root.next()
    }

    // Each step does something, then waits until its condition holds (5 s at most).
    readonly property var plan: [
        ["the helper's state is read", () => root.state({phase: "selecting", kind: "shot"}), () => CaptureState.phase === "selecting"],
        ["idle", () => root.state({}), () => CaptureState.phase === "idle"],
        ["nothing is built before it is asked for", () => {}, () => root.drawing === null && CaptureState.drawingReady],
        ["a request opens it over the live screen", () => CaptureState.toolWanted("draw"),
            () => root.drawing !== null && root.drawing.open && !root.drawing.frozen && root.win.visible && root.part("bar").visible && root.shapes() === 0],
        ["a drag draws", () => root.drag(300, 300, 700, 420), () => root.shapes() === 1],
        ["a letter chooses the tool", () => events.keyClick(Qt.Key_R, Qt.NoModifier, -1), () => root.drawing.tool === "rectangle"],
        ["and it draws its shape", () => root.drag(800, 300, 1000, 500), () => root.shapes() === 2],
        ["a colour of the bar", () => root.click("swatch_blue"), () => root.drawing.swatch === "blue" && root.shapes() === 2],
        ["a tool of the bar", () => root.click("tool_arrow"), () => root.drawing.tool === "arrow" && root.shapes() === 2],
        ["an arrow", () => root.drag(400, 700, 700, 600), () => root.shapes() === 3],
        ["Ctrl+Z takes the last shape back", () => events.keyClick(Qt.Key_Z, Qt.ControlModifier, -1), () => root.shapes() === 2],
        ["a picture waits for the bar to go, not for the drawing", () => root.shooting("11111111"),
            () => CaptureState.phase === "shooting" && !root.part("bar").visible && root.shapes() === 2 && CaptureState.drawingReady && CaptureState.ackedSeq === "11111111"],
        ["the bar comes back after it", () => root.state({}), () => root.part("bar").visible && !CaptureState.drawingReady],
        ["Freeze asks for the pictures", () => root.click("freeze"), () => root.drawing.freezing && capture.tool === "draw" && root.shapes() === 2],
        ["they are taken without the drawing", () => root.shooting("22222222"), () => root.shapes() === -1 && !root.part("bar").visible && CaptureState.ackedSeq === "22222222"],
        ["they show under it, and the helper is let go", () => root.frozenState("tool", 3),
            () => root.drawing.frozen && !root.drawing.freezing && root.drawing.token === "" && root.shapes() === 2 && root.part("bar").visible && capture.tool === ""],
        ["the frozen screen's own surface stayed away", () => {}, () => !capture.frozen.open && capture.frozen.answered === ""],
        ["it stays frozen when the helper is idle", () => root.state({}), () => CaptureState.phase === "idle" && root.drawing.frozen && root.shapes() === 2],
        ["the button brings the live screen back", () => root.click("freeze"), () => !root.drawing.frozen && root.shapes() === 2],
        ["a freeze the helper gives up", () => root.click("freeze"), () => root.drawing.freezing],
        ["is seen to begin", () => root.shooting("44444444"), () => root.drawing.begun],
        ["and leaves the screen live", () => root.state({}), () => !root.drawing.freezing && !root.drawing.frozen && root.shapes() === 2 && capture.tool === ""],
        ["a screenshot's frozen screen opens over the drawing", () => root.frozenState("shot", 5), () => capture.frozen.open && root.drawing.open && !root.drawing.frozen],
        ["and closes", () => capture.frozen.answer(""), () => !capture.frozen.open && root.drawing.open],
        // No compositor here gives the keyboard back to the window under it.
        ["idle after it", () => {
            root.state({});
            root.part("bar").Window.window.requestActivate();
        }, () => CaptureState.phase === "idle" && root.part("bar").Window.active],
        ["the toolbar opens over the drawing", () => capture.show(), () => capture.open && root.drawing.open && root.shapes() === 2],
        ["its button goes back to it", () => capture.startTool("draw"), () => !capture.open && root.drawing.open && root.shapes() === 2],
        ["the drawing has the keyboard", () => root.part("bar").Window.window.requestActivate(), () => root.part("bar").Window.active],
        ["Esc erases the drawing and leaves", () => events.keyClick(Qt.Key_Escape, Qt.NoModifier, -1),
            () => !root.drawing.open && !root.win.visible && CaptureState.drawingReady],
        ["the next one starts empty", () => capture.startTool("draw"), () => root.drawing.open && root.shapes() === 0],
        ["a stroke before the lock", () => root.drag(300, 300, 700, 420), () => root.shapes() === 1],
        ["the lock closes it", () => {
            SessionState.locked = true;
        }, () => !root.drawing.open],
        ["nothing opens under the lock", () => capture.startTool("draw"), () => !root.drawing.open],
        ["the unlock opens nothing by itself", () => {
            SessionState.locked = false;
        }, () => !root.drawing.open && !root.win.visible],
        ["again after it", () => capture.startTool("draw"), () => root.drawing.open && root.shapes() === 0],
        ["a security sheet closes it", () => {
            SessionState.securityKeyboard = true;
        }, () => !root.drawing.open],
        ["and it does not open under one", () => capture.startTool("draw"), () => !root.drawing.open]
    ]
    property int at: -1
    property real since: 0

    function next(): void {
        at++;
        if (at >= plan.length) {
            console.info(failures.length === 0 ? "draw-screen: PASS (" + plan.length + " steps)" : "draw-screen: FAIL " + failures.join("; "));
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
