pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The comment of a card (InfoWindow; user.xdg.comment, docs/specs/files.md "Comments"): a field of a few lines that grows with
// what is typed, then scrolls. What was typed is kept when the field loses the keyboard, with Ctrl+Return, and when the card
// closes; Esc puts back what the item has. An item that can't carry one shows the field read-only, with the reason.
Item {
    id: root

    property real labelWidth: 0
    readonly property real labelImplicitWidth: label.implicitWidth
    // The item's comment as it is stored, and why it can't be changed ("" when it can).
    property string comment: ""
    property string reason: ""
    // What the field started from, and whether something was typed since that is not kept yet.
    property string shown: ""
    readonly property bool changed: field.text.trim() !== root.shown.trim()

    // The text typed is to be kept: answers whether it was (`keep` returns false when it could not be written).
    property var keep: text => true

    // Under its label when the column left beside it is too narrow to write in, like the tags.
    readonly property bool below: root.width - root.labelWidth - Tokens.spacingSm < Tokens.filesCardCommentMinWidth

    // Keeps what was typed. A refusal leaves the text in the field: nothing is lost.
    function commit(): bool {
        if (root.reason !== "" || !root.changed)
            return true;
        if (root.keep(field.text) !== true)
            return false;
        root.shown = field.text;
        return true;
    }

    function restore(): void {
        root.shown = root.comment;
        field.text = root.comment;
    }

    // Read again (an undo, another window): what is being typed stays.
    onCommentChanged: {
        if (!root.changed)
            root.restore();
    }
    Component.onCompleted: root.restore()

    height: field.y + field.height + (why.visible ? why.implicitHeight + Tokens.spacingXs : 0)

    ElidedText {
        id: label
        textFormat: Text.PlainText
        width: root.below ? root.width : root.labelWidth
        y: Tokens.spacingXs
        horizontalAlignment: root.below ? Text.AlignLeft : Text.AlignRight
        text: qsTr("Comment:")
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.weight: Tokens.typographySmallWeight
    }

    TextArea {
        id: field
        objectName: "cardComment"
        x: root.below ? 0 : root.labelWidth + Tokens.spacingSm
        y: root.below ? label.y + label.implicitHeight + Tokens.spacingSm : 0
        width: root.width - x
        height: implicitHeight
        minimumHeight: Tokens.filesCardCommentHeight
        maximumHeight: Tokens.filesCardCommentMaxHeight
        readOnly: root.reason !== ""
        accessibleName: qsTr("Comment")
        accessibleDescription: root.reason
        onAccepted: root.commit()
        onFieldFocusedChanged: {
            if (!field.fieldFocused)
                root.commit();
        }
        // Before the card's own Esc, which closes it: only while there is something to put back.
        Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape && root.changed && !field.readOnly
        Keys.onEscapePressed: event => {
            event.accepted = root.changed && !field.readOnly;
            if (event.accepted)
                root.restore();
        }
    }

    Text {
        id: why
        visible: root.reason !== ""
        textFormat: Text.PlainText
        anchors.top: field.bottom
        anchors.topMargin: Tokens.spacingXs
        x: field.x
        width: field.width
        text: root.reason
        wrapMode: Text.Wrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyCaptionLineHeight
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
    }
}
