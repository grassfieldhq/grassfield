import QtQuick

// The one drop target of every surface (Files, the Dock, the Overview, Plateaus, the desktop; docs/design-system.md section 12,
// Drop target; the UI audit of 2026-12-10, 10.6): the selection ring outside the target's shape, so the target keeps its size,
// in the horizon line's colour, fading in and out on motion.fast (a fade within motion.reducedMax under Reduce Motion). A target
// that does not take the drag over it (a read-only folder, a file on the Dock's app side) shows the ring in the secondary colour
// with a no-entry mark at its corner: a refusal is told by shape, not colour alone (R-8.4). Put it inside the target's item.
Item {
    id: root

    // A drop would land here.
    property bool active: false
    // A drag is over the target and it does not take that drag.
    property bool refused: false
    // The target's own corner; the ring's corner stays concentric with it.
    property real shapeRadius: 0

    // The window's device pixels per logical pixel (PixelGrid, ADR-0073): the ring and its gap are whole device pixels.
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real ringWidth: PixelGrid.stroke(Tokens.dropRingWidth, root.pixelRatio)
    readonly property real outset: root.ringWidth + PixelGrid.stroke(Tokens.dropRingGap, root.pixelRatio)
    readonly property bool shown: root.active || root.refused
    // What it said last, which it keeps while it fades out: a refusal never turns into the colour of a welcome.
    property bool saidNo: false
    function say(): void {
        if (root.active || root.refused)
            root.saidNo = root.refused;
    }
    onActiveChanged: root.say()
    onRefusedChanged: root.say()

    anchors.fill: parent
    z: 1

    Rectangle {
        objectName: "dropRing"
        anchors.fill: parent
        anchors.margins: -root.outset
        radius: root.shapeRadius > 0 ? root.shapeRadius + root.outset : 0
        color: "transparent"
        border.width: root.ringWidth
        border.color: root.saidNo ? Appearance.windowSecondary : Appearance.colors.accentLine
        opacity: root.shown ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
    }

    // The no-entry mark: a circle crossed by one bar, at the ring's top-right corner.
    Item {
        objectName: "dropRefusedMark"
        width: Tokens.dropMarkSize
        height: Tokens.dropMarkSize
        x: parent.width + root.outset - width / 2
        y: -root.outset - height / 2
        visible: root.refused
        Accessible.role: Accessible.Indicator
        Accessible.name: qsTr("Can’t drop here")

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Appearance.colors.windowBackground
            border.width: Tokens.dropMarkStroke
            border.color: Appearance.windowSecondary
        }

        Rectangle {
            anchors.centerIn: parent
            width: parent.width - 2 * Tokens.dropMarkStroke
            height: Tokens.dropMarkStroke
            rotation: -45
            color: Appearance.windowSecondary
        }
    }
}
