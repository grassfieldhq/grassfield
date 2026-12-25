import QtQuick
import Grassfield.Ui

// The end of a pane whose settings are Grassfield's own (Restore.js): Restore Original Settings… while one of them is not as it was at
// first (Main.qml asks before), then, once they are back, the sentence that says so with Undo beside it. Nothing while the pane is as
// it came: there is nothing to bring back.
Item {
    id: root

    // The pane has a setting that was changed; the last restoring of the pane can be undone.
    property bool changed: false
    property bool undoable: false
    // General speaks for every pane.
    property bool everything: false
    readonly property bool shown: root.changed || root.undoable

    signal restoreRequested
    signal undoRequested

    visible: root.shown
    implicitHeight: root.shown ? foot.implicitHeight : 0
    height: implicitHeight

    Flow {
        id: foot
        width: parent.width
        layoutDirection: Qt.RightToLeft
        spacing: Tokens.spacingSm

        Button {
            id: button
            objectName: "restoreButton"
            push: true
            text: !root.changed ? qsTr("Undo") : root.everything ? qsTr("Restore All Original Settings…") : qsTr("Restore Original Settings…")
            onClicked: root.changed ? root.restoreRequested() : root.undoRequested()
        }

        Text {
            objectName: "restoredNote"
            visible: !root.changed
            width: Math.min(implicitWidth, parent.width)
            height: Math.max(implicitHeight, button.height)
            verticalAlignment: Text.AlignVCenter
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            text: root.everything ? qsTr("All the original settings are back.") : qsTr("The original settings are back.")
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }
    }
}
