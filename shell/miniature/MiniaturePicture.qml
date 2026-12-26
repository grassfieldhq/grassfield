pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Wayland
import Grassfield.Ui
import qs.services
import "../services/MiniaturesLogic.js" as Logic

// What a live miniature shows: the picture of its window, or of the part of it, as Hyprland captures it each time the window changes.
// The app's icon until the first picture is there.
Item {
    id: root

    // Miniatures' entry, and whether its window is read at all.
    required property var entry
    property bool reading: false
    readonly property ScreencopyView capture: view.item as ScreencopyView
    readonly property bool shows: root.capture !== null && root.capture.hasContent

    readonly property var fit: Logic.fitted(root.entry.windowWidth, root.entry.windowHeight, root.entry.part, {w: root.width, h: root.height})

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
                live: true
                paintCursor: false
                onSourceSizeChanged: Miniatures.windowResized(root.entry, shot.sourceSize.width, shot.sourceSize.height)
            }
        }
    }
}
