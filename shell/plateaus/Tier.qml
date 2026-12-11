pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Grassfield.Ui

// One tier of Plateaus (cahier des charges section 6.5 and R-8.3; docs/design-system.md 12.14, sections 4.3, 8 and 11): the
// plateau the group's live thumbnail stands on, of Highland Mist (panel class): its tread (the flat top, seen from the front)
// and its plate (the front face) with the group's icon and name; the hover and drop-target ring round the whole tier, the
// keyboard focus ring and the pointer. The thumbnail itself is the compositor plugin's: it draws the group's windows into
// `tile` in the window layer, under this surface, so nothing is drawn over the tile but the rings outside it. Everything shown
// comes from the host (Plateaus.qml), so this file loads without Quickshell (tests/unit/tst_plateaus.qml).
Item {
    id: root

    // Rects relative to the host surface, {x, y, w, h}: the whole tier, its tile (the plugin's thumbnail), its tread and its
    // plate.
    property var outline: ({x: 0, y: 0, w: 0, h: 0})
    property var tile: ({x: 0, y: 0, w: 0, h: 0})
    property var tread: ({x: 0, y: 0, w: 0, h: 0})
    property var plate: ({x: 0, y: 0, w: 0, h: 0})
    // A group stands on this tier.
    property bool present: false
    // The group's id: a new group on the tier fades its name in (the plugin moves the thumbnails meanwhile).
    property int groupId: -1
    property string name: ""
    property string description: ""
    property url iconSource: ""
    // The plateaus have the keyboard (the focus ring shows).
    property bool keyboard: false
    // A dragged group's window would join this tier's group.
    property bool dropTarget: false
    // Some tier is dragged (its ghost follows the pointer; only the drop target has a ring meanwhile).
    property bool dragActive: false
    // Where the plate lies on its output (output px), for the Mist's legibility floor.
    property rect backdrop: Qt.rect(0, 0, 0, 0)
    // The item the pointer positions are given in (the window's content item).
    property Item space: null

    readonly property bool hovered: area.containsMouse
    readonly property bool elided: label.truncated

    signal activated(bool shift)
    signal stepRequested(string step)
    signal pressedAt(point p)
    signal movedTo(point p)
    signal releasedAt(point p, bool shift, bool inside)
    signal canceled

    function toSpace(mx: real, my: real): point {
        return root.space ? area.mapToItem(root.space, mx, my) : Qt.point(mx, my);
    }

    x: root.outline.x
    y: root.outline.y
    width: root.outline.w
    height: root.outline.h
    // A tier appears and goes by a fade (section 8: the Reduce Motion form is the same fade, capped at motion.reducedMax).
    opacity: root.present ? 1 : 0
    // Visible at once when a group arrives (the keyboard may focus it before the fade's first frame).
    visible: root.present || opacity > 0
    // A Tab stop (the surface only takes the keyboard in the keyboard mode); a tier with no group is invisible, so Tab skips it.
    activeFocusOnTab: true

    Behavior on opacity {
        NumberAnimation {
            duration: Appearance.duration(Tokens.motionNormal)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }

    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.description: root.description
    Accessible.focusable: root.present
    Accessible.onPressAction: root.activated(false)

    // Return or Space brings the group forward (Shift+Return merges it into the current group); Up goes to the tier behind,
    // Down to the tier in front, Home to the front tier, End to the backmost. Tab follows the tiers too. Escape is the host's.
    Keys.onReturnPressed: event => root.activated((event.modifiers & Qt.ShiftModifier) !== 0)
    Keys.onEnterPressed: event => root.activated((event.modifiers & Qt.ShiftModifier) !== 0)
    Keys.onSpacePressed: root.activated(false)
    Keys.onUpPressed: root.stepRequested("back")
    Keys.onDownPressed: root.stepRequested("front")
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
            root.stepRequested(event.key === Qt.Key_Home ? "first" : "last");
            event.accepted = true;
        }
    }

    // The focused tier's group went (it came forward another way, its windows closed): the focus stays at this place, clamped to
    // the tiers left (the last tier going leaves it on the one just in front, never further).
    onPresentChanged: {
        if (!root.present && root.activeFocus)
            root.stepRequested("stay");
    }

    onGroupIdChanged: {
        if (root.groupId >= 0)
            regroup.restart();
    }

    // A group arriving on the tier: its icon and name fade in while the plugin moves its thumbnail into the tile, over the same
    // motion.slow; under Reduce Motion a fade of at most motion.reducedMax (Appearance.duration), the thumbnail snaps.
    NumberAnimation {
        id: regroup
        target: content
        property: "opacity"
        from: 0
        to: 1
        duration: Appearance.duration(Tokens.motionSlow)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.curve
    }

    // Hover and drop-target ring round the whole tier, clear of it by plateaus.ringGap (the one ring model of
    // the Overview's windows and Desktops). During a drag only the drop target has it, so it never tells hover from target by
    // colour alone; the keyboard's focus ring replaces it.
    Rectangle {
        anchors.fill: parent
        anchors.margins: -Tokens.plateausRingWidth - Tokens.plateausRingGap
        radius: Tokens.plateausRingRadius + Tokens.plateausRingWidth + Tokens.plateausRingGap
        color: "transparent"
        border.width: Tokens.plateausRingWidth
        border.color: Appearance.focusRingColor
        // A drop target wears the one drop ring (DropRing, below); this ring is the hover's.
        opacity: root.hovered && !root.dragActive && !root.dropTarget && !(root.activeFocus && root.keyboard) ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
    }

    DropRing {
        active: root.dropTarget
        shapeRadius: Tokens.plateausRingRadius
    }

    FocusRing {
        visible: root.activeFocus && root.keyboard
        shapeRadius: Tokens.plateausRingRadius
    }

    // The tread: the plateau's flat top, from the tile's width at the back to the plate's at the front, in the plate's own Mist
    // as drawn (a piece of a surface's Mist outside its shape takes its tint, docs/specs/ui.md 3b), lit from above by the Mist's
    // dew (its rim colour and opacity, docs/design-system.md section 4.1): one light from the top (cahier des charges R-4.9.1).
    Shape {
        id: treadShape
        x: root.tread.x - root.outline.x
        y: root.tread.y - root.outline.y
        width: root.tread.w
        height: root.tread.h
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 0
            fillColor: plateSurface.fillColor
            startX: root.tile.x - root.tread.x
            startY: 0
            PathLine {
                x: root.tile.x + root.tile.w - root.tread.x
                y: 0
            }
            PathLine {
                x: root.tread.w
                y: root.tread.h
            }
            PathLine {
                x: 0
                y: root.tread.h
            }
            PathLine {
                x: root.tile.x - root.tread.x
                y: 0
            }
        }

        ShapePath {
            strokeWidth: 0
            fillColor: Appearance.withAlpha(Appearance.colors.materialHighlight, plateSurface.mistRimOpacity)
            startX: root.tile.x - root.tread.x
            startY: 0
            PathLine {
                x: root.tile.x + root.tile.w - root.tread.x
                y: 0
            }
            PathLine {
                x: root.tread.w
                y: root.tread.h
            }
            PathLine {
                x: 0
                y: root.tread.h
            }
            PathLine {
                x: root.tile.x - root.tread.x
                y: 0
            }
        }
    }

    // The plate: Mist of the panel class (docs/design-system.md section 4.3), its blur from the layer rule of the namespace.
    Material {
        id: plateSurface
        mistClass: "panel"
        x: root.plate.x - root.outline.x
        y: root.plate.y - root.outline.y
        width: root.plate.w
        height: root.plate.h
        radius: Tokens.radiusControl
        shadowEnabled: false
        backdropRect: root.backdrop

        Row {
            id: content
            anchors.centerIn: parent
            spacing: Tokens.spacingXs

            TintedIcon {
                id: icon
                anchors.verticalCenter: parent.verticalCenter
                size: Tokens.plateausIconSize
                source: root.iconSource
                asynchronous: true
            }

            ElidedText {
                id: label
                // The plate's own tooltip, beside it, shows the whole name.
                tipEnabled: false
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, plateSurface.width - icon.width - content.spacing - 2 * Tokens.spacingSm)
                text: root.name
                textFormat: Text.PlainText
                maximumLineCount: 1
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCalloutSize
            }
        }
    }

    // The full name of a plate whose name is cut short (cahier des charges R-8.5), beside it, for the pointer and the keyboard.
    Tooltip {
        z: 1
        tail: true
        tailSide: "left"
        text: root.name
        shown: root.present && root.elided && ((root.hovered && !root.dragActive) || (root.activeFocus && root.keyboard))
        delay: root.activeFocus && root.keyboard ? 0 : Tokens.controlTooltipDelay
        x: plateSurface.x + plateSurface.width + Tokens.spacingXs
        y: plateSurface.y + (plateSurface.height - height) / 2
    }

    MouseArea {
        id: area
        anchors.fill: parent
        enabled: root.present
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        cursorShape: Qt.ArrowCursor

        onPressed: mouse => root.pressedAt(root.toSpace(mouse.x, mouse.y))
        onPositionChanged: mouse => {
            if (pressed)
                root.movedTo(root.toSpace(mouse.x, mouse.y));
        }
        onReleased: mouse => root.releasedAt(root.toSpace(mouse.x, mouse.y), (mouse.modifiers & Qt.ShiftModifier) !== 0, containsMouse)
        onCanceled: root.canceled()
    }
}
