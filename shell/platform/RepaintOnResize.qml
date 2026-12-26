import QtQuick
import QtQuick.Window
import Grassfield.Ui

// Asks its window for a frame more after the window changed its size or its scale. A layer surface or a popup that is resized, or mapped
// before the compositor told it its scale, can commit its last picture for the size before: nothing else in the scene changes, so nothing
// draws it again, and it stays small in a corner of its place (audit of 2026-12-25: the wallpaper after two display changes in a row, a
// widget after a move, the desktop's menu). One frame in the next turn, one more a moment later, when the compositor has answered; none
// at rest. For any window whose surface changes size: put one in its content.
Item {
    id: root

    readonly property var host: root.Window.window
    // What the last picture was drawn for.
    readonly property string shape: root.host ? root.host.width + "x" + root.host.height + "@" + PixelGrid.ratio(root.host, Screen.devicePixelRatio) : ""

    visible: false
    onShapeChanged: {
        if (root.shape === "")
            return;
        Qt.callLater(root.draw);
        again.restart();
    }

    function draw(): void {
        if (root.host && root.host.visible)
            root.host.update();
    }

    Timer {
        id: again
        interval: Tokens.motionRepaintDelay
        onTriggered: root.draw()
    }
}
