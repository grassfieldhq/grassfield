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
