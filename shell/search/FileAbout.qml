pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import Quickshell
import "Details.js" as Details
import "Passages.js" as Passages
import "TextCommands.js" as Texts

// A file that Search found, asked about (ADR-0094 D-13; docs/specs/text-commands.md section 7). Its text is read on this computer by
// FileText.qml. The field then asks about it: the passages that go with the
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
    readonly property alias source: fileText
    // The reader and its first argument.
    property alias tool: fileText.tool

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
            type: qsTr("Type a question about this file"),
            waiting: qsTr("Waiting for an answer…"),
            ask: qsTr("Ask", "a button: puts the question typed in the field"),
            more: qsTr("Next Passages", "a button: shows the passages of a file that come after these for the same question"),
            stop: qsTr("Stop"),
            open: qsTranslate("FileAbout", "Open"),
            allFirst: qsTr("The whole file goes with your question. Nothing is sent before you ask."),
            someFirst: qsTr("Type a question: what the file says about it shows here, and goes with it. Nothing is sent before you ask.")
        })

    // Whether the action is offered on a file: by its name; the reader looks at what it holds.
    function reads(path: string): bool {
        return root.model !== "" && fileText.reads(path);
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
        root.shown({id: root.textId, title: path.slice(path.lastIndexOf("/") + 1), subtitle: root.place, state: "waiting", message: fileText.words.reading});
        fileText.read(path);
    }

    FileText {
        id: fileText
        onOpened: file => {
            root.file = file;
            root.show();
        }
        onRefused: why => {
            root.failed = true;
            root.changed(root.textId, {state: "failed", message: fileText.words[why], actions: why === "absent" ? [] : [{id: "open", text: root.words.open}]});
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
        root.changed(root.textId, {state: "done", message: "", quotesTitle: fileText.told(f, root.chosen.how, root.words), quotes: fileText.quotes(root.chosen, null), actions: root.actions()});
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
        return {kind: "about", key: "about", title: root.typed !== "" ? root.typed : root.words.type, subtitle: root.place, glyph: "jose"};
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
        const cited = fileText.cited(text, root.given);
        root.changed(root.answerId, {quotesTitle: cited.title, quotes: cited.quotes});
    }

    // Its view closed: it is forgotten, and what is still being read is given up.
    function forget(): void {
        fileText.stop();
        root.path = "";
        root.from = "";
        root.file = null;
        root.chosen = null;
        root.given = null;
        root.question = "";
        root.failed = false;
    }
}
