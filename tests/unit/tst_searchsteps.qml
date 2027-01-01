import QtQuick
import QtTest
import "../../shell/search/Steps.js" as Steps

// Steps.js (ADR-0094 D-10, docs/specs/command-palette.md section 3.9): the closed list of what Search may set.
TestCase {
    name: "SearchSteps"

    function test_valid_data() {
        const ok = (action, value) => ({tag: action + " " + value, step: {action: action, value: value}, valid: true});
        const no = (tag, step) => ({tag: tag, step: step, valid: false});
        return [
            ok("appearance", "dark"), ok("appearance", "light"), ok("appearance", "auto"),
            ok("volume", 0), ok("volume", 40), ok("volume", 100),
            ok("mute", "on"), ok("mute", "off"),
            ok("media", "play"), ok("media", "pause"), ok("media", "next"), ok("media", "previous"),
            ok("calm", "on"), ok("calm", "off"), ok("calm", "hour"), ok("calm", "tomorrow"),
            ok("nightlight", "on"), ok("nightlight", "off"),
            ok("open", "org.test.Paper"), ok("settings", "wallpaper"),
            ok("folder", "downloads"), ok("folder", "trash"), ok("memo", "milk, bread"), ok("capture", "window"), ok("capture", "draw"),
            no("another folder", {action: "folder", value: "/etc"}),
            no("a memo of nothing", {action: "memo", value: "  "}),
            no("a memo of two lines", {action: "memo", value: "a\nb"}),
            no("a book", {action: "memo", value: "x".repeat(301)}),
            no("a memo that is no text", {action: "memo", value: 4}),
            no("a capture that is sent", {action: "capture", value: "send"}),
            {tag: "place a window", step: {action: "place", value: "left", window: "55d0c0ffee"}, valid: true},
            {tag: "place an app's window", step: {action: "place", value: "top-right", app: "org.test.Paper"}, valid: true},
            {tag: "arrange", step: {action: "arrange", value: "left-right", window: "a1"}, valid: true},
            {tag: "minimize", step: {action: "minimize", value: "on", app: "org.test.Paper"}, valid: true},
            no("place nothing", {action: "place", value: "left"}),
            no("place two things", {action: "place", value: "left", window: "a1", app: "x"}),
            no("place anywhere", {action: "place", value: "over there", window: "a1"}),
            no("an address with more in it", {action: "place", value: "left", window: "a1\") os.execute(\""}),
            no("an address with 0x", {action: "place", value: "left", window: "0xa1"}),
            no("a window for the volume", {action: "volume", value: 40, window: "a1"}),
            no("open nothing", {action: "open", value: ""}),
            no("open a control character", {action: "open", value: "a\nb"}),
            no("open a list", {action: "open", value: ["sh", "-c"]}),
            no("a page Settings does not have", {action: "settings", value: "passwords"}),
            no("another action", {action: "shutdown", value: "on"}),
            no("an inherited name", {action: "constructor", value: "on"}),
            no("another value", {action: "appearance", value: "blue"}),
            no("a toggle", {action: "mute", value: "toggle"}),
            no("too loud", {action: "volume", value: 101}),
            no("below 0", {action: "volume", value: -1}),
            no("half a per cent", {action: "volume", value: 40.5}),
            no("a number as text", {action: "volume", value: "40"}),
            no("not a number", {action: "volume", value: NaN}),
            no("no value", {action: "mute"}),
            no("a field too many", {action: "mute", value: "on", then: "rm"}),
            no("a list", ["mute", "on"]),
            no("nothing", null),
            no("a text", "mute on"),
            no("no action", {value: "on"})
        ];
    }

    function test_valid(data) {
        compare(Steps.valid(data.step), data.valid);
    }

    // The words of a memo are for once: a list that writes one is not kept. What opens can be.
    function test_keepable() {
        const memo = {action: "memo", value: "milk"}, folder = {action: "folder", value: "downloads"};
        verify(Steps.keepable([folder, {action: "mute", value: "on"}]));
        verify(!Steps.keepable([folder, memo]));
        verify(!Steps.keepable([]));
        verify(!Steps.keepable(Array.from({length: Steps.MAX_STEPS + 1}, () => folder)));
        verify(Steps.validKept(folder) && !Steps.validKept(memo));
    }

    function test_holds() {
        const holds = (action, value, state) => Steps.holds({action: action, value: value}, state);
        verify(holds("appearance", "auto", "auto") && !holds("appearance", "dark", "auto"), "automatic is not dark, even at night");
        verify(holds("volume", 40, 40) && !holds("volume", 40, 41));
        verify(holds("mute", "on", true) && holds("mute", "off", false) && !holds("mute", "on", false));
        verify(holds("nightlight", "off", false) && !holds("nightlight", "off", true));
        verify(holds("media", "play", true) && holds("media", "pause", false) && !holds("media", "play", false));
        verify(!holds("media", "next", true) && !holds("media", "previous", false), "another track is always another one");
        verify(holds("calm", "on", {on: true, until: 0}) && holds("calm", "off", {on: false, until: 0}));
        verify(!holds("calm", "on", {on: true, until: 5}), "on until five o'clock is not on");
        verify(!holds("calm", "hour", {on: true, until: 5}));
        verify(holds("minimize", "on", true) && !holds("minimize", "on", false));
        verify(!holds("place", "left", "left") && !holds("open", "a", "a"), "placed and opened again");
    }

    function rec(action, value, before, address, after) {
        return {step: {action: action, value: value}, address: address ?? "", before: before, after: after ?? null, done: true};
    }

    function test_leavesUndo() {
        verify(Steps.leavesUndo(rec("volume", 40, 10)));
        verify(!Steps.leavesUndo(rec("volume", 40, 40)), "it was there already");
        verify(!Steps.leavesUndo(rec("open", "x", undefined)) && !Steps.leavesUndo(rec("settings", "sound", undefined)));
        verify(!Steps.leavesUndo(rec("media", "next", true)) && Steps.leavesUndo(rec("media", "pause", true)));
        verify(!Steps.leavesUndo(rec("place", "left", null, "a")), "its place was not known");
        verify(Steps.leavesUndo(rec("place", "left", {}, "a")));
        verify(Steps.changedNothing(rec("volume", 40, 40)) && !Steps.changedNothing(rec("volume", 40, 10)));
        verify(!Steps.changedNothing(rec("open", "x", undefined)) && !Steps.changedNothing(rec("media", "next", true)) && !Steps.changedNothing(rec("place", "left", null, "a")), "it is not known");
        verify(Steps.leavesUndo(rec("minimize", "on", false, "a")) && !Steps.leavesUndo(rec("minimize", "on", true, "a")));
    }

    function back(records) {
        return Steps.statesBack(records).map(b => b.record.step.action + (b.record.address === "" ? "" : " " + b.record.address) + " " + JSON.stringify(b.before));
    }

    function test_statesBack() {
        compare(back([rec("appearance", "dark", "auto"), rec("volume", 40, 80), rec("mute", "on", false)]), ["mute false", "volume 80", 'appearance "auto"'], "last first");
        compare(back([rec("volume", 40, 80), rec("mute", "on", false), rec("volume", 10, 40)]), ["volume 80", "mute false"], "set twice: what was there ahead of the first");
        compare(back([rec("minimize", "on", false, "a"), rec("minimize", "on", false, "b"), rec("place", "left", {}, "c"), rec("open", "x", undefined)]), ["minimize b false", "minimize a false"]);
        compare(back([]), []);
        // A level that gave a muted output its sound back: silent again, even when the level itself was there already.
        const woke = (value, before) => Object.assign(rec("volume", value, before), {woke: true});
        compare(back([woke(40, 80)]), ["volume 80", "mute true"]);
        verify(Steps.leavesUndo(woke(40, 40)));
        compare(back([woke(40, 40)]), ["volume 40", "mute true"]);
        compare(back([woke(40, 80), rec("mute", "on", false), rec("volume", 20, 40)]), ["volume 80", "mute true"], "silent ahead of the first");
    }

    function test_kept() {
        verify(Steps.kept(rec("volume", 40, 80), 40) && !Steps.kept(rec("volume", 40, 80), 41), "the person moved the volume since");
        const hour = rec("calm", "hour", {on: false, until: 0}, "", {on: true, until: 500});
        verify(Steps.kept(hour, {on: true, until: 500}));
        verify(!Steps.kept(hour, {on: true, until: 900}), "for longer since");
        verify(!Steps.kept(hour, {on: false, until: 0}), "it ended");
        verify(Steps.kept(rec("calm", "off", {on: true, until: 0}), {on: false, until: 0}));
    }

    function test_valueOf() {
        compare([Steps.valueOf("mute", true), Steps.valueOf("nightlight", false), Steps.valueOf("media", true), Steps.valueOf("volume", 12), Steps.valueOf("appearance", "auto")],
            ["on", "off", "play", 12, "auto"]);
    }

    function at(place) {
        return {place: place, layout: "", zone: -1, group: 0};
    }

    function zone(layout, index, group) {
        return {place: "", layout: layout, zone: index, group: group};
    }

    function places(records, now) {
        return Steps.placesBack(records, now).map(w => w.address + " " + (w.to === null ? "free" : w.to.place || w.to.layout + " " + w.to.zone));
    }

    function test_placesBack() {
        compare(places([rec("place", "left", {}, "a")], {a: at("left")}), ["a free"]);
        compare(places([rec("place", "left", {a: at("right")}, "a")], {a: at("left")}), ["a right"]);
        compare(places([rec("place", "left", {a: zone("thirds", 2, 1)}, "a")], {a: at("left")}), ["a thirds 2"]);
        compare(places([rec("place", "left", {a: at("left")}, "a")], {a: at("left")}), [], "it was there already");
        compare(places([rec("place", "left", {}, "a")], {a: at("top")}), [], "the person moved it since");
        compare(places([rec("place", "left", {}, "a")], {}), [], "moved by hand since");
        compare(places([rec("place", "previous", {a: at("fill")}, "a")], {}), ["a fill"]);
        compare(places([rec("place", "left", {}, "a"), rec("place", "right", {a: at("left")}, "a")], {a: at("right")}), ["a free"], "placed twice: ahead of the first");
        compare(places([rec("place", "left", {}, "a"), rec("place", "right", {a: at("left")}, "b")], {a: at("left"), b: at("right")}), ["b free", "a free"], "last first");
    }

    function test_placesBackAfterAnArrangement() {
        const before = {b: at("top"), z: at("fill")};
        const now = {a: zone("left-right", 0, 7), b: zone("left-right", 1, 7), z: at("fill"), y: zone("left-right", 0, 3)};
        compare(places([rec("arrange", "left-right", before, "a")], now), ["b top", "a free"], "the group it made, no other window");
        compare(places([rec("arrange", "left-right", before, "a")], {a: at("fill"), b: zone("left-right", 1, 7)}), [], "the person placed it elsewhere since");
        compare(places([rec("arrange", "left-right", before, "a")], {a: zone("left-right", 0, 0), b: zone("left-right", 1, 0)}), ["a free"], "without a group, that window alone");
        compare(places([rec("place", "left", {}, "a"), rec("arrange", "left-right", {a: at("left"), b: at("top")}, "a")], now), ["b top", "a free"]);
    }

    readonly property var apps: [
        {id: "org.grassfield.Files", name: "Files", genericName: "File Manager", comment: "", keywords: ["folder"]},
        {id: "org.gnome.Nautilus", name: "Files (GNOME)", genericName: "", comment: "", keywords: ["folder"]},
        {id: "firefox", name: "Firefox", genericName: "Web Browser", comment: "Browse the web", keywords: ["internet"]},
        {id: "chromium", name: "Chromium", genericName: "Web Browser", comment: "", keywords: []},
        {id: "term", name: "Terminal", genericName: "", comment: "", keywords: []},
        {id: "img", name: "Image de Synthèse", genericName: "", comment: "", keywords: []}
    ]

    function test_findApp_data() {
        const is = (word, id, least) => ({tag: word, word: word, least: least ?? 40, id: id, several: []});
        const no = (word, several, least) => ({tag: word + " no", word: word, least: least ?? 40, id: "", several: several ?? []});
        return [
            is("Files", "org.grassfield.Files"), is("firefox", "firefox"), is("fire", "firefox"), is("gnome", "org.gnome.Nautilus"), is("file manager", "org.grassfield.Files"),
            is("internet", "firefox"), no("web browser", ["Chromium", "Firefox"]), no("browse", [], 40), no("frfx"), no("", []), no("nothing here"),
            no("web browser", [], 65), no("internet", [], 65), is("synthese", "img", 65)
        ];
    }

    function test_findApp(data) {
        const found = Steps.findApp(data.word, apps, data.least);
        compare(found.app ? found.app.id : "", data.id);
        compare((found.several ?? []).slice().sort(), data.several);
    }

    readonly property var en: ({places: {left: "Left", right: "Right", "top-left": "Top Left", fill: "Fill", center: "Center"}, minimize: ["minimize"],
            fillers: ["put", "move", "place", "the", "window", "to", "on", "at", "in"]})
    readonly property var fr: ({places: {left: "Gauche", right: "Droite", "top-left": "En haut à gauche", fill: "Remplir", center: "Centrer"}, minimize: ["réduire", "réduis"],
            fillers: ["mets", "mettre", "la", "le", "fenêtre", "de", "à", "au"]})

    function test_windowAsked_data() {
        const is = (query, action, value, id, words) => ({tag: query, query: query, want: action + " " + value + " " + id, words: words ?? en});
        const no = (query, words) => ({tag: query + " no", query: query, want: "", words: words ?? en});
        return [
            is("files left", "place", "left", "org.grassfield.Files"), is("left files", "place", "left", "org.grassfield.Files"),
            is("put Files on the left", "place", "left", "org.grassfield.Files"), is("move the terminal window to the right", "place", "right", "term"),
            is("firefox top left", "place", "top-left", "firefox"), is("fill fire", "place", "fill", "firefox"), is("minimize firefox", "minimize", "on", "firefox"),
            is("fichiers à gauche", "place", "left", "f", fr), is("mets la fenêtre de fichiers en haut à gauche", "place", "top-left", "f", fr),
            is("réduis firefox", "minimize", "on", "firefox", fr), is("image de synthèse à droite", "place", "right", "img", fr),
            no("left"), no("files"), no("put on the left"), no("files left now"), no("notes left"), no("frfx left"), no("web browser left"), no("left files right"), no(""),
            no("files leftover")
        ];
    }

    function test_windowAsked(data) {
        const open = apps.concat([{id: "f", name: "Fichiers", genericName: "", comment: "", keywords: []}]);
        const ask = Steps.windowAsked(data.query, data.words, open);
        compare(ask === null ? "" : ask.action + " " + ask.value + " " + ask.app.id, data.want);
    }

    function test_volumeAsked_data() {
        const en = [["volume", "sound"], ["set", "the", "to", "at"]];
        const fr = [["volume", "son"], ["mettre", "mets", "régler", "règle", "le", "à"]];
        const q = (query, level, words) => ({tag: query, query: query, level: level, words: words ?? en});
        return [
            q("volume 40", 40), q("Volume 40%", 40), q("40% volume", 40), q("set the volume to 40 %", 40), q("sound at 0", 0), q("volume 100", 100),
            q("volume 101", -1), q("volume 1000", -1), q("volume", -1), q("40", -1), q("set to 40", -1), q("", -1),
            q("volume 2 notes", -1), q("volume 4 5", -1), q("volume 4.5", -1), q("volume 4,5", -1), q("volume +10", -1), q("volume -10", -1), q("volume - 10", -1),
            q("volumes 40", -1),
            q("volume à 40 %", 40, fr), q("mets le son à 25", 25, fr), q("règle le volume à 40\u00a0%", 40, fr), q("Regler le volume a 40", 40, fr), q("tome 2 volume 3", -1, fr)
        ];
    }

    function test_volumeAsked(data) {
        compare(Steps.volumeAsked(data.query, data.words[0], data.words[1]), data.level);
    }
}
