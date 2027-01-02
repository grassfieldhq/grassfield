import QtQuick
import QtQuick.Window
import Grassfield.Ui

// One row of a PanelGroup: its title (and a line under it) at the leading edge, its control at the trailing edge, a hairline above every row
// but the first one shown.
Item {
    id: row

    property string title: ""
    property string subtitle: ""
    default property alias control: slot.data
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    width: parent ? parent.width : 0
    implicitHeight: Math.max(Tokens.filesPrintRowHeight, labels.implicitHeight + 2 * Tokens.spacingSm, slot.implicitHeight + 2 * Tokens.spacingXs)
    Accessible.role: Accessible.Grouping
    Accessible.name: row.title

    Rectangle {
        visible: !row.Positioner.isFirstItem
        x: Tokens.filesPrintRowInset
        width: parent.width - 2 * Tokens.filesPrintRowInset
        height: PixelGrid.stroke(Tokens.appsBorderWidth, row.pixelRatio)
        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    Column {
        id: labels
        anchors.left: parent.left
        anchors.leftMargin: Tokens.filesPrintRowInset
        anchors.right: slot.left
        anchors.rightMargin: Tokens.spacingLg
        // On the grid of pixels, as a Settings row: the centre of an odd line in an even row put the title a pixel over its control's text.
        y: PixelGrid.snap((row.height - height) / 2, row.pixelRatio)

        Text {
            width: parent.width
            textFormat: Text.PlainText
            text: row.title
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
        }

        Text {
            width: parent.width
            visible: row.subtitle !== ""
            textFormat: Text.PlainText
            text: row.subtitle
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }
    }

    Row {
        id: slot
        anchors.right: parent.right
        anchors.rightMargin: Tokens.filesPrintRowInset
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.spacingSm
    }
}
