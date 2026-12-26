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
        for (const raw of ["K", "SHIFT + K", "CTRL + C", "ALT + K", "SUPER", "", "SUPER + K + L", "SUPER + XF86Mail", "SUPER + mouse:272", "SUPER + K\" }"])
            verify(!OwnShortcuts.valid(raw), raw);
        compare(OwnShortcuts.canonical("SHIFT + SUPER + code:30"), OwnShortcuts.canonical("SUPER + SHIFT + U"));
        compare(OwnShortcuts.canonical("SUPER + code:10"), OwnShortcuts.canonical("SUPER + 1"));
    }

    function test_changeAndPutBack() {
        const lock = entry("Lock screen");
        let changes = OwnShortcuts.change(all, [], lock, "SUPER + CTRL + F9");
        compare(changes, [{description: "Lock screen", was: "SUPER + CTRL + Q", now: "SUPER + CTRL + F9"}]);
        // The quarter's "SUPER + CTRL + code:45" is K: taken, however it is written.
        compare(OwnShortcuts.holder(all, [], lock, "SUPER + CTRL + K").kind, "taken");
        const text = OwnShortcuts.serialize(changes);
        compare(OwnShortcuts.parse(text), changes);
        let now = OwnShortcuts.withChanges(all, changes);
        compare(entry("Lock screen", now).keys, "Super + Ctrl + F9");
        verify(entry("Lock screen", now).changed);
        changes = OwnShortcuts.change(all, changes, lock, "");
        now = OwnShortcuts.withChanges(all, changes);
        compare(entry("Lock screen", now).keys, "", "switched off");
        compare(OwnShortcuts.change(all, changes, lock, lock.raw), [], "put back is no change");
        // The sheet's rows: an action without keys keeps its place in Settings and leaves the shell's list.
        const rows = OwnShortcuts.rows(now, "lock screen", t => t, k => k);
        compare(rows.length, 1);
        compare(rows[0].keys, []);
        compare(rows[0].entry.raw, "SUPER + CTRL + Q");
    }

    function test_conflicts() {
        const files = entry("Files");
        compare(OwnShortcuts.holder(all, [], files, "SUPER + SPACE").description, "Search");
        // The action that had the keys has none, and gets them back when the other gives them up.
        let changes = OwnShortcuts.change(all, [], files, "SUPER + SPACE");
        compare(entry("Search", OwnShortcuts.withChanges(all, changes)).keys, "");
        compare(entry("Files", OwnShortcuts.withChanges(all, changes)).keys, "Super + Space");
        compare(changes.length, 2);
        // Keys that stay: an application's command, the switcher, a Desktop by its number.
        for (const [raw, kind] of [["SUPER + C", "fixed"], ["SUPER + TAB", "fixed"], ["SUPER + CTRL + code:12", "fixed"], ["SUPER + ALT + code:11", "fixed"], ["SUPER + SHIFT + code:13", "fixed"], ["SUPER + J", "app"], ["SUPER + SHIFT + E", "app"], ["SUPER + F5", ""], ["CTRL + ALT + F", ""]])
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

    // What the compositor answers once the changes are in force gives the same shortcuts and the same changes.
    function test_theAnswerWithTheChanges() {
        const changes = [{description: "Lock screen", was: "SUPER + CTRL + Q", now: "SUPER + J"}, {description: "Terminal", was: "SUPER + RETURN", now: ""}, {description: "Files", was: "XF86Explorer", now: "SUPER + ALT + E"},
            {description: "Tile the window to the bottom-right quarter", was: "SUPER + CTRL + code:45", now: "SUPER + CTRL + code:14"}];
        const then = session.filter(b => b[1] !== "Terminal" && b[1] !== "Lock screen" && b[0] !== "SUPER + J" && b[0] !== "SUPER + CTRL + code:45")
            .concat([["SUPER + J", "Lock screen"], ["SUPER + ALT + E", "Files"], ["SUPER + CTRL + code:14", "Tile the window to the bottom-right quarter"]]);
        const read = OwnShortcuts.entries(reply(then), changes, null);
        const key = e => e.description + "|" + e.raw;
        compare(read.map(key).sort(), all.map(key).sort());
        const now = OwnShortcuts.withChanges(read, changes, null);
        compare(entry("Lock screen", now).keys, "Super + J");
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
        const fixed = own.filter(r => r.entry === null && ["In the Application", "Text"].indexOf(r.group) < 0).map(r => r.title);
        compare(fixed.sort(), ["Switch application", "Switch to the previous application", "Next window", "Previous window", "Move window", "Resize window", "Go to Desktop 1 to 9",
            "Move the window to Desktop 1 to 9", "Bring plateau 1 to 4 forward",
            // system.lua's.
            "Screenshot of the screen", "Screenshot of a selection", "Capture text from the screen", "Stop the screen recording"].sort());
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
        compare(OwnShortcuts.menuKeys([{description: "Files", was: "XF86Explorer", now: "SUPER + CTRL + Q"}], "Lock screen", "SUPER + CTRL + Q"), "", "given to another");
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
        for (const key in OwnShortcuts.PRESSED)
            verify(Bindings.NAMES[OwnShortcuts.PRESSED[key]] !== undefined, OwnShortcuts.PRESSED[key]);
    }

    Component {
        id: backendComponent
        QtObject {
            property string configFile: "/cfg/grassfield.json"
            property var files: ({})
            property string failure: ""
            function readText(path: string): var {
                return files[path] !== undefined ? {ok: true, text: files[path]} : {ok: false, text: ""};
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
        list.openWith(testCase.reply([["SUPER + SHIFT + code:60", "Keyboard shortcuts"], ["SUPER + F1", "Keyboard shortcuts"], ["SUPER + SPACE", "Search"]]), signs);
        compare(list.message, "Super+Shift+: shows this list from anywhere.");
        keyClick(Qt.Key_S);
        compare(find(list, i => i instanceof ShortcutList).query, "s", "what is typed searches");
        compare(list.change(entry("Keyboard shortcuts", list.effective), "SUPER + CTRL + F9"), "");
        compare(list.message, "Super+Ctrl+F9 shows this list from anywhere.");
        list.openWith(testCase.reply([["SUPER + SPACE", "Search"]]), signs);
        compare(list.message, "Super+Ctrl+F9 shows this list from anywhere.", "the change is in the file");
        list.openWith("", signs);
        compare(list.message, "The list of shortcuts could not be read.");
    }

    // From beginning to end: Change…, the held keys ticked, the last one typed, the conflict said, kept, then all put back.
    function test_sheets() {
        const backend = testCase.made(backendComponent, {});
        const host = createTemporaryObject(hostComponent, testCase, {backend: backend});
        host.list.openWith(testCase.reply(testCase.session), null);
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
        host.list.openWith(testCase.reply(testCase.session), null);
        compare(entry("Search", host.list.effective).keys, "");
        compare(host.list.extraButtons.map(b => b.id), ["back"]);
        host.list.extra("back");
        compare(OwnShortcuts.parse(backend.files["/cfg/shortcuts.lua"]), []);
        compare(entry("Search", host.list.effective).keys, "Super + Space");
    }

    // Every change makes the rows anew: the list keeps its place and the keyboard goes back to the button that was pressed, so Escape
    // still closes the sheet.
    function test_keyboardComesBack() {
        const host = createTemporaryObject(hostComponent, testCase, {backend: testCase.made(backendComponent, {})});
        host.list.openWith(testCase.reply(testCase.session), null);
        const list = find(host.list, i => i instanceof ShortcutList);
        const view = find(list, i => i instanceof ListView);
        const button = () => find(view, i => i.objectName === "changeShortcut" && i.Accessible.name === "Change the shortcut of Show Desktop");
        const row = list.rows.findIndex(r => r.title === "Show Desktop");
        verify(row > 0);
        view.positionViewAtIndex(row, ListView.Beginning);
        tryVerify(() => button() !== null);
        const place = view.contentY;
        button().forceActiveFocus();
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
