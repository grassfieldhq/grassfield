pragma ComponentBehavior: Bound
import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import "Passages.js" as Passages

// The text of one file that a question is about (ADR-0094 D-13, ADR-0123 D-7; docs/specs/text-commands.md section 7), for Search (FileAbout.qml) and for José. It is read on this
// computer by a confined process (apps/portal/src/documenttext.h), never by the shell, once, when the person chooses the file. Nothing is written or kept.
Scope {
    id: root

    // Its passages are all there (Passages.open).
    signal opened(file: var)
    // It cannot be read: "password", "kind", "none", "absent", "failed".
    signal refused(why: string)

    // The reader and its first argument: none in a dev session without GRASSFIELD_DOCUMENT_TEXT.
    property var tool: {
        const path = Mode.dev ? Mode.devValue("DOCUMENT_TEXT") : "/usr/lib/grassfield/grassfield-portal";
        return path === "" ? [] : [path, "--document-text"];
    }

    // Not in the functions below: Quickshell gives a text there the file of the button that called them (docs/specs/i18n.md).
    readonly property var words: ({
            reading: qsTr("Reading the file…"),
            all: qsTr("The whole file goes with the question:"),
            some: qsTr("Goes with the question, chosen among %1 passages:", "above the passages of a file that go with the question"),
            start: qsTr("The file has none of these words. Its start goes with the question:"),
            part: qsTr("Only the start of this file was read."),
            cited: qsTr("What the answer cites:", "above passages of a file"),
            uncited: qsTr("The answer cites nothing. What José was given:", "above passages of a file"),
            page: qsTr("%1 · Page %2", "above a passage of a file: its number, and its page"),
            line: qsTr("%1 · Line %2", "above a passage of a file: its number, and its first line"),
            password: qsTr("This file is protected by a password."),
            kind: qsTr("This file holds no text that can be read here."),
            none: qsTr("No text was found in this file: its pages may be pictures. Open it, then use Ask About Text on the Screen."),
            absent: qsTr("This file isn’t there any more."),
            failed: qsTr("This file could not be read.")
        })

    // Whether a file is offered: by its name; the reader looks at what it holds.
    function reads(path: string): bool {
        return root.tool.length > 0 && Passages.readable(path);
    }

    function read(path: string): void {
        root.stop();
        if (root.tool.length === 0)
            return;
        // In a scope of its own: a document can take memory that is not the shell's.
        const p = readerProc.createObject(root, {command: Apps.helperScoped(root.tool.concat([path]), "Grassfield Search file")}) as Process;
        root.reader = p;
        p.running = true;
        deadline.restart();
    }

    // A file that is not read from the disk (Passages.openOwn): cut and counted as the others, then `opened`.
    function open(file: var): void {
        root.stop();
        cutter.file = file;
        cutter.start();
    }

    // What is still being read is given up.
    function stop(): void {
        deadline.stop();
        cutter.stop();
        cutter.file = null;
        if (root.reader !== null)
            root.reader.running = false;
        root.reader = null;
    }

    // The passages `numbers` of `from` (Passages.choose; all of them for null), each under its number and its place.
    function quotes(from: var, numbers: var): var {
        return from.passages.map((p, i) => ({
                    head: p.own ? (i + 1) + " · " + p.own.from : p.page > 0 ? root.words.page.arg(i + 1).arg(p.page) : p.line > 0 ? root.words.line.arg(i + 1).arg(p.line) : String(i + 1),
                    text: p.text,
                    page: p.page,
                    line: p.line
                })).filter((q, i) => numbers === null || numbers.indexOf(i + 1) >= 0);
    }

    // What the passages of a question are, above them. `words`: the caller's own for some of them.
    function told(file: var, how: string, words: var): string {
        const said = how === "words" ? root.words.some.arg(file.passages.length.toLocaleString(Qt.locale(), "f", 0)) : (words ?? root.words)[how] ?? root.words[how];
        return file.whole ? said : root.words.part + " " + said;
    }

    // Under an answer: {title, quotes}, the passages it cites, else all it was given.
    function cited(text: string, given: var): var {
        const numbers = Passages.cited(text, given.passages.length);
        return {title: numbers.length > 0 ? root.words.cited : root.words.uncited, quotes: root.quotes(given, numbers.length > 0 ? numbers : null)};
    }

    property var reader: null

    Component {
        id: readerProc

        Process {
            id: proc
            // A program that cannot start ends without having started, and says no exit.
            property bool didStart: false
            onStarted: didStart = true
            onRunningChanged: {
                if (!running && !didStart)
                    root.ended(proc, -1, "");
            }
            stdout: StdioCollector {
                id: out
            }
            // qmllint disable signal-handler-parameters
            onExited: exitCode => {
                // qmllint enable signal-handler-parameters
                root.ended(proc, exitCode, out.text);
            }
        }
    }

    // The reader stops by itself after some seconds; a file on a network that does not answer holds it for longer.
    Timer {
        id: deadline
        interval: 20000
        onTriggered: root.ended(root.reader, -1, "")
    }

    function ended(proc: var, code: int, text: string): void {
        if (proc === null)
            return;
        const mine = proc === root.reader;
        if (mine) {
            deadline.stop();
            root.reader = null;
        }
        proc.running = false;
        proc.destroy(200);
        if (!mine)
            return;
        const doc = Passages.parse(code, text);
        if (doc.why !== "") {
            root.refused(doc.why);
            return;
        }
        cutter.file = Passages.open(doc);
        cutter.start();
    }

    // Cut and counted a little at a time: a book never holds the shell.
    Timer {
        id: cutter
        property var file: null
        interval: 1
        repeat: true
        onTriggered: {
            if (!Passages.read(cutter.file, 6))
                return;
            cutter.stop();
            const file = cutter.file;
            cutter.file = null;
            root.opened(file);
        }
    }

    Component.onDestruction: root.stop()
}
