import QtQuick
import Grassfield.Ui

// One line of a card (InfoWindow, SharedInfoWindow): a label and its value, or a section header. A line without a value takes no
// room.
Item {
    id: line

    property string header: ""
    property string label: ""
    property string value: ""
    // The labels' column of the card.
    property real labelWidth: 0
    readonly property bool isHeader: line.header !== ""

    visible: line.isHeader || line.value !== ""
    // A header: spacing.md above it, then its title line; its own gap to the rows is the column's spacing.
    height: !visible ? 0 : line.isHeader ? Tokens.spacingMd + sectionHeader.height - Tokens.spacingSm
                                         : Math.max(labelText.implicitHeight, valueText.implicitHeight)
    // A header is its section header's heading; a row is read as its label and value.
    Accessible.ignored: line.isHeader
    Accessible.role: Accessible.StaticText
    Accessible.name: line.isHeader ? "" : line.label + " " + line.value

    // Grassfield.Ui's one section header (docs/design-system.md section 12.21) from the content's leading edge.
    SectionHeader {
        id: sectionHeader
        objectName: "infoSectionHeader"
        visible: line.isHeader
        y: Tokens.spacingMd
        width: parent.width
        text: line.header
    }

    // Labels align with the first value line; a cut label shows its whole text in the tooltip (R-8.5; UI audit
    // of 2026-12-12, T11).
    ElidedText {
        id: labelText
        textFormat: Text.PlainText
        visible: !line.isHeader
        width: line.labelWidth
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideRight
        text: line.label
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.weight: Tokens.typographySmallWeight
    }

    Text {
        id: valueText
        textFormat: Text.PlainText
        visible: !line.isHeader
        x: line.labelWidth + Tokens.spacingSm
        width: parent.width - x
        text: line.value
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyCaptionLineHeight
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
    }
}
