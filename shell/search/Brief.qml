import qs.notifications
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui

// "Your Day" in Search (cahier des charges R-6.19.12; ADR-0116; docs/specs/day.md): the day in full, as Day.qml writes it by rule. With a model on this
// computer, Sum Up has it said in a few words, above the day and told apart from it. Only at the press of the button, which says where the
// text goes, and the text is the one the view shows. Search shows the level, as it does for Why.
Scope {
    id: root

    signal shown(level: var)
    signal changed(patch: var)
    // Sum Up: `text` goes to the model of this computer, whose answer comes back through `wording` and `worded`.
    signal asked(text: string)
    // The model's name, "" when there is none, and where it is, in words (Search.localPlace).
    property string model: ""
    property string place: ""

    readonly property string levelId: "day"
    // The day as the view shows it, and what is asked of the model about it: the same moment.
    property string day: ""
    property string request: ""

    readonly property var entries: [{
        id: "sys.day",
        title: qsTr("Your Day"),
        subtitle: qsTr("Agenda, tasks and weather"),
        keywords: [qsTr("briefing"), qsTr("day"), qsTr("today"), qsTr("summary"), qsTr("agenda")],
        keywordsEn: ["briefing", "day", "today", "summary", "agenda", "brief", "point du jour", "ma journée", "résumé"],
        glyph: "sun",
        kind: "system",
        provider: "builtin",
        available: true,
        stays: true,
        run: () => {
            if (!SessionState.refuses("search"))
                root.start();
        }
    }]

    function start(): void {
        root.day = Day.text();
        root.request = Day.request();
        root.shown({id: root.levelId, title: qsTr("Your Day"), subtitle: qsTr("Made on this computer"), text: root.day, state: "done", message: root.model !== "" ? root.sentence() : "", actions: root.rest(true)});
    }

    // Before the button: where the text goes.
    function sentence(): string {
        return qsTr("Sum Up: %1", "the button Sum Up, then where the text goes, for example On this computer").arg(root.place);
    }
    // The model is found a moment after Search opens: the view already there gets its button.
    onModelChanged: {
        Day.modelSeen(root.model !== "");
        if (root.day !== "")
            root.changed({message: root.model !== "" ? root.sentence() : "", actions: root.rest(true)});
    }
    function rest(first: bool): var {
        const out = [{id: "copy", text: qsTr("Copy")}];
        if (root.model !== "")
            out.unshift({id: "sum", text: first ? qsTr("Sum Up") : qsTr("Try Again")});
        return out;
    }

    // The level closed: nothing of the day stays here.
    function forget(): void {
        root.day = "";
        root.request = "";
    }

    function action(id: string): void {
        if (id !== "sum" || root.model === "" || root.request === "")
            return;
        root.changed({state: "waiting", text: root.day, message: qsTr("José is reading your day…"), actions: [{id: "stop", text: qsTr("Stop")}]});
        root.asked(root.request);
    }

    function withWords(text: string): string {
        return qsTr("In a few words, by José, who can be wrong") + "\n" + text + "\n\n" + root.day;
    }
    function wording(text: string): void {
        root.changed({text: root.withWords(text), message: ""});
    }
    // The words ended: `how` as LocalModel.js says it, `told` in a sentence.
    function worded(how: string, text: string, told: string): void {
        const complete = how === "done" && text !== "";
        root.changed({
            state: complete || how === "stopped" || how === "long" ? "done" : "failed",
            text: text !== "" ? root.withWords(text) : root.day,
            message: told,
            actions: root.rest(false)
        });
    }
}
