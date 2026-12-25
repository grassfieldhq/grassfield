import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml

// The person's own keyboard shortcuts (ADR-0083, second audit A2a-30): the rules (Bindings.js, on the session's real files) and the two
// sheets of Settings > Keyboard. tests/shell/own_shortcuts.sh has the same rules in Lua.
TestCase {
    id: testCase
    name: "OwnShortcuts"
    width: 720
    height: 640
    visible: true
    when: windowShown

    function read(name) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../config/hypr/grassfield/" + name), false);
        xhr.send();
        return xhr.responseText;
    }

    readonly property var all: Bindings.entries(read("bindings.lua"), read("forwarding.lua"))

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
            verify(Bindings.editable(entry(name)), name);
        for (const name of ["Copy", "Save", "Previous word", "Switch application", "Next window", "Move window"])
            verify(!Bindings.editable(entry(name)), name);
        // Every key a person may choose: with Super, two held keys, or a function key.
        for (const raw of ["SUPER + K", "SUPER + code:14", "CTRL + ALT + K", "ALT + SHIFT + K", "F5", "SHIFT + F5", "SUPER + SPACE"])
            verify(Bindings.valid(raw), raw);
        for (const raw of ["K", "SHIFT + K", "CTRL + C", "ALT + K", "SUPER", "", "SUPER + K + L", "SUPER + XF86Mail", "SUPER + mouse:272", "SUPER + K\" }"])
            verify(!Bindings.valid(raw), raw);
        compare(Bindings.canonical("SHIFT + SUPER + code:30"), Bindings.canonical("SUPER + SHIFT + U"));
        compare(Bindings.canonical("SUPER + code:10"), Bindings.canonical("SUPER + 1"));
    }

    function test_changeAndPutBack() {
        const lock = entry("Lock screen");
        let changes = Bindings.change(all, [], lock, "SUPER + CTRL + F9");
        compare(changes, [{description: "Lock screen", was: "SUPER + CTRL + Q", now: "SUPER + CTRL + F9"}]);
        // The quarter's "SUPER + CTRL + code:45" is K: taken, however it is written.
        compare(Bindings.holder(all, [], lock, "SUPER + CTRL + K").kind, "taken");
        const text = Bindings.serializeChanges(changes);
        compare(Bindings.parseChanges(text), changes);
        let now = Bindings.withChanges(all, changes);
        compare(entry("Lock screen", now).keys, "Super + Ctrl + F9");
        verify(entry("Lock screen", now).changed);
        changes = Bindings.change(all, changes, lock, "");
        now = Bindings.withChanges(all, changes);
        compare(entry("Lock screen", now).keys, "", "switched off");
        compare(Bindings.change(all, changes, lock, lock.raw), [], "put back is no change");
        // The sheet's rows: an action without keys keeps its place in Settings and leaves the shell's list.
        const rows = Bindings.rows(now, "lock screen", t => t, k => k, true);
        compare(rows.length, 1);
        compare(rows[0].keys, []);
        compare(rows[0].entry.raw, "SUPER + CTRL + Q");
        compare(Bindings.rows(now, "lock screen", t => t, k => k).length, 0);
    }

    function test_conflicts() {
        const files = entry("Files");
        compare(Bindings.holder(all, [], files, "SUPER + SPACE").description, "Search");
        // The action that had the keys has none, and gets them back when the other gives them up.
        let changes = Bindings.change(all, [], files, "SUPER + SPACE");
        compare(entry("Search", Bindings.withChanges(all, changes)).keys, "");
        compare(entry("Files", Bindings.withChanges(all, changes)).keys, "Super + Space");
        compare(changes.length, 2);
        // Keys that stay: an application's command, the switcher, a Desktop by its number.
        for (const [raw, kind] of [["SUPER + C", "fixed"], ["SUPER + TAB", "fixed"], ["SUPER + CTRL + code:12", "fixed"], ["SUPER + ALT + 2", "fixed"], ["SUPER + SHIFT + code:13", "fixed"], ["SUPER + J", "app"], ["SUPER + SHIFT + E", "app"], ["SUPER + F5", ""], ["CTRL + ALT + F", ""]])
            compare(Bindings.holder(all, [], files, raw).kind, kind, raw);
        compare(Bindings.change(all, [], files, "SUPER + C"), [], "refused");
        // A media key stays beside the added one; without it there is no change left.
        changes = Bindings.change(all, [], files, "SUPER + ALT + E");
        compare(changes, [{description: "Files", was: files.raw, now: "SUPER + ALT + E"}]);
        compare(Bindings.change(all, changes, files, ""), []);
        // What was given to one is free again for nobody else by surprise: the keys it had are free.
        const search = entry("Search");
        changes = Bindings.change(all, [], search, "SUPER + ALT + K");
        compare(Bindings.holder(all, changes, files, "SUPER + SPACE").kind, "");
        compare(Bindings.holder(all, changes, files, "SUPER + ALT + K").description, "Search");
    }

    function test_theFileIsNotTrusted() {
        compare(Bindings.parseChanges("return {\n  { \"Files\", \"A\", \"K\" },\n  { \"Files\", \"A\", \"SUPER + K\" },\n  { \"Mail\", \"B\", \"SUPER + K\" },\n os.execute()\n}"), [{description: "Files", was: "A", now: "SUPER + K"}]);
        compare(Bindings.parseChanges(undefined), []);
        // A line of another version changes nothing.
        compare(Bindings.withChanges(all, [{description: "Search", was: "SUPER + F9", now: "SUPER + SPACE"}]).filter(e => e.changed || (e.now === "" && !/XF86/.test(e.raw))), []);
    }

    function test_pressedKeys() {
        compare(Bindings.pressedKey(Qt.Key_K, 45), "K");
        compare(Bindings.pressedKey(Qt.Key_Eacute, 11), "code:11", "2 on a French keyboard");
        compare(Bindings.pressedKey(Qt.Key_5, 0), "code:14");
        compare(Bindings.pressedKey(Qt.Key_F12, 96), "F12");
        compare(Bindings.pressedKey(Qt.Key_Left, 113), "LEFT");
        compare(Bindings.pressedKey(Qt.Key_Super_L, 133), "");
        for (const key in Bindings.PRESSED)
            verify(Bindings.NAMES[Bindings.PRESSED[key]] !== undefined, Bindings.PRESSED[key]);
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
                onChangeRequested: (shortcuts, changes, entry, title) => changeSheet.openFor(shortcuts, changes, entry, title)
            }
            SettingsQml.ShortcutChangeSheet {
                id: changeSheet
                onChosen: raw => {
                    const failure = list.change(changeSheet.entry, raw);
                    if (failure !== "")
                        changeSheet.errorText = failure;
                }
            }
        }
    }

    // From beginning to end: Change…, the held keys ticked, the last one typed, the conflict said, kept, then all put back.
    function test_sheets() {
        const backend = testCase.made(backendComponent, {});
        const host = createTemporaryObject(hostComponent, testCase, {backend: backend});
        host.list.openWith(all, "bindings.lua");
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
        compare(Bindings.parseChanges(backend.files["/cfg/shortcuts.lua"]).length, 2);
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
        // The list opened again reads the file; Put All Back empties it.
        host.list.close();
        host.list.openWith(all, "bindings.lua");
        compare(entry("Search", host.list.effective).keys, "");
        compare(host.list.extraButtons.map(b => b.id), ["back"]);
        host.list.extra("back");
        compare(Bindings.parseChanges(backend.files["/cfg/shortcuts.lua"]), []);
        compare(entry("Search", host.list.effective).keys, "Super + Space");
    }
}
