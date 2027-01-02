import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui
import "Say.js" as Logic
import "Steps.js" as StepsJs

// Say (ADR-0094 D-10; docs/specs/say.md): a sentence becomes a list of actions of the closed list. The model chooses the
// names; this checks them, finds the apps, and shows the list. Only the person runs it, and Undo All puts it back.
// With a model of this computer that is offered the menus (Say.js MENUS_OFFERED), a sentence the list has nothing for looks for one command of the application in front (D-14): the model chooses
// among those, and it is shown and run in the same way.
// José shows the level and puts the request to the model (shell/jose/Jose.qml).
Scope {
    id: root

    // José opens the level `shown` and changes it with `changed`.
    signal shown(level: var)
    signal changed(patch: var)
    // `request` ({kind (Models.js), text, body}) goes to the model; what it answers comes back through `answered`.
    signal asked(request: var)
    // Buttons: Done, Ask (the sentence, as a question), Keep….
    signal left
    signal question(text: string)
    signal keep(text: string)

    // The model's name, "" when there is none, the service that is asked in its place ("" for none), and where a sentence goes, in words.
    property string model: ""
    property string service: ""
    property string place: ""
    // Search's records of the apps and of the pages of Settings, the window Search opened over ("" for none), and a step in words
    // (BuiltinCommands.describe).
    property var apps: []
    property var pages: []
    property string front: ""
    property var describe: step => ""
    // The menus of the application Search opened over: its name ("" when it is not known), its commands (Menus.js), and `choose`, which runs one that is still there and
    // says why not otherwise.
    property string menuApp: ""
    property var menuCommands: []
    property var choose: command => ""

    readonly property string levelId: "say"
    // Only with a model that passed (docs/specs/say.md section 3), or a service the owner opened (Q-187).
    readonly property bool offered: root.service !== "" ? Logic.serviceOffered(root.service) : Logic.passed(root.model)
    // What "louder" adds: two presses of the volume key.
    readonly property int louder: 10

    // The sentence of the level, the list it shows and can run ([] when it cannot), and the time it was shown.
    property string sentence: ""
    property var list: []
    property double since: 0
    // As the sentence found things when it left: {service, model, inApps, front, app, commands}. José's panel can fold and open over another window, and its text can go somewhere
    // else, before the answer is there or read: "this window", the menus and the way to read the answer stay those of the sentence.
    property var from: null
    // The commands the model chooses among now (Say.js `menuLines`), and the one that is shown, null for none.
    property var among: []
    property var command: null
    // The actions of the closed list while the menus are looked in too, null when it had none.
    property var instead: null
    // The list that runs, then that ran: null when none did.
    property var going: null
    property var ran: null

    // In a binding, not in the functions: a function reached from a button of Grassfield.Ui would look its texts up in that file's context.
    readonly property var words: ({
            choosing: qsTr("Choosing the actions…"),
            looking: qsTr("Looking in the menus of %1…", "%1: an app"),
            lookingFront: qsTr("Looking in the menus of the app in front…"),
            stop: qsTr("Stop"),
            again: qsTr("Try Again"),
            ask: qsTr("Ask", "a button: puts the sentence to José as a question"),
            run: qsTr("Run"),
            done: qsTr("Done"),
            undo: qsTranslate("Say", "Undo"),
            undoAll: qsTr("Undo All"),
            keep: qsTr("Keep…", "a button: keeps the actions as a command of one's own"),
            nothingYet: qsTr("Nothing has changed yet."),
            cannot: qsTr("Nothing runs until every line can."),
            running: qsTr("Running…"),
            allDone: qsTr("Done.", "every action of the list ran"),
            someDone: qsTr("Not all of it could be done."),
            undone: qsTr("Undone, except what you changed since."),
            tooLate: qsTr("This can’t be undone any more."),
            no: qsTr("José can’t do all of this. José sets the appearance, the volume, media, Calm and Night Light, opens an app, a folder or a page of Settings, places windows, writes a memo and starts a capture."),
            noMenu: qsTr("José can’t do all of this, and no single command in the menus of %1 does."),
            noMenuFront: qsTr("José can’t do all of this, and no single command in the menus of the app in front does."),
            place: qsTr("%1: %2", "%1: an app, %2: the place of a command in its menus, for example Edit › Find"),
            turnsOff: qsTr("It is on now: running this turns it off."),
            turnsOn: qsTr("It is off now: running this turns it on."),
            inUse: qsTr("It is already the one in use."),
            chosen: qsTr("Chosen in the menus of the app."),
            elsewhere: qsTr("Another window is in front now, so nothing was chosen."),
            bad: qsTr("José’s answer can’t be used, so nothing was run."),
            forGood: qsTr("%1 (can’t be undone)", "%1: an action, for example Open Files"),
            failed: qsTr("%1 (could not be done)", "%1: an action"),
            app: qsTr("%1 (the app is not installed)", "%1: an action"),
            window: qsTr("%1 (no such window is open)", "%1: an action"),
            computer: qsTr("%1 (not on this computer now)", "%1: an action"),
            noWindow: qsTr("No window is in front"),
            noApp: qsTr("No app is called “%1”"),
            several: qsTr("“%1” can be several apps: %2")
        })

    // Whether the one that answers is offered the actions in Grassfield's apps too (Say.js APPS_OFFERED), and the sentence may be about them.
    readonly property bool inApps: Logic.appsOffered(root.service !== "" ? root.service : root.model) && Logic.forApps(root.sentence)

    // Whether `text` is a request that can become a list.
    function wants(text: string): bool {
        return root.offered && Logic.asked(text) !== "";
    }

    // Whether its actions come before its answer: always on this computer, where the menus may have it; with a service, only for the words of an action.
    function first(text: string): bool {
        return root.wants(text) && (root.service === "" || Logic.likely(text));
    }

    // ---- from the sentence to the list ----------------------------------------------------------------------------------------------

    // Only from the row, which shows the sentence, and from Try Again.
    function start(text: string): void {
        if (!root.offered || Logic.sentence(text) === "" || SessionState.refuses("jose"))
            return;
        root.forget();
        root.shown({id: root.levelId, title: text, subtitle: root.place, state: "waiting", message: root.words.choosing, actions: [{id: "stop", text: root.words.stop}]});
        root.sentence = text;
        root.from = {service: root.service, model: root.model, inApps: root.inApps, front: root.front, app: root.menuApp, commands: root.menuCommands};
        root.asked(root.service !== "" ? {kind: "typed", text: Logic.serviceText(text, root.inApps)} : {kind: "typed", text: text, body: Logic.body(root.model, text, root.inApps)});
    }

    // The model's answer ended: `how` as LocalModel.js says it, `told` in a sentence.
    function answered(how: string, answer: string, told: string): void {
        const among = root.among;
        const instead = root.instead;
        root.among = [];
        if (how !== "done" && how !== "long") {
            root.changed({state: how === "stopped" ? "done" : "failed", message: told, actions: [{id: "again", text: root.words.again}]});
            return;
        }
        let r = how !== "done" ? {bad: "too long"} : among.length > 0 ? Logic.readMenu(answer, among) : Logic.read(root.from.service !== "" ? Logic.unfenced(answer) : answer, root.from.inApps ? root.sentence : undefined);
        if (r.command !== undefined) {
            root.offer(r.command);
            return;
        }
        if (among.length === 0 && Logic.looksInMenus(r) && root.look(r.actions ?? null))
            return;
        // Nothing in the menus: the window is what was meant.
        if (instead !== null)
            r = {actions: instead};
        if (r.actions === undefined) {
            const no = among.length === 0 ? root.words.no : root.from.app !== "" ? root.words.noMenu.arg(root.from.app) : root.words.noMenuFront;
            root.changed({state: r.bad !== undefined ? "failed" : "done", message: r.bad !== undefined ? root.words.bad : no, actions: [{id: "ask", text: root.words.ask}]});
            return;
        }
        root.present(Logic.steps(r.actions, {
            apps: root.apps,
            pages: root.pages,
            front: root.from.front,
            volume: Steps.available("volume") ? Steps.state({action: "volume"}) : 0,
            louder: root.louder,
            inApps: root.from.inApps
        }));
    }

    // The same model looks for the sentence in the menus (Say.js `looksInMenus`); `instead`: what the closed list has for it, null for nothing. False when there
    // are no menus to look in, with a service, or with a model that is not offered them.
    function look(instead: var): bool {
        const from = root.from;
        const among = from.service === "" && Logic.menusOffered(from.model) ? Logic.menuLines(from.commands) : [];
        if (among.length === 0)
            return false;
        root.among = among;
        root.instead = instead;
        root.changed({message: from.app !== "" ? root.words.looking.arg(from.app) : root.words.lookingFront});
        root.asked({kind: "menus", text: root.sentence, body: Logic.menuBody(from.model, root.sentence, among)});
        return true;
    }

    // Shows the command of the menus that would be chosen: its application, its place in full, and what running it does to a thing that is on
    // or off. "Show Ruler" also hides it: a model reads that wrong, so it is said from the menu's own state. Nothing here can undo it.
    function offer(command: var): void {
        const path = command.path.concat([command.label]).join(" › ");
        const place = root.from.app !== "" ? root.words.place.arg(root.from.app).arg(path) : path;
        const state = command.on === null ? root.words.nothingYet : !command.on ? root.words.turnsOn : command.choice ? root.words.inUse : root.words.turnsOff;
        root.changed({state: "done", text: root.lines([root.words.forGood.arg(place)]), message: state, actions: [{id: "run", text: root.words.run}]});
        root.command = command;
        root.since = Date.now();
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
        const command = root.command;
        const shownFor = Date.now() - root.since;
        if (steps.length === 0 && command === null || shownFor >= 0 && shownFor < Tokens.panelAlertArmMs || SessionState.refuses("jose"))
            return;
        if (command !== null) {
            // Its menu may have changed since: it is then refused. Else the panel folds, for the application to have the keyboard.
            root.command = null;
            const refused = root.front === root.from.front ? root.choose(command) : root.words.elsewhere;
            if (refused === "") {
                root.changed({message: root.words.chosen, actions: []});
                root.left();
            } else {
                root.changed({state: "failed", message: refused, actions: [{id: "again", text: root.words.again}]});
            }
            return;
        }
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
                actions: [{id: "done", text: root.words.done}].concat(back > 0 ? [{id: "undo", text: back > 1 ? root.words.undoAll : root.words.undo}] : [], all && StepsJs.keepable(Steps.last) ? [{id: "keep", text: root.words.keep}] : [])
            });
            if (all && root.ran.some(s => StepsJs.SHOWN.includes(s.action)))
                root.left();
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
        root.from = null;
        root.list = [];
        root.among = [];
        root.instead = null;
        root.command = null;
        root.going = null;
        root.ran = null;
    }
}
