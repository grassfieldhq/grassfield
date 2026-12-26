pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui
import qs.platform
import qs.services
import "../services/PopupKinds.js" as PopupKinds

// Keyboard Shortcuts (Super+/, the Grassfield menu; docs/specs/shortcuts.md): every key of the session, by group, with a search
// field. The compositor gives the keys it really has, named as they are printed on the keyboard in use, with the person's own changes
// (Settings > Keyboard, ADR-0083), so the sheet cannot name a key that does nothing or something else.
Dialog {
    id: root

    title: qsTr("Keyboard Shortcuts")
    message: qsTr("Super with a letter is the command of the app in front: Super+S saves, Super+F finds.")
    sheet: true
    panelWidth: Tokens.panelShortcutsWidth
    onRejected: Popups.close()

    SessionKeys {
        id: session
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
            waiting: !session.answered
            shortcuts: session.list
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
