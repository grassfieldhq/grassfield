pragma ComponentBehavior: Bound
import QtQuick
import Qt.labs.platform as Platform

// The window's menus in the global menu bar (T1: ADR-0008), exported by Qt through DBusMenu; Main.qml creates it only while the
// registrar is there. Every item runs the same action as the window's own controls and keys.
Platform.MenuBar {
    id: bar

    // Main.qml.
    required property var win
    // The text that has the keyboard (the field, the search, the recipient, a message's words), or null.
    readonly property var editor: bar.win.editor

    Platform.Menu {
        title: qsTr("File")

        Platform.MenuItem {
            text: qsTr("New Message")
            shortcut: "Ctrl+N"
            enabled: bar.win.ready
            onTriggered: bar.win.compose()
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: qsTr("Close Window")
            shortcut: "Ctrl+W"
            onTriggered: bar.win.close()
        }
    }

    Platform.Menu {
        title: qsTr("Edit")

        Platform.MenuItem {
            text: qsTr("Undo")
            shortcut: StandardKey.Undo
            enabled: bar.editor !== null && !bar.editor.readOnly && bar.editor.canUndo
            onTriggered: bar.editor.undo()
        }
        Platform.MenuItem {
            text: qsTr("Redo")
            shortcut: StandardKey.Redo
            enabled: bar.editor !== null && !bar.editor.readOnly && bar.editor.canRedo
            onTriggered: bar.editor.redo()
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: qsTr("Cut")
            shortcut: StandardKey.Cut
            enabled: bar.editor !== null && !bar.editor.readOnly && bar.editor.selectedText !== ""
            onTriggered: bar.editor.cut()
        }
        Platform.MenuItem {
            text: qsTr("Copy")
            shortcut: StandardKey.Copy
            enabled: bar.editor !== null && bar.editor.selectedText !== ""
            onTriggered: bar.editor.copy()
        }
        Platform.MenuItem {
            text: qsTr("Paste")
            shortcut: StandardKey.Paste
            enabled: bar.editor !== null && !bar.editor.readOnly
            onTriggered: bar.editor.paste()
        }
        Platform.MenuItem {
            text: qsTr("Select All")
            shortcut: StandardKey.SelectAll
            enabled: bar.editor !== null
            onTriggered: bar.editor.selectAll()
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: qsTr("Find a Conversation")
            shortcut: "Ctrl+F"
            enabled: bar.win.ready
            onTriggered: bar.win.find()
        }
    }
}
