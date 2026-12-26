pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.lib
import qs.platform
import "ClipboardLogic.js" as ClipboardLogic
import "ConnectLogic.js" as Logic

// Grassfield Connect in the shell (ADR-0093, docs/specs/connect.md): the paired devices for Quick Settings, their transfers for In
// Progress (shell.qml hands them to MenuBridge), the lock, and the copies that may be sent to a device. Connect is off for most
// people: nothing runs and nothing is tried until grassfield-connect says it is there (the file beside its socket).
Singleton {
    id: root

    // In a dev session only GRASSFIELD_CONNECT_SOCKET counts (as MenuBridge.socketPath).
    readonly property string socketPath: {
        if (Mode.dev)
            return String(Mode.devValue("CONNECT_SOCKET") || "");
        const runtime = Quickshell.env("XDG_RUNTIME_DIR");
        return runtime ? String(runtime) + "/grassfield/connect.sock" : "";
    }
    readonly property bool connected: socket.connected
    // [{id, name, kind, reachable, battery (-1 unknown), charging, can: [ring, clipboard, files, session]}]: the paired devices, connected first
    property var devices: []
    // The compositor's lock state as the announcing helper reads it, while it runs.
    property bool helperLocked: false
    // What is on the clipboard now passed the filters and was copied on this computer.
    property bool clipboardReady: false
    // The last thing asked from here and how it went: {device, action, done (answered well), failed}, null when nothing was asked
    // or what was sent is no longer on the clipboard.
    property var last: null

    // Between two Grassfield computers (lot C4; SessionResume.qml): another one asks what is open here; what is open there; something to
    // open here, that someone clicked.
    signal windowsAsked(string id)
    signal sessionTold(var msg)
    signal openAsked(var opening)
    // A parsed "ongoing" JSON object, and the end of one. `lost`: the service went away with everything it showed.
    signal activity(var msg)
    signal activityEnded(string id)
    signal lost

    function find(id: string): var {
        return root.devices.find(d => d.id === id) || null;
    }

    function can(id: string, ability: string): bool {
        return Logic.can(root.find(id), ability);
    }

    function ring(id: string): void {
        root.ask(id, "ring", seq => Logic.deviceLine("ring", id, seq));
    }
    function sendClipboard(id: string): void {
        if (root.clipboardReady)
            root.ask(id, "clipboard", seq => Logic.deviceLine("send-clipboard", id, seq));
    }
    // Opens the desktop's file chooser; what is chosen goes to the device.
    function chooseFiles(id: string): void {
        root.ask(id, "files", seq => Logic.deviceLine("choose-files", id, seq));
    }
    // The app that shows a phone's messages or its files, on that phone (docs/specs/messages.md, files.md FP-20b).
    function openMessages(id: string): void {
        if (root.can(id, "messages"))
            Apps.openDetached((Mode.devValue("MESSAGES_CMD") || "grassfield-messages").split(" ").concat("--phone=" + id));
    }
    function openFiles(id: string): void {
        if (root.can(id, "browse"))
            Apps.openDetached((Mode.devValue("FILES_CMD") || "grassfield-files").split(" ").concat("--phone=" + id));
    }
    // The button `action` of the activity `id`.
    function act(id: string, action: string): void {
        root.send(Logic.line("ongoing-action", {id: id, action: action}));
    }

    // Asks what is open on `id`; `done(error)`: "" once sessionTold came, else why not. Nothing is asked while locked.
    function askSession(id: string, done: var): void {
        if (SessionState.locked || !root.can(id, "session")) {
            done("unknown");
            return;
        }
        root.seq++;
        root.waiting = Object.assign({}, root.waiting, {[root.seq]: done});
        root.send(Logic.deviceLine("ask-session", id, root.seq));
    }
    // Opens these items of the session `session` of `id` here: openAsked for each, when it is there.
    function take(id: string, session: string, items: var): void {
        root.send(Logic.deviceLine("take", id, 0, {id: session, items: items}));
    }
    // Offers `window` ({app, name, title, pid, url}) to `id`. The service says it when that does not work.
    function continueOn(id: string, window: var): void {
        if (!SessionState.locked && root.can(id, "session"))
            root.send(Logic.deviceLine("continue", id, 0, {window: window}));
    }
    // What is open here: [{name, windows: [{app, name, title, pid, url}]}], the answer to windowsAsked.
    function tellWindows(id: string, desktops: var): void {
        root.send(Logic.line("windows", {id: id, desktops: desktops}));
    }

    // ---- the socket ----

    property int seq: 0
    // {seq: function(error)}: what waits for its answer.
    property var waiting: ({})
    function answered(seq: int, error: string): void {
        const done = root.waiting[seq];
        if (!done)
            return;
        const left = Object.assign({}, root.waiting);
        delete left[seq];
        root.waiting = left;
        done(error);
    }

    function ask(id: string, action: string, line: var): void {
        root.last = null;
        if (SessionState.locked || !root.can(id, action))
            return;
        root.seq++;
        root.last = {
            device: id,
            action: action,
            done: false,
            failed: false
        };
        root.send(line(root.seq));
    }

    function send(line: string): void {
        if (line === "" || !socket.connected)
            return;
        socket.write(line);
        socket.flush();
    }

    function handle(line: string): void {
        const msg = Logic.parse(line);
        if (!msg) {
            console.info("grassfield: connect: ignored a malformed line");
            return;
        }
        switch (msg.type) {
        case "state":
            root.devices = msg.devices;
            break;
        case "ongoing":
            root.activity(msg.msg);
            break;
        case "ongoing-end":
            root.activityEnded(msg.id);
            break;
        case "windows":
            root.windowsAsked(msg.id);
            break;
        case "session":
            root.sessionTold(msg);
            break;
        case "open":
            root.openAsked(msg.opening);
            break;
        case "answer":
            root.answered(msg.seq, msg.error);
            // An answer to something asked before the last one is no news.
            if (msg.seq === root.seq && root.last)
                root.last = Object.assign({}, root.last, {
                    done: msg.error === "",
                    failed: msg.error !== ""
                });
            break;
        }
    }

    readonly property bool sessionLocked: SessionState.locked
    onSessionLockedChanged: root.sayLock()

    function sayLock(): void {
        root.send(Logic.line("lock", {locked: root.sessionLocked}));
        root.tell([root.sessionLocked ? "P" : "R"]);
    }

    // The folder is made first: a file in a folder that is not there cannot be watched for.
    readonly property string folder: root.socketPath.replace(/\/[^/]*$/, "")
    Process {
        running: root.folder !== ""
        command: ["mkdir", "-p", "-m", "700", "--", root.folder]
        // qmllint disable signal-handler-parameters
        onExited: readyFile.path = root.socketPath.replace(/\.sock$/, "") + "-ready"
        // qmllint enable signal-handler-parameters
    }
    FileView {
        id: readyFile
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: socket.connected = true
    }

    Socket {
        id: socket
        path: root.socketPath
        parser: SplitParser {
            onRead: data => root.handle(data)
        }
        onConnectedChanged: {
            if (connected) {
                root.send(Logic.helloLine());
                root.send(Logic.line("lock", {locked: root.sessionLocked}));
                return;
            }
            root.devices = [];
            root.last = null;
            Object.keys(root.waiting).forEach(seq => root.answered(Number(seq), "failed"));
            root.lost();
        }
    }

    // ---- the clipboard (ADR-0093 D4) ----
    // A helper of its own, apart from the history's, that says when something was copied and never what (announcer.h): it runs only
    // while a device that may have the clipboard is connected.

    readonly property bool announcing: Clipboard.display !== "" && root.devices.some(d => Logic.can(d, "clipboard")) && !pause.running && !root.unsupported
    // The compositor has no ext-data-control-v1 or no lock notifier: nothing is ever sent by itself.
    property bool unsupported: false
    property int pauseMs: 2000

    function tell(fields: var): void {
        if (announcer.running)
            announcer.write(ClipboardLogic.line(fields) + "\n");
    }

    function announced(text: string): void {
        const f = ClipboardLogic.parseLine(text);
        switch (f[0]) {
        case "S":
            if (f[1] === "ok")
                root.pauseMs = 2000;
            break;
        case "L":
            root.helperLocked = f[1] === "1";
            break;
        case "C":
            // Whatever it is now, what was about to be sent is no longer on the clipboard.
            root.clipboardReady = false;
            if (root.last && root.last.action === "clipboard")
                root.last = null;
            root.send(Logic.line("changed"));
            break;
        case "O":
            root.tell([Clipboard.trusted(root.helperLocked) ? "Y" : "N", f[1]]);
            break;
        case "P":
            root.clipboardReady = true;
            root.send(Logic.line("copied", {pid: Number(f[1]) || 0}));
            break;
        }
    }

    Process {
        id: announcer
        running: root.announcing
        command: [Clipboard.tool, "--announce", "--display", Clipboard.display]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.announced(line)
        }
        onStarted: root.tell([root.sessionLocked ? "P" : "R"])
        // qmllint disable signal-handler-parameters
        onExited: code => root.unsupported = code === 3
        // qmllint enable signal-handler-parameters
        onRunningChanged: {
            if (running)
                return;
            root.helperLocked = false;
            root.clipboardReady = false;
            // It ended by itself (the compositor's connection, a crash): tried again after a pause that doubles, 5 minutes at most.
            if (root.announcing) {
                pause.interval = root.pauseMs;
                root.pauseMs = Math.min(root.pauseMs * 2, 300000);
                pause.start();
            }
        }
    }
    Timer {
        id: pause
    }
}
