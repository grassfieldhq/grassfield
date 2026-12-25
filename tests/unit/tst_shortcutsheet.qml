pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/platform/MenuBridge.js" as MenuBridge

// The Shortcut Sheet (cahier des charges R-6.14.11, ADR-0079 section 6; docs/specs/menubar.md "Shortcut Sheet"): the rows read in an
// application's menus, and shell/overlay/ShortcutColumns.qml, the search field over the two lists. The sheet around them
// (ShortcutSheet.qml) reads the shell's services: tst_popupkinds.qml and tests/security/lock_surfaces.sh cover its kind.
TestCase {
    id: testCase
    name: "ShortcutSheet"
    width: 780
    height: 520
    visible: true
    when: windowShown

    readonly property var columns: [
        {title: "Files", rows: [{group: "File", text: "New Window", keys: "Ctrl+N"}, {group: "File", text: "New Folder", keys: "Ctrl+Shift+N"}, {group: "View", text: "Déplacer › À gauche", keys: "Ctrl+1"}]},
        {title: "Grassfield", rows: [{group: "", text: "Search", keys: "Super+Space"}, {group: "In every app", text: "Copy", keys: "Super+C"}]}
    ]

    Component {
        id: columnsComponent
        ShortcutColumnsUnderTest {}
    }

    component ShortcutColumnsUnderTest: Loader {
        property var given: []
        width: testCase.width
        focus: true
        Component.onCompleted: setSource("../../shell/overlay/ShortcutColumns.qml", {columns: given, listHeight: 300, focus: true})
    }

    function lists(item: var): var {
        let out = item.objectName === "shortcutRows" ? [item] : [];
        for (let i = 0; i < item.children.length; ++i)
            out = out.concat(lists(item.children[i]));
        return out;
    }

    // The menus as the bridge sends them, sanitised as every line of it.
    function test_rowsOfTheMenus() {
        const it = (id, label, extra) => Object.assign({id: id, type: "standard", label: label}, extra);
        const items = MenuBridge.sanitizeItems([
            it(1, "File", {submenu: true, children: [
                it(2, "New Window", {shortcut: [["Control", "N"]]}), {id: 3, type: "separator"}, it(4, "Rename"),
                it(5, "Hidden", {visible: false, shortcut: [["Control", "H"]]}), it(6, "Save", {enabled: false, shortcut: [["Control", "S"], ["F2"]]}),
                it(7, "Align", {submenu: true, children: [it(8, "Left", {shortcut: [["Alt", "Left"]]}), it(9, "Deeper", {submenu: true, children: [it(10, "Top", {shortcut: [["F5"]]})]})]})]}),
            it(11, "Secret", {visible: false, submenu: true, children: [it(12, "Nothing", {shortcut: [["F9"]]})]}),
            it(13, "Help", {submenu: true, children: []})
        ], 0, {items: 100});
        compare(MenuBridge.shortcutRows(items), [
            {group: "File", text: "New Window", keys: "Ctrl+N"},
            {group: "File", text: "Save", keys: "Ctrl+S"},
            {group: "File", text: "Align › Left", keys: "Alt+Left"},
            {group: "File", text: "Align › Deeper › Top", keys: "F5"}
        ]);
        compare(MenuBridge.shortcutRows([]), []);
        compare(MenuBridge.shortcutRows(undefined), []);
    }

    function make(): var {
        const loader = createTemporaryObject(columnsComponent, testCase, {given: testCase.columns});
        verify(loader.item !== null);
        loader.item.forceActiveFocus();
        return loader.item;
    }

    // Typing keeps the rows whose name, keys or group hold every word, in both lists, whatever the accents.
    function test_typingFinds() {
        const c = make();
        const [left, right] = lists(c);
        const field = findChild(c, "shortcutSearch");
        verify(field.activeFocus, "the sheet opens in its field");
        compare([left.count, right.count], [3, 2]);
        for (const [typed, l, r] of [["new", 2, 0], ["ctrl shift", 1, 0], ["deplacer", 1, 0], ["every", 0, 1], ["  super  ", 0, 2], ["zzz", 0, 0], ["", 3, 2]]) {
            field.text = typed;
            compare([left.count, right.count], [l, r], typed);
        }
    }

    // Down goes from the field into the list, the arrows move along it, Tab goes to the next one; Escape empties the field, then is
    // the sheet's.
    function test_keyboard() {
        const c = make();
        const [left, right] = lists(c);
        const field = findChild(c, "shortcutSearch");
        keyClick(Qt.Key_Down);
        verify(left.activeFocus);
        compare(left.currentIndex, 0);
        keyClick(Qt.Key_Down);
        compare(left.currentIndex, 1);
        compare(left.currentItem.Accessible.name, "New Folder, Ctrl+Shift+N");
        keyClick(Qt.Key_Tab);
        verify(right.activeFocus);
        keyClick(Qt.Key_Backtab);
        keyClick(Qt.Key_Backtab);
        verify(field.activeFocus);
        keyClick("n");
        compare(field.text, "n");
        keyClick(Qt.Key_Escape);
        compare(field.text, "");
        // An empty list is no stop.
        field.text = "copy";
        keyClick(Qt.Key_Tab);
        verify(right.activeFocus);
    }
}
