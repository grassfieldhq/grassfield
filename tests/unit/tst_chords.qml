import QtQuick
import QtTest
import Grassfield.Ui

// The table of shortcuts and the person's own chords (ui/Grassfield/Ui/Chords.js; R-6.14.11, ADR-0079 section 6): the three real
// Lua files are read, every description and key name has its words, the person's file is read as config/hypr/grassfield/shortcuts.lua
// reads it (the shared vectors; tests/shell/shortcuts.sh is its half), a taken chord is refused and says by what, a key event
// becomes a chord.
TestCase {
    name: "Chords"

    function read(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        return xhr.responseText;
    }

    property var real: []
    readonly property var en: k => k

    function initTestCase() {
        real = Chords.table(read("config/hypr/grassfield/bindings.lua") + "\n" + read("config/hypr/grassfield/system.lua"), read("config/hypr/grassfield/forwarding.lua"));
    }

    function shortcut(id) {
        return real.find(s => s.id === id);
    }

    function test_table() {
        const lua = [
            '-- comment bind("A", "no", x)',
            'bind("SUPER + Q", "Close window", hl.dsp.window.close())',
            'bind("SUPER + W", "Close window", hl.dsp.window.close())',
            'bind("SUPER + W", "Close window", hl.dsp.window.close())',
            'keep("SUPER + CTRL + Q", "Lock screen", a)',
            'fixed("SUPER + mouse:272", "Move window", b, { mouse = true })',
            'bind("CTRL + code:" .. tostring(space + 9), "Computed " .. space, c)',
            'series("CTRL + code:", 10, 18, "Switch to Space %d", function(n) return c(n) end)',
            'bind("XF86AudioMute", "Mute", d)',
            'bind("SUPER + CTRL + F", "Say \\"hi\\"", e)',
            'local x = 1'
        ].join("\n");
        const list = Chords.table(lua, 'bind("SUPER + C", "Copy", f)\nword_key("ALT + LEFT", "Previous word", "CTRL", "Left")');
        compare(list.map(s => s.id + ":" + s.mode), ["close_window:bind", "lock_screen:keep", "move_window:fixed", "switch_to_space_d:fixed", "mute:bind", "say_hi:bind", "copy:fixed", "previous_word:fixed"]);
        compare(list[0].keys, ["SUPER + Q", "SUPER + W"]);
        compare(list[3].keys.length, 9);
        compare(Chords.texts(list[0], {}, en), ["Super+Q", "Super+W"]);
        compare(Chords.texts(list[2], {}, en), ["Super+Left Mouse Button"]);
        compare(Chords.texts(list[3], {}, en), ["Ctrl+1–9"]);
        compare(Chords.texts(list[4], {}, en), ["Dedicated key"]);
        compare(list[5].description, 'Say "hi"');
        compare(Chords.texts(list[5], {}, k => k === "Super" ? "S" : k), ["S+Ctrl+F"]);
    }

    function test_realFiles() {
        verify(real.length > 80, "found " + real.length);
        const texts = id => Chords.texts(shortcut(id), {}, en);
        compare(texts("search"), ["Super+Space", "Dedicated key"]);
        // The app switcher's keys are part of what it does; the key above Tab is bound by its place (AZERTY) and has a name of its own.
        compare(texts("switch_application"), ["Super+Tab"]);
        compare(shortcut("switch_application").mode, "fixed");
        compare(texts("switch_to_the_previous_application"), ["Super+Shift+Tab"]);
        compare(texts("next_window_of_the_application"), ["Super+Key above Tab"]);
        // The keys forwarded to the application (forwarding.lua) are listed with them, and none is the person's to change.
        for (const [id, keys] of [["previous_word", "Alt+Left"], ["back", "Super+["], ["copy", "Super+C"], ["paste", "Super+V"], ["cut", "Super+X"], ["select_all", "Super+A"],
                                  ["undo", "Super+Z"], ["redo", "Super+Shift+Z"], ["delete_to_the_beginning_of_the_line", "Super+Backspace"]]) {
            compare(texts(id), [keys]);
            compare(shortcut(id).mode, "fixed", id);
        }
        // The capture keys (system.lua) and their keypad twins are one shortcut each.
        compare(texts("screenshot_of_a_selection"), ["Super+Shift+4", "Print Screen"]);
        // The keys that protect the person.
        compare(real.filter(s => s.mode === "keep").map(s => s.id).sort(), ["force_quit_applications", "lock_screen", "stop_the_screen_recording"]);
        // No two shortcuts answer one chord.
        const seen = {};
        for (const s of real) {
            for (const k of s.keys) {
                verify(seen[Chords.canonical(k)] === undefined, k + " of " + s.id + " is also " + seen[Chords.canonical(k)]);
                seen[Chords.canonical(k)] = s.id;
            }
        }
    }

    // Every description and key name of the real files is listed for translation.
    function test_translatable() {
        const names = Object.keys(Chords.NAMES).map(k => Chords.NAMES[k]).concat([Chords.DEDICATED]);
        for (const s of real) {
            verify(Chords.DESCRIPTIONS.indexOf(s.description) >= 0, "not listed in Chords.DESCRIPTIONS: " + s.description);
            for (const k of s.keys) {
                for (const token of k.split(" + ")) {
                    const key = Chords.keyName(token);
                    verify(names.indexOf(key) >= 0 || /^([A-Z0-9]|F[0-9]+)$/.test(key), "key without a translatable name: " + token);
                }
            }
        }
        for (const d of Chords.DESCRIPTIONS)
            verify(real.some(s => s.description === d), "a description no shortcut has: " + d);
        // Internal feature names of the files are shown under their UI names (renamed 2026-10-18), and the lexicon's words
        // (cahier R-4.8.5, lot 6): The Feed, Stop an App, Activity.
        compare(Chords.uiName("Next Space"), "Next Desktop");
        compare(Chords.uiName("Previous Space"), "Previous Desktop");
        compare(Chords.uiName("Notification Center"), "The Feed");
        compare(Chords.uiName("Force Quit Applications"), "Stop an App");
        compare(Chords.uiName("Activity Monitor"), "Activity");
        compare(Chords.uiName("Search"), "Search");
    }

    function test_vectors() {
        const vectors = JSON.parse(read("tests/fixtures/shortcuts-vectors.json"));
        verify(vectors.length > 40);
        for (const v of vectors)
            compare(Chords.readFile(v.text), v.chords, v.name);
        // What is written is what is read.
        const chords = {search: "SUPER + K", lock_screen: "SUPER + L"};
        compare(Chords.readFile(Chords.writeFile(chords)), chords);
        compare(Chords.readFile(Chords.writeFile({})), {});
    }

    function test_resolve() {
        // The same cases as tests/shell/shortcuts.sh: a trade holds, a taken chord leaves the default, a chain falls back whole.
        compare(Chords.resolve(real, {search: "CTRL + UP", overview: "SUPER + SPACE"}), {search: "CTRL + UP", overview: "SUPER + SPACE"});
        compare(Chords.resolve(real, {terminal: "SUPER + SPACE", search: "CTRL + UP"}), {});
        compare(Chords.resolve(real, {search: "SUPER + CTRL + Q", terminal: "SUPER + C", hide_app: "CTRL + code:12", switch_application: "SUPER + K", nothing: "SUPER + J"}), {});
        compare(Chords.resolve(real, {lock_screen: "SUPER + L"}), {lock_screen: "SUPER + L"});
        compare(Chords.keysOf(shortcut("lock_screen"), {lock_screen: "SUPER + L"}), ["SUPER + L", "SUPER + CTRL + Q"]);
        compare(Chords.keysOf(shortcut("apps"), {apps: "F6"}), ["F6", "XF86LaunchA"]);
        compare(Chords.keysOf(shortcut("close_window"), {close_window: "SUPER + SHIFT + W"}), ["SUPER + SHIFT + W"]);
    }

    function test_conflicts() {
        const why = (id, chord, chords, code) => Chords.conflict(real, chords || {}, id, chord, code || 0,
            Chords.foreign('hl.bind("SUPER + G", hl.dsp.exec_cmd("x"))\n-- hl.bind("SUPER + B", y)'),
            Chords.foreign('o.bind("SUPER + K", "Keybindings", { omarchy = "x" })\no.bind("SUPER + M", "Minimize window to the dock", "x")\n  o.bind_toggle("SUPER + ALT + J", "Toggle something", "x")\no.bind("SUPER + " .. key, "Computed", x)'));
        compare(why("overview", "SUPER + J"), null);
        compare(why("overview", "SUPER + SPACE"), {why: "shortcut", description: "Search"});
        compare(why("overview", "SUPER + CTRL + Q"), {why: "shortcut", description: "Lock screen"});
        compare(why("overview", "SUPER + C"), {why: "shortcut", description: "Copy"});
        compare(why("overview", "CTRL + code:12"), {why: "shortcut", description: "Switch to Space %d"});
        compare(why("overview", "SUPER + ALT + code:11"), {why: "shortcut", description: "Bring Plateau %d forward"});
        compare(why("lock_screen", "SUPER + CTRL + Q"), {why: "same"});
        compare(why("overview", "SUPER + G"), {why: "own"});
        compare(why("overview", "SUPER + B"), null);
        compare(why("overview", "SUPER + K"), {why: "omarchy", description: "Keybindings"});
        compare(why("overview", "SUPER + ALT + J"), {why: "omarchy", description: "Toggle something"});
        compare(why("overview", "CTRL + K"), {why: "apps"});
        compare(why("overview", "K"), {why: "modifier"});
        compare(why("overview", "CTRL + ALT + F2"), {why: "console"});
        // A default another shortcut left is free, whatever Omarchy does with it: Grassfield had it.
        compare(why("overview", "SUPER + M"), {why: "shortcut", description: "Minimize window"});
        compare(why("overview", "SUPER + M", {minimize_window: "SUPER + ALT + M"}), null);
        // Another shortcut's own chord, and the shortcut's own.
        compare(why("overview", "SUPER + J", {search: "SUPER + J"}), {why: "shortcut", description: "Search"});
        compare(why("search", "SUPER + J", {search: "SUPER + J"}), null);
        // A key bound by its place is compared by its place: on a Dvorak keyboard the letter U is not where Super+Ctrl+code:30 is.
        compare(why("overview", "SUPER + CTRL + U"), {why: "shortcut", description: "Tile the window to the top-left quarter"});
        compare(why("overview", "SUPER + CTRL + U", {}, 41), null);
        compare(why("overview", "SUPER + CTRL + G", {}, 30), {why: "shortcut", description: "Tile the window to the top-left quarter"});
    }

    function test_changes() {
        compare(Chords.withChord(real, {}, "overview", "SUPER + J"), {overview: "SUPER + J"});
        // The only default is no choice of its own; one of two defaults is.
        compare(Chords.withChord(real, {overview: "SUPER + J"}, "overview", "CTRL + UP"), {});
        compare(Chords.withChord(real, {}, "close_window", "SUPER + W"), {close_window: "SUPER + W"});
        // A line that no longer held and had this chord goes; one of a later version stays.
        compare(Chords.withChord(real, {gone: "SUPER + J", later: "SUPER + ALT + K"}, "overview", "SUPER + J"), {later: "SUPER + ALT + K", overview: "SUPER + J"});
        // A default another shortcut took meanwhile cannot come back before that one leaves it.
        const traded = {minimize_window: "SUPER + ALT + M", notification_center: "SUPER + M"};
        compare(Chords.defaultTakenBy(real, traded, "minimize_window"), "Notification Center");
        compare(Chords.defaultTakenBy(real, traded, "notification_center"), "");
    }

    function test_keyEvents() {
        const M = Qt.MetaModifier, C = Qt.ControlModifier, A = Qt.AltModifier, S = Qt.ShiftModifier;
        const chord = (key, modifiers, code) => Chords.fromKey(key, modifiers, code || 0).chord;
        compare(chord(Qt.Key_M, M | S, 58), "SUPER + SHIFT + M");
        compare(chord(Qt.Key_Backtab, C | S, 23), "CTRL + SHIFT + TAB");
        compare(chord(Qt.Key_F6, 0, 72), "F6");
        compare(chord(Qt.Key_Print, 0, 107), "PRINT");
        compare(chord(Qt.Key_PageUp, M, 112), "SUPER + PRIOR");
        compare(chord(Qt.Key_Return, M | A, 36), "SUPER + ALT + RETURN");
        // A digit by its place: the top row's second key is é on AZERTY.
        compare(chord(Qt.Key_Eacute, M, 11), "SUPER + code:11");
        compare(chord(Qt.Key_7, M), "SUPER + code:16");
        // A letter by what the key types in the session's first layout: with French first, the key of A types q while U.S. is in use.
        const typed = (key, modifiers, code, label) => Chords.fromKey(key, modifiers, code, label).chord;
        compare(typed(Qt.Key_Q, M, 24, "a"), "SUPER + A");
        compare(typed(Qt.Key_Semicolon, M, 47, "m"), "SUPER + M");
        compare(typed(0x424, M, 38, "a"), "SUPER + A", "a Cyrillic layout in use");
        verify(Chords.fromKey(Qt.Key_M, M, 58, ",").unusable);
        verify(Chords.fromKey(Qt.Key_BracketLeft, M, 34, "dead_circumflex").unusable);
        compare(typed(Qt.Key_Eacute, M, 11, "é"), "SUPER + code:11");
        compare(typed(Qt.Key_Return, M, 36, "Return"), "SUPER + RETURN");
        compare(typed(Qt.Key_Space, M, 65, "space"), "SUPER + SPACE");
        // Modifiers alone are not a chord yet; the ones held are told.
        compare(Chords.fromKey(Qt.Key_Meta, 0, 133), {held: ["SUPER"], chord: "", unusable: false});
        compare(Chords.fromKey(Qt.Key_Shift, M | C, 50).held, ["SUPER", "CTRL", "SHIFT"]);
        // Keys a shortcut cannot use: the keypad, punctuation, media keys.
        verify(Chords.fromKey(Qt.Key_7, M | Qt.KeypadModifier, 79).unusable);
        verify(Chords.fromKey(Qt.Key_Semicolon, M, 47).unusable);
        verify(Chords.fromKey(Qt.Key_VolumeUp, 0, 123).unusable);
        // Whatever an event gives, it is a chord the file takes, or it is refused with a reason.
        for (const key of [Qt.Key_A, Qt.Key_1, Qt.Key_Space, Qt.Key_F1, Qt.Key_Escape])
            compare(Chords.refused(chord(key, M)), "");
    }
}
