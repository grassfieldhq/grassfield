pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui
import "MenuNav.js" as MenuNav
import "MenuPlace.js" as MenuPlace

// The context menu of a text (audit of 2026-12-24, U4): Undo, Redo, Cut, Copy, Paste, Delete, Select All on a right click or the
// Menu key (Shift+F10). Put one inside a TextInput, a TextEdit or a TextField; Grassfield.Ui's TextField has its own, so a host
// only adds one to a text it draws itself (Memos, the Viewer's text).
// The text keeps the keyboard's focus while the menu is open, so its selection stays drawn and a field that ends its edit when it
// loses the focus (a name in Files) does not end it under the menu; the host passes its keys on: `Keys.forwardTo: [textMenu]`.
Item {
    id: root

    // The text the menu acts on.
    property Item text: parent
    // The same without a type (a TextInput, a TextEdit or a TextField: each has these members, no common type has).
    readonly property var field: root.text
    // Its characters are hidden (a password): nothing leaves the field.
    readonly property bool secret: root.field && root.field.echoMode !== undefined && root.field.echoMode !== TextInput.Normal
    readonly property bool selected: root.field !== null && root.field.selectedText !== ""
    readonly property TextMenuPopup popup: loader.item as TextMenuPopup
    readonly property bool open: root.popup !== null && root.popup.visible

    function close(): void {
        if (root.popup)
            root.popup.close();
    }

    function items(): var {
        const f = root.field;
        const copy = {id: "copy", text: qsTr("Copy"), shortcut: qsTr("Ctrl+C"), enabled: root.selected && !root.secret};
        const all = {id: "selectAll", text: qsTr("Select All"), shortcut: qsTr("Ctrl+A"), enabled: f.length > 0 && f.selectedText.length < f.length};
        if (f.readOnly)
            return [copy, {separator: true}, all];
        return [
            {id: "undo", text: qsTr("Undo"), shortcut: qsTr("Ctrl+Z"), enabled: f.canUndo},
            {id: "redo", text: qsTr("Redo"), shortcut: qsTr("Ctrl+Shift+Z"), enabled: f.canRedo},
            {separator: true},
            {id: "cut", text: qsTr("Cut"), shortcut: qsTr("Ctrl+X"), enabled: root.selected && !root.secret},
            copy,
            {id: "paste", text: qsTr("Paste"), shortcut: qsTr("Ctrl+V"), enabled: f.canPaste},
            {id: "delete", text: qsTr("Delete"), enabled: root.selected},
            {separator: true},
            all
        ];
    }

    // What a row does where the text's own command is not enough: {id: function}. Memos pastes plain text; the Viewer copies and
    // selects a text drawn in pieces.
    property var commands: ({})

    function run(id: string): void {
        const f = root.field;
        if (typeof root.commands[id] === "function") {
            root.commands[id]();
            return;
        }
        switch (id) {
        case "undo":
            f.undo();
            break;
        case "redo":
            f.redo();
            break;
        case "cut":
            f.cut();
            break;
        case "copy":
            f.copy();
            break;
        case "paste":
            f.paste();
            break;
        case "delete":
            f.remove(f.selectionStart, f.selectionEnd);
            break;
        case "selectAll":
            f.selectAll();
            break;
        }
    }

    // At `at` (the text's coordinates). Outside the selection a right click first puts the cursor there, as a left one does.
    function openAt(at: point, byKeyboard: bool): void {
        const f = root.field;
        if (!root.text.visible || !root.text.enabled)
            return;
        root.text.forceActiveFocus(byKeyboard ? Qt.ShortcutFocusReason : Qt.MouseFocusReason);
        if (!byKeyboard) {
            const p = f.positionAt(at.x, at.y);
            if (p < f.selectionStart || p > f.selectionEnd || !root.selected)
                f.cursorPosition = p;
        }
        loader.active = true;
        const popup = root.popup;
        const menu = root.popup.menu;
        menu.model = root.items();
        menu.measure();
        menu.currentIndex = byKeyboard ? MenuNav.first(menu.model) : -1;
        const area = popup.parent;
        const place = MenuPlace.place(root.text.mapToItem(area, at.x, at.y), {w: menu.width, h: menu.height}, {w: area.width, h: area.height}, Tokens.spacingSm);
        popup.x = place.x;
        popup.y = place.y;
        popup.open();
    }

    function openAtCursor(): void {
        const r = root.field.cursorRectangle;
        root.openAt(Qt.point(r.x, r.y + r.height), true);
    }

    anchors.fill: parent
    Accessible.ignored: true

    TapHandler {
        acceptedButtons: Qt.RightButton
        // The press opens it, as every context menu here; the release then does not run a row.
        onPressedChanged: if (pressed)
            root.openAt(Qt.point(point.position.x, point.position.y), false)
    }

    Keys.onPressed: event => {
        if (root.open) {
            root.popup.menu.keyPressed(event);
            // The text takes no key under the menu, a letter included: the menu selects by first letters.
            event.accepted = true;
        } else if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
            root.openAtCursor();
            event.accepted = true;
        } else {
            event.accepted = false;
        }
    }

    Connections {
        target: root.text

        function onActiveFocusChanged(): void {
            if (!root.text.activeFocus)
                root.close();
        }

        function onVisibleChanged(): void {
            root.close();
        }
    }

    // The window's content: the menu may be larger than the field.
    readonly property Item host: Window.contentItem ? Window.contentItem : root

    // Made at the first opening: a window with a dozen fields keeps no menu it never shows.
    Loader {
        id: loader
        active: false

        sourceComponent: TextMenuPopup {
            parent: root.host
            onChosen: id => root.run(id)
        }
    }
}
