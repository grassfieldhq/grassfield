import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import "Aloud.js" as Logic

// An answer read aloud (ADR-0123 D-10; docs/specs/jose.md section 8), by `spd-say` of speech-dispatcher: the voices of the person, on this computer. It says the text it is
// given and nothing else; the text goes on its standard input, since the arguments of a process are read by every other one. Never in a dev session, whose voice would be the
// owner's: GRASSFIELD_VOICE names the stand-in of a test there.
Scope {
    id: root

    readonly property string program: Mode.dev ? Mode.devValue("VOICE") : "spd-say"
    readonly property bool speaking: speaker.running && !root.hushed
    // The voice could not say the last answer, until the next one.
    property bool failed: false

    // What is to be said next: {lines, language}, null for nothing.
    property var next: null
    property bool hushed: false

    // `language`: "fr", "en"…
    function read(text: string, language: string): void {
        root.stop();
        root.failed = false;
        const lines = Logic.lines(text);
        if (lines.length === 0 || root.program === "")
            return;
        root.next = {lines: lines, language: language};
        root.go();
    }

    // At once, in the middle of a word: the sentence being said ends too, not only those that follow.
    function stop(): void {
        root.next = null;
        if (!speaker.running)
            return;
        root.hushed = true;
        speaker.running = false;
    }

    function go(): void {
        if (root.next === null || speaker.running || root.hushed)
            return;
        // -e reads a line of the standard input and says it, -w waits for its end before the next: ended, it says no other. By their letters: 0.12.1 asks `--stop` for an
        // argument it does not take. -t asks for a woman's voice, as José is one (Q-191); a synthesiser that has none in the language keeps its own.
        speaker.command = Apps.helperScoped([root.program, "-w", "-e", "-N", "grassfield-jose", "-t", "female1", "-l", root.next.language], "Grassfield Jose voice");
        speaker.stdinEnabled = true;
        speaker.running = true;
    }

    Component.onDestruction: root.stop()

    Process {
        id: speaker

        onStarted: {
            write((root.next?.lines ?? []).join("\n") + "\n");
            root.next = null;
            stdinEnabled = false;
        }
        onRunningChanged: {
            if (running)
                return;
            // The sentence it had given is still being said.
            if (root.hushed)
                silencer.running = true;
            else
                root.go();
        }
        // qmllint disable signal-handler-parameters
        onExited: code => {
            // qmllint enable signal-handler-parameters
            root.failed = code !== 0 && !root.hushed;
        }
    }

    Process {
        id: silencer

        command: Apps.helperScoped([root.program, "-S"], "Grassfield Jose silence")
        onRunningChanged: {
            if (running)
                return;
            root.hushed = false;
            root.go();
        }
    }
}
