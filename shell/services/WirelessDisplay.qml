pragma ComponentBehavior: Bound
pragma Singleton
import qs.platform
import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import "WirelessDisplayLogic.js" as Logic
import "../lib/WirelessOutput.js" as Output

// A wireless display (docs/specs/wireless-display.md; ADR-0118; cahier R-6.23.x): this computer's picture on a television or a receiver that
// speaks Google Cast or AirPlay, as a display more (an output Hyprland makes for it) or as a copy of the display the person looks at.
// The work is done by a program of its own, cast-helper, which the person installs (Settings > Displays). It runs while the panel
// (shell/overlay/WirelessDisplayPanel.qml) looks for receivers or a display is connected, and at no other time: closed and disconnected, there is
// no search, no port and no process. It has no part of the screen but the one the person chose: it asks the portal as any app does, and the
// share picker answers for that one request (SharePicker.allowOnce).
// What was made is taken back at every end, a failure or a crash included: the output of its own is there while `outputWanted` says so, and any
// other time it is found it is removed (`stray`), the one a shell that died left behind too.
Singleton {
    id: root

    // The package's, by its whole path, never what PATH finds: it is given the picture of the screen. Dev: only the program a test names
    // (GRASSFIELD_CAST_HELPER), none otherwise.
    readonly property string program: Mode.dev ? Mode.devValue("CAST_HELPER") : "/usr/bin/cast-helper"
    // The program it needs for AirPlay, the package's too: nothing is asked of a receiver that speaks AirPlay alone without it (gate).
    readonly property string airplayProgram: Mode.dev ? Mode.devValue("DOUBLETAKE") : "/usr/bin/doubletake"
    // What is there of them: "present", "offered" (this computer can install it) or "none". Looked for when the panel or Quick Settings opens
    // (refresh). `looked`: it was looked for once.
    property string castPart: "none"
    property string airplayPart: "none"
    readonly property bool installed: root.castPart === "present"
    property bool looked: false

    readonly property bool panelOpen: Popups.kind === "wirelessDisplay"
    // "" nothing connected; "starting"; "pairing" the receiver asks for its code (`credential`: "pin" or "password"); "on"; "ending".
    property string phase: ""
    onPhaseChanged: SharePicker.connecting = root.phase === "starting" || root.phase === "pairing"
    readonly property bool busy: root.phase !== ""
    readonly property bool on: root.phase === "on"
    // A receiver can be chosen: the program runs, and what the last connection made is gone.
    readonly property bool ready: root.up && !root.busy && !root.sweeping
    property string credential: "pin"
    // The code given last was not the one.
    property bool codeRefused: false
    // The receiver connected or being connected ({id, name, model, cast, airplay}) and what it shows: "extend" or "mirror".
    property var receiver: null
    property string mode: "extend"
    readonly property string name: root.receiver !== null ? root.receiver.name : ""
    // The receivers found, while the panel looks for them: without those that need what this computer has not and cannot install.
    property var found: []
    readonly property var receivers: root.found.filter(r => r.cast || root.airplayPart !== "none")
    // Why the last try did not work, {reason, id, name, missing, airplay (by AirPlay alone)}, or null; and that the network cannot be searched.
    property var failure: null
    property bool searchFailed: false
    // Where the sound of the whole computer is heard: "there", "here" (AirPlay) or "both" (what gives it to the receiver alone is not installed).
    property string sound: "there"

    // A short message on the screen, once the panel has gone (Osd.qml).
    signal said(string text, string symbol)

    // ---- the panel ----

    function open(): void {
        root.openOn("");
    }

    // On display `screenName`, the one that Mirror shows ("": the active one).
    function openOn(screenName: string): void {
        root.failure = null;
        root.broken = false;
        root.refresh();
        Popups.openCentered("wirelessDisplay", {}, screenName);
    }

    function refresh(): void {
        look.running = root.program !== "";
        root.looked = root.looked || root.program === "";
    }

    // The search, or the program that ended by itself, again.
    function retry(): void {
        root.failure = null;
        root.searchFailed = false;
        root.broken = false;
        root.follow();
        if (root.searching) {
            root.tell(Logic.discover(false));
            root.tell(Logic.discover(true));
        }
    }

    onPanelOpenChanged: {
        if (!root.panelOpen) {
            root.failure = null;
            root.searchFailed = false;
        }
    }

    // ---- the person's word ----

    // Shows this computer's picture on the receiver `id`: "extend" or "mirror".
    function connectTo(id: string, mode: string): bool {
        const receiver = root.receivers.find(r => r.id === id) ?? null;
        if (receiver === null || !root.ready || SessionState.locked || (mode !== "extend" && mode !== "mirror"))
            return false;
        root.failure = null;
        root.receiver = receiver;
        root.mode = mode;
        root.looksAt = root.panelOpen && Popups.screenName !== "" ? Popups.screenName : Compositor.activeScreenName;
        root.asked = false;
        root.live = false;
        root.lived = false;
        root.why = null;
        root.sound = receiver.cast ? "there" : "here";
        root.gated = receiver.cast;
        root.codeGiven = false;
        root.codeRefused = false;
        root.phase = "starting";
        root.publish();
        if (mode === "extend") {
            root.outputWanted = true;
            root.sweeps = 0;
            outputWait.restart();
            root.ask(Logic.ruleRequest(), () => {
                if (root.outputWanted)
                    root.ask(Logic.createRequest(), null);
            });
        }
        root.begin();
        return true;
    }

    // The code the receiver shows, or its password.
    function pair(code: string): bool {
        if (root.phase !== "pairing" || !root.up || SessionState.locked || !Logic.isCode(code))
            return false;
        // The program for AirPlay asks for the screen once it is paired: the same share, the same click.
        SharePicker.allowOnce(root.source, engine.processId);
        root.tell(Logic.pair(code.trim()));
        root.codeGiven = true;
        root.phase = "starting";
        root.publish();
        return true;
    }

    function disconnectNow(): void {
        if (!root.busy || root.phase === "ending")
            return;
        SharePicker.forbid();
        if (!root.asked || !root.up) {
            root.conclude(null);
            return;
        }
        root.phase = "ending";
        root.publish();
        root.tell(Logic.stop());
        // It gives the receiver back first, which takes it 6 s at most.
        patience.interval = root.stopMs;
        patience.restart();
    }

    // ---- the connection ----

    // The display the person looked at when they chose; the output shared.
    property string looksAt: ""
    property string source: ""
    // The program was asked to start; it holds a connection now; it held one since.
    property bool asked: false
    property bool live: false
    property bool lived: false
    property bool codeGiven: false
    // The failure it said, until the connection is over.
    property var why: null

    readonly property int stopMs: 8000
    readonly property int outputMs: 15000
    readonly property int startMs: 20000

    // Once the output is there (at once for a mirror), the program is asked. It takes the request from the click as this computer's.
    function begin(): void {
        if (root.phase !== "starting" || root.asked)
            return;
        root.source = Logic.sourceOf(root.mode, root.looksAt, Screens.names);
        if (root.source === "") {
            if (root.mode === "mirror")
                root.conclude({reason: "output", missing: []});
            return;
        }
        outputWait.stop();
        if (!root.gated) {
            gate.running = true;
            return;
        }
        root.asked = true;
        SharePicker.allowOnce(root.source, engine.processId);
        root.tell(Logic.start(root.receiver));
        patience.interval = root.startMs;
        patience.restart();
    }

    // The receiver speaks Google Cast, or the program for AirPlay was there just now.
    property bool gated: false
    Process {
        id: gate
        command: ["test", "-x", root.airplayProgram]
        onExited: code => {
            if (root.phase !== "starting" || root.asked || root.gated)
                return;
            root.gated = code === 0;
            if (root.gated) {
                root.begin();
                return;
            }
            root.refresh();
            root.conclude({reason: "missing", missing: ["doubletake"]});
        }
    }

    Connections {
        target: Screens

        function onNamesChanged(): void {
            root.begin();
        }
    }

    // The end of it, whatever ended it. `why`: {reason, missing}, null when the person asked.
    function conclude(why: var): void {
        const was = root.phase, id = root.receiver?.id ?? "", name = root.name, airplay = root.receiver !== null && root.receiver.airplay && !root.receiver.cast;
        SharePicker.forbid();
        for (const t of [outputWait, patience, settle])
            t.stop();
        root.outputWanted = false;
        root.asked = false;
        root.live = false;
        root.why = null;
        root.phase = "";
        root.publish();
        root.receiver = null;
        root.follow();
        if (why === null)
            return;
        root.failure = {reason: why.reason, id: id, name: name, missing: why.missing, airplay: airplay};
        console.info("grassfield: wireless display: " + why.reason + " while " + was);
        if (root.panelOpen)
            return;
        if (was !== "on" && Popups.kind === "" && !SessionState.locked)
            Popups.openCentered("wirelessDisplay", {}, "");
        else
            root.said(qsTr("“%1” is disconnected").arg(name), "display");
    }

    function heard(line: string): void {
        const said = Logic.read(line);
        if (said === null)
            return;
        if (said.event === "state") {
            // The whole list comes again for each device found: shown ten times a second at most.
            listing.latest = said.receivers;
            listing.running = true;
            root.live = said.session !== null;
            if (!root.asked)
                return;
            if (said.session === null) {
                // What it says of it comes with it, before or after.
                if (root.lived || root.phase === "ending")
                    settle.restart();
                return;
            }
            root.lived = true;
            if (root.phase === "ending" || root.why !== null)
                return;
            // It holds the connection, and gives it up by itself if it must.
            patience.stop();
            root.credential = said.session.credential;
            if (root.phase === said.session.phase)
                return;
            root.phase = said.session.phase;
            root.codeRefused = root.phase === "pairing" && root.codeGiven;
            root.publish();
        } else if (said.event === "error") {
            if (said.search) {
                root.searchFailed = true;
            } else if (root.asked && root.phase !== "ending") {
                root.why = {reason: said.reason, missing: said.missing};
                settle.restart();
            }
        } else if (said.event === "warning" && root.asked && said.code !== "") {
            root.sound = said.code === "soundOnBoth" ? "both" : "here";
        }
    }

    // What was said and the end of the connection are two lines.
    Timer {
        id: settle
        interval: 300
        onTriggered: {
            if (!root.live)
                root.conclude(root.phase === "ending" ? null : root.why ?? {reason: "ended", missing: []});
            else if (root.why !== null && !patience.running)
                patience.restart();
        }
    }

    // The program says nothing of what it was asked: it is stopped, and with it all it holds.
    Timer {
        id: patience
        onTriggered: {
            const asked = root.phase === "ending";
            root.leave();
            root.conclude(asked ? null : root.why ?? {reason: "unanswered", missing: []});
        }
    }

    Timer {
        id: outputWait
        interval: root.outputMs
        onTriggered: root.conclude({reason: "output", missing: []})
    }

    // ---- the output of its own ----

    property bool outputWanted: false
    // It is there and nothing wants it.
    readonly property bool stray: Screens.names.indexOf(Output.NAME) >= 0 && !root.outputWanted
    property int sweeps: 0
    readonly property int maxSweeps: 20
    readonly property bool sweeping: root.stray && root.sweeps < root.maxSweeps

    function ask(request: string, then: var): void {
        if (Compositor.requestPath === "") {
            if (then !== null)
                then();
            return;
        }
        // Hyprland forgets a request whose asker left before it was read: a busy computer has the time that the output has.
        const query = hyprQuery.createObject(root, {path: Compositor.requestPath, line: request, answerMs: root.outputMs}) as HyprQuery;
        query.answered.connect((reply, ok) => {
            if (!ok || reply.trim() !== "ok")
                console.warn("grassfield: wireless display: Hyprland answered " + JSON.stringify(reply.slice(0, 200)) + " to " + request.split(" ")[0]);
            if (then !== null)
                then();
        });
    }

    Component {
        id: hyprQuery
        HyprQuery {}
    }

    // Its windows go back to the other displays as it goes (Hyprland). One request at a time.
    property bool removing: false
    Timer {
        interval: 500
        repeat: true
        triggeredOnStart: true
        running: root.sweeping
        onTriggered: {
            if (root.removing)
                return;
            root.removing = true;
            root.sweeps++;
            root.ask(Logic.removeRequest(), () => root.removing = false);
        }
    }

    Connections {
        target: Compositor

        // The configuration read again forgets a rule given while it runs.
        function onConfigReloaded(): void {
            if (root.outputWanted)
                root.ask(Logic.ruleRequest(), null);
        }
    }

    // ---- the program ----

    readonly property bool wanted: root.program !== "" && (root.busy || (root.panelOpen && root.installed))
    readonly property bool searching: root.up && root.panelOpen && !root.busy
    // It runs and takes requests. It was told to stop; it ended by itself, and is not started again until asked.
    property bool up: false
    property bool leaving: false
    property bool broken: false

    onWantedChanged: root.follow()
    onSearchingChanged: {
        if (root.up)
            root.tell(Logic.discover(root.searching));
        if (!root.searching && !root.busy)
            root.forgetFound();
    }

    function follow(): void {
        if (!root.wanted)
            root.leave();
        else if (!engine.running && !root.broken)
            engine.running = true;
    }

    function leave(): void {
        root.up = false;
        if (!engine.running || root.leaving)
            return;
        root.leaving = true;
        engine.running = false;
        lastWord.restart();
    }

    Timer {
        id: listing
        property var latest: []
        interval: 100
        onTriggered: root.found = listing.latest
    }
    function forgetFound(): void {
        listing.running = false;
        root.found = [];
    }

    // What is read of it and is not a line yet (Logic.take); nothing more is read of one that said too much.
    property var partial: null
    property bool deaf: false
    function took(chunk: string): void {
        if (root.deaf)
            return;
        root.partial = Logic.take(root.partial, chunk, Date.now());
        if (root.partial.over) {
            root.deaf = true;
            console.warn("grassfield: wireless display: cast-helper said more than it may, and is stopped");
            engine.signal(9);
            return;
        }
        for (const line of root.partial.lines)
            root.heard(line);
    }

    function tell(line: string): void {
        if (engine.running)
            engine.write(line + "\n");
    }

    // A program that does not end when it is told to.
    Timer {
        id: lastWord
        interval: root.stopMs
        onTriggered: {
            if (engine.running && root.leaving)
                engine.signal(9);
        }
    }

    readonly property var places: Mode.dev ? {} : {PATH: "/usr/bin"}

    // It ends with this shell: its input closes, and the kernel tells it. In a scope of its own, for what works for long is not the shell's.
    Process {
        id: engine
        command: ["setpriv", "--pdeathsig", "TERM", "--"].concat(Apps.helperScoped([root.program], "Grassfield Wireless Display"))
        // What it starts by a name is the packages'.
        environment: root.places
        stdinEnabled: true
        // As it comes: a line is put together here, where its length and what comes in a second are bounded.
        stdout: SplitParser {
            splitMarker: ""
            onRead: chunk => root.took(chunk)
        }
        onStarted: {
            root.partial = null;
            root.deaf = false;
            SharePicker.program = engine.processId;
            root.up = !root.leaving;
            if (root.searching)
                root.tell(Logic.discover(true));
        }
        onRunningChanged: {
            if (engine.running)
                return;
            lastWord.stop();
            SharePicker.program = 0;
            const told = root.leaving;
            root.leaving = false;
            root.up = false;
            root.live = false;
            root.forgetFound();
            if (told) {
                // Wanted again meanwhile (the panel closed and opened).
                Qt.callLater(root.follow);
                return;
            }
            root.broken = true;
            console.warn("grassfield: wireless display: cast-helper ended by itself");
            if (root.busy)
                root.conclude(root.phase === "ending" ? null : root.why ?? {reason: "stopped", missing: []});
            else
                root.failure = {reason: "stopped", id: "", name: "", missing: [], airplay: false};
        }
    }

    Process {
        id: look
        command: ["sh", Quickshell.shellPath("services/wireless-parts.sh"), "grassfield-cast-helper=" + root.program, "doubletake=" + root.airplayProgram]
        stdout: StdioCollector {
            onStreamFinished: {
                root.castPart = Logic.partOf(text, "grassfield-cast-helper");
                root.airplayPart = Logic.partOf(text, "doubletake");
                root.looked = true;
            }
        }
    }

    // ---- In Progress, in the menu bar ----

    property string entry: ""

    function publish(): void {
        if (root.entry !== "")
            MenuBridge.endOwn(root.entry);
        root.entry = !root.busy ? "" : MenuBridge.showOwn({
            kind: "display",
            title: qsTr("Wireless Display"),
            subtitle: root.phase === "on" ? (root.mode === "extend" ? qsTr("“%1” · one more display").arg(root.name) : qsTr("“%1” · same picture").arg(root.name))
                : root.phase === "ending" ? qsTr("Disconnecting from “%1”…").arg(root.name)
                : root.phase === "pairing" ? qsTr("“%1” asks for a code").arg(root.name) : qsTr("Connecting to “%1”…").arg(root.name),
            actions: root.phase === "ending" ? [] : [{id: "disconnect", label: root.phase === "on" ? qsTranslate("WirelessDisplay", "Disconnect") : qsTr("Cancel")}]
        }, () => root.disconnectNow());
    }

    IpcHandler {
        target: "wirelessDisplay"

        // Settings > Displays opens the panel, and ends the connection.
        function open(): string {
            if (SessionState.refuses("wirelessDisplay"))
                return "locked";
            root.open();
            return "ok";
        }
        function disconnect(): string {
            if (SessionState.refuses("wirelessDisplay"))
                return "locked";
            root.disconnectNow();
            return "ok";
        }
        // Test hook: what it is doing.
        function status(): string {
            if (!Mode.dev)
                return Mode.refused;
            return JSON.stringify({phase: root.phase, up: root.up, installed: root.installed, receivers: root.receivers, failure: root.failure, output: Screens.names.indexOf(Output.NAME) >= 0});
        }
    }
}
