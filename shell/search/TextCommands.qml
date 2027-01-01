import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import "TextCommands.js" as Logic

// The text commands (ADR-0094 D-12; docs/specs/text-commands.md): Summarize, Improve, Translate and Explain, by a model. A command
// shows the copied text first, whole, in a view of its own; the button of that view sends it. A text typed in the field is on its row
// already, so its row sends it. Search shows the two views and puts the request to the model.
Scope {
    id: root

    // Search opens the level `shown` and changes one with `changed` (Search.openDetail, updateDetail).
    signal shown(level: var)
    signal changed(id: string, patch: var)
    // `request` ({text, quick, room}) goes to the model, whose answer Search writes in the level `answerId`.
    signal asked(request: var)

    // The model's name, "" when there is none, and where a text goes, in words.
    property string model: ""
    property string place: ""

    readonly property string textId: "text"
    readonly property string answerId: "answer"
    // What is on the screen: {what, to, text}, null when nothing is. Forgotten with the views.
    property var current: null

    readonly property string ownLanguage: Logic.own(Qt.locale().name)

    readonly property var entries: Logic.COMMANDS.map(what => ({
                id: "text." + what,
                title: root.copiedTitle(what, ""),
                subtitle: root.place,
                keywords: root.words[what],
                keywordsEn: root.wordsEn[what],
                glyph: root.glyphs[what],
                kind: "text",
                provider: "builtin",
                available: root.model !== "",
                run: () => root.open(what, "")
            }))

    readonly property var glyphs: ({summarize: "list", improve: "checkmark", translate: "globe", explain: "book"})
    readonly property var words: ({
            summarize: [qsTr("summary")],
            improve: [qsTr("correct"), qsTr("rewrite"), qsTr("spelling")],
            translate: [qsTr("translation"), qsTr("language")],
            explain: [qsTr("meaning")]
        })
    readonly property var wordsEn: ({summarize: ["summary", "clipboard"], improve: ["correct", "rewrite", "spelling", "grammar", "clipboard"], translate: ["translation", "language", "clipboard"], explain: ["meaning", "clipboard"]})

    // The command on the copied text, `to` a language or "".
    function copiedTitle(what: string, to: string): string {
        if (to !== "")
            return qsTr("Translate Copied Text to %1", "a language").arg(TextWords.languageName(to));
        return ({summarize: qsTr("Summarize Copied Text"), improve: qsTr("Improve Copied Text"), translate: qsTr("Translate Copied Text"), explain: qsTr("Explain Copied Text")})[what];
    }

    function title(what: string, to: string): string {
        return TextWords.title(what, to);
    }

    // ---- the copied text ----------------------------------------------------------------------------------------------------------

    // Only here, when the person runs a command, and never while locked.
    function open(what: string, to: string): void {
        if (root.model === "" || SessionState.refuses("search"))
            return;
        root.shown({id: root.textId, title: root.copiedTitle(what, to), subtitle: root.place, state: "waiting"});
        root.current = {what: what, to: to, text: ""};
        reader.running = false;
        reader.command = ["sh", Quickshell.shellPath("search/copied-text.sh")];
        reader.running = true;
    }

    function read(code: int, text: string): void {
        if (root.current === null)
            return;
        const c = Logic.copied(code, text);
        const count = n => Number(n).toLocaleString(Qt.locale(), "f", 0);
        if (c.why !== "") {
            const told = {
                empty: qsTr("There is no copied text. Copy a text, then try again."),
                none: qsTr("What you copied is not a text."),
                secret: qsTr("What you copied is marked as a password: it is not read."),
                long: qsTr("The copied text is too long: %1 characters, and José reads %2 at most.").arg(count(c.text.length)).arg(count(Logic.MAX_TEXT))
            };
            root.changed(root.textId, {state: "failed", message: told[c.why] ?? qsTr("The copied text could not be read"), actions: [{id: "again", text: qsTr("Try Again")}]});
            return;
        }
        root.changed(root.textId, root.whole(root.current.what, root.current.to, c.text));
    }

    // The text shown whole, with the buttons that send it.
    function whole(what: string, to: string, text: string): var {
        root.current = {what: what, to: to, text: text};
        const languages = what !== "translate" ? [root.ownLanguage] : to !== "" ? [to] : Logic.targets(root.ownLanguage, text);
        return {
            state: "done",
            text: text,
            message: qsTr("José gets this text when you choose, and nothing before.", "under the copied text, shown whole"),
            actions: languages.map(l => ({id: "send-" + l, text: root.title(what, l)}))
        };
    }

    // A text typed in the field, which its row does not show whole and which may leave this computer (Search.qml).
    function review(what: string, to: string, text: string): void {
        if (root.model === "" || SessionState.refuses("search"))
            return;
        root.shown(Object.assign({id: root.textId, title: root.title(what, to !== "" ? to : root.ownLanguage), subtitle: root.place}, root.whole(what, to, text)));
    }

    Process {
        id: reader
        stdout: StdioCollector {
            id: out
        }
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            // qmllint enable signal-handler-parameters
            root.read(exitCode, out.text);
        }
    }

    // ---- to the model -------------------------------------------------------------------------------------------------------------

    // A button of the two views.
    function action(id: string): void {
        if (root.current === null)
            return;
        if (id.startsWith("send-"))
            root.ask(root.current.what, id.slice(5), root.current.text);
        else if (id === "again" && root.current.text === "")
            root.open(root.current.what, root.current.to);
        else if (id === "again")
            root.ask(root.current.what, root.current.to, root.current.text);
    }

    // The text that is on the screen, on its row or in its view.
    function ask(what: string, to: string, text: string): void {
        if (root.model === "" || SessionState.refuses("search"))
            return;
        const language = to !== "" ? to : root.ownLanguage;
        root.shown({
            id: root.answerId,
            title: root.title(what, language),
            subtitle: root.place,
            state: "waiting",
            message: qsTr("Waiting for an answer…"),
            actions: [{id: "stop", text: qsTr("Stop")}]
        });
        root.current = {what: what, to: language, text: text};
        root.asked({text: Logic.request(what, language, text), quick: true, room: Logic.room(what, text)});
    }

    // The views closed: the text is forgotten.
    function forget(): void {
        reader.running = false;
        root.current = null;
    }
}
