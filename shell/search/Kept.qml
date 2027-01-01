import qs.platform
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui
import "Kept.js" as Logic
import "Steps.js" as StepsJs
import "When.js" as When

// The commands a person keeps (ADR-0094 D-13; docs/specs/keep.md): a list of actions that ran becomes a command of their own, in
// commands.json. It runs without a model, always the same way, and only what the closed list allows: the steps are checked when the
// file is read and again when they run. Search shows the naming row and the entries.
Scope {
    id: root

    required property CommandStore store
    // What a step does, in words (BuiltinCommands.describe).
    property var describe: step => ""
    // The address of the window Search opened over, "" for none.
    property string front: ""

    // The list being named: {id ("" for a new command), steps}, null when none is.
    property var naming: null

    // The command whose time is being typed: {id, name, steps}, null for none.
    property var timing: null
    readonly property bool asking: root.naming !== null || root.timing !== null

    // The command deleted last, while Search is open, as it was, null for none. Until Search closes a row brings it back, with its keys.
    property var gone: null
    property bool shown: false
    onShownChanged: if (!root.shown)
        root.settle()

    // Search shows the field with `text` in it.
    signal asked(text: string)
    // A sentence for the notice under the rows.
    signal told(text: string)

    readonly property var kept: store.data.kept

    function titles(steps: var): var {
        return steps.map(s => root.describe(s));
    }

    // Names the last list that ran, or renames a command.
    function begin(typed: string): void {
        if (!StepsJs.keepable(Steps.last))
            return;
        const steps = Steps.last.map(s => StepsJs.toKept(s));
        root.naming = {id: "", steps: steps};
        root.asked(Logic.suggestion(typed, root.titles(steps)));
    }

    function rename(id: string): void {
        const k = root.kept.find(x => x.id === id);
        if (k === undefined)
            return;
        root.naming = {id: id, steps: k.steps};
        root.asked(k.name);
    }

    // Asks when the command runs by itself.
    function time(id: string): void {
        const k = root.kept.find(x => x.id === id);
        if (k === undefined || !When.allowed(k.steps))
            return;
        root.timing = {id: id, name: k.name, steps: k.steps};
        root.asked(k.when !== undefined ? root.whenText(k.when) : "");
    }

    function stopTiming(id: string): void {
        const k = root.kept.find(x => x.id === id);
        if (k !== undefined && !SessionState.refuses("search"))
            root.write({id: k.id, name: k.name, steps: k.steps}, "update");
    }

    function cancel(): void {
        root.naming = null;
        root.timing = null;
    }

    readonly property var whenWords: ({
            all: qsTr("Every day at %1", "%1: a time"),
            week: qsTr("Monday to Friday at %1", "%1: a time"),
            weekend: qsTr("Saturday and Sunday at %1", "%1: a time"),
            some: qsTr("%1 at %2", "%1: days of the week, %2: a time"),
            connected: qsTr("When a display is connected"),
            removed: qsTr("When a display is disconnected")
        })

    // When it runs, in words that `When.read` reads too: the person changes them.
    function whenText(when: var): string {
        if (when.display !== undefined)
            return root.whenWords[when.display];
        const [h, min] = when.at.split(":").map(Number);
        const time = Appearance.timeText(new Date(2001, 0, 1, h, min));
        const group = When.group(when.days);
        const said = group !== "" ? root.whenWords[group].arg(time) : root.whenWords.some.arg(when.days.map(d => Qt.locale().dayName(d)).join(", ")).arg(time);
        return said.charAt(0).toUpperCase() + said.slice(1);
    }

    function read(text: string): var {
        return When.read(text, !/15/.test(Appearance.timeText(new Date(2001, 0, 1, 15, 0))));
    }

    function timeRow(text: string): var {
        const when = root.read(text);
        const title = when !== null ? qsTr("Run “%1”: %2", "%1: a command of the person's own, %2: when").arg(root.timing.name).arg(root.whenText(when))
            : text.trim() === "" ? qsTr("Type a time and its days, or “display connected”") : qsTr("Not understood. Try “Monday to Friday at 8:30”");
        return {kind: "keep", key: "keep", title: title, subtitle: root.titles(root.timing.steps).join(", "), glyph: "clock"};
    }

    // The row under the field while a name is typed.
    function row(text: string): var {
        if (root.timing !== null)
            return root.timeRow(text);
        const v = Logic.verdict(text, root.naming, root.kept);
        const title = {
            none: () => qsTr("Type a name for this command"),
            keep: () => qsTr("Keep “%1”").arg(v.name),
            replace: () => qsTr("Replace “%1”").arg(v.name),
            rename: () => qsTranslate("Kept", "Rename to “%1”").arg(v.name),
            taken: () => qsTr("“%1” is already a command").arg(v.name)
        };
        return {kind: "keep", key: "keep", title: title[v.does](), subtitle: root.titles(root.naming.steps).join(", "), glyph: "pin"};
    }

    // Writes a command; false, and a sentence, when it could not.
    function write(item: var, mode: string): bool {
        const r = root.store.change("kept", item, mode);
        if (!r.ok)
            root.told(r.reason === "file-invalid" ? qsTr("Your commands could not be read, so nothing was changed") : qsTr("This command could not be kept"));
        return r.ok;
    }

    // Return on the row of a time: whether it was written.
    function saveTime(text: string): bool {
        const when = root.read(text);
        if (when === null || SessionState.refuses("search") || !root.write(Object.assign({}, root.timing, {when: when}), "update"))
            return false;
        root.timing = null;
        return true;
    }

    // Return on that row. The name it was kept under, "" when nothing was written.
    function save(text: string): string {
        const v = Logic.verdict(text, root.naming, root.kept);
        if (v.does === "none" || v.does === "taken" || SessionState.refuses("search"))
            return "";
        const item = {id: v.id ?? "kept." + root.newId(), name: v.name, steps: root.naming.steps};
        // Another name, or another list that may run by itself too: it still runs when it did.
        const when = root.kept.find(k => k.id === item.id)?.when;
        if (when !== undefined && When.allowed(item.steps))
            item.when = when;
        if (!root.write(item, v.does === "keep" ? "add" : "update"))
            return "";
        // Its keys, if it has any, are under its name in the lists of shortcuts.
        SessionConfig.renameCommands({[item.id]: v.name});
        root.naming = null;
        return v.name;
    }

    function newId(): string {
        let id = "";
        for (let i = 0; i < 32; i++)
            id += Math.floor(Math.random() * 16).toString(16);
        return id;
    }

    function remove(id: string): void {
        const item = root.kept.find(x => x.id === id);
        if (item === undefined || SessionState.refuses("search"))
            return;
        root.settle();
        root.gone = Object.assign({}, item);
        if (!root.store.remove("kept", id).ok)
            root.gone = null;
        else if (!root.shown)
            root.settle();
    }

    // The deletion stays: the command's keys go too.
    function settle(): void {
        const item = root.gone;
        root.gone = null;
        if (item !== null)
            SessionConfig.renameCommands({[item.id]: ""});
    }

    function bringBack(): void {
        const item = root.gone;
        if (item === null || SessionState.refuses("search"))
            return;
        // Two commands never have one name: another may have taken it meanwhile.
        if (Logic.verdict(item.name, {id: item.id}, root.kept).does === "taken") {
            root.told(qsTr("“%1” is already a command").arg(item.name));
            return;
        }
        // Before the store says that it changed: the rows are made again then.
        root.gone = null;
        if (!root.store.change("kept", item, "add").ok) {
            root.gone = item;
            root.told(qsTr("This command could not be kept"));
        }
    }

    function steps(id: string): var {
        const k = root.kept.find(x => x.id === id);
        return k !== undefined ? k.steps.map(s => StepsJs.fromKept(s, root.front)) : [];
    }

    // Why the command cannot run now, "" when it can: all of its list runs, or none of it.
    function obstacle(id: string): string {
        const k = root.kept.find(x => x.id === id);
        return k !== undefined ? StepWords.obstacle(root.steps(id), k.steps) : "";
    }

    readonly property var timedWords: [qsTr("runs by itself"), qsTr("automation"), qsTr("schedule")]

    readonly property var back: root.gone === null ? [] : [{
            id: "kept.back",
            title: qsTr("Bring Back “%1”", "%1: the name of a command just deleted").arg(root.gone.name),
            subtitle: qsTr("Deleted. It can come back until Search closes"),
            keywords: [root.gone.name],
            keywordsEn: [],
            glyph: "undo",
            kind: "kept",
            provider: "kept",
            available: true,
            stays: true,
            // Gone in a moment: no keys of its own.
            passing: true,
            run: () => root.bringBack(),
            actions: []
        }]

    readonly property var entries: root.back.concat(kept.map(k => ({
        id: k.id,
        title: k.name,
        subtitle: (k.when !== undefined ? [root.whenText(k.when)] : []).concat([root.titles(k.steps).join(", ")]).join(" · "),
        keywords: k.when !== undefined ? root.timedWords : [],
        keywordsEn: k.when !== undefined ? ["runs by itself", "automation", "automatic", "schedule"] : [],
        glyph: k.when !== undefined ? "clock" : "pin",
        kind: "kept",
        provider: "kept",
        available: true,
        run: () => Steps.run(root.steps(k.id)),
        actions: [
            {id: "rename", title: qsTr("Rename…"), stays: true, run: () => root.rename(k.id)},
        ].concat(When.allowed(k.steps) ? [{id: "when", title: k.when !== undefined ? qsTr("Change When It Runs…") : qsTr("Run by Itself…"), stays: true, run: () => root.time(k.id)}] : [],
            k.when !== undefined ? [{id: "stop", title: qsTr("Stop Running by Itself"), stays: true, run: () => root.stopTiming(k.id)}] : [], [
            {id: "delete", title: qsTr("Delete Command"), destructive: true, stays: true, run: () => root.remove(k.id)}
        ])
    })))
}
