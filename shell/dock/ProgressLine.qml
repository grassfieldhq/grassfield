import QtQuick
import QtQuick.Window
import Grassfield.Ui

// How far something is on a Dock tile (LauncherEntry, R-4.2.7; a copy into a folder): the horizon line near the bottom of the icon
// (owner decision Q-53, docs/design-system.md section 12.22), on a plate of the appearance's fill colour at
// dock.progressTrackOpacity so the line reads over any icon. The host anchors it to the icon's sides and foot and says the percentage
// in the tile's name and tooltip (Q-53: never the line alone).
Rectangle {
    id: root
    objectName: "dockProgress"

    // 0..1; below 0 for nothing.
    property real value: -1
    readonly property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    visible: root.value >= 0
    // Whole device pixels (PixelGrid; P9): 5 x inset 6 were 6.25 and 7.5 device px at 1.25.
    height: PixelGrid.stroke(Tokens.dockProgressHeight, root.pixelRatio)
    radius: height / 2
    anchors.leftMargin: PixelGrid.snap(Tokens.dockProgressInset, root.pixelRatio)
    anchors.rightMargin: PixelGrid.snap(Tokens.dockProgressInset, root.pixelRatio)
    anchors.bottomMargin: PixelGrid.snap(Tokens.dockProgressBottomOffset, root.pixelRatio)
    color: Appearance.withAlpha(Appearance.colors.fill, Tokens.dockProgressTrackOpacity)

    HorizonProgress {
        objectName: "dockProgressLine"
        anchors.verticalCenter: parent.verticalCenter
        x: parent.radius
        width: parent.width - 2 * parent.radius
        value: Math.max(0, root.value)
        Accessible.ignored: true
    }
}
