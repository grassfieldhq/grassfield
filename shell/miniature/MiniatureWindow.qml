pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import qs.platform
import qs.services

// One live miniature (docs/specs/window-tools.md § 2): a surface as small as it is, on the layer of the Dock, so a full-screen window
// covers it and the Overview, Search and the menus open over it. A click brings its window forward, a drag moves it, the wheel
// and its two buttons change its size, Close is at its top left. It takes no keyboard. While it is dragged the pointer is
// Hyprland's (PointerFollow): the surface moves under it.
// Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: win

    // Miniatures' entry.
    required property var modelData
    readonly property var entry: win.modelData
    readonly property bool wanted: !win.entry.leaving && !Miniatures.paused
    // Its window is read while the miniature can be seen.
    readonly property bool reading: win.wanted && !Compositor.fullscreenOn(win.entry.screenName, Compositor.topologyRevision)
    // Room for its shadow.
    readonly property int edge: Tokens.spacingLg
    readonly property Item card: plate

    screen: Miniatures.screenOf(win.entry)
    // It stays mapped a moment after its picture was unloaded: a capture torn down with its window took the shell with it.
    visible: win.screen !== null && (hold.mapped || plate.opacity > 0)
    KeyboardRelease {
        id: hold
        shown: win.wanted
    }

    anchors {
        top: true
        left: true
    }
    // qmllint disable unqualified unresolved-type
    margins.left: win.entry.at.x - win.edge
    margins.top: win.entry.at.y - win.edge
    // qmllint enable unqualified unresolved-type
    implicitWidth: win.entry.size.w + 2 * win.edge
    implicitHeight: win.entry.size.h + 2 * win.edge
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "grassfield-miniature"
    // qmllint disable missing-type
    // The shadow lets the click through; so does a miniature that leaves.
    mask: win.wanted ? body : nothing
    // qmllint enable missing-type

    Region {
        id: nothing
    }
    Region {
        id: body
        item: plate
    }

    // It fades in and out; Reduce Motion shortens the fade (motion.reducedMax).
    property bool entered: false
    Component.onCompleted: win.entered = true

    // The pointer at (x, y), layout coordinates, holds the miniature at `grip` of its corner.
    property var grip: null
    property point held: Qt.point(0, 0)
    function drag(x: real, y: real): void {
        if (!win.screen)
            return;
        const at = Qt.point(x - win.screen.x, y - win.screen.y);
        if (win.grip === null)
            win.grip = {x: at.x - win.entry.at.x, y: at.y - win.entry.at.y};
        win.held = Qt.point(x, y);
        Miniatures.moveTo(win.entry, at.x - win.grip.x, at.y - win.grip.y);
    }

    PointerFollow {
        id: follow
        active: pointer.dragging
        onMoved: (x, y) => win.drag(x, y)
        onActiveChanged: {
            if (!follow.active && win.grip !== null)
                Miniatures.dropped(win.entry, win.held.x, win.held.y, win.grip);
            win.grip = null;
        }
    }

    Item {
        id: plate

        // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
        readonly property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

        x: win.edge
        y: win.edge
        width: win.entry.size.w
        height: win.entry.size.h
        opacity: win.entered && win.wanted ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
        Accessible.role: Accessible.Button // button-ok: the miniature itself, a picture that brings its window forward
        Accessible.name: qsTr("Live miniature of %1").arg(Miniatures.nameOf(win.entry.toplevel))
        Accessible.description: qsTr("Brings the window forward")
        Accessible.onPressAction: Miniatures.bringForward(win.entry)

        // The shadow under it, and the matt edge drawn over the picture below: a floating card, the panel class
        // (docs/design-system.md section 4.3), as the capture thumbnail's.
        Material {
            id: material
            mistClass: "panel"
            anchors.fill: parent
            radius: Tokens.radiusPanel
            highlightEnabled: false
            borderEnabled: false
        }

        MiniaturePicture {
            id: content
            anchors.fill: parent
            entry: win.entry
            reading: win.reading

            // The panel's corner over the picture.
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: corners
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
        }
        Rectangle {
            id: corners
            anchors.fill: parent
            radius: Tokens.radiusPanel
            visible: false
            layer.enabled: true
        }
        Rectangle {
            anchors.fill: parent
            radius: Tokens.radiusPanel
            color: "transparent"
            border.width: material.hairline
            border.color: Appearance.withAlpha(material.mistEdgeColor, material.mistEdgeOpacity)
        }

        HoverHandler {
            id: hover
        }

        MouseArea {
            id: pointer

            property point pressedAt: Qt.point(0, 0)
            property bool dragging: false
            property real turned: 0

            anchors.fill: parent
            cursorShape: pointer.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            onPressed: mouse => pointer.pressedAt = Qt.point(mouse.x, mouse.y)
            onPositionChanged: mouse => {
                if (Math.hypot(mouse.x - pointer.pressedAt.x, mouse.y - pointer.pressedAt.y) >= Tokens.captureThumbnailDragThreshold)
                    pointer.dragging = true;
            }
            onReleased: {
                if (pointer.dragging)
                    pointer.dragging = false;
                else if (pointer.containsMouse)
                    Miniatures.bringForward(win.entry);
            }
            onCanceled: pointer.dragging = false
            // One step for each notch of a wheel; a touchpad's small moves add up to it.
            onWheel: wheel => {
                pointer.turned += wheel.angleDelta.y / 120;
                const steps = Math.trunc(pointer.turned);
                pointer.turned -= steps;
                if (steps !== 0)
                    Miniatures.grow(win.entry, steps);
            }
        }

        // Close at the top left, as on every window; the size at the other end.
        MiniatureButtons {
            x: Tokens.captureThumbnailInset
            shown: hover.hovered && !pointer.dragging

            MiniatureButton {
                iconName: "close-glyph"
                accessibleName: qsTr("Close Miniature")
                onClicked: Miniatures.close(win.entry)
            }
        }
        MiniatureButtons {
            x: plate.width - width - Tokens.captureThumbnailInset
            shown: hover.hovered && !pointer.dragging

            MiniatureButton {
                iconName: "minus"
                accessibleName: qsTr("Smaller")
                enabled: win.entry.side > Tokens.miniatureSideMin
                onClicked: Miniatures.grow(win.entry, -1)
            }
            MiniatureButton {
                iconName: "plus"
                accessibleName: qsTr("Larger")
                enabled: win.entry.side < Tokens.miniatureSideMax
                onClicked: Miniatures.grow(win.entry, 1)
            }
        }
    }

    component MiniatureButton: ToolButton {
        width: Tokens.captureThumbnailButtonSize
        height: Tokens.captureThumbnailButtonSize
        capsule: true
        compact: true
        dimsWithWindow: false
        // A tooltip would lie over the picture, or outside the small surface.
        tooltip: ""
    }

    // Buttons in a capsule of Mist over the picture, while the pointer is on the miniature.
    component MiniatureButtons: Item {
        id: group

        property bool shown: false
        default property alias buttons: row.data

        visible: group.shown
        // At the top; in the middle of a miniature too low for that.
        y: group.parent ? Math.min(Tokens.captureThumbnailInset, (group.parent.height - group.height) / 2) : 0
        width: row.implicitWidth + 2 * Tokens.spacingXs
        height: Tokens.captureThumbnailButtonSize + 2 * Tokens.spacingXs

        Material {
            mistClass: "panel"
            anchors.fill: parent
            radius: height / 2
        }
        Row {
            id: row
            anchors.centerIn: parent
        }
    }
}
