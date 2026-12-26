pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.lib
import qs.services
import "Details.js" as Details
import "Passages.js" as Passages
import "TextCommands.js" as Texts

// A file that Search found, asked about (ADR-0094 D-13; docs/specs/text-commands.md section 7). Its text is read on this computer by a
// confined process (apps/portal/src/documenttext.h), never by the shell. The field then asks about it: the passages that go with the
// question are chosen here, without a model, and shown while the question is typed; the answer stands over those it cites. Nothing
// goes to the model before, nothing is written or kept: it goes with its view.
Scope {
    id: root

    // The field is emptied for the question. `from` keeps what it held.
    signal opened
    // Search opens the level `shown` and changes one with `changed`.
    signal shown(level: var)
    signal changed(id: string, patch: var)
    // `request` ({text, quick, room}) goes to the model, whose answer Search writes in the level `answerId`.
    signal asked(request: var)
    // One of the text commands, on the whole of a short file (TextCommands.ask).
    signal command(what: string, to: string, text: string)
    // The person wants the file itself.
    signal wanted(path: string)

    property string model: ""
    property string place: ""
    // What is typed in the field: a question once the file is there.
    property string query: ""
    // A text command's name on a button (TextCommands.title).
    property var title: (what, to) => ""
    // The reader and its first argument: none in a dev session without GRASSFIELD_DOCUMENT_TEXT.
    property var tool: {
        const path = Mode.dev ? Mode.devValue("DOCUMENT_TEXT") : "/usr/lib/grassfield/grassfield-portal";
        return path === "" ? [] : [path, "--document-text"];
    }

    readonly property string textId: "file"
    readonly property string answerId: "file-answer"

    // The file, "" for none, and what the field held when it was chosen.
    property string path: ""
    property string from: ""
    // Its passages (Passages.open), null until they are all there; the ones on the screen.
    property var file: null
    property var chosen: null
    // Those that went with the question that was asked.
    property var given: null
    property bool failed: false
    property string question: ""
    // How many times the person asked for the passages that come after the first ones.
    property int turn: 0
    // While there is one, the field asks about it.
    readonly property bool holding: root.path !== "" && !root.failed

    // Not in the functions below: Quickshell gives a text there the file of the button that called them (docs/specs/i18n.md).
    readonly property var words: ({
            reading: qsTr("Reading the file…"),
            type: qsTr("Type a question about this file"),
            waiting: qsTr("Waiting for an answer…"),
            ask: qsTr("Ask", "a button: puts the question typed in the field"),
            more: qsTr("Next Passages", "a button: shows the passages of a file that come after these for the same question"),
            stop: qsTr("Stop"),
            open: qsTr("Open"),
            allFirst: qsTr("The whole file goes with your question. Nothing is sent before you ask."),
            someFirst: qsTr("Type a question: what the file says about it shows here, and goes with it. Nothing is sent before you ask."),
            all: qsTr("The whole file goes with the question:"),
            some: qsTr("Goes with the question, chosen among %1 passages:", "above the passages of a file that are put to a model with the question"),
            start: qsTr("The file has none of these words. Its start goes with the question:"),
            part: qsTr("Only the start of this file was read."),
            cited: qsTr("What the answer cites:", "above passages of a file"),
            uncited: qsTr("The answer cites nothing. What the model was given:", "above passages of a file"),
            page: qsTr("%1 · Page %2", "above a passage of a file: its number, and its page"),
            line: qsTr("%1 · Line %2", "above a passage of a file: its number, and its first line"),
            password: qsTr("This file is protected by a password."),
            kind: qsTr("This file holds no text that can be read here."),
            none: qsTr("No text was found in this file: its pages may be pictures. Open it, then use Ask About Text on the Screen."),
            absent: qsTr("This file isn’t there any more."),
            broken: qsTr("This file could not be read.")
        })

    // Whether the action is offered on a file: by its name; the reader looks at what it holds.
    function reads(path: string): bool {
        return root.model !== "" && root.tool.length > 0 && Passages.readable(path);
    }

    // ---- the file -----------------------------------------------------------------------------------------------------------------

    // Only here, when the person chooses the action, and never while locked.
    function choose(path: string, query: string): void {
        if (root.model === "" || root.tool.length === 0 || SessionState.refuses("search"))
            return;
        root.forget();
        root.from = query;
        root.opened();
        root.path = path;
        root.shown({id: root.textId, title: path.slice(path.lastIndexOf("/") + 1), subtitle: root.place, state: "waiting", message: root.words.reading});
        // In a scope of its own: a document can take memory that is not the shell's.
        const p = readerProc.createObject(root, {path: path, command: Apps.helperScoped(root.tool.concat([path]), "Grassfield Search file")}) as Process;
        root.reader = p;
        p.running = true;
        deadline.restart();
    }

    property var reader: null

    Component {
        id: readerProc

        Process {
            id: proc
            property string path: ""
            // A program that cannot start ends without having started, and says no exit.
            property bool didStart: false
            onStarted: didStart = true
            onRunningChanged: {
                if (!running && !didStart)
                    root.read(proc, -1, "");
            }
            stdout: StdioCollector {
                id: out
            }
            // qmllint disable signal-handler-parameters
            onExited: exitCode => {
                // qmllint enable signal-handler-parameters
                root.read(proc, exitCode, out.text);
            }
        }
    }

    // The reader stops by itself after some seconds; a file on a network that does not answer holds it for longer.
    Timer {
        id: deadline
        interval: 20000
        onTriggered: root.read(root.reader, -1, "")
    }

    function read(proc: var, code: int, text: string): void {
        if (proc === null)
            return;
        const mine = proc === root.reader;
        if (mine) {
            deadline.stop();
            root.reader = null;
        }
        proc.running = false;
        proc.destroy(200);
        if (!mine || !root.holding)
            return;
        const doc = Passages.parse(code, text);
        if (doc.why !== "") {
            root.failed = true;
            root.changed(root.textId, {state: "failed", message: root.words[doc.why === "failed" ? "broken" : doc.why], actions: doc.why === "absent" ? [] : [{id: "open", text: root.words.open}]});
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
            root.file = cutter.file;
            cutter.file = null;
            root.show();
        }
    }

    // ---- what goes with a question --------------------------------------------------------------------------------------------------

    readonly property string typed: Details.cleanText(root.query).trim()
    onTypedChanged: {
        root.turn = 0;
        if (root.holding && root.file !== null)
            root.show();
    }

    // The whole of it can be put to a text command, and is on the screen then.
    readonly property bool whole: root.file !== null && root.file.whole && root.file.length <= Texts.MAX_TEXT

    // The view of the file: what goes with the question that is typed, else its text.
    function show(): void {
        const f = root.file;
        root.chosen = root.typed !== "" ? Passages.choose(f, root.typed, root.turn) : {passages: root.whole ? f.passages : Passages.start(f, Passages.ROOM), how: root.whole ? "allFirst" : "someFirst"};
        const told = root.chosen.how === "words" ? root.words.some.arg(f.passages.length.toLocaleString(Qt.locale(), "f", 0)) : root.words[root.chosen.how];
        root.changed(root.textId, {state: "done", message: "", quotesTitle: f.whole ? told : root.words.part + " " + told, quotes: root.quotes(root.chosen, null), actions: root.actions()});
    }

    // The passages `numbers` of `from` (all of them for null), each under its number and its place.
    function quotes(from: var, numbers: var): var {
        return from.passages.map((p, i) => ({
                    head: p.page > 0 ? root.words.page.arg(i + 1).arg(p.page) : p.line > 0 ? root.words.line.arg(i + 1).arg(p.line) : String(i + 1),
                    text: p.text
                })).filter((q, i) => numbers === null || numbers.indexOf(i + 1) >= 0);
    }

    // What Return does first: a question once one is typed, else the text commands on a file that is all there.
    function actions(): var {
        if (root.typed !== "")
            return [{id: "ask", text: root.words.ask}].concat(root.chosen.more ? [{id: "more", text: root.words.more}] : []);
        if (!root.whole)
            return [];
        const own = Texts.own(Qt.locale().name);
        const text = Passages.text(root.file);
        const to = Texts.targets(own, text)[0];
        const out = [{id: "summarize", text: root.title("summarize", own)}, {id: "explain", text: root.title("explain", own)}];
        // Not into the language it is written in already.
        if (to !== Texts.written(text))
            out.push({id: "translate", text: root.title("translate", to)});
        return out;
    }

    // The one row of the results while it is there.
    function row(): var {
        return {kind: "about", key: "about", title: root.typed !== "" ? root.typed : root.words.type, subtitle: root.place, glyph: "lightbulb"};
    }

    // A button of the two views, or the row.
    function action(id: string): void {
        if (id === "open") {
            root.wanted(root.path);
        } else if (root.holding && root.file !== null) {
            const own = Texts.own(Qt.locale().name);
            if (id === "ask") {
                root.ask(root.typed, root.chosen);
            } else if (id === "again") {
                root.ask(root.question, root.given);
            } else if (id === "more") {
                root.turn++;
                root.show();
            } else if (!root.whole) {
                return;
            } else if (id === "translate") {
                root.command(id, Texts.targets(own, Passages.text(root.file))[0], Passages.text(root.file));
            } else if (id === "explain" || id === "summarize") {
                root.command(id, own, Passages.text(root.file));
            }
        }
    }

    // The question, and the passages `from` that were on the screen under it.
    function ask(question: string, from: var): void {
        if (question === "" || root.model === "" || SessionState.refuses("search"))
            return;
        root.question = question;
        root.given = from;
        root.shown({id: root.answerId, title: question, subtitle: root.place, state: "waiting", message: root.words.waiting, actions: [{id: "stop", text: root.words.stop}]});
        const text = Passages.request(question, from.passages, Texts.own(Qt.locale().name));
        root.asked({text: text, quick: true, room: Texts.room("ask", text)});
    }

    // The answer is whole: under it, the passages it cites, else all it was given.
    function answered(text: string): void {
        if (text === "" || root.given === null)
            return;
        const cited = Passages.cited(text, root.given.passages.length);
        root.changed(root.answerId, {quotesTitle: cited.length > 0 ? root.words.cited : root.words.uncited, quotes: root.quotes(root.given, cited.length > 0 ? cited : null)});
    }

    // Its view closed: it is forgotten, and what is still being read is given up.
    function forget(): void {
        deadline.stop();
        cutter.stop();
        cutter.file = null;
        if (root.reader !== null)
            root.reader.running = false;
        root.reader = null;
        root.path = "";
        root.from = "";
        root.file = null;
        root.chosen = null;
        root.given = null;
        root.question = "";
        root.failed = false;
    }
}
