pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import Quickshell.Wayland
import Grassfield.Ui
import "../services/MiniaturesLogic.js" as Logic

// What a live miniature shows: the picture of its window, or of the part of it, as Hyprland captures it. The app's icon until the first
// picture is there.
// Hyprland answers a capture at the display's next frame, whether the window changed or not, and a picture that comes draws the
// miniature again, which is one more frame: a view that asks at once (ScreencopyView.live) keeps the display drawing for as long as it
// is open. So the pictures are asked for at the miniature's own pace, after that frame; the one asked for while nothing is drawn
// waits for the next change (VQ-054).
Item {
    id: root

    // Miniatures' entry, and whether its window is read at all.
    required property var entry
    property bool reading: false
    readonly property ScreencopyView capture: view.item as ScreencopyView
    readonly property bool shows: root.capture !== null && root.capture.hasContent

    readonly property var fit: Logic.fitted(root.entry.windowWidth, root.entry.windowHeight, root.entry.part, {w: root.width, h: root.height})

    Timer {
        interval: Tokens.miniatureIntervalMs
        running: root.shows
        repeat: true
        onTriggered: root.capture.captureFrame()
    }
    // A change that fell between a picture and the next request shows at the display's next frame: one is made now and then, by drawing
    // the miniature again (a point under it all changes its colour).
    Timer {
        interval: Tokens.miniatureRestIntervalMs
        running: root.shows
        repeat: true
        onTriggered: point.turn = !point.turn
    }
    Rectangle {
        id: point
        property bool turn: false
        width: 1
        height: 1
        color: point.turn ? Appearance.colors.materialTint : Appearance.colors.materialBorder
    }

    // Opaque: a translucent window's picture would show the desktop through it.
    Rectangle {
        anchors.fill: parent
        color: Appearance.withAlpha(Appearance.colors.materialTint, 1)
    }

    TintedIcon {
        readonly property var app: Apps.lookup(root.entry.toplevel ? root.entry.toplevel.appId : "")

        anchors.centerIn: parent
        visible: !root.shows
        size: Math.min(Tokens.panelSharePickerIconSize, root.height - 2 * Tokens.spacingXs)
        source: ThemeIcons.appIcon(app ? app.icon : "", "application-x-executable")
        asynchronous: true
    }

    Item {
        x: root.fit.clip.x
        y: root.fit.clip.y
        width: root.fit.clip.w
        height: root.fit.clip.h
        clip: true

        Loader {
            id: view
            x: root.fit.view.x
            y: root.fit.view.y
            width: root.fit.view.w
            height: root.fit.view.h
            active: root.reading && root.entry.toplevel !== null

            sourceComponent: ScreencopyView {
                id: shot
                captureSource: root.entry.toplevel
                live: false
                paintCursor: false
                onSourceSizeChanged: Miniatures.windowResized(root.entry, shot.sourceSize.width, shot.sourceSize.height)
            }
        }
    }
}
