pragma ComponentBehavior: Bound
import qs.dock
import qs.overlay.controlcenter
import qs.services
import QtQuick
import Grassfield.Ui
import "../../desktop/IconsLogic.js" as Icons

// The files held in the menu bar (HeldFiles), in their activity's details: the pictures of the first ones and the name of a file alone. A
// drag takes them all back, to any folder or app; a click opens the one under the pointer.
Row {
    id: root

    // In the overlay's popover, which leaves while a file is dragged out; false in the menu bar's capsule.
    property bool inOverlay: false
    // One was opened: what shows them can go.
    signal opened
    readonly property int most: Math.floor((root.width + root.spacing) / (Tokens.ongoingFileSize + root.spacing))

    spacing: Tokens.spacingSm

    Repeater {
        model: root.visible ? HeldFiles.paths.slice(0, root.most) : []

        delegate: StackItemArea {
            id: file

            required property string modelData
            readonly property string name: file.modelData.slice(file.modelData.lastIndexOf("/") + 1)

            function open(): void {
                Apps.openDetached(["gio", "open", Icons.uriList([file.modelData]).trim()]);
                root.opened();
            }

            objectName: "heldFile"
            width: Tokens.ongoingFileSize
            height: width
            uri: Icons.uriList(HeldFiles.paths).trim()
            picture: icon
            inOverlay: root.inOverlay
            activeFocusOnTab: true
            Accessible.role: Accessible.Button  // button-ok: a file held, which opens
            Accessible.name: DisplayName.text(file.name)
            Accessible.onPressAction: file.open()
            onClicked: file.open()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    file.open();
                    event.accepted = true;
                }
            }
            onTaken: HeldFiles.release()
            onOutChanged: HeldFiles.dragging = file.out
            Component.onDestruction: {
                if (file.out)
                    HeldFiles.dragging = false;
            }

            KeyFocus {
                id: keyFocus
                pointer: Popups.openedByPointer
            }
            FocusRing {
                visible: keyFocus.active
            }

            StackIcon {
                id: icon
                path: file.modelData
                size: Tokens.ongoingFileSize
            }
        }
    }

    Label {
        id: alone
        anchors.verticalCenter: parent.verticalCenter
        visible: HeldFiles.paths.length === 1
        width: root.width - Tokens.ongoingFileSize - root.spacing
        text: alone.visible ? DisplayName.text(HeldFiles.paths[0].slice(HeldFiles.paths[0].lastIndexOf("/") + 1)) : ""
    }
}
