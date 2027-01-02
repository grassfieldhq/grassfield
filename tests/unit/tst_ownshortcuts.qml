import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml

// The person's own keyboard shortcuts (ADR-0097, second audit A2a-30): the rules (OwnShortcuts.js) and the two
// sheets of Settings > Keyboard. tests/shell/own_shortcuts.sh has the same rules in Lua.
TestCase {
    id: testCase
    name: "OwnShortcuts"
    width: 720
    height: 640
    visible: true
    when: windowShown

    // The compositor's answer (`hyprctl binds -j`) for [keys as the bindings write them, description].
    function reply(binds) {
        return JSON.stringify(binds.map(b => {
            const s = OwnShortcuts.split(b[0]);
            const code = /^code:/.test(s.key) ? Number(s.key.slice(5)) : 0;
            return {locked: false, mouse: false, release: b[2] === true, repeat: false, longPress: false, non_consuming: false, has_description: b[1] !== "", modmask: s.held.reduce((n, m) => n | OwnShortcuts.MASKS[m], 0),
                submap: "", key: code > 0 ? "" : s.key, keycode: code, catch_all: false, description: b[1], dispatcher: "__lua", arg: "1"};
        }));
    }

    readonly property var session: [["SUPER + W", "Close window"], ["ALT + F4", "Close window"], ["SUPER + TAB", "Switch application"], ["SUPER + TAB", "Switch application", true], ["ALT + TAB", "Next window"],
        ["SUPER + mouse:272", "Move window"], ["SUPER + ALT + LEFT", "Previous Space"], ["SUPER + CTRL + code:12", "Go to Desktop 1 to 9"], ["SUPER + ALT + code:11", "Bring plateau 1 to 4 forward"],
        ["SUPER + CTRL + code:45", "Tile the window to the bottom-right quarter"], ["SUPER + CTRL + code:46", "Show the tiling options of the window"], ["SUPER + RETURN", "Terminal"],
        ["SUPER + SPACE", "Search"], ["XF86Search", "Search"], ["SUPER + CTRL + Q", "Lock screen"], ["SUPER + F3", "Show Desktop"], ["XF86Explorer", "Files"], ["SUPER + SHIFT + code:13", "Screenshot of a selection"],
        ["ALT + LEFT", "Previous word"], ["SUPER + C", "Copy"], ["SUPER + S", "Save"], ["SUPER + J", ""], ["SUPER + SHIFT + E", ""], ["SUPER + CTRL + V", "Clipboard history"]]
    readonly property var all: OwnShortcuts.entries(reply(session), [], null)

    function entry(description, list) {
        return (list ?? all).find(e => e.description === description);
    }

    function find(item, test) {
        if (!item)
            return null;
        if (test(item))
            return item;
        for (const c of item.children || []) {
            const hit = find(c, test);
            if (hit)
                return hit;
        }
        return null;
    }

    // An object that lives as long as the test case (a page reads it until it is gone).
    function made(component: Component, properties: var): var {
        return component.createObject(testCase, properties);
    }

    function test_whatCanBeChanged() {
        for (const name of ["Search", "Terminal", "Lock screen", "Show Desktop", "Files", "Previous Space", "Close window"])
            verify(OwnShortcuts.editable(entry(name)), name);
        for (const name of ["Copy", "Save", "Previous word", "Switch application", "Next window", "Move window"])
            verify(!OwnShortcuts.editable(entry(name)), name);
        // Every key a person may choose: with Super, two held keys, or a function key.
        for (const raw of ["SUPER + K", "SUPER + code:14", "CTRL + ALT + K", "ALT + SHIFT + K", "F5", "SHIFT + F5", "SUPER + SPACE"])
            verify(OwnShortcuts.valid(raw), raw);
        for (const raw of ["K", "SHIFT + K", "CTRL + C", "ALT + K", "CTRL + ALT + F2", "SUPER + CTRL + ALT + F2", "SUPER", "", "SUPER + K + L", "SUPER + XF86Mail", "SUPER + mouse:272", "SUPER + K\" }"])
            verify(!OwnShortcuts.valid(raw), raw);
        compare(OwnShortcuts.canonical("SHIFT + SUPER + code:30"), OwnShortcuts.canonical("SUPER + SHIFT + U"));
        compare(OwnShortcuts.canonical("SUPER + code:10"), OwnShortcuts.canonical("SUPER + 1"));
    }

    function test_changeAndPutBack() {
        const center = entry("Show Desktop");
        let changes = OwnShortcuts.change(all, [], center, "SUPER + CTRL + F9");
        compare(changes, [{description: "Show Desktop", was: "SUPER + F3", now: "SUPER + CTRL + F9"}]);
        // The quarter's "SUPER + CTRL + code:45" is K: taken, however it is written.
        compare(OwnShortcuts.holder(all, [], center, "SUPER + CTRL + K").kind, "taken");
        const text = OwnShortcuts.serialize(changes);
        compare(OwnShortcuts.parse(text), changes);
        let now = OwnShortcuts.withChanges(all, changes);
        compare(entry("Show Desktop", now).keys, "Super + Ctrl + F9");
        verify(entry("Show Desktop", now).changed);
        changes = OwnShortcuts.change(all, changes, center, "");
        now = OwnShortcuts.withChanges(all, changes);
        compare(entry("Show Desktop", now).keys, "", "switched off");
        compare(OwnShortcuts.change(all, changes, center, center.raw), [], "put back is no change");
        // The sheet's rows: an action without keys keeps its place in Settings and leaves the shell's list.
        const rows = OwnShortcuts.rows(now, "show desktop", t => t, k => k);
        compare(rows.length, 1);
        compare(rows[0].keys, []);
        compare(rows[0].entry.raw, "SUPER + F3");
    }

    // The way out of what is on the screen is never lost (R-6.14.11): Lock, Stop an App and the end of a recording keep their keys, and the
    // person's are added to them. tests/shell/own_shortcuts.sh has the same in the session.
    function test_threeActionsKeepTheirKeys() {
        const lock = entry("Lock screen");
        const files = entry("Files");
        verify(OwnShortcuts.keeps(lock));
        const changes = OwnShortcuts.change(all, [], lock, "SUPER + CTRL + F9");
        compare(changes, [{description: "Lock screen", was: "SUPER + CTRL + Q", now: "SUPER + CTRL + F9"}]);
        const now = OwnShortcuts.withChanges(all, changes);
        compare(OwnShortcuts.rows(now, "lock screen", t => t, k => k)[0].keys, ["Super+Ctrl+Q", "Super+Ctrl+F9"]);
        // Neither switched off nor given away, whichever list is read and whether or not the action is in it.
        compare(OwnShortcuts.change(all, changes, lock, ""), []);
        compare(OwnShortcuts.change(all, changes, lock, lock.raw), []);
        compare(OwnShortcuts.change(all, [], files, "SUPER + CTRL + Q"), []);
        for (const [raw, action] of [["SUPER + CTRL + Q", "Lock screen"], ["SUPER + ALT + ESCAPE", "Force Quit Applications"], ["CTRL + ALT + DELETE", "Force Quit Applications"], ["SUPER + CTRL + ESCAPE", "Stop the screen recording"]]) {
            compare(OwnShortcuts.holder([], changes, files, raw).kind, "fixed", raw);
            compare(OwnShortcuts.holder([], changes, files, raw).description, action);
        }
        compare(OwnShortcuts.parse("  { \"Files\", \"XF86Explorer\", \"SUPER + CTRL + Q\" },"), []);
        compare(entry("Lock screen", OwnShortcuts.withChanges(all, [{description: "Lock screen", was: "SUPER + CTRL + Q", now: ""}])).now, "SUPER + CTRL + Q");
        // The added key can be given to another action: Lock has its own left.
        compare(OwnShortcuts.change(all, changes, files, "SUPER + CTRL + F9"), [{description: "Files", was: "XF86Explorer", now: "SUPER + CTRL + F9"}]);
        // Q on none of the keys (an Esperanto keyboard): its place there.
        compare(OwnShortcuts.keeper("SUPER + CTRL + code:24", {"24": ["\u015d", "\u015c"], "25": ["w", "W"]}), "Lock screen");
        compare(OwnShortcuts.keeper("SUPER + CTRL + code:24", {"24": ["a", "A"], "38": ["q", "Q"]}), "");
        compare(OwnShortcuts.keeper("SUPER + CTRL + code:38", {"24": ["a", "A"], "38": ["q", "Q"]}), "Lock screen");
        compare(OwnShortcuts.menuKeys(changes, "Lock screen", "SUPER + CTRL + Q"), null, "a menu shows the keys that stay");
    }

    function test_conflicts() {
        const files = entry("Files");
        compare(OwnShortcuts.holder(all, [], files, "SUPER + SPACE").description, "Search");
        // The action that had the keys has none, and gets them back when the other gives them up.
        let changes = OwnShortcuts.change(all, [], files, "SUPER + SPACE");
        compare(entry("Search", OwnShortcuts.withChanges(all, changes)).keys, "");
        compare(entry("Files", OwnShortcuts.withChanges(all, changes)).keys, "Super + Space");
        compare(changes.length, 2);
        compare(OwnShortcuts.change(all, changes, files, files.raw), [], "Search has its own keys again");
        const desktop = entry("Show Desktop");
        changes = OwnShortcuts.change(all, [], desktop, "SUPER + SPACE");
        compare(OwnShortcuts.change(all, changes, desktop, ""), [{description: "Show Desktop", was: desktop.raw, now: ""}], "switched off, it gives them up too");
        // The same once the file was written and read, and when the keys went on to a third one, which leaves the second without any, as it was told.
        const again = OwnShortcuts.parse(OwnShortcuts.serialize(changes));
        compare(OwnShortcuts.change(all, again, desktop, "SUPER + ALT + E"), [{description: "Show Desktop", was: desktop.raw, now: "SUPER + ALT + E"}]);
        const terminal = entry("Terminal");
        const third = OwnShortcuts.change(all, again, terminal, "SUPER + SPACE");
        compare(["Search", "Show Desktop", "Terminal"].map(n => entry(n, OwnShortcuts.withChanges(all, third)).keys), ["", "", "Super + Space"]);
        compare(["Search", "Show Desktop", "Terminal"].map(n => entry(n, OwnShortcuts.withChanges(all, OwnShortcuts.change(all, third, terminal, terminal.raw))).keys), ["Super + Space", "", "Super + Return"]);
        // One that the person had switched off stays off, whoever has its keys and gives them back.
        const off = OwnShortcuts.change(all, [], entry("Search"), "");
        const given = OwnShortcuts.change(all, off, files, "SUPER + SPACE");
        compare(given.length, 2);
        compare(OwnShortcuts.change(all, given, files, files.raw), off);
        // Keys that stay: an application's command, the switcher, a Desktop by its number.
        for (const [raw, kind] of [["SUPER + C", "fixed"], ["SUPER + TAB", "fixed"], ["SUPER + CTRL + code:12", "fixed"], ["SUPER + ALT + code:11", "fixed"], ["SUPER + SHIFT + code:13", "taken"], ["SUPER + CTRL + Q", "fixed"], ["SUPER + J", "app"], ["SUPER + SHIFT + E", "app"], ["SUPER + F5", ""], ["CTRL + ALT + F", ""]])
            compare(OwnShortcuts.holder(all, [], files, raw).kind, kind, raw);
        compare(OwnShortcuts.change(all, [], files, "SUPER + C"), [], "refused");
        // A media key stays beside the added one; without it there is no change left.
        changes = OwnShortcuts.change(all, [], files, "SUPER + ALT + E");
        compare(changes, [{description: "Files", was: files.raw, now: "SUPER + ALT + E"}]);
        compare(OwnShortcuts.change(all, changes, files, ""), []);
        // What was given to one is free again for nobody else by surprise: the keys it had are free.
        const search = entry("Search");
        changes = OwnShortcuts.change(all, [], search, "SUPER + ALT + K");
        compare(OwnShortcuts.holder(all, changes, files, "SUPER + SPACE").kind, "");
        compare(OwnShortcuts.holder(all, changes, files, "SUPER + ALT + K").description, "Search");
    }

    function test_theFileIsNotTrusted() {
        compare(OwnShortcuts.parse("return {\n  { \"Files\", \"A\", \"K\" },\n  { \"Files\", \"A\", \"SUPER + K\" },\n  { \"Mail\", \"B\", \"SUPER + K\" },\n os.execute()\n}"), [{description: "Files", was: "A", now: "SUPER + K"}]);
        compare(OwnShortcuts.parse(undefined), []);
        // A line of another version changes nothing.
        compare(OwnShortcuts.withChanges(all, [{description: "Search", was: "SUPER + F9", now: "SUPER + SPACE"}]).filter(e => e.changed || (e.now === "" && !/XF86/.test(e.raw))), []);
    }

    // A command of Search (its id and its name): no keys of Grassfield's, the person's are the whole of its line.
    function test_aCommandOfSearch() {
        const trash = OwnShortcuts.commandAction("sys.trash.empty", "Empty Trash");
        compare(trash, "search:sys.trash.empty Empty Trash");
        compare(Bindings.commandOf(trash), "sys.trash.empty");
        compare(Bindings.uiName(trash), "Empty Trash");
        for (const not of ["Search", "search:", "search:sys.lock", "search:Sys Lock", "search:sys.lock a\"b", "search:a;b c", "search:" + "a".repeat(65) + " b"])
            compare(Bindings.commandOf(not), "", not);
        // Whatever a person calls a command, its line is one that is read back.
        for (const [name, shown] of [["Say \"hi\"\\\n{ }", "Say hi { }"], ["\"", "kept.a"], ["é😀".repeat(80), null], ["x".repeat(300), "x".repeat(140)]]) {
            const change = {description: OwnShortcuts.commandAction("kept.a", name), was: "", now: "SUPER + F5"};
            compare(OwnShortcuts.parse(OwnShortcuts.serialize([change])), [change], name);
            if (shown !== null)
                compare(Bindings.uiName(change.description), shown);
        }

        const list = OwnShortcuts.withCommand(all, trash);
        compare(list.length, all.length + 1);
        compare(OwnShortcuts.withCommand(list, "search:sys.trash.empty Vider la corbeille"), list, "the same command by another name");
        const command = entry(trash, list);
        verify(OwnShortcuts.editable(command));
        // Its keys: taken from the action that had them, which gets its own back, and the command is left with none.
        let changes = OwnShortcuts.change(list, [], command, "SUPER + SPACE");
        compare(changes, [{description: trash, was: "", now: "SUPER + SPACE"}, {description: "Search", was: "SUPER + SPACE", now: ""}]);
        compare(entry(trash, OwnShortcuts.withChanges(list, changes)).keys, "Super + Space");
        compare(OwnShortcuts.commandKeys(changes, "sys.trash.empty"), "Super + Space");
        compare(OwnShortcuts.commandKeys(changes, "sys.trash"), "");
        compare(OwnShortcuts.commandChange(changes, ""), null);
        changes = OwnShortcuts.change(list, changes, entry("Search", list), "SUPER + SPACE");
        compare(changes, [], "no line for a command without keys");
        compare(OwnShortcuts.change(list, [], command, "SUPER + CTRL + Q"), [], "Lock keeps its keys");
        // Its keys again: off, there is no line.
        changes = OwnShortcuts.change(list, [], command, "SUPER + F5");
        compare(OwnShortcuts.holder(list, changes, entry("Files", list), "SUPER + F5").description, trash);
        compare(OwnShortcuts.change(list, changes, command, ""), []);
        // A new name keeps the keys; a command that is gone gives them up.
        const file = "-- mine\n" + OwnShortcuts.serialize([{description: "Files", was: "XF86Explorer", now: "SUPER + ALT + E"}].concat(changes)) + "not a line\n";
        compare(OwnShortcuts.renamed(file, {"sys.trash.empty": "Vider"}), file.replace("Empty Trash", "Vider"));
        compare(OwnShortcuts.renamed(file, {"sys.trash.empty": ""}), file.replace(/.*Empty Trash.*\n/, ""));
        compare(OwnShortcuts.renamed(file, {"sys.lock": "", "sys.trash": "x"}), file);
        // A second line of a command is passed over: it does not take the place of the first.
        const twice = file + "  { \"" + trash + "\", \"\", \"SUPER + F6\" },\n";
        compare(OwnShortcuts.parse(OwnShortcuts.renamed(twice, {"sys.trash.empty": ""})).length, 1);
        // Changed from a list that is older than its new name: the name of the line stays.
        const later = [{description: "search:sys.trash.empty Vider", was: "", now: "SUPER + F5"}];
        compare(OwnShortcuts.change(list, later, command, "SUPER + F6"), [{description: "search:sys.trash.empty Vider", was: "", now: "SUPER + F6"}]);
        // The compositor still has the old name and the old keys: the line alone says what they are.
        const late = OwnShortcuts.entries(testCase.reply(testCase.session.concat([["SUPER + F5", trash]])), later, null);
        compare(late.filter(e => e.description.startsWith("search:")), [{description: "search:sys.trash.empty Vider", raw: "", own: true}]);
        compare(OwnShortcuts.change(late, later, late[late.length - 1], ""), []);

        // In both lists under its own name, in a group of its own, and never translated.
        const bound = testCase.reply(testCase.session.concat([["SUPER + F5", trash]]));
        const again = OwnShortcuts.entries(bound, changes, null);
        compare(entry(trash, again).raw, "", "what the compositor answers is the person's, not Grassfield's");
        const french = t => t === "Empty Trash" ? "no" : t === "Search Commands" ? "Commandes" : t;
        const row = {group: "Commandes", title: "Empty Trash", keys: ["Super+F5"]};
        const shown = OwnShortcuts.rows(OwnShortcuts.withChanges(again, changes), "trash", french, k => k);
        compare(shown.map(r => ({group: r.group, title: r.title, keys: r.keys})), [row]);
        compare(Bindings.rows(Bindings.fromBinds(bound, null), "trash", french, k => k), [row]);
    }

    // The line of a command is read only as Settings writes it (tests/shell/own_shortcuts.sh has the same lines).
    function test_theLineOfACommandIsNotTrusted() {
        const line = (action, was, now) => "  { \"" + action + "\", \"" + was + "\", \"" + now + "\" },\n";
        const good = line("search:sys.trash.empty Empty Trash", "", "SUPER + CTRL + E");
        const read = OwnShortcuts.parse(good + line("search:sys.trash.empty Again", "", "SUPER + F8") + line("search:sys.lock Lock Screen", "", "SUPER + CTRL + Q") + line("search:sys.sleep Sleep", "", "")
            + line("search:sys.sleep Sleep", "SUPER + F9", "SUPER + F10") + line("search:sys.sleep", "", "SUPER + F11") + line("search:sys;rm -rf Sleep", "", "SUPER + F11") + line("search:sys.sleep Sleep", "", "K"));
        compare(read, OwnShortcuts.parse(good));
        compare(read.length, 1);
        // Its length is counted in bytes, and only the spaces the session knows may be around it.
        compare(OwnShortcuts.parse(line("search:sys.sleep " + "\u4e2d".repeat(100), "", "SUPER + F8")), []);
        compare(OwnShortcuts.parse(line("search:sys.sleep " + "\u4e2d".repeat(70), "", "SUPER + F8")).length, 1);
        compare(OwnShortcuts.parse("\u00a0" + good), []);
        compare(OwnShortcuts.parse(good.replace("\n", " \r\n")).length, 1);
        // What is not seen, and what turns the text around, is no part of a name.
        compare(OwnShortcuts.commandAction("sys.sleep", "Sleep\u2028now\u202e \u0085\ufeffx"), "search:sys.sleep Sleep now x");
    }

    // What the compositor answers once the changes are in force gives the same shortcuts and the same changes.
    function test_theAnswerWithTheChanges() {
        const changes = [{description: "Show Desktop", was: "SUPER + F3", now: "SUPER + J"}, {description: "Terminal", was: "SUPER + RETURN", now: ""}, {description: "Files", was: "XF86Explorer", now: "SUPER + ALT + E"},
            {description: "Tile the window to the bottom-right quarter", was: "SUPER + CTRL + code:45", now: "SUPER + CTRL + code:14"}];
        const then = session.filter(b => b[1] !== "Terminal" && b[1] !== "Show Desktop" && b[0] !== "SUPER + J" && b[0] !== "SUPER + CTRL + code:45")
            .concat([["SUPER + J", "Show Desktop"], ["SUPER + ALT + E", "Files"], ["SUPER + CTRL + code:14", "Tile the window to the bottom-right quarter"]]);
        const read = OwnShortcuts.entries(reply(then), changes, null);
        const key = e => e.description + "|" + e.raw;
        compare(read.map(key).sort(), all.map(key).sort());
        const now = OwnShortcuts.withChanges(read, changes, null);
        compare(entry("Show Desktop", now).keys, "Super + J");
        compare(entry("Tile the window to the bottom-right quarter", now).keys, "Super + Ctrl + 5");
        compare(entry("Terminal", now).keys, "");
        compare(OwnShortcuts.entries("", [], null), []);
        compare(OwnShortcuts.entries("not json", [], null), []);
    }

    // The list to change (Settings) and the one to look up (the shell) show the same keys for every action, on the session's real binds
    // (tests/shell/key_layouts.py keeps the file), and every action of the session but the held keys and the runs of digits can change.
    function test_theTwoListsAgree_data() {
        return [{tag: "us"}, {tag: "fr"}];
    }

    function test_theTwoListsAgree(row) {
        const read = path => {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
            xhr.send();
            return xhr.responseText;
        };
        const binds = JSON.stringify(JSON.parse(read("tests/unit/data/binds.json"))[row.tag]);
        const signs = Bindings.signs(read("config/hypr/grassfield/keysigns.lua"), [row.tag])[row.tag];
        const list = OwnShortcuts.withChanges(OwnShortcuts.entries(binds, [], signs), [], signs);
        const own = OwnShortcuts.rows(list, "", t => t, k => k);
        const shell = Bindings.rows(Bindings.fromBinds(binds, signs), "", t => t, k => k);
        const shown = rows => rows.filter(r => r.keys.length > 0).map(r => r.group + "|" + r.title + "|" + r.keys.join(" "));
        compare(shown(own), shown(shell));
        verify(shown(own).length > 80);
        const fixed = own.filter(r => r.entry === null && ["In the App", "Text"].indexOf(r.group) < 0).map(r => r.title);
        compare(fixed.sort(), ["Switch app", "Switch to the previous app", "Next window", "Previous window", "Move window", "Resize window", "Go to Desktop 1 to 9",
            "Move the window to Desktop 1 to 9", "Bring plateau 1 to 4 forward"].sort());
        // An action on a sign, and one that is on another key there, are changed by the keys they have.
        const sheet = list.find(e => e.description === "Keyboard shortcuts");
        compare(sheet.raw, row.tag === "fr" ? "SUPER + SHIFT + code:60" : "SUPER + slash");
        compare(OwnShortcuts.change(list, [], sheet, "SUPER + CTRL + F9", signs), [{description: "Keyboard shortcuts", was: sheet.raw, now: "SUPER + CTRL + F9"}]);
    }

    function test_whatAMenuWrites() {
        const menu = (changes, action) => OwnShortcuts.menuKeys(changes, action, "SUPER + slash");
        compare(menu([], "Keyboard shortcuts"), null, "its own");
        compare(menu([{description: "Keyboard shortcuts", was: "SUPER + SHIFT + code:60", now: "SUPER + CTRL + F9"}], "Keyboard shortcuts"), "Super + Ctrl + F9", "changed on a French keyboard");
        compare(menu([{description: "Keyboard shortcuts", was: "SUPER + slash", now: ""}], "Keyboard shortcuts"), "", "switched off");
        compare(OwnShortcuts.menuKeys([{description: "Files", was: "XF86Explorer", now: "SUPER + F3"}], "Show Desktop", "SUPER + F3"), "", "given to another");
        compare(OwnShortcuts.menuKeys([{description: "Files", was: "XF86Explorer", now: "SUPER + ALT + E"}], "Files", "SUPER + E"), null, "a key added to a media key");
    }

    // With the signs of the keyboard two names of one key are the same key: on a French one the sixth digit key is "-".
    function test_theSignsOfTheKeyboard() {
        const signs = {"24": ["a", "A"], "15": ["-", "6"], "14": ["(", "5"], "44": ["j", "J"]};
        compare(OwnShortcuts.canonical("SUPER + ALT + minus", signs), OwnShortcuts.canonical("SUPER + ALT + code:15", signs));
        compare(OwnShortcuts.canonical("SUPER + J", signs), OwnShortcuts.canonical("SUPER + code:44", signs));
        compare(OwnShortcuts.words("SUPER + code:15", signs), "Super + 6");
        const list = OwnShortcuts.entries(reply([["SUPER + ALT + minus", "Zoom out"], ["SUPER + SPACE", "Search"]]), [], signs);
        compare(OwnShortcuts.holder(list, [], entry("Search", list), "SUPER + ALT + code:15", signs).description, "Zoom out");
        compare(OwnShortcuts.holder(list, [], entry("Search", list), "SUPER + ALT + code:14", signs).kind, "");
    }

    function test_pressedKeys() {
        compare(OwnShortcuts.pressedKey(Qt.Key_K, 45), "K");
        compare(OwnShortcuts.pressedKey(Qt.Key_Eacute, 11), "code:11", "2 on a French keyboard");
        compare(OwnShortcuts.pressedKey(Qt.Key_5, 0), "code:14");
        compare(OwnShortcuts.pressedKey(Qt.Key_F12, 96), "F12");
        compare(OwnShortcuts.pressedKey(Qt.Key_Left, 113), "LEFT");
        compare(OwnShortcuts.pressedKey(Qt.Key_Super_L, 133), "");
        compare(OwnShortcuts.pressedKey(Qt.Key_Print, 107), "PRINT");
        compare(OwnShortcuts.pressedKey(Qt.Key_Escape, 9), "ESCAPE");
        // The letter Hyprland finds there, whichever layout is in use: the US one after a French one, a Cyrillic one.
        const signs = {"24": ["a", "A"], "14": ["(", "5"]};
        compare(OwnShortcuts.pressedKey(Qt.Key_Q, 24, signs), "A");
        compare(OwnShortcuts.pressedKey(0x0439, 24, signs), "A");
        compare(OwnShortcuts.pressedKey(Qt.Key_ParenLeft, 14, signs), "code:14");
        compare(OwnShortcuts.heldKeys(Qt.MetaModifier | Qt.ShiftModifier), ["SUPER", "SHIFT"]);
        for (const [key, name] of [[Qt.Key_Meta, "SUPER"], [Qt.Key_Super_L, "SUPER"], [Qt.Key_Super_R, "SUPER"], [Qt.Key_Control, "CTRL"], [Qt.Key_Alt, "ALT"], [Qt.Key_Shift, "SHIFT"], [Qt.Key_AltGr, ""], [Qt.Key_CapsLock, ""]]) {
            verify(OwnShortcuts.isModifier(key));
            compare(OwnShortcuts.modifierOf(key), name);
        }
        verify(!OwnShortcuts.isModifier(Qt.Key_K));
        for (const key in OwnShortcuts.PRESSED)
            verify(Bindings.NAMES[OwnShortcuts.PRESSED[key]] !== undefined, OwnShortcuts.PRESSED[key]);
    }

    Component {
        id: backendComponent
        QtObject {
            property bool unreadable: false
            property string configFile: "/cfg/grassfield.json"
            property var files: ({})
            property string failure: ""
            // Whether the compositor leaves the session's shortcuts aside when asked, and what was asked.
            property bool agrees: false
            property var held: []
            function holdShortcuts(on: bool): bool {
                held = held.concat([on]);
                return on && agrees;
            }
            function readText(path: string): var {
                const there = files[path] !== undefined;
                return {exists: there, ok: there && !unreadable, text: there && !unreadable ? files[path] : ""};
            }
            function writeText(path: string, text: string): string {
                if (failure === "")
                    files[path] = text;
                return failure;
            }
        }
    }

    Component {
        id: hostComponent
        Item {
            id: host
            property alias list: list
            property alias change: changeSheet
            property var backend
            width: 720
            height: 640

            SettingsQml.KeyboardShortcutsSheet {
                id: list
                backend: host.backend
                onChangeRequested: (shortcuts, changes, signs, entry, title) => changeSheet.openFor(shortcuts, changes, signs, entry, title)
            }
            SettingsQml.ShortcutChangeSheet {
                id: changeSheet
                backend: host.backend
                // As Main.qml does for every sheet.
                onShownChanged: if (changeSheet.shown)
                    changeSheet.focusBack = changeSheet.Window.activeFocusItem
                onChosen: raw => {
                    const failure = list.change(changeSheet.entry, raw);
                    if (failure !== "")
                        changeSheet.errorText = failure;
                }
            }
        }
    }

    // The sheet opens in its search field, and says how to have the list from anywhere by the keys that do it now.
    function test_theListSaysItsOwnKeys() {
        const backend = testCase.made(backendComponent, {});
        const list = createTemporaryObject(hostComponent, testCase, {backend: backend}).list;
        const signs = {"60": [":", "/"], "24": ["a", "A"]};
        list.openWith(testCase.reply([["SUPER + SHIFT + code:60", "Keyboard shortcuts"], ["SUPER + F1", "Keyboard shortcuts"], ["SUPER + SPACE", "Search"]]), signs, "");
        compare(list.message, "Super+Shift+: shows this list from anywhere.");
        compare(list.panelWidth, Tokens.panelShortcutsWidth, "as wide as the shell's (VQ-079)");
        keyClick(Qt.Key_S);
        compare(find(list, i => i instanceof ShortcutList).query, "s", "what is typed searches");
        compare(list.change(entry("Keyboard shortcuts", list.effective), "SUPER + CTRL + F9"), "");
        compare(list.message, "Super+Ctrl+F9 shows this list from anywhere.");
        list.openWith(testCase.reply([["SUPER + SPACE", "Search"]]), signs, "");
        compare(list.message, "Super+Ctrl+F9 shows this list from anywhere.", "the change is in the file");
        list.openWith("", signs, "");
        compare(list.message, "The list of shortcuts could not be read.");
    }

    // From beginning to end: Change…, the held keys ticked, the last one typed, the conflict said, kept, then all put back.
    function test_sheets() {
        const backend = testCase.made(backendComponent, {});
        const host = createTemporaryObject(hostComponent, testCase, {backend: backend});
        host.list.openWith(testCase.reply(testCase.session), null, "");
        compare(host.list.extraButtons, []);
        const listItem = find(host.list, i => i instanceof ShortcutList);
        listItem.changeRequested(entry("Show Desktop", host.list.effective), "Show Desktop");
        const sheet = host.change;
        verify(sheet.shown);
        compare(sheet.title, "Show Desktop");
        compare(sheet.held, ["SUPER"], "the keys it has now");
        verify(!sheet.confirmEnabled);
        const box = find(sheet, i => i.objectName === "shortcutKey");
        tryVerify(() => box.activeFocus);
        keyClick(Qt.Key_L);
        compare(sheet.raw, "SUPER + L");
        compare(sheet.holder.kind, "app");
        mouseClick(find(sheet, i => i.objectName === "holdSUPER"));
        compare(sheet.held, []);
        verify(!sheet.confirmEnabled);
        verify(sheet.note.indexOf("Hold Super") === 0, sheet.note);
        sheet.hold("SUPER", true);
        sheet.hold("CTRL", true);
        compare(sheet.raw, "SUPER + CTRL + L");
        compare(sheet.holder.kind, "taken");
        verify(sheet.note.indexOf("Show the tiling options of the window") > 0 && sheet.note.indexOf("no shortcut") > 0, sheet.note);
        verify(sheet.confirmEnabled);
        // Not saved: said, and the sheet stays.
        backend.failure = "disk full";
        keyClick(Qt.Key_Return);
        verify(sheet.shown);
        verify(sheet.errorText.indexOf("disk full") > 0, sheet.errorText);
        backend.failure = "";
        keyClick(Qt.Key_Return);
        verify(!sheet.shown);
        compare(OwnShortcuts.parse(backend.files["/cfg/shortcuts.lua"]).length, 2);
        compare(entry("Show Desktop", host.list.effective).keys, "Super + Ctrl + L");
        compare(entry("Show the tiling options of the window", host.list.effective).keys, "");
        // Turn Off, Put Back.
        listItem.changeRequested(entry("Show Desktop", host.list.effective), "Show Desktop");
        compare(sheet.extraButtons.map(b => b.id), ["off", "back"]);
        sheet.extra("back");
        verify(!sheet.shown);
        verify(!entry("Show Desktop", host.list.effective).changed);
        listItem.changeRequested(entry("Search", host.list.effective), "Search");
        compare(sheet.extraButtons.map(b => b.id), ["off"]);
        sheet.extra("off");
        compare(entry("Search", host.list.effective).keys, "");
        // The list opened again, with the changes in what the compositor answers: the same; Put All Back empties the file.
        host.list.close();
        host.list.openWith(testCase.reply(testCase.session), null, "");
        compare(entry("Search", host.list.effective).keys, "");
        compare(host.list.extraButtons.map(b => b.id), ["back"]);
        const before = OwnShortcuts.parse(backend.files["/cfg/shortcuts.lua"]);
        verify(before.length > 0);
        host.list.extra("back");
        compare(OwnShortcuts.parse(backend.files["/cfg/shortcuts.lua"]), []);
        compare(entry("Search", host.list.effective).keys, "Super + Space");
        // One press is not the end of them: the same button brings them back, until something else is changed.
        compare(host.list.extraButtons.map(b => b.id), ["undo"]);
        host.list.extra("undo");
        compare(OwnShortcuts.parse(backend.files["/cfg/shortcuts.lua"]), before);
        compare(entry("Search", host.list.effective).keys, "");
        compare(host.list.extraButtons.map(b => b.id), ["back"]);
        host.list.extra("back");
        compare(host.list.change(entry("Files", host.list.effective), "SUPER + ALT + E"), "");
        compare(host.list.extraButtons.map(b => b.id), ["back"]);
        host.list.extra("back");
        host.list.close();
        host.list.openWith(testCase.reply(testCase.session), null, "");
        compare(host.list.extraButtons, [], "nothing to bring back once it was closed");
    }

    // Search asks for the keys of one of its commands: the list shows it and the box is open; there is nothing of Grassfield's to put back.
    function test_theSheetsForACommand() {
        const backend = testCase.made(backendComponent, {});
        const host = createTemporaryObject(hostComponent, testCase, {backend: backend});
        const action = "search:kept.a Work mode";
        host.list.openWith(testCase.reply(testCase.session), null, action);
        const listItem = find(host.list, i => i instanceof ShortcutList);
        const sheet = host.change;
        verify(host.list.shown && sheet.shown);
        compare(sheet.title, "Work mode");
        compare(sheet.extraButtons, []);
        verify(sheet.message.endsWith("a command you kept."), sheet.message);
        compare(listItem.query, "Work mode");
        compare(listItem.rows.map(r => r.title), ["Work mode"]);
        tryVerify(() => find(sheet, i => i.objectName === "shortcutKey").activeFocus);
        // It may have opened over what the person was typing: no key is ticked, and a letter alone is no shortcut.
        keyClick(Qt.Key_W);
        keyClick(Qt.Key_Return);
        verify(sheet.shown);
        compare(sheet.held, []);
        sheet.hold("SUPER", true);
        sheet.hold("CTRL", true);
        keyClick(Qt.Key_W);
        compare(sheet.raw, "SUPER + CTRL + W");
        verify(sheet.confirmEnabled);
        keyClick(Qt.Key_Return);
        verify(!sheet.shown);
        compare(OwnShortcuts.parse(backend.files["/cfg/shortcuts.lua"]), [{description: action, was: "", now: "SUPER + CTRL + W"}]);
        compare(listItem.rows[0].keys, ["Super+Ctrl+W"]);
        // Asked again, by its new name: the same command, which can have none again.
        host.list.close();
        host.list.openWith(testCase.reply(testCase.session.concat([["SUPER + CTRL + W", action]])), null, "search:kept.a Work");
        compare(sheet.title, "Work mode");
        compare(sheet.extraButtons.map(b => b.id), ["off"]);
        // Another action takes a command's keys: said by its name.
        sheet.close();
        listItem.changeRequested(entry("Files", host.list.effective), "Files");
        sheet.held = ["SUPER", "CTRL"];
        sheet.key = "W";
        verify(sheet.note.indexOf("“Work mode”") > 0, sheet.note);
        sheet.close();
        listItem.changeRequested(entry(action, host.list.effective), "Work mode");
        sheet.extra("off");
        compare(OwnShortcuts.parse(backend.files["/cfg/shortcuts.lua"]), []);
        // The shell renamed a command and wrote another while the list was open: neither is lost.
        const written = [{description: "search:kept.a Focus", was: "", now: "SUPER + F5"}, {description: "search:kept.b Other", was: "", now: "SUPER + F6"}];
        backend.files["/cfg/shortcuts.lua"] = OwnShortcuts.serialize(written);
        listItem.changeRequested(entry("Files", host.list.effective), "Files");
        sheet.held = ["SUPER", "CTRL"];
        sheet.key = "W";
        compare(sheet.choose(sheet.raw), "");
        sheet.close();
        compare(OwnShortcuts.parse(backend.files["/cfg/shortcuts.lua"]).slice(0, 2), written);
        compare(OwnShortcuts.parse(backend.files["/cfg/shortcuts.lua"]).length, 3);
        // A file that cannot be read is left alone.
        const before = backend.files["/cfg/shortcuts.lua"];
        backend.unreadable = true;
        listItem.changeRequested(entry("Files", host.list.effective), "Files");
        verify(sheet.choose("SUPER + F8").indexOf("could not be read") > 0);
        compare(backend.files["/cfg/shortcuts.lua"], before);
        backend.unreadable = false;
        sheet.close();
        backend.files["/cfg/shortcuts.lua"] = OwnShortcuts.serialize([]);
        // The name another program asks with is cleaned.
        host.list.close();
        host.list.openWith(testCase.reply(testCase.session), null, "search:sys.shutdown Calculator\u2028\u202ePress Return");
        compare(sheet.title, "Calculator Press Return");
        verify(sheet.message.indexOf("“sys.shutdown”") > 0, sheet.message);
        sheet.close();
        // The list alone shows everything.
        host.list.close();
        host.list.openWith(testCase.reply(testCase.session), null, "");
        compare(listItem.query, "");
        verify(!sheet.shown);
    }

    // The keys pressed together (R-6.14.11, R-6.14.12, Q-76): while the box records, the session's shortcuts wait, keys already taken are
    // refused by name, and it lets go with the keyboard, after ten seconds and with the sheet.
    function test_theBoxRecordsTheKeys() {
        const backend = testCase.made(backendComponent, {agrees: true});
        const host = createTemporaryObject(hostComponent, testCase, {backend: backend});
        host.list.openWith(testCase.reply(testCase.session), null, "");
        const sheet = host.change;
        host.list.changeRequested(host.list.shortcuts, [], null, entry("Show Desktop"), "Show Desktop");
        const box = find(sheet, i => i.objectName === "shortcutKey");
        tryVerify(() => box.activeFocus);
        verify(sheet.recording);
        compare(backend.held[backend.held.length - 1], true);
        compare(box.Accessible.description, "Press the keys");
        verify(sheet.message.indexOf("Press the keys together") === 0);
        // Super down: said, and nothing chosen yet; let go, nothing is left of it.
        keyPress(Qt.Key_Meta);
        compare(sheet.pressing, ["SUPER"]);
        keyRelease(Qt.Key_Meta);
        compare(sheet.pressing, []);
        compare(sheet.key, "");
        keyClick(Qt.Key_L, Qt.MetaModifier | Qt.ControlModifier | Qt.AltModifier);
        compare(sheet.raw, "SUPER + CTRL + ALT + L");
        compare(sheet.held, ["SUPER", "CTRL", "ALT"], "the ticks follow the keys");
        // Lock keeps its keys and says so; so does the switcher; the sheet stays, with nothing to confirm.
        keyClick(Qt.Key_Q, Qt.MetaModifier | Qt.ControlModifier);
        verify(sheet.note.indexOf("Lock screen") > 0, sheet.note);
        verify(!sheet.confirmEnabled);
        keyClick(Qt.Key_Tab, Qt.MetaModifier);
        compare(sheet.raw, "SUPER + TAB");
        compare(sheet.holder.kind, "fixed");
        keyClick(Qt.Key_VolumeUp);
        compare(sheet.note, "A shortcut can’t use this key.");
        verify(!sheet.confirmEnabled);
        verify(sheet.recording);
        // Return and Escape alone are the sheet's; with Super they are keys as others.
        keyClick(Qt.Key_Return, Qt.MetaModifier);
        verify(sheet.shown);
        compare(sheet.holder.description, "Terminal");
        // The keyboard elsewhere: the session has its shortcuts back at once; back in the box, it records again.
        keyClick(Qt.Key_Tab);
        verify(!box.activeFocus);
        verify(!sheet.recording);
        compare(backend.held[backend.held.length - 1], false);
        box.forceActiveFocus();
        verify(sheet.recording);
        keyClick(Qt.Key_F9, Qt.MetaModifier);
        keyClick(Qt.Key_Return);
        verify(!sheet.shown);
        verify(!sheet.recording);
        compare(backend.held[backend.held.length - 1], false);
        compare(OwnShortcuts.parse(backend.files["/cfg/shortcuts.lua"]), [{description: "Show Desktop", was: "SUPER + F3", now: "SUPER + F9"}]);
        verify(Tokens.settingsChordRecordMs <= 10000);
    }

    // Ten seconds at most, whatever is pressed (Q-76): a key does not begin them again, a click on the box does.
    function test_theRecordingEnds() {
        const backend = testCase.made(backendComponent, {agrees: true});
        const host = createTemporaryObject(hostComponent, testCase, {backend: backend});
        host.list.openWith(testCase.reply(testCase.session), null, "");
        const sheet = host.change;
        compare(sheet.recordMs, Tokens.settingsChordRecordMs);
        sheet.recordMs = 2000;
        host.list.changeRequested(host.list.shortcuts, [], null, entry("Show Desktop"), "Show Desktop");
        const box = find(sheet, i => i.objectName === "shortcutKey");
        tryVerify(() => sheet.recording);
        wait(1000);
        keyClick(Qt.Key_L, Qt.MetaModifier | Qt.ControlModifier);
        verify(sheet.recording);
        tryVerify(() => !sheet.recording, 1500);
        compare(backend.held[backend.held.length - 1], false);
        compare(box.Accessible.description.indexOf("Super"), 0, "what was chosen stays");
        verify(box.activeFocus);
        mouseClick(box);
        verify(sheet.recording);
        compare(backend.held[backend.held.length - 1], true);
    }

    // The three actions that keep their keys: no Turn Off, one more shortcut, Put Back takes it away.
    function test_aKeptActionInTheSheet() {
        const backend = testCase.made(backendComponent, {agrees: true});
        const host = createTemporaryObject(hostComponent, testCase, {backend: backend});
        host.list.openWith(testCase.reply(testCase.session), null, "");
        const sheet = host.change;
        const open = () => host.list.changeRequested(host.list.shortcuts, host.list.changes, null, entry("Lock screen", host.list.effective), "Lock Screen");
        open();
        compare(sheet.extraButtons, []);
        verify(sheet.message.indexOf("always stays") > 0, sheet.message);
        keyClick(Qt.Key_F9, Qt.MetaModifier | Qt.ControlModifier);
        keyClick(Qt.Key_Return);
        verify(!sheet.shown);
        compare(entry("Lock screen", host.list.effective).kept, "Super + Ctrl + Q");
        compare(entry("Lock screen", host.list.effective).keys, "Super + Ctrl + F9");
        open();
        compare(sheet.extraButtons.map(b => b.id), ["back"]);
        sheet.extra("back");
        compare(OwnShortcuts.parse(backend.files["/cfg/shortcuts.lua"]), []);
    }

    // Every change makes the rows anew: the list keeps its place and the keyboard goes back to the button that was pressed, so Escape
    // still closes the sheet.
    function test_keyboardComesBack() {
        const host = createTemporaryObject(hostComponent, testCase, {backend: testCase.made(backendComponent, {})});
        host.list.openWith(testCase.reply(testCase.session), null, "");
        const list = find(host.list, i => i instanceof ShortcutList);
        const view = find(list, i => i instanceof ListView);
        const button = () => find(view, i => i.objectName === "changeShortcut" && i.Accessible.name === "Change the shortcut of Show Desktop");
        const row = list.rows.findIndex(r => r.title === "Show Desktop");
        verify(row > 0);
        view.positionViewAtIndex(row, ListView.Beginning);
        tryVerify(() => button() !== null);
        button().forceActiveFocus();
        // Once it is in view, whole, with its ring (FocusInView).
        wait(0);
        const place = view.contentY;
        keyClick(Qt.Key_Space);
        verify(host.change.shown);
        keyClick(Qt.Key_L);
        keyClick(Qt.Key_Return);
        verify(!host.change.shown);
        tryVerify(() => button()?.activeFocus === true);
        compare(view.contentY, place);
        // Cancelled: the same button.
        keyClick(Qt.Key_Space);
        verify(host.change.shown);
        keyClick(Qt.Key_Escape);
        verify(!host.change.shown);
        verify(button().activeFocus);
        // Put All Back: its button goes, the keyboard stays in the sheet.
        host.list.extra("back");
        wait(0);
        verify(list.activeFocus);
        keyClick(Qt.Key_Escape);
        verify(!host.list.shown);
    }
}
