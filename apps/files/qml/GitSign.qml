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

    // Over the window's content, under the sign and inside the window, as a cut name's (ElidedText); it exists only while wanted.
    Timer {
        id: linger
        interval: Appearance.duration(Tokens.motionFast)
    }

    Connections {
        target: hover
        function onHoveredChanged(): void {
            if (!hover.hovered)
                linger.restart();
        }
    }

    Loader {
        id: tip
        readonly property Item over: root.Window.contentItem ? root.Window.contentItem : root
        readonly property point below: tip.active ? root.mapToItem(tip.over, 0, root.height + Tokens.spacingXs) : Qt.point(0, 0)
        readonly property point above: tip.active ? root.mapToItem(tip.over, 0, -Tokens.spacingXs) : Qt.point(0, 0)
        parent: tip.over
        z: Number.MAX_SAFE_INTEGER
        active: hover.hovered || linger.running
        x: Math.max(0, Math.min(tip.over.width - tip.width, tip.below.x))
        y: tip.below.y + tip.height <= tip.over.height ? tip.below.y : Math.max(0, tip.above.y - tip.height)

        sourceComponent: Tooltip {
            objectName: "gitTip"
            text: root.name
            // From false once it exists: the tooltip's delay starts on the change.
            shown: hover.hovered && tip.status === Loader.Ready
        }
    }
}
