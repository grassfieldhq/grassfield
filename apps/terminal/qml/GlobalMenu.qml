pragma ComponentBehavior: Bound
import QtQuick
import Qt.labs.platform as Platform

// A window's menus in the global menu bar (docs/specs/terminal.md TM30; ADR-0008), exported by Qt through DBusMenu while the registrar is
// there: File, Edit, View, Panes. The app menu and Window are the shell's (T0). Every item is an action of Commands.js, with the
// keys it has now; the keys themselves are answered before a menu could be (src/keys.h).
Platform.MenuBar {
    id: bar

    // TerminalWindow.qml.
    required property var win

    component Action: Platform.MenuItem {
        id: item

        required property string action

        text: bar.win.manager.nameOf(item.action)
        shortcut: bar.win.manager.bindings[item.action][0] ?? ""
        enabled: !bar.win.asking && bar.win.can(item.action)
        onTriggered: bar.win.run(item.action)
    }

    Platform.Menu {
        title: qsTr("File")

        Action { action: "new-window" }
        Action { action: "new-tab" }
        Platform.MenuSeparator {}
        Action { action: "rename-tab" }
        Action { action: "print" }
        Action { action: "settings" }
        Platform.MenuSeparator {}
        Action { action: "close-pane" }
        Action { action: "quit" }
    }

    Platform.Menu {
        title: qsTr("Edit")

        Action { action: "copy" }
        Action { action: "copy-colors" }
        Action { action: "paste" }
        Platform.MenuSeparator {}
        Action { action: "select-all" }
        Action { action: "select-output" }
        Platform.MenuSeparator {}
        Action { action: "find" }
        Action { action: "find-next" }
        Action { action: "find-previous" }
        Platform.MenuSeparator {}
        Action { action: "clear" }
    }

    Platform.Menu {
        title: qsTr("View")

        Action { action: "command-palette" }
        Platform.MenuSeparator {}
        Action { action: "bigger" }
        Action { action: "smaller" }
        Action { action: "actual-size" }
        Platform.MenuSeparator {}
        Action { action: "previous-prompt" }
        Action { action: "next-prompt" }
        Action { action: "scroll-top" }
        Action { action: "scroll-bottom" }
        Platform.MenuSeparator {}
        Action { action: "previous-tab" }
        Action { action: "next-tab" }
    }

    Platform.Menu {
        title: qsTr("Panes")

        Action { action: "split-right" }
        Action { action: "split-down" }
        Platform.MenuSeparator {}
        Action {
            action: "zoom-pane"
            checkable: true
            checked: bar.win.tab?.zoomed ?? false
            onTriggered: checked = Qt.binding(() => bar.win.tab?.zoomed ?? false)
        }
        Action { action: "equalize-panes" }
        Platform.MenuSeparator {}
        Action { action: "pane-left" }
        Action { action: "pane-right" }
        Action { action: "pane-up" }
        Action { action: "pane-down" }
    }
}
