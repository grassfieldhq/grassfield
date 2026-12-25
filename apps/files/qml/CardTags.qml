import QtQuick
import Grassfield.Ui

// The colour tags of a card (InfoWindow, SharedInfoWindow): a click adds or removes one (user.xdg.tags). Items that can't carry
// tags (remote, in the Trash, links, volumes without extended attributes) show the row disabled, the reason under it and in a
// tooltip.
Item {
    id: root

    property real labelWidth: 0
    readonly property real labelImplicitWidth: tagLabel.implicitWidth
    // Why the tags can't be changed, "" when they can.
    property string reason: ""
    // Every tag by name, those of other applications too (the swatches show the colour ones).
    property string names: ""
    // TagColors.swatches().
    property var model: []

    signal chosen(int index)

    // The discs beside their label when they fit, else under it: the last one was cut by the window's edge.
    readonly property bool below: root.width > 0 && root.labelWidth + Tokens.spacingSm + tagSwatches.swatchesWidth > root.width

    height: tagSwatches.y + tagSwatches.implicitHeight
    Accessible.role: Accessible.Grouping
    Accessible.name: tagLabel.text

    ElidedText {
        id: tagLabel
        textFormat: Text.PlainText
        width: root.labelWidth
        y: Tokens.spacingXs
        horizontalAlignment: root.below ? Text.AlignLeft : Text.AlignRight
        text: qsTr("Tags:")
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
    }

    SwatchRow {
        id: tagSwatches
        objectName: "cardTags"
        x: (root.below ? 0 : root.labelWidth + Tokens.spacingSm) - Tokens.menuItemPadding
        y: root.below ? tagLabel.y + tagLabel.implicitHeight : 0
        width: parent.width - x
        enabled: root.reason === ""
        activeFocusOnTab: enabled
        caption: root.reason === "" ? root.names : root.names === "" ? root.reason : qsTr("%1 (%2)").arg(root.names).arg(root.reason)
        accessibleName: qsTr("Tags")
        model: root.model
        onChosen: index => root.chosen(index)
    }

    HoverHandler {
        id: tagHover
    }

    Tooltip {
        text: root.reason
        shown: tagHover.hovered && root.reason !== ""
        x: tagSwatches.x
        y: -height - Tokens.spacingXs
        z: 1
    }
}
