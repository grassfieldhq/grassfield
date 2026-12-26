pragma ComponentBehavior: Bound
import QtQuick
import Qt.labs.platform as Platform
import "MemoLogic.js" as MemoLogic

// A memo's menus in the global menu bar (T1: master-prompt 5.7, ADR-0008), exported by Qt through DBusMenu; each memo window
// has its own (MemoWindow.qml creates it only while the registrar is there). Menus: File, Edit, Font, Color, then
// the Window menu's own items (Translucent, Collapse) in a Note menu: the shell owns Window (T0), and a second
// one would show twice (ADR-0051 D-5). Every item runs the same action as the window's keys.
Platform.MenuBar {
    id: bar

    // MemoWindow.qml.
    required property var win
    readonly property var editor: bar.win.editor
    // The text can be worked on: the memo is open, and no question of its own is up.
    readonly property bool expanded: bar.win.editable

    Platform.Menu {
        title: qsTr("File")

        Platform.MenuItem {
            text: qsTr("New Memo")
            shortcut: "Ctrl+N"
            onTriggered: bar.win.manager.newMemo()
        }
        // The memos that were closed (they are kept) come back.
        Platform.MenuItem {
            text: qsTr("Show All Memos")
            shortcut: "Ctrl+Shift+A"
            enabled: bar.win.manager.someAway
            onTriggered: bar.win.manager.showAll()
        }
        Platform.MenuSeparator {}
        // Print… (owner decision Q-32): shown and exported as Super+P, written "Meta+P" for Qt (Super is Qt's Meta). In the
        // Grassfield session that chord arrives as Ctrl+P (ADR-0098), which the window answers too.
        Platform.MenuItem {
            text: qsTr("Print…")
            shortcut: "Meta+P"
            enabled: bar.win.canPrint
            onTriggered: bar.win.printMemo()
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: qsTr("Close")
            shortcut: "Ctrl+W"
            onTriggered: bar.win.requestClose()
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: qsTr("Delete Memo…")
            shortcut: "Ctrl+Shift+Backspace"
            onTriggered: bar.win.requestDelete()
        }
    }

    Platform.Menu {
        title: qsTr("Edit")

        Platform.MenuItem {
            text: qsTr("Undo")
            shortcut: StandardKey.Undo
            enabled: bar.expanded && bar.editor.canUndo
            onTriggered: bar.editor.undo()
        }
        Platform.MenuItem {
            text: qsTr("Redo")
            shortcut: StandardKey.Redo
            enabled: bar.expanded && bar.editor.canRedo
            onTriggered: bar.editor.redo()
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: qsTr("Cut")
            shortcut: StandardKey.Cut
            enabled: bar.expanded && bar.editor.selectedText !== ""
            onTriggered: bar.editor.cut()
        }
        Platform.MenuItem {
            text: qsTr("Copy")
            shortcut: StandardKey.Copy
            enabled: bar.expanded && bar.editor.selectedText !== ""
            onTriggered: bar.editor.copy()
        }
        // The only paste is plain text (ADR-0051 D-4).
        Platform.MenuItem {
            text: qsTr("Paste")
            shortcut: StandardKey.Paste
            enabled: bar.expanded
            onTriggered: bar.win.paste()
        }
        Platform.MenuItem {
            text: qsTr("Select All")
            shortcut: StandardKey.SelectAll
            enabled: bar.expanded
            onTriggered: bar.editor.selectAll()
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: qsTr("Emoji & Characters…").replace("&", "&&")
            enabled: bar.expanded
            onTriggered: bar.win.backend.openEmojiPanel()
        }
    }

    Platform.Menu {
        title: qsTr("Font")

        Platform.MenuItem {
            text: qsTr("Bold")
            shortcut: "Ctrl+B"
            enabled: bar.expanded
            onTriggered: bar.win.bold()
        }
        Platform.MenuItem {
            text: qsTr("Italic")
            shortcut: "Ctrl+I"
            enabled: bar.expanded
            onTriggered: bar.win.italic()
        }
        Platform.MenuItem {
            text: qsTr("Underline")
            shortcut: "Ctrl+U"
            enabled: bar.expanded
            onTriggered: bar.win.underline()
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: qsTr("Bigger")
            shortcut: "Ctrl++"
            enabled: bar.expanded
            onTriggered: bar.win.bigger()
        }
        Platform.MenuItem {
            text: qsTr("Smaller")
            shortcut: "Ctrl+-"
            enabled: bar.expanded
            onTriggered: bar.win.smaller()
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: qsTr("Bulleted List")
            shortcut: "Ctrl+Shift+7"
            enabled: bar.expanded
            onTriggered: bar.win.toggleList()
        }
    }

    Platform.Menu {
        title: qsTr("Colour")

        Platform.MenuItem {
            text: qsTr("Gold")
            shortcut: MemoLogic.colorShortcut(0)
            checkable: true
            checked: bar.win.colorName === "gold"
            onTriggered: {
                checked = Qt.binding(() => bar.win.colorName === "gold");
                bar.win.setColor("gold");
            }
        }
        Platform.MenuItem {
            text: qsTr("Sage")
            shortcut: MemoLogic.colorShortcut(1)
            checkable: true
            checked: bar.win.colorName === "sage"
            onTriggered: {
                checked = Qt.binding(() => bar.win.colorName === "sage");
                bar.win.setColor("sage");
            }
        }
        Platform.MenuItem {
            text: qsTr("Lichen")
            shortcut: MemoLogic.colorShortcut(2)
            checkable: true
            checked: bar.win.colorName === "lichen"
            onTriggered: {
                checked = Qt.binding(() => bar.win.colorName === "lichen");
                bar.win.setColor("lichen");
            }
        }
        Platform.MenuItem {
            text: qsTr("Lake")
            shortcut: MemoLogic.colorShortcut(3)
            checkable: true
            checked: bar.win.colorName === "lake"
            onTriggered: {
                checked = Qt.binding(() => bar.win.colorName === "lake");
                bar.win.setColor("lake");
            }
        }
        Platform.MenuItem {
            text: qsTr("Earth")
            shortcut: MemoLogic.colorShortcut(4)
            checkable: true
            checked: bar.win.colorName === "earth"
            onTriggered: {
                checked = Qt.binding(() => bar.win.colorName === "earth");
                bar.win.setColor("earth");
            }
        }
        Platform.MenuItem {
            text: qsTr("Light")
            shortcut: MemoLogic.colorShortcut(5)
            checkable: true
            checked: bar.win.colorName === "light"
            onTriggered: {
                checked = Qt.binding(() => bar.win.colorName === "light");
                bar.win.setColor("light");
            }
        }
    }

    Platform.Menu {
        title: qsTr("Note")

        Platform.MenuItem {
            text: qsTr("Translucent")
            shortcut: "Ctrl+Alt+T"
            checkable: true
            checked: bar.win.translucent
            onTriggered: {
                checked = Qt.binding(() => bar.win.translucent);
                bar.win.toggleTranslucent();
            }
        }
        Platform.MenuItem {
            text: bar.win.collapsed ? qsTr("Expand") : qsTr("Collapse")
            shortcut: "Ctrl+Alt+C"
            onTriggered: bar.win.toggleCollapsed()
        }
    }
}
