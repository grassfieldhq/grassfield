pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Quickshell.Io
import Grassfield.Ui
import qs.lib
import qs.platform
import qs.services
import "../services/PopupKinds.js" as PopupKinds

// Keyboard Shortcuts (Super+/, the Grassfield menu; docs/specs/menubar.md): every key of the session, by group, with a search
// field. The keys are read from the session's own bindings files and the person's changes to them (Settings > Keyboard), so the
// sheet cannot name a key that does something else.
Dialog {
    id: root

    title: qsTr("Keyboard Shortcuts")
    message: qsTr("Super with a letter is the command of the app in front: Super+S saves, Super+F finds.")
    sheet: true
    panelWidth: Tokens.panelShortcutsWidth
    onRejected: Popups.close()

    // The installed session keeps hypr/ beside shell/ (/usr/share/grassfield), the repository under config/.
    readonly property string folder: Mode.shellDir + (Mode.dev ? "/../config/hypr/grassfield/" : "/../hypr/grassfield/")

    FileView {
        id: bindingsFile
        path: root.folder + "bindings.lua"
        blockLoading: true
        printErrors: false
    }

    // The keys that reach the app in front (word and line navigation, Super with a letter).
    FileView {
        id: forwardingFile
        path: root.folder + "forwarding.lua"
        blockLoading: true
        printErrors: false
    }

    // What the sheet is tall without its list (constant once laid out): the list gives way on a small screen, the sheet stays
    // between the menu bar and the bottom edge.
    property real chrome: 0
    onHeightChanged: root.chrome = root.height - list.listHeight

    content: [
        ShortcutList {
            id: list
            listHeight: PopupKinds.listRoom({wanted: Tokens.panelShortcutsListHeight, least: Tokens.menuItemHeight * 4, output: root.Window.height > 0 ? root.Window.height : Infinity, bar: Tokens.menubarHeight, margin: Tokens.panelPopupMargin, chrome: root.chrome})
            width: parent.width
            focus: true
            shortcuts: OwnShortcuts.shown(Bindings.parse(bindingsFile.text() + "\n" + forwardingFile.text()), SessionConfig.ownShortcuts)
        }
    ]

    buttons: [
        Button {
            text: qsTr("Done")
            primary: true
            onClicked: Popups.close()
        }
    ]
}
