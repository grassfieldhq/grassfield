import QtQuick
import Grassfield.Ui

// What was just done with the file, for a moment, over the foot of the view (docs/specs/preview.md P15, P16): "Copied", the name of a
// copy. Nothing waits for an answer.
Item {
    id: root

    property string text: ""
    property real maximumWidth: 0

    visible: root.text !== ""
    width: Math.min(words.implicitWidth + 2 * Tokens.spacingLg, root.maximumWidth)
    height: Tokens.toolbarCapsule

    Material {
        mistClass: "panel"
        anchors.fill: parent
        radius: height / 2
    }
    ElidedText {
        id: words
        anchors.fill: parent
        anchors.leftMargin: Tokens.spacingLg
        anchors.rightMargin: Tokens.spacingLg
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideMiddle
        textFormat: Text.PlainText
        text: root.text
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        Accessible.role: Accessible.AlertMessage
        Accessible.name: text
    }
}
