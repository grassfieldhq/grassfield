import QtQuick
import Grassfield.Ui

// The field under a thread and its button: Return sends, Shift+Return starts a line (as the answer field of a notification sends with
// Return). It grows with its text (TextArea).
Item {
    id: root

    property alias text: field.text
    readonly property alias editor: field.editor
    // The message can be given to the phone now.
    property bool ready: true
    property string placeholder: ""

    signal sent(string text)
    signal edited(var editor)

    readonly property bool sendable: root.ready && field.text.trim() !== ""

    implicitHeight: field.implicitHeight

    function send(): void {
        if (!root.sendable)
            return;
        const text = field.text;
        field.editor.clear();
        root.sent(text);
    }

    TextArea {
        id: field
        objectName: "messageField"
        anchors.left: parent.left
        anchors.right: button.left
        anchors.rightMargin: Tokens.spacingSm
        height: parent.height
        enabled: root.ready
        maximumTextHeight: Tokens.messagesFieldMaxHeight
        placeholderText: root.placeholder
        onAccepted: root.send()

        Connections {
            target: field.editor
            function onActiveFocusChanged(): void {
                if (field.editor.activeFocus)
                    root.edited(field.editor);
            }
        }
    }

    ToolButton {
        id: button
        objectName: "send"
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        // Centred on a field of one line; it stays there while the field grows.
        anchors.bottomMargin: Math.max(0, (Tokens.typographyBodyLineHeight + 2 * Tokens.spacingSm - height) / 2)
        enabled: root.sendable
        iconName: "paperplane"
        accessibleName: qsTr("Send")
        onClicked: {
            root.send();
            field.editor.forceActiveFocus();
        }
    }
}
