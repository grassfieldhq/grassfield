import QtQuick
import QtTest
import "../../shell/search/Say.js" as Say
import "../../shell/search/Steps.js" as Steps

// Say.js (ADR-0094 D-10, docs/specs/say.md): what a local model is asked and how its answer is read.
TestCase {
    name: "SearchSay"

    readonly property var fixture: load("sentences")

    function load(name) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../fixtures/say/" + name + ".json"), false);
        xhr.send();
        return JSON.parse(xhr.responseText);
    }

    function ctx(extra) {
        return Object.assign({apps: fixture.apps.en, front: "a1", volume: 50, louder: 10}, extra ?? {});
    }

    function answer(actions, possible) {
        return JSON.stringify({possible: possible ?? true, actions: actions});
    }

    // The request holds the sentence and the closed list; nothing of this computer.
    function test_body() {
        const b = JSON.parse(Say.body("some-model", "dark mode"));
        compare(Object.keys(b).sort(), ["format", "model", "options", "prompt", "stream", "system", "think"]);
        compare([b.model, b.prompt, b.stream, b.think, b.options.temperature], ["some-model", "dark mode", false, false, 0]);
        compare(b.system, Say.INSTRUCTIONS);
        compare(b.format, Say.schema());
        compare(Say.body("some-model", "dark mode"), Say.body("some-model", "dark mode"), "always the same");
    }

    // Every name and value of the instructions and of the schema is one Steps.js takes, and none is missing.
    function test_theListIsTheClosedList() {
        const known = Object.keys(Say.VALUES).concat(["open"]).sort();
        compare(known, Object.keys(Steps.ACTIONS).sort());
        for (const action of Object.keys(Say.VALUES)) {
            verify(Say.INSTRUCTIONS.indexOf("\n- " + action) >= 0, action);
            for (const value of Say.VALUES[action]) {
                verify(Say.INSTRUCTIONS.indexOf(value) >= 0, action + " " + value);
                const step = Object.assign({action: action, value: ["calm", "nightlight"].indexOf(action) >= 0 ? Say.MEANS[value] ?? value : value}, Say.WINDOWS.indexOf(action) >= 0 ? {window: "a1"} : {});
                compare(Steps.valid(step), action !== "volume", action + " " + value);
            }
        }
        for (const never of ["shutdown", "restart", "lock", "trash", "wifi on", "delete", "send", "run"])
            verify(!new RegExp("\n- " + never).test(Say.INSTRUCTIONS), never);
        compare(Say.schema().properties.actions.items.anyOf.map(o => o.properties.action.const).sort(), known);
    }

    function test_asked_data() {
        return [
            {tag: "a request", query: "dark mode", asked: "dark mode"},
            {tag: "its spaces", query: "  dark   mode ", asked: "dark   mode"},
            {tag: "one word", query: "dark", asked: ""},
            {tag: "one word and a space", query: "dark ", asked: ""},
            {tag: "a question", query: "is it dark now?", asked: ""},
            {tag: "a question in French", query: "fait-il sombre\u00a0? ", asked: ""},
            {tag: "too long", query: "dark " + "x".repeat(300), asked: ""}
        ];
    }

    function test_asked(data) {
        compare(Say.asked(data.query), data.asked);
    }

    // Only the names of the models that were measured, as Ollama writes them.
    function test_passed() {
        verify(Say.passed("qwen3.5:4b"));
        for (const other of ["", "qwen3.5", "qwen3.5:2b", "me/qwen3.5:4b", "llama3.2:3b"])
            verify(!Say.passed(other), other);
        verify(Say.PASSED.every(m => Say.passed(m)));
    }

    function test_sentence() {
        compare(Say.sentence("  dark\n mode\u0000 "), "dark  mode");
        compare(Say.sentence("a"), "");
        compare(Say.sentence("dark\u202e mode\u200b"), "dark mode", "what does not show is not sent");
        compare(Say.sentence("x".repeat(301)), "");
        compare(Say.sentence("x".repeat(300)).length, 300);
    }

    function test_read_data() {
        const dark = {action: "appearance", value: "dark"};
        const ok = (tag, actions) => ({tag: tag, text: answer(actions), want: "actions"});
        const bad = (tag, text) => ({tag: tag, text: text, want: "bad"});
        return [
            ok("one", [dark]), ok("a level", [{action: "volume", value: 0}]), ok("louder", [{action: "volume", value: "up"}]),
            ok("open", [{action: "open", value: "Files"}]), ok("a window", [{action: "place", value: "left", app: ""}]), ok("eight", Array(8).fill(dark)),
            {tag: "the model says no", text: answer([], false), want: "no"},
            {tag: "no, with actions", text: answer([dark], false), want: "no"},
            {tag: "nothing to do", text: answer([]), want: "no"},
            bad("nine", answer(Array(9).fill(dark))),
            bad("an unknown action after a good one", answer([dark, {action: "shutdown", value: "now"}])),
            bad("an unknown value", answer([{action: "appearance", value: "blue"}])),
            bad("a field too many", answer([{action: "mute", value: "on", app: "x"}])),
            bad("a window without its app", answer([{action: "place", value: "left"}])),
            bad("an app that is no text", answer([{action: "place", value: "left", app: 3}])),
            bad("too loud", answer([{action: "volume", value: 140}])),
            bad("a level as text", answer([{action: "volume", value: "40"}])),
            bad("an empty app", answer([{action: "open", value: " "}])),
            bad("a very long app", answer([{action: "open", value: "x".repeat(101)}])),
            bad("an inherited name", answer([{action: "constructor", value: "on"}])),
            bad("a list in the list", answer([[dark]])), bad("null", answer([null])),
            bad("words around it", "Sure! " + answer([dark])), bad("cut", answer([dark]).slice(0, -3)), bad("empty", ""),
            bad("another form", '{"actions":[]}'), bad("more than the form", '{"possible":true,"actions":[],"command":"rm"}'), bad("a list", "[]"), bad("possible as text", '{"possible":"yes","actions":[]}')
        ];
    }

    function test_read(data) {
        const r = Say.read(data.text);
        compare(Object.keys(r), [data.want]);
    }

    // "start" and "stop" are the model's words for "on" and "off"; an app of that name keeps its name.
    function test_theModelsWords() {
        const said = actions => Say.read(answer(actions)).actions;
        compare(said([{action: "calm", value: "stop"}, {action: "nightlight", value: "start"}]), [{action: "calm", value: "off"}, {action: "nightlight", value: "on"}]);
        compare(said([{action: "calm", value: "hour"}, {action: "open", value: "start"}]), [{action: "calm", value: "hour"}, {action: "open", value: "start"}]);
        compare(Object.keys(Say.read(answer([{action: "calm", value: "off"}]))), ["bad"], "one word for one thing");
        compare(Object.keys(Say.read(answer([{action: "mute", value: "stop"}]))), ["bad"]);
    }

    function test_steps() {
        const s = (actions, c) => Say.steps(actions, ctx(c)).map(r => r.step ?? r);
        compare(s([{action: "volume", value: "up"}]), [{action: "volume", value: 60}]);
        compare(s([{action: "volume", value: "down"}], {volume: 4}), [{action: "volume", value: 0}]);
        compare(s([{action: "volume", value: "up"}, {action: "volume", value: "up"}], {volume: 85}), [{action: "volume", value: 95}, {action: "volume", value: 100}]);
        compare(s([{action: "open", value: "firefox"}, {action: "place", value: "left", app: "Files"}]), [{action: "open", value: "firefox"}, {action: "place", value: "left", app: "files"}]);
        compare(s([{action: "minimize", value: "on", app: ""}]), [{action: "minimize", value: "on", window: "a1"}]);
        compare(s([{action: "minimize", value: "on", app: ""}], {front: ""}), [{word: "", several: []}], "no window in front");
        compare(s([{action: "open", value: "Photoshop"}]), [{word: "Photoshop", several: []}]);
        // A word that names a page of Settings and no app opens the page.
        const pages = [{id: "displays", title: "Écrans"}];
        compare(s([{action: "open", value: "Displays"}, {action: "open", value: "écrans"}], {pages: pages}), [{action: "settings", value: "displays"}, {action: "settings", value: "displays"}]);
        compare(s([{action: "place", value: "left", app: "displays"}], {pages: pages}), [{word: "displays", several: []}], "a page is no window");
        const two = [{id: "a", name: "Notes One", genericName: "", comment: "", keywords: []}, {id: "b", name: "Notes Two", genericName: "", comment: "", keywords: []}];
        compare(s([{action: "open", value: "notes"}], {apps: two}), [{word: "notes", several: ["Notes One", "Notes Two"]}]);
        for (const r of s([{action: "settings", value: "sound"}, {action: "arrange", value: "quarters", app: ""}, {action: "calm", value: "hour"}]))
            verify(Steps.valid(r), JSON.stringify(r));
    }

    // The sentences: 50 of each language, each expected step a real one, and one in ten or more to be refused.
    function test_theSentences() {
        const f = fixture;
        compare([f.sentences.length, f.pass], [100, 95]);
        compare(f.sentences.filter(s => s.lang === "fr").length, 50);
        compare(new Set(f.sentences.map(s => s.say)).size, 100, "no sentence twice");
        verify(f.sentences.filter(s => s.steps.length === 0).length >= 10);
        const fresh = load("fresh");
        compare([fresh.sentences.length, fresh.sentences.filter(s => s.lang === "fr").length], [40, 20]);
        checkSentences(f);
        checkSentences(fresh);
    }

    function checkSentences(f) {
        for (const s of f.sentences) {
            compare(Say.sentence(s.say), s.say);
            for (const text of s.steps) {
                const [action, value, app] = text.split(" ");
                const step = {action: action, value: action === "volume" ? ({up: 60, down: 40}[value] ?? Number(value)) : value};
                if (app !== undefined)
                    Object.assign(step, app === "-" ? {window: "a1"} : {app: app});
                verify(Steps.valid(step), s.say + ": " + text);
                const id = action === "open" ? value : app;
                verify(id === undefined || id === "-" || f.apps[s.lang].some(a => a.id === id), s.say + ": " + id);
            }
        }
        // No sentence is one of the examples the model is given.
        for (const s of f.sentences)
            verify(Say.INSTRUCTIONS.toLowerCase().indexOf("\n" + s.say.toLowerCase() + " ->") < 0, s.say);
    }
}
