import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import "Details.js" as Details
import "TextCommands.js" as Logic

// A part of the screen that the person hands over (ADR-0094 D-12; docs/specs/text-commands.md section 5). They draw an area; its text, read on this
// computer, or the picture itself is shown whole beside the results (grassfield-capture text or picture --print). The field then asks about it,
// and the buttons put a text command to it, or have the picture described. Nothing goes to the model before, and nothing is written, copied
// or kept: it goes with its view.
Scope {
    id: root

    // Search closes for the area to be drawn, and opens again, empty, with the text.
    signal left
    signal opened
    // Search opens the level `shown` and changes the one with the text with `changed`.
    signal shown(level: var)
    signal changed(patch: var)
    // `request` ({text, quick, room, picture}) goes to the model, whose answer Search writes in the level `answerId`.
    signal asked(request: var)
    // Grassfield's own words under the answer.
    signal told(message: string)
    // One of the text commands, on this text (TextCommands.ask).
    signal command(what: string, to: string, text: string)

    property string model: ""
    property string place: ""
    // The model that reads pictures and what its rows say, "" for none.
    property string reader: ""
    property string readerPlace: ""
    // What is typed in the field: a question once a text is there.
    property string query: ""
    // A text command's name on a button (TextCommands.title).
    property var title: (what, to) => ""

    readonly property string textId: "screen"
    readonly property string answerId: "about"

    // What is handed over, "" when nothing is: a text, or a picture (a PNG in base64). While there is one, the field asks about it.
    property string text: ""
    property string picture: ""
    readonly property bool holding: root.text !== "" || root.picture !== ""
    // Which of the two the person asked for.
    property bool pictured: false
    readonly property string here: root.pictured ? root.readerPlace : root.place
    property string question: ""
    // Search is closing for the area to be drawn; then the helper runs.
    property bool closing: false
    property bool reading: false

    // Not in the functions below: Quickshell gives a text there the file of the button that called them (docs/specs/i18n.md).
    readonly property var words: ({
            entry: qsTr("Ask About Text on the Screen…"),
            pictureEntry: qsTr("Ask About a Picture on the Screen…"),
            draw: qsTr("Draw an area. %1", "%1: On this computer, with a model's name"),
            title: qsTr("Text on the Screen"),
            pictureTitle: qsTr("Picture on the Screen"),
            nothingYet: qsTr("Nothing is sent before you ask."),
            waiting: qsTr("Waiting for an answer…"),
            ask: qsTr("Ask", "a button: puts the question typed in the field"),
            stop: qsTr("Stop"),
            again: qsTr("Choose Another Area"),
            type: qsTr("Type a question about this text"),
            pictureType: qsTr("Type a question about this picture"),
            describe: qsTr("Describe", "a button: the model says what a picture shows"),
            misread: qsTr("A model can misread a picture. Escape shows it again."),
            none: qsTr("No text was found there."),
            long: qsTr("There is too much text there: %1 characters, and a model gets %2 at most."),
            tool: qsTr("Text recognition is not installed."),
            failed: qsTr("The screen could not be read.")
        })

    readonly property var entries: [{
            id: "text.screen",
            title: root.words.entry,
            subtitle: root.words.draw.arg(root.place),
            keywords: [qsTr("screen"), qsTr("area"), qsTr("read"), qsTr("translation")],
            keywordsEn: ["screen", "area", "read", "ocr", "translate", "capture"],
            glyph: "capture-text",
            kind: "text",
            provider: "builtin",
            available: root.model !== "",
            run: () => root.choose(false)
        }, {
            id: "text.picture",
            title: root.words.pictureEntry,
            subtitle: root.words.draw.arg(root.readerPlace),
            keywords: [qsTr("screen"), qsTr("area"), qsTr("image"), qsTr("describe")],
            keywordsEn: ["screen", "area", "image", "describe", "chart", "capture"],
            glyph: "capture-selection",
            kind: "text",
            provider: "builtin",
            available: root.reader !== "",
            run: () => root.choose(true)
        }]

    // ---- the area -----------------------------------------------------------------------------------------------------------------

    // Only here, when the person runs the command, and never while locked. Search leaves the screen first: it is not in the picture.
    function choose(pictured: bool): void {
        if ((pictured ? root.reader : root.model) === "" || SessionState.refuses("search"))
            return;
        root.cancel();
        root.pictured = pictured;
        root.closing = true;
        root.left();
    }

    // Search has left the screen.
    function gone(): void {
        if (!root.closing)
            return;
        root.closing = false;
        if (CaptureState.tool === "") {
            console.info("grassfield: the screen is not read (dev session without GRASSFIELD_CAPTURE_HELPER)");
            return;
        }
        root.reading = true;
        // In a scope of its own: reading a whole display takes memory that is not the shell's.
        helper.command = Apps.helperScoped([CaptureState.tool, root.pictured ? "picture" : "text", "--print"], "Grassfield Search part of the screen");
        helper.running = true;
    }

    // Search was opened again meanwhile, or the session locked: nothing comes back.
    function cancel(): void {
        root.closing = false;
        root.reading = false;
        helper.running = false;
    }

    // The helper ended (its exits: packaging/bin/grassfield-capture).
    function read(code: int, printed: string): void {
        if (!root.reading)
            return;
        root.reading = false;
        // No area was chosen: the person gave up.
        if (code === 3 || SessionState.refuses("search"))
            return;
        root.opened();
        if (root.pictured) {
            root.picture = code === 0 ? Details.picture(printed) : "";
            root.shown(root.picture !== "" ? {id: root.textId, title: root.words.pictureTitle, subtitle: root.here, picture: root.picture, message: root.words.nothingYet, actions: root.actions()}
                : {id: root.textId, title: root.words.pictureTitle, state: "failed", message: root.words.failed, actions: [{id: "choose", text: root.words.again}]});
            return;
        }
        const text = Details.cleanText(printed).trim();
        const why = code !== 0 ? ({4: "none", 5: "tool"}[code] ?? "failed") : printed.length > Logic.MAX_TEXT ? "long" : text === "" ? "none" : "";
        if (why !== "") {
            const count = n => Number(n).toLocaleString(Qt.locale(), "f", 0);
            root.shown({
                id: root.textId,
                title: root.words.title,
                state: "failed",
                message: why === "long" ? root.words.long.arg(count(printed.length)).arg(count(Logic.MAX_TEXT)) : root.words[why],
                actions: why === "tool" ? [] : [{id: "choose", text: root.words.again}]
            });
            return;
        }
        root.text = text;
        root.shown({id: root.textId, title: root.words.title, subtitle: root.place, text: text, message: root.words.nothingYet, actions: root.actions()});
    }

    Process {
        id: helper
        stdout: StdioCollector {
            id: out
        }
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            // qmllint enable signal-handler-parameters
            root.read(exitCode, out.text);
        }
    }

    Connections {
        target: SessionState

        function onLockedChanged(): void {
            if (SessionState.locked)
                root.cancel();
        }
    }

    // ---- about its text -------------------------------------------------------------------------------------------------------------

    readonly property string typed: Details.cleanText(root.query).trim()

    // Under the text: what Return does first. A question once one is typed, else the text commands.
    function actions(): var {
        if (root.typed !== "")
            return [{id: "ask", text: root.words.ask}];
        if (root.pictured)
            return [{id: "describe", text: root.words.describe}];
        const own = Logic.own(Qt.locale().name);
        const to = Logic.targets(own, root.text)[0];
        const out = [{id: "explain", text: root.title("explain", own)}, {id: "summarize", text: root.title("summarize", own)}];
        // Not into the language it is written in already.
        if (to !== Logic.written(root.text))
            out.push({id: "translate", text: root.title("translate", to)});
        return out;
    }

    onTypedChanged: {
        if (root.holding)
            root.changed({actions: root.actions()});
    }

    // The one row of the results while it is there.
    function row(): var {
        return {kind: "about", key: "about", title: root.typed !== "" ? root.typed : root.pictured ? root.words.pictureType : root.words.type, subtitle: root.here, glyph: "lightbulb"};
    }

    // A button of the two views, or the row.
    function action(id: string): void {
        if (id === "choose") {
            root.choose(root.pictured);
        } else if (root.holding) {
            const own = Logic.own(Qt.locale().name);
            if (id === "ask")
                root.ask(root.typed);
            else if (id === "again")
                root.ask(root.question);
            else if (id === "describe")
                root.ask("");
            else if (root.pictured)
                return;
            else if (id === "translate")
                root.command(id, Logic.targets(own, root.text)[0], root.text);
            else if (id === "explain" || id === "summarize")
                root.command(id, own, root.text);
        }
    }

    // The question and what it is about, both on the screen. No question: a picture is described.
    function ask(question: string): void {
        if (question === "" && !root.pictured || !root.holding || (root.pictured ? root.reader : root.model) === "" || SessionState.refuses("search"))
            return;
        root.shown({id: root.answerId, title: question !== "" ? question : root.words.describe, subtitle: root.here, state: "waiting", message: root.words.waiting, actions: [{id: "stop", text: root.words.stop}]});
        root.question = question;
        if (root.pictured)
            root.asked({text: Logic.aboutPicture(question, Logic.own(Qt.locale().name)), quick: true, picture: root.picture});
        else
            root.asked({text: Logic.about(question, root.text, Logic.own(Qt.locale().name)), quick: true, room: Logic.room("ask", question + root.text)});
    }

    // The model's answer is whole. Letters and numbers of a picture are the first thing that a small model gets wrong.
    function answered(why: string): void {
        if (root.pictured && why === "done")
            root.told(root.words.misread);
    }

    // Its view closed: it is forgotten.
    function forget(): void {
        root.text = "";
        root.picture = "";
        root.question = "";
    }
}
