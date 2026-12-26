import QtQuick
import Quickshell
import Grassfield.Ui
import qs.services
import "Say.js" as Logic
import "Steps.js" as StepsJs

// Say (ADR-0094 D-10; docs/specs/say.md): a sentence becomes a list of actions of the closed list. The model of this computer chooses the
// names; this checks them, finds the apps, and shows the list beside the results. Only the person runs it, and Undo All puts it back.
// Search shows the level and puts the request to the model.
Scope {
    id: root

    // Search opens the level `shown` and changes it with `changed` (Search.openDetail, updateDetail).
    signal shown(level: var)
    signal changed(patch: var)
    // `request` ({text, body}) goes to the model; what it answers comes back through `answered`.
    signal asked(request: var)
    // Buttons: Done, Ask (the sentence, as a question), Keep….
    signal left
    signal question(text: string)
    signal keep(text: string)

    // The model's name, "" when there is none, and where a sentence goes, in words.
    property string model: ""
    property string place: ""
    // Search's records of the apps and of the pages of Settings, the window Search opened over ("" for none), and a step in words
    // (BuiltinCommands.describe).
    property var apps: []
    property var pages: []
    property string front: ""
    property var describe: step => ""

    readonly property string levelId: "say"
    // Only with a model that passed (docs/specs/say.md section 3).
    readonly property bool offered: Logic.passed(root.model)
    // What "louder" adds: two presses of the volume key.
    readonly property int louder: 10

    // The sentence of the level, the list it shows and can run ([] when it cannot), and the time it was shown.
    property string sentence: ""
    property var list: []
    property double since: 0
    // The list that runs, then that ran: null when none did.
    property var going: null
    property var ran: null

    // In a binding, not in the functions: a function reached from a button of Grassfield.Ui would look its texts up in that file's context.
    readonly property var words: ({
            row: qsTr("%1. Shows the actions", "%1: On this computer, with a model's name; what the row does: nothing runs yet"),
            choosing: qsTr("Choosing the actions…"),
            stop: qsTr("Stop"),
            again: qsTr("Try Again"),
            ask: qsTr("Ask", "a button: puts the sentence to the model as a question"),
            run: qsTr("Run"),
            done: qsTr("Done"),
            undo: qsTr("Undo"),
            undoAll: qsTr("Undo All"),
            keep: qsTr("Keep…", "a button: keeps the actions as a command of one's own"),
            nothingYet: qsTr("Nothing has changed yet."),
            cannot: qsTr("Nothing runs until every line can."),
            running: qsTr("Running…"),
            allDone: qsTr("Done.", "every action of the list ran"),
            someDone: qsTr("Not all of it could be done."),
            undone: qsTr("Undone, except what you changed since."),
            tooLate: qsTr("This can’t be undone any more."),
            no: qsTr("Search can’t do all of this. It sets the appearance, the volume, media, Calm and Night Light, opens an app or a page of Settings, and places windows."),
            bad: qsTr("The model’s answer can’t be used, so nothing was run."),
            forGood: qsTr("%1 (can’t be undone)", "%1: an action, for example Open Files"),
            failed: qsTr("%1 (could not be done)", "%1: an action"),
            app: qsTr("%1 (the app is not installed)", "%1: an action"),
            window: qsTr("%1 (no such window is open)", "%1: an action"),
            computer: qsTr("%1 (not on this computer now)", "%1: an action"),
            noWindow: qsTr("No window is in front"),
            noApp: qsTr("No app is called “%1”"),
            several: qsTr("“%1” can be several apps: %2")
        })

    // The row of `text` in Search, null when it is not a request.
    function row(text: string): var {
        const sentence = root.offered ? Logic.asked(text) : "";
        return sentence === "" ? null : {kind: "say", key: "say", title: sentence, subtitle: root.words.row.arg(root.place), glyph: "list"};
    }

    // ---- from the sentence to the list ----------------------------------------------------------------------------------------------

    // Only from the row, which shows the sentence, and from Try Again.
    function start(text: string): void {
        if (!root.offered || Logic.sentence(text) === "" || SessionState.refuses("search"))
            return;
        root.forget();
        root.shown({id: root.levelId, title: text, subtitle: root.place, state: "waiting", message: root.words.choosing, actions: [{id: "stop", text: root.words.stop}]});
        root.sentence = text;
        root.asked({text: text, body: Logic.body(root.model, text)});
    }

    // The model's answer ended: `how` as LocalModel.js says it, `told` in a sentence.
    function answered(how: string, answer: string, told: string): void {
        if (how !== "done" && how !== "long") {
            root.changed({state: how === "stopped" ? "done" : "failed", message: told, actions: [{id: "again", text: root.words.again}]});
            return;
        }
        const r = how === "done" ? Logic.read(answer) : {bad: "too long"};
        if (r.actions === undefined) {
            root.changed({state: r.bad !== undefined ? "failed" : "done", message: r.bad !== undefined ? root.words.bad : root.words.no, actions: [{id: "ask", text: root.words.ask}]});
            return;
        }
        root.present(Logic.steps(r.actions, {
            apps: root.apps,
            pages: root.pages,
            front: root.front,
            volume: Steps.available("volume") ? Steps.state({action: "volume"}) : 0,
            louder: root.louder
        }));
    }

    // Shows what would be done, a line for each action ([{step}] or [{word, several}], Say.js `steps`). One line that cannot run, and none of
    // them does.
    function present(items: var): void {
        const steps = items.map(i => i.step ?? null);
        const why = Steps.obstacles(steps);
        const ready = why.every(w => w === "");
        root.changed({
            state: "done",
            text: root.lines(items.map((item, i) => {
                if (item.step === undefined)
                    return item.word === "" ? root.words.noWindow : item.several.length > 0 ? root.words.several.arg(item.word).arg(item.several.join(", ")) : root.words.noApp.arg(item.word);
                const name = root.describe(item.step);
                return why[i] !== "" ? root.words[why[i]].arg(name) : StepsJs.undoable(item.step) ? name : root.words.forGood.arg(name);
            })),
            message: ready ? root.words.nothingYet : root.words.cannot,
            actions: ready ? [{id: "run", text: root.words.run}] : []
        });
        root.list = ready ? steps : [];
        root.since = Date.now();
    }

    function lines(list: var): string {
        return list.map(l => "• " + l).join("\n");
    }

    // ---- the person runs it -----------------------------------------------------------------------------------------------------------

    function action(id: string): void {
        switch (id) {
        case "again":
            root.start(root.sentence);
            return;
        case "ask":
            root.question(root.sentence);
            return;
        case "run":
            root.run();
            return;
        case "undo":
            root.undo();
            return;
        case "keep":
            if (root.isLast())
                root.keep(root.sentence);
            return;
        case "done":
            root.left();
        }
    }

    // A Return meant for something else does not run a list that has just come: it must have been there to be read.
    function run(): void {
        const steps = root.list;
        const shownFor = Date.now() - root.since;
        if (steps.length === 0 || shownFor >= 0 && shownFor < Tokens.panelAlertArmMs || SessionState.refuses("search"))
            return;
        // The apps and the windows may have changed since: the list is shown again, with what is missing.
        if (Steps.obstacles(steps).some(w => w !== "")) {
            root.present(steps.map(s => ({step: s})));
            return;
        }
        root.list = [];
        root.going = steps;
        root.changed({state: "waiting", message: root.words.running, actions: []});
        if (!Steps.run(steps)) {
            root.going = null;
            root.changed({state: "failed", message: root.words.someDone});
        }
    }

    Connections {
        target: Steps

        function onEnded(results: var): void {
            // Another list may end first: this one has its own steps.
            if (root.going === null || results[0].step !== root.going[0])
                return;
            root.ran = root.going;
            root.going = null;
            const all = results.every(r => r.done);
            const back = Steps.undoable.length;
            root.changed({
                state: all ? "done" : "failed",
                text: root.lines(results.map(r => r.done ? root.describe(r.step) : root.words.failed.arg(root.describe(r.step)))),
                message: all ? root.words.allDone : root.words.someDone,
                // Done first: a second Return must not undo what the first one did.
                actions: [{id: "done", text: root.words.done}].concat(back > 0 ? [{id: "undo", text: back > 1 ? root.words.undoAll : root.words.undo}] : [], all ? [{id: "keep", text: root.words.keep}] : [])
            });
        }
    }

    // Whether the last list that ran, the one Undo and Keep are about, is the one of this level.
    function isLast(): bool {
        return root.ran !== null && Steps.last[0] === root.ran[0];
    }

    function undo(): void {
        const undone = root.isLast() && Steps.undo();
        root.changed({message: undone ? root.words.undone : root.words.tooLate, actions: [{id: "done", text: root.words.done}]});
    }

    // The level closed: the sentence and its list are forgotten. A list that runs goes on.
    function forget(): void {
        root.sentence = "";
        root.list = [];
        root.going = null;
        root.ran = null;
    }
}
