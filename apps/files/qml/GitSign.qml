pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// What Git says of an item (ADR-0091; docs/specs/files.md, "Git"): a symbol, and its name in a tooltip and in what the item is called
// to a screen reader, never a colour alone (R-6.13.14). In a row it stands at the end of the name's room; over an icon it is on a small
// plate of the window's colour, which any picture leaves readable. Made only for the items that have one.
Item {
    id: root

    property string sign: ""
    property string name: ""
    property bool plate: false
    property color color: Appearance.windowSecondary

    // The window's device pixels per logical pixel, and a rule in whole device pixels (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real side: root.plate ? PixelGrid.snap(Tokens.filesGitPlateSize, root.pixelRatio) : symbol.width

    implicitWidth: root.side
    implicitHeight: root.side
    Accessible.ignored: true

    Rectangle {
        anchors.fill: parent
        visible: root.plate
        radius: width / 2
        color: Appearance.windowFill
        border.width: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
        border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    Icon {
        id: symbol
        anchors.centerIn: parent
        name: root.sign
        size: Tokens.filesListIconSize
        // Beside the name in a row, whose text follows Text Size; the plate's size is the icon's business.
        followsText: !root.plate
        color: root.plate ? Appearance.colors.text : root.color
    }

    HoverHandler {
        id: hover
    }

    SignTip {
        sign: root
        text: root.name
        wanted: hover.hovered
        tipName: "gitTip"
    }
}
