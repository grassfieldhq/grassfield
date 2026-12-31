import QtQuick
import Quickshell
import Quickshell.Io
import "../search/TextCommands.js" as Copied

// The text selected in the app in front (ADR-0123 D-6; docs/specs/jose.md section 6), read once when José opens by her key and never otherwise. It stays in memory. A selection that was there
// the last time is not new: it is offered, and does not go along by itself.
Scope {
    id: root

    // `was`: `seenKind` when it is the text of the last reading, else "".
    signal came(text: string, isNew: bool, was: string)
    // There is one, and it is not taken: "long", or "secret" (marked as a password). When it was asked for, also why there is none (TextCommands.copied).
    signal missed(why: string)

    // The person asked for it (an app's menu): it is the one, new or not.
    property bool asked: false
    // The selection of the last reading.
    property string seen: ""
    // What it was found to be (Jose.qml): "own" for a memo's or a message's, or while its app is not known, "secret" for one read over a password manager, "near" for one that a password manager
    // in front since the reading before may have shown, else "given".
    property string seenKind: "given"

    function read(asked: bool): void {
        root.asked = asked;
        reader.running = false;
        reader.running = true;
    }

    function drop(): void {
        reader.running = false;
    }

    Process {
        id: reader
        command: ["sh", Quickshell.shellPath("search/copied-text.sh"), "--primary"]
        stdout: StdioCollector {
            id: out
        }
        onExited: exitCode => {
            const c = Copied.copied(exitCode, out.text);
            if (c.why !== "") {
                if (c.why === "long" || c.why === "secret" || root.asked)
                    root.missed(c.why);
                return;
            }
            const same = c.text === root.seen;
            root.seen = c.text;
            root.came(c.text, root.asked || !same, same ? root.seenKind : "");
        }
    }
}
