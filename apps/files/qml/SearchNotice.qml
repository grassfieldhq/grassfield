import QtQuick
import Grassfield.Ui

// What a finished search could not look at, above the results it found (R-6.13.3; ADR-0027, amendment 1): one sentence with what
// to do (FolderModel.searchLack). No height when the answer is complete; an empty view says it itself (FolderState).
Item {
    id: root

    property var model: null
    readonly property string text: root.model && root.model.isSearch && root.model.count > 0 && !root.model.loading ? (root.model.searchLack ?? "") : ""

    objectName: "searchNotice"
    visible: root.text !== ""
    height: visible ? sentence.implicitHeight + 2 * Tokens.spacingSm : 0
    Accessible.role: Accessible.AlertMessage
    Accessible.name: root.text

    Icon {
        id: sign
        x: Tokens.spacingMd
        y: Tokens.spacingSm + (Tokens.typographyCaptionLineHeight - height) / 2
        name: "info"
        size: Tokens.menuIconSize
        color: Appearance.windowSecondary
    }

    Text {
        id: sentence
        textFormat: Text.PlainText
        x: sign.x + sign.width + Tokens.spacingSm
        y: Tokens.spacingSm
        width: parent.width - x - Tokens.spacingMd
        text: root.text
        wrapMode: Text.WordWrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyCaptionLineHeight
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        Accessible.ignored: true
    }
}
