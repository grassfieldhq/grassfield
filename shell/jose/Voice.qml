import qs.lib
import qs.search
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui

// The voice (ADR-0123 D-5; docs/specs/jose.md section 6): while the key is held, the dictation tool of the person's listens and writes in the field. Grassfield hears nothing: it
// starts and stops that tool. Only with Dictation turned on in Settings > Keyboard, never while locked, never in a dev session (the owner's tool would write into the owner's
// session), where GRASSFIELD_DICTATION names the stand-in of a test.
Scope {
    id: root

    // Holding the key does something: Dictation is on. Whether the tool is there is known once it is asked.
    readonly property bool able: Settings.keyboardDictation && (!Mode.dev || root.standIn !== "")

    // The panel is open, or she stands by the Dock: else nothing listens.
    property bool panel: false

    // "", "listening" while the microphone is open, "writing" until the tool has written.
    property string phase: ""
    // Why holding the key did nothing: "off", "none" (no tool), "failed". Until the panel opens again.
    property string why: ""
    // How long the tool may take to write once it is told to stop (a property: a test waits less).
    property int writeMs: Tokens.joseVoiceWriteMs
    // A text that was written at once ended then: its Return may be the tool's.
    property double writtenAt: 0

    readonly property string standIn: Mode.devValue("DICTATION")

    // What the microphone does, or why it did nothing, in words; "" for nothing to say.
    readonly property string said: ({listening: qsTr("Listening…"), writing: qsTr("Writing what was said…")})[root.phase]
        ?? ({off: qsTr("To speak to José, turn on Dictation in Settings > Keyboard."), none: qsTr("To speak to José, install a dictation tool: Settings > Keyboard says how."), failed: qsTr("The dictation tool did not start. Settings > Keyboard says more.")})[root.why] ?? ""

    function holdsReturn(): bool {
        const age = Date.now() - root.writtenAt;
        return root.phase !== "" || typed.holdsReturn() || age >= 0 && age < Tokens.searchDictationRestMs;
    }

    // What the field holds changed: `added` characters came at once.
    function wrote(added: int): void {
        if (root.phase === "writing" && added > 1) {
            root.writtenAt = Date.now();
            if (!typed.state.writing)
                root.phase = "";
        }
    }

    function start(): void {
        if (root.phase !== "" || !root.panel || SessionState.refuses("jose"))
            return;
        root.why = "";
        if (Mode.dev && root.standIn === "")
            return;
        if (!Settings.keyboardDictation) {
            root.why = "off";
            return;
        }
        root.phase = "listening";
        limit.restart();
        root.tell("start");
    }

    function stop(): void {
        if (root.phase !== "listening")
            return;
        limit.stop();
        root.phase = "writing";
        written.restart();
        root.tell("stop");
    }

    // What is said is not wanted any more: the microphone closes, and the words are given up when the tool can (voice.sh). When it cannot, it still writes, until `phase` is "".
    function cancel(): void {
        if (root.phase === "")
            return;
        if (root.phase === "listening") {
            limit.stop();
            root.phase = "writing";
            written.restart();
        }
        root.tell("cancel");
    }

    function order(what: string): var {
        return root.standIn !== "" ? [root.standIn, what] : ["sh", Quickshell.shellPath("jose/voice.sh"), what];
    }

    // One at a time, in order: a stop or a cancel asked while the tool starts waits for it.
    property string next: ""
    function tell(what: string): void {
        if (tool.running) {
            root.next = what;
            return;
        }
        tool.what = what;
        tool.command = root.order(what);
        tool.running = true;
    }

    // The shell ends or is loaded again while the microphone is open, or before the stop could be said.
    Component.onDestruction: if (root.phase !== "" || root.closes(root.next))
        Quickshell.execDetached(root.order("cancel"))

    function closes(what: string): bool {
        return what === "stop" || what === "cancel";
    }

    onPanelChanged: {
        // Folded, there is no field for the words: they would be typed in the window behind.
        if (root.panel)
            root.why = "";
        else
            root.cancel();
    }

    Process {
        id: tool

        property string what: ""

        onExited: exitCode => {
            const next = root.next;
            root.next = "";
            if (what === "start" && exitCode !== 0) {
                limit.stop();
                root.phase = "";
                root.why = exitCode === 127 ? "none" : "failed";
                // Some tools answer with a failure after they opened the microphone.
                if (exitCode !== 127)
                    root.tell(next === "cancel" ? next : "stop");
                return;
            }
            if (next !== "")
                root.tell(next);
            // (it says that it gives up, and may still be at it)
            else if (what === "stop" && exitCode !== 0 || what === "cancel" && exitCode !== 4 && !typed.state.writing)
                root.phase = "";
        }
    }

    // Voxtype says in a file when it has written.
    Dictation {
        id: typed
        active: root.panel

        onStateChanged: if (root.phase === "writing" && !state.writing && state.endedAt > 0)
            root.phase = ""
    }

    // The microphone is not left open when a release never comes.
    Timer {
        id: limit
        interval: Tokens.joseVoiceMaxMs
        onTriggered: root.stop()
    }

    // Nothing was heard, or the tool does not say. One whose start has not returned is told to stop all the same, and once more if it returns (`next`).
    Timer {
        id: written
        interval: root.writeMs
        onTriggered: {
            if (root.closes(root.next))
                Quickshell.execDetached(root.order(root.next));
            if (root.phase === "writing")
                root.phase = "";
        }
    }

    Connections {
        target: SessionState

        function onLockedChanged(): void {
            // (the words would be typed in the field of the password)
            if (SessionState.locked)
                root.cancel();
        }

        // (and so would they in the sheet's)
        function onSheetOpenChanged(): void {
            if (SessionState.sheetOpen)
                root.cancel();
        }
    }
}
