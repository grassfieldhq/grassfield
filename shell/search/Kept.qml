import QtQuick
import Quickshell
import qs.services
import "Kept.js" as Logic
import "Steps.js" as StepsJs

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
        if (Steps.last.length === 0 || Steps.last.length > StepsJs.MAX_STEPS)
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

    function cancel(): void {
        root.naming = null;
    }

    // The row under the field while a name is typed.
    function row(text: string): var {
        const v = Logic.verdict(text, root.naming, root.kept);
        const title = {
            none: () => qsTr("Type a name for this command"),
            keep: () => qsTr("Keep “%1”").arg(v.name),
            replace: () => qsTr("Replace “%1”").arg(v.name),
            rename: () => qsTr("Rename to “%1”").arg(v.name),
            taken: () => qsTr("“%1” is already a command").arg(v.name)
        };
        return {kind: "keep", key: "keep", title: title[v.does](), subtitle: root.titles(root.naming.steps).join(", "), glyph: "pin"};
    }

    // Return on that row. The name it was kept under, "" when nothing was written.
    function save(text: string): string {
        const v = Logic.verdict(text, root.naming, root.kept);
        if (v.does === "none" || v.does === "taken" || SessionState.refuses("search"))
            return "";
        const item = {id: v.id ?? "kept." + root.newId(), name: v.name, steps: root.naming.steps};
        const r = root.store.change("kept", item, v.does === "keep" ? "add" : "update");
        if (!r.ok) {
            root.told(r.reason === "file-invalid" ? qsTr("Your commands could not be read, so nothing was changed") : qsTr("This command could not be kept"));
            return "";
        }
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
        if (!SessionState.refuses("search"))
            root.store.remove("kept", id);
    }

    function steps(id: string): var {
        const k = root.kept.find(x => x.id === id);
        return k !== undefined ? k.steps.map(s => StepsJs.fromKept(s, root.front)) : [];
    }

    // Why the command cannot run now, "" when it can: all of its list runs, or none of it.
    function obstacle(id: string): string {
        const k = root.kept.find(x => x.id === id);
        if (k === undefined)
            return "";
        const why = Steps.obstacles(root.steps(id));
        const at = why.findIndex(w => w !== "");
        if (at < 0)
            return "";
        const what = root.describe(k.steps[at]);
        return {
            app: qsTr("Can’t run: the app is not installed (%1)"),
            window: qsTr("Can’t run: no such window is open (%1)"),
            computer: qsTr("Can’t run on this computer now (%1)")
        }[why[at]].arg(what);
    }

    readonly property var entries: kept.map(k => ({
        id: k.id,
        title: k.name,
        subtitle: root.titles(k.steps).join(", "),
        keywords: [],
        keywordsEn: [],
        glyph: "pin",
        kind: "kept",
        provider: "kept",
        available: true,
        run: () => Steps.run(root.steps(k.id)),
        actions: [
            {id: "rename", title: qsTr("Rename…"), stays: true, run: () => root.rename(k.id)},
            {id: "delete", title: qsTr("Delete Command"), destructive: true, stays: true, run: () => root.remove(k.id)}
        ]
    }))
}
