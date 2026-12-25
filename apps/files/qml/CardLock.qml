import QtQuick
import Grassfield.Ui

// The closed padlock of a card's Sharing & Permissions (InfoWindow, SharedInfoWindow) with why nothing can be changed here.
Row {
    id: root
    objectName: "cardLock"

    property string reason: ""

    spacing: Tokens.spacingSm

    Icon {
        name: "lock"
        size: Tokens.menuIconSize
        color: Appearance.windowSecondary
    }

    Text {
        textFormat: Text.PlainText
        width: parent.width - Tokens.menuIconSize - Tokens.spacingSm
        text: root.reason
        wrapMode: Text.Wrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyCaptionLineHeight
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
    }
}
