import QtQuick
import QtTest
import "../../shell/search/Actions.js" as Actions
import "../../shell/search/CommandsFile.js" as CommandsFile
import "../../shell/search/Kept.js" as Kept
import "../../shell/search/Steps.js" as Steps

// The commands a person keeps (ADR-0094 D-13; docs/specs/keep.md): their names, their list in commands.json, and what of it can run.
TestCase {
    name: "SearchKept"

    readonly property var there: [{id: "kept.a", name: "Work mode"}, {id: "kept.b", name: "Évening"}]

    function file(steps: var, more: var): var {
        return CommandsFile.validate({v: 1, kept: [Object.assign({id: "kept.a", name: "Work mode", steps: steps}, more ?? {})]});
    }

    function test_names() {
        compare(Kept.cleanName("  Work \t mode\n"), "Work mode");
        compare(Kept.cleanName("a\u202eb\u200bc"), "a b c");
        compare(Kept.cleanName("x".repeat(200)).length, 80);
        compare(Kept.cleanName(" \u200b "), "");
        verify(CommandsFile.validate({v: 1, kept: [{id: "kept.a", name: Kept.cleanName("é\u0007 “x” 🎬"), steps: [{action: "mute", value: "on"}]}]}).ok);
    }

    function test_verdict() {
        const fresh = {id: ""};
        compare(Kept.verdict(" ", fresh, there), {does: "none"});
        compare(Kept.verdict("Night", fresh, there), {does: "keep", name: "Night"});
        compare(Kept.verdict("work MODE ", fresh, there), {does: "replace", name: "work MODE", id: "kept.a"});
        compare(Kept.verdict("évening", fresh, there), {does: "replace", name: "évening", id: "kept.b"});
        const old = {id: "kept.a"};
        compare(Kept.verdict("Work Mode", old, there), {does: "rename", name: "Work Mode", id: "kept.a"}, "its own name, written otherwise");
        compare(Kept.verdict("évening", old, there), {does: "taken", name: "évening"});
    }

    function test_suggestion() {
        compare(Kept.suggestion("work mode: dark, Files left", ["Dark Appearance"]), "work mode");
        compare(Kept.suggestion("", ["Dark Appearance", "Volume at 40 %"]), "Dark Appearance, Volume at 40 %");
        compare(Kept.suggestion(": dark", ["Mute"]), "Mute");
    }

    function test_keptSteps() {
        const app = {action: "place", value: "left", app: "org.x.Files"};
        const front = {action: "place", value: "left", window: "a1b2"};
        compare(Steps.toKept(app), app);
        compare(Steps.toKept(front), {action: "place", value: "left", front: true}, "an address means nothing tomorrow");
        compare(Steps.fromKept({action: "place", value: "left", front: true}, "c3"), {action: "place", value: "left", window: "c3"});
        compare(Steps.fromKept({action: "place", value: "left", front: true}, ""), null);
        compare(Steps.fromKept(app, ""), app);
        for (const s of [{action: "volume", value: 40}, {action: "open", value: "org.x.Files"}, {action: "settings", value: "sound"}, app, {action: "minimize", value: "on", front: true}])
            verify(Steps.validKept(s), JSON.stringify(s));
        for (const s of [front, null, [], "dark", {action: "run", value: "rm"}, {action: "volume", value: 101}, {action: "volume", value: "40"}, {action: "volume", value: 40, front: true},
            {action: "place", value: "left"}, {action: "place", value: "left", front: "yes"}, {action: "place", value: "left", front: true, app: "org.x.Files"},
            {action: "place", value: "left", front: true, more: 1}, {action: "place", value: "left", app: "a\nb"}, {action: "settings", value: "sudo"}])
            verify(!Steps.validKept(s), JSON.stringify(s));
    }

    function test_file() {
        const list = [{action: "appearance", value: "dark"}, {action: "place", value: "left", app: "org.x.Files"}];
        const r = file(list);
        verify(r.ok);
        compare(r.data.kept[0], {id: "kept.a", name: "Work mode", steps: list});
        compare(CommandsFile.parseText(CommandsFile.serialize(r.data).text).data.kept, r.data.kept);
        compare(file([]).reason, "steps");
        verify(file(Array(8).fill(list[0])).ok);
        compare(file(Array(9).fill(list[0])).reason, "steps", "more than a person can read");
        compare(file("dark").reason, "steps");
        const bad = file([list[0], {action: "run", value: "rm"}]);
        compare([bad.path, bad.reason], ["kept[0].steps[1]", "step"]);
        compare(file(list, {shell: "rm"}).reason, "shape");
        compare(file(list, {id: "sys.lock"}).reason, "id");
        compare(file(list, {name: "a\nb"}).reason, "name");
        compare(CommandsFile.validate({v: 1, kept: [{id: "kept.a", name: "x", steps: list}, {id: "kept.a", name: "y", steps: list}]}).reason, "duplicate");
    }

    // The Settings app cannot write one; a file the person imports can hold some, which wait like the others for the person to run them.
    function test_ways() {
        const item = {id: "kept.a", name: "Work mode", steps: [{action: "mute", value: "on"}]};
        compare(CommandsFile.parseRequest(JSON.stringify({list: "kept", item: item})).reason, "list");
        compare(CommandsFile.withoutItem(CommandsFile.validate({v: 1, kept: [item]}).data, "kept.a").ok, false);
        const m = CommandsFile.mergeImport(CommandsFile.empty(), CommandsFile.validate({v: 1, kept: [item]}).data);
        compare([m.added, m.data.kept], [1, [item]]);
    }

    function test_actions() {
        const item = {kind: "command", actions: [{id: "rename", title: "Rename…", stays: true, run: () => {}}, {id: "delete", title: "Delete", destructive: true, stays: true, run: () => {}}]};
        const list = Actions.forItem(item, {run: "Run"});
        compare(list.map(a => a.separator ? "-" : a.id), ["run", "x:rename", "-", "x:delete"]);
        verify(list[1].stays && list[3].stays && list[0].stays === undefined);
    }
}
