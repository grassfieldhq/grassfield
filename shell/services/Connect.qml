pragma Singleton
import qs.platform
import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import "ClipboardLogic.js" as ClipboardLogic
import "ConnectLogic.js" as Logic

// Grassfield Connect in the shell (ADR-0103, docs/specs/connect.md): the paired devices for Quick Settings, their transfers for In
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
    // [{phone (its Bluetooth address), name}]: the phones a call can be placed with now
    property var callers: []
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
    // Sends these files; `done(error)`: "" once they left, else why not.
    function sendFiles(id: string, paths: var, done: var): void {
        root.askFor("send-files", id, "files", {paths: paths}, done);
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
        root.askFor("ask-session", id, "session", {}, done);
    }
    function askFor(type: string, id: string, ability: string, more: var, done: var): void {
        if (SessionState.locked || !root.can(id, ability)) {
            done("unknown");
            return;
        }
        root.seq++;
        root.waiting = Object.assign({}, root.waiting, {[root.seq]: done});
        root.send(Logic.deviceLine(type, id, root.seq, more));
    }
    // Opens these items of the session `session` of `id` here: openAsked for each, when it is there.
    function take(id: string, session: string, items: var): void {
        root.send(Logic.deviceLine("take", id, 0, {id: session, items: items}));
    }
    // Offers `window` ({app, name, title, pid, url}) to `id`. The service says it when that does not work; `done(error)` as above.
    function continueOn(id: string, window: var, done = error => {}): void {
        root.askFor("continue", id, "session", {window: window}, done);
    }
    // The page `url` for the browser of `id` (ContinuePage.qml).
    function sendPage(id: string, url: string, done: var): void {
        root.askFor("page", id, "files", {url: url}, done);
    }
    // Who of the phones' contacts goes with the words: `done([{name, number, phone}])`, five at most.
    function people(words: string, done: var): void {
        if (SessionState.locked || root.callers.length === 0) {
            done([]);
            return;
        }
        root.seq++;
        root.waiting = Object.assign({}, root.waiting, {[root.seq]: found => done(Array.isArray(found) ? found : [])});
        root.send(Logic.line("people", {words: words, seq: root.seq}));
    }
    // `phone` calls `number`, and the call shows in the menu bar. The service says it when it does not take it.
    function call(phone: string, number: string): void {
        if (!SessionState.locked)
            root.send(Logic.callLine(phone, number, 0));
    }
    // Who can be written to and goes with the words: `done({phones, people: [{name, number, device, phone}]})`, five people at most; `phones`: how many give their messages to this computer.
    function contacts(words: string, done: var): void {
        if (SessionState.locked || !socket.connected) {
            done({phones: 0, people: [], more: false});
            return;
        }
        root.seq++;
        root.waiting = Object.assign({}, root.waiting, {[root.seq]: found => done(found?.people ? found : {phones: 0, people: [], more: false})});
        root.send(Logic.line("contacts", {words: words, seq: root.seq}));
    }
    // The phone `device` sends `text` to `number`; `done(error)`: "" once it took it, "given" when it is on its way and the phone has said nothing yet; else "unconfirmed" (it may have left), "unknown", "invalid" or "failed". Called by the person's own press alone (shell/jose/Letter.qml).
    function write(device: string, number: string, text: string, done: var): void {
        const line = Logic.writeLine(device, number, text, root.seq + 1);
        if (SessionState.locked || !socket.connected || line === "") {
            done(line === "" ? "invalid" : "unknown");
            return;
        }
        root.seq++;
        root.waiting = Object.assign({}, root.waiting, {[root.seq]: done});
        root.send(line);
    }
    // What is open here: [{name, windows: [{app, name, title, pid, url}]}], the answer to windowsAsked.
    function tellWindows(id: string, desktops: var): void {
        root.send(Logic.line("windows", {id: id, desktops: desktops}));
    }

    // ---- the socket ----

    property int seq: 0
    // {seq: function(error)}: what waits for its answer (`people` and `contacts` get who was found).
    property var waiting: ({})
    // How long each has waited, in seconds, and how long it may (ConnectLogic.answerSeconds; tests shorten it): after that it is
    // answered "failed" here, as when the service goes away. A late answer then finds nothing waiting.
    property var ages: ({})
    property int answerSeconds: Logic.answerSeconds

    Timer {
        interval: 1000
        repeat: true
        running: Object.keys(root.waiting).length > 0
        onTriggered: {
            const now = Logic.tick(root.ages, Object.keys(root.waiting), root.answerSeconds);
            root.ages = now.ages;
            if (now.late.length > 0)
                console.info("grassfield: connect: no answer in " + root.answerSeconds + " s to " + now.late.length + " request(s)");
            now.late.forEach(seq => root.answered(seq, "failed"));
        }
    }
    function answered(seq: int, error: var): void {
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
            seq: root.seq,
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
            // The service speaks: a link lost after this is tried again soon. (Not on the connection itself: a service that
            // takes the socket and closes it at once, as it does to a second shell, would be asked every two seconds for good.)
            reconnect.interval = Logic.reconnectFirstMs;
            root.devices = msg.devices;
            // The same ones again are no change: Search makes its rows from them.
            if (JSON.stringify(msg.callers) !== JSON.stringify(root.callers))
                root.callers = msg.callers;
            break;
        case "people":
            root.answered(msg.seq, msg.people);
            break;
        case "contacts":
            root.answered(msg.seq, msg);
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
            if (msg.seq === root.last?.seq)
                root.last = Object.assign({}, root.last, {
                    done: msg.error === "",
                    failed: msg.error !== ""
                });
            break;
        }
    }

    readonly property bool sessionLocked: SessionState.locked
    onSessionLockedChanged: {
        root.sayLock();
        root.tell([root.sessionLocked ? "P" : "R"]);
    }
    // A password is asked for: no device moves the pointer or types meanwhile.
    readonly property bool authorizing: SessionState.authorizing
    onAuthorizingChanged: root.sayLock()

    function sayLock(): void {
        root.send(Logic.line("lock", {locked: root.sessionLocked, authorizing: root.authorizing}));
    }

    // The folder is there first: a file in a folder that is not there cannot be watched for. The session's is KeyWindow's, so nothing runs
    // here for a Connect that is off; a dev session's own is made.
    readonly property string devFolder: Mode.dev ? root.socketPath.replace(/\/[^/]*$/, "") : ""
    property bool devFolderMade: false
    Process {
        running: root.devFolder !== ""
        command: ["mkdir", "-p", "-m", "700", "--", root.devFolder]
        // qmllint disable signal-handler-parameters
        onExited: root.devFolderMade = true
        // qmllint enable signal-handler-parameters
    }
    FileView {
        id: readyFile
        path: root.socketPath !== "" && (Mode.dev ? root.devFolderMade : KeyWindow.folderReady) ? root.socketPath.replace(/\.sock$/, "") + "-ready" : ""
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            root.serviceThere = true;
            reconnect.interval = Logic.reconnectFirstMs;
            socket.connected = true;
        }
        onLoadFailed: root.serviceThere = false
    }

    // The service says it is there (its file) and the link is not: tried again, less and less often (ConnectLogic.reconnectAfter).
    // Nothing is tried for a Connect that is off: its file is not there.
    property bool serviceThere: false
    Timer {
        id: reconnect
        interval: Logic.reconnectFirstMs
        repeat: true
        running: root.serviceThere && root.socketPath !== "" && !socket.connected
        // After the try, as MenuBridge's: an interval set inside the handler would count from the try itself.
        function slower(): void {
            if (!socket.connected)
                reconnect.interval = Logic.reconnectAfter(reconnect.interval);
        }
        onTriggered: {
            socket.connected = true;
            Qt.callLater(reconnect.slower);
        }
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
                root.sayLock();
                return;
            }
            root.devices = [];
            root.callers = [];
            root.last = null;
            Object.keys(root.waiting).forEach(seq => root.answered(Number(seq), "failed"));
            root.lost();
        }
    }

    // ---- the clipboard (ADR-0103 D4) ----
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
            // The last copy of an app that was closed, offered again (ADR-0101): it was sent when it was made, and a device may have
            // copied something else since. Send Clipboard still sends it.
            if (f[3] !== "kept")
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
