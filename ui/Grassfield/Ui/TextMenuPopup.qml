import QtQuick
import QtQuick.Templates as T
import Grassfield.Ui

// The popup of TextMenu: a PopupMenu above the window's content that never takes the focus (the text keeps it).
T.Popup {
    id: root

    readonly property alias menu: list

    signal chosen(string id)

    width: list.width
    height: list.height
    padding: 0
    z: Number.MAX_SAFE_INTEGER
    closePolicy: T.Popup.CloseOnPressOutside
    background: Item {}

    // A Popup resizes its content item, which would replace the menu's own size bindings: the menu sits in a plain Item.
    contentItem: Item {
        implicitWidth: list.width
        implicitHeight: list.height

        PopupMenu {
            id: list
            // In a shell surface no blur region follows this popup: the menu draws its Mist opaque there.
            opaque: true
            activeFocusOnTab: false
            accessibleName: qsTr("Text")
            onActivated: item => {
                root.close();
                root.chosen(item.id);
            }
            onCloseRequested: root.close()
        }
    }
}
