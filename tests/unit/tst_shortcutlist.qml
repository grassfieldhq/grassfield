import QtQuick
import QtTest
import Grassfield.Ui

// The list of the keyboard shortcuts (ADR-0098): the shell's sheet (Super+/) and Settings > Keyboard show the session's own keys by
// group, the field filters them, an unknown word says so.
TestCase {
    id: testCase
    name: "ShortcutList"
    width: 600
    height: 600
    visible: true
    when: windowShown

    function read(file: string): string {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + file), false);
        xhr.send();
        return xhr.responseText;
    }

    // The real session's shortcuts on a US keyboard (tests/shell/key_layouts.py keeps the file).
    function shortcuts(): var {
        return Bindings.fromBinds(JSON.stringify(JSON.parse(read("tests/unit/data/binds.json")).us),
            Bindings.signs(read("config/hypr/grassfield/keysigns.lua"), ["us"]).us);
    }

    Component {
        id: component
        ShortcutList {
            width: 480
        }
    }

    function find(item: Item, test: var): Item {
        if (test(item))
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const hit = find(item.children[i], test);
            if (hit)
                return hit;
        }
        return null;
    }

    function test_listAndFilter() {
        const list = createTemporaryObject(component, testCase, {shortcuts: shortcuts()});
        verify(list.rows.length > 80, "rows: " + list.rows.length);
        // Every row of the real files has a group of its own title.
        verify(list.rows.every(r => r.group !== "" && r.keys.length > 0), JSON.stringify(list.rows.find(r => r.group === "")));
        // The groups are headed on screen (seen without headings: ListView's sections do not read an array's entries).
        const view = find(list, i => i instanceof ListView);
        tryVerify(() => view.itemAtIndex(0) !== null);
        const heading = i => find(view.itemAtIndex(i), x => x.objectName === "shortcutHeading");
        verify(heading(0).visible && heading(0).text === list.rows[0].group && heading(0).text !== "");
        verify(!heading(1).visible, "once a group");
        const field = find(list, i => i instanceof SearchField);
        verify(field !== null);
        list.forceActiveFocus();
        verify(field.activeFocus, "the field takes the keyboard");
        for (const c of "lock")
            keyClick(c);
        compare(list.rows.map(r => r.title), ["Lock screen"]);
        compare(list.rows[0].keys, ["Super+Ctrl+Q"]);
        keyClick(Qt.Key_Escape);
        verify(list.rows.length > 80, "Escape clears the field first");
        for (const c of "zzz")
            keyClick(c);
        const message = find(list, i => i instanceof StateMessage) as StateMessage;
        verify(message.visible && message.text.indexOf("zzz") >= 0);
    }

    function test_keysScroll() {
        const list = createTemporaryObject(component, testCase, {shortcuts: shortcuts()});
        list.forceActiveFocus();
        const view = find(list, i => i instanceof ListView);
        tryVerify(() => view.contentHeight > view.height);
        const top = view.contentY;
        keyClick(Qt.Key_Down);
        compare(view.contentY - top, Tokens.menuItemHeight);
        keyClick(Qt.Key_PageDown);
        verify(view.contentY - top > view.height / 2);
        keyClick(Qt.Key_Up);
        for (let i = 0; i < 60; i++)
            keyClick(Qt.Key_PageUp);
        compare(view.contentY, view.originY);
    }
}
