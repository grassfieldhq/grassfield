import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml

// Settings > Keyboard > Keyboard Shortcuts… (R-6.14.11, ADR-0079 section 6): the sheet over the real Lua files. Keys are recorded only by
// the focused field and only while it records; what it writes is the file the session reads (Chords.js, tests/shell/shortcuts.sh);
// keys already taken are refused by name; Lock, Stop an App and stopping a recording keep theirs; a shortcut, or all, go back to their
// defaults; the session's shortcuts wait (holdShortcuts) for exactly as long as the field records.
TestCase {
    id: testCase
    name: "SettingsShortcuts"
    width: 740
    height: 720
    visible: true
    when: windowShown

    readonly property string path: "/home/u/.config/grassfield/shortcuts.lua"

    function read(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        return xhr.responseText;
    }

    Component {
        id: fakeBackend
        QtObject {
            property string configFile: "/home/u/.config/grassfield/grassfield.json"
            property string bindingsFile: "/s/bindings.lua"
            property string homeDir: "/home/u"
            property var files: ({})
            property int writes: 0
            property string writeFailure: ""
            property bool held: false
            signal fileChanged(string path)
            function watch(path: string): bool {
                return true;
            }
            function readText(path: string): var {
                return {exists: files[path] !== undefined, ok: files[path] !== undefined, text: files[path] ?? ""};
            }
            function writeText(path: string, text: string): string {
                if (writeFailure !== "")
                    return writeFailure;
                writes++;
                files[path] = text;
                fileChanged(path);
                return "";
            }
            function keyLabel(layout: string, variant: string, code: int): string {
                return layout + "/" + variant + "/" + code;
            }
            function holdShortcuts(on: bool): bool {
                held = on;
                return on;
            }
        }
    }

    Component {
        id: host
        Item {
            id: hostItem
            property var backend
            property alias sheet: sheetItem
            width: testCase.width
            height: testCase.height
            SettingsQml.KeyboardShortcutsSheet {
                id: sheetItem
                backend: hostItem.backend
            }
        }
    }

    Component {
        id: windowComponent
        Window {
            width: 100
            height: 100
            visible: true
        }
    }

    // What the page of the same file shows meanwhile (KeyboardPage's Dictation row, Zoom's note).
    Component {
        id: tableComponent
        SettingsQml.ShortcutTable {}
    }

    // The sheet open over the real table, with the person's file when given.
    function opened(own) {
        const files = {
            "/s/bindings.lua": read("config/hypr/grassfield/bindings.lua"),
            "/s/system.lua": read("config/hypr/grassfield/system.lua"),
            "/s/forwarding.lua": read("config/hypr/grassfield/forwarding.lua"),
            "/usr/share/omarchy/default/hypr/bindings/utilities.lua": 'o.bind("SUPER + K", "Keybindings", { omarchy = "menu-keybindings" })\n',
            "/home/u/.config/grassfield/hypr/user.lua": 'hl.bind("SUPER + G", hl.dsp.exec_cmd("true"))\n'
        };
        if (own !== undefined)
            files[path] = own;
        const backend = createTemporaryObject(fakeBackend, testCase, {files: files});
        const h = createTemporaryObject(host, testCase, {backend: backend});
        const table = createTemporaryObject(tableComponent, testCase, {backend: backend});
        table.reload();
        const sheet = h.sheet;
        sheet.openShortcuts();
        const list = findChild(sheet, "shortcutList");
        verify(list, "the list");
        // At rest: a click during the drop-in lands beside.
        wait(Tokens.motionSheet !== undefined ? Tokens.motionSheet : 500);
        return {backend: backend, table: table, sheet: sheet, list: list, row: id => {
            const i = sheet.rows.findIndex(r => r.shortcut.id === id);
            verify(i >= 0, id);
            list.positionViewAtIndex(i, ListView.Beginning);
            tryVerify(() => list.itemAtIndex(i) !== null);
            return list.itemAtIndex(i);
        }};
    }

    // Hyprland finds a letter in the session's first layout, a Latin one: the field asks what the key types there.
    function test_theLetterIsTheFirstLayouts() {
        const o = opened(undefined);
        const first = files => {
            o.backend.files = Object.assign({}, o.backend.files, files);
            o.sheet.openShortcuts();
            return o.sheet.source;
        };
        compare(first({}), {layout: "us", variant: ""});
        compare(first({"/etc/vconsole.conf": "XKBLAYOUT=fr\nXKBVARIANT=bepo\n"}), {layout: "fr", variant: "bepo"});
        const own = "/home/u/.config/grassfield/keyboard.lua";
        compare(first({[own]: "return {\n  kb_layout = \"ru,us\",\n  kb_variant = \",intl\",\n}\n"}), {layout: "us", variant: "intl"});
        const button = findChild(o.row("overview"), "chordButton");
        compare(button.parent.source, {layout: "us", variant: "intl"});
        compare(button.parent.label(24), "us/intl/24");
        compare(button.parent.label(0), "", "an event without a keycode");
    }

    function record(row, key, modifiers) {
        const button = findChild(row, "chordButton");
        const field = findChild(row, "chordField");
        mouseClick(button);
        tryCompare(field, "activeFocus", true);
        verify(field.visible, "the field records");
        keyPress(Qt.Key_Meta);
        keyPress(key, modifiers);
        keyRelease(key, modifiers);
        verify(!field.visible, "one chord ends it");
    }

    function own(o) {
        return Chords.readFile(o.backend.files[path] ?? "return {\n}\n");
    }

    function test_aChordIsRecordedAndWritten() {
        const o = opened();
        verify(o.sheet.rows.length > 80);
        const row = o.row("overview");
        compare(row.title, "Overview");
        compare(findChild(row, "chordButton").text, "Ctrl+Up");
        record(row, Qt.Key_J, Qt.MetaModifier | Qt.ShiftModifier);
        compare(own(o), {overview: "SUPER + SHIFT + J"});
        compare(findChild(row, "chordButton").text, "Super+Shift+J");
        compare(row.subtitle, "");
        verify(!o.backend.held, "the session's shortcuts are back");
        verify(findChild(row, "chordButton").activeFocus, "the keyboard goes back to the button");
    }

    function test_theSessionWaitsOnlyWhileTheFieldRecords() {
        const o = opened();
        const row = o.row("overview");
        const button = findChild(row, "chordButton");
        const field = findChild(row, "chordField");
        // A key pressed on the button alone records nothing.
        button.forceActiveFocus();
        keyClick(Qt.Key_J, Qt.MetaModifier);
        verify(!field.visible && !o.backend.held);
        compare(o.backend.writes, 0);
        // Space starts it; the modifiers held are shown; Esc ends it, and the sheet stays open.
        keyClick(Qt.Key_Space);
        verify(field.visible && o.backend.held);
        keyPress(Qt.Key_Meta);
        compare(field.text, "Super+");
        keyPress(Qt.Key_Control, Qt.MetaModifier);
        compare(field.text, "Super+Ctrl+");
        // (The test's release lets go of both.)
        keyRelease(Qt.Key_Control, Qt.MetaModifier);
        compare(field.text, "");
        keyClick(Qt.Key_Escape);
        verify(!field.visible && !o.backend.held && o.sheet.shown);
        // Tab goes on to the next control and records nothing.
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Tab);
        verify(!field.visible && !o.backend.held && !button.activeFocus);
        // Another item that takes the keyboard ends it.
        button.forceActiveFocus();
        keyClick(Qt.Key_Space);
        verify(o.backend.held);
        const next = findChild(o.list.itemAtIndex(o.list.indexAt(1, o.list.contentY + 1) + 1), "chordButton");
        next.forceActiveFocus();
        verify(!o.backend.held);
        tryCompare(field, "visible", false);
        verify(next.activeFocus, "and keeps it");
        // So does another window.
        button.forceActiveFocus();
        keyClick(Qt.Key_Space);
        verify(o.backend.held);
        const other = createTemporaryObject(windowComponent, testCase);
        other.requestActivate();
        tryCompare(o.backend, "held", false);
        tryCompare(field, "visible", false);
        other.destroy();
        testCase.Window.window.requestActivate();
        // Back in this one, the button has the keyboard.
        tryCompare(button, "activeFocus", true);
        // So does the row going away.
        keyClick(Qt.Key_Space);
        verify(o.backend.held);
        o.list.positionViewAtEnd();
        tryCompare(o.backend, "held", false);
        compare(o.backend.writes, 0);
    }

    // The modifier let go before the key: the key, still held, does not press the button it came back to.
    function test_aKeyHeldAfterItsModifier() {
        const o = opened();
        const row = o.row("overview");
        const field = findChild(row, "chordField");
        mouseClick(findChild(row, "chordButton"));
        keyPress(Qt.Key_Space, Qt.MetaModifier);
        compare(row.subtitle, "Super+Space is used by “Search”.");
        keyRelease(Qt.Key_Meta);
        verify(field.visible, "still the field's");
        verify(!o.backend.held, "but the session's shortcuts are back");
        keyRelease(Qt.Key_Space);
        verify(!field.visible);
    }

    function test_takenKeysAreRefusedByName() {
        const o = opened();
        const row = o.row("overview");
        for (const [key, modifiers, note] of [
            [Qt.Key_Space, Qt.MetaModifier, "Super+Space is used by “Search”."],
            [Qt.Key_Q, Qt.MetaModifier | Qt.ControlModifier, "Super+Ctrl+Q is used by “Lock screen”."],
            [Qt.Key_Escape, Qt.MetaModifier | Qt.AltModifier, "Super+Alt+Esc is used by “Stop an App”."],
            [Qt.Key_C, Qt.MetaModifier, "Super+C is used by “Copy”."],
            [Qt.Key_3, Qt.ControlModifier, "Ctrl+3 is used by “Switch to Desktop 1 to 9”."],
            [Qt.Key_G, Qt.MetaModifier, "Super+G is used by your own additions to the session."],
            [Qt.Key_K, Qt.MetaModifier, "Super+K is used by Omarchy for “Keybindings”."],
            [Qt.Key_J, 0, "Add Super, Ctrl or Alt to J."],
            [Qt.Key_C, Qt.ControlModifier, "Ctrl+C belongs to the apps. Add Super or Alt."],
            [Qt.Key_F2, Qt.ControlModifier | Qt.AltModifier, "Ctrl+Alt+F2 opens a console. Choose other keys."],
            [Qt.Key_Semicolon, Qt.MetaModifier, "A shortcut can’t use this key."]]) {
            record(row, key, modifiers);
            compare(row.subtitle, note);
        }
        compare(o.backend.writes, 0);
        // The refusal goes with the next change.
        record(row, Qt.Key_J, Qt.MetaModifier);
        compare(row.subtitle, "");
        compare(own(o), {overview: "SUPER + J"});
    }

    function test_protectedShortcutsKeepTheirKeys() {
        const o = opened();
        for (const [id, first] of [["lock_screen", "Super+Ctrl+Q"], ["force_quit_applications", "Super+Alt+Esc"], ["stop_the_screen_recording", "Super+Ctrl+Esc"]]) {
            const row = o.row(id);
            compare(row.valueText, first);
            compare(findChild(row, "chordButton").text, "Add…");
        }
        const row = o.row("lock_screen");
        record(row, Qt.Key_L, Qt.MetaModifier);
        compare(own(o), {lock_screen: "SUPER + L"});
        compare(row.valueText, "Super+Ctrl+Q");
        compare(findChild(row, "chordButton").text, "Super+L");
        record(row, Qt.Key_Q, Qt.MetaModifier | Qt.ControlModifier);
        compare(row.subtitle, "This shortcut already has Super+Ctrl+Q.");
    }

    function test_resetOneAndAll() {
        const o = opened('return {\n  notification_center = "SUPER + M",\n  minimize_window = "SUPER + ALT + M",\n}\n');
        verify(o.table.changed);
        compare(o.sheet.extraButtons.length, 1);
        // The Feed has the default of Minimize: that one cannot come back first.
        compare(o.table.reset("minimize_window"), "“The Feed” uses these keys now. Change it first.");
        compare(o.table.reset("notification_center"), "");
        compare(o.table.reset("minimize_window"), "");
        compare(own(o), {});
        compare(o.sheet.extraButtons.length, 0);
        record(o.row("overview"), Qt.Key_J, Qt.MetaModifier);
        o.sheet.extra("reset");
        compare(own(o), {});
        compare(findChild(o.row("overview"), "chordButton").text, "Ctrl+Up");
    }

    function test_theFixedKeysAreListedLast() {
        const o = opened();
        const first = o.sheet.rows.findIndex(r => r.shortcut.mode === "fixed");
        verify(first > 40 && o.sheet.rows.slice(first).every(r => r.shortcut.mode === "fixed" && r.group === "Keys that do not change"));
        const row = o.row("switch_to_space_d");
        compare(row.title, "Switch to Desktop 1 to 9");
        compare(row.valueText, "Ctrl+1–9");
        verify(!findChild(row, "chordButton").visible);
    }

    function test_aFileThatIsNotSettingsOwn() {
        const o = opened('os.execute("true")\nreturn {\n  overview = "SUPER + J",\n}\n');
        verify(o.table.broken);
        verify(o.sheet.message.startsWith("Your own shortcuts could not be read"));
        compare(findChild(o.row("overview"), "chordButton").text, "Ctrl+Up", "the defaults, as in the session");
        record(o.row("search"), Qt.Key_J, Qt.MetaModifier);
        compare(own(o), {search: "SUPER + J"});
        verify(!o.table.broken);
    }

    function test_aChordLostToALaterVersion() {
        const o = opened('return {\n  overview = "SUPER + C",\n}\n');
        const row = o.row("overview");
        compare(findChild(row, "chordButton").text, "Ctrl+Up");
        compare(row.subtitle, "The keys you chose are now taken, so it has its default keys.");
    }

    function test_aFailedWriteIsSaid() {
        const o = opened();
        o.backend.writeFailure = "Read-only file system.";
        const row = o.row("overview");
        record(row, Qt.Key_J, Qt.MetaModifier);
        compare(row.subtitle, "The change could not be saved: Read-only file system.");
        compare(findChild(row, "chordButton").text, "Ctrl+Up");
    }
}
