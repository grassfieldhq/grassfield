pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.services

// One cell of the Apps grid: the application icon, its name under it (one or two lines, elided), a hover
// highlight and, on the selected cell, a plate with the shared focus ring outside it (R-8.3). A click activates. In the delete
// mode (ADR-0046) nothing moves: an app the Store may remove stands on a plate of Mist with its Remove button.
Item {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    // Display item {key, id, name, rec}.
    required property var info
    property real cellW: Tokens.launcherMinCellWidth
    property real cellH: Tokens.launcherCellHeight
    // True while the keyboard (or a search) owns the selection ring on this cell.
    property bool selected: false

    // Deleting apps (ADR-0046), a static mode (UI audit of 2026-12-09, 5.7: the rocking icons and the red badge were a copy;
    // owner decision Q-35): while `editing` nothing moves; `removable` sets the app on a plate of Mist (the panel class over the
    // Apps panel's overlay Mist) with its Remove button, whose click asks for the Store's alert; a press held on the icon asks the
    // owner to start editing.
    property bool editing: false
    property bool removable: false

    signal activated
    signal deleteRequested
    signal holdStarted
    // A secondary click on the icon asks for its menu (A13), at `at` in window coordinates.
    signal menuRequested(point at)

    readonly property real labelHeight: Tokens.launcherLabelSize * Tokens.launcherLabelLineHeight * Tokens.launcherLabelLines
    readonly property real iconTop: PixelGrid.snap((cellH - Tokens.launcherIconSize - Tokens.launcherLabelGap - labelHeight) / 2, root.pixelRatio)
    readonly property real highlightSize: Tokens.launcherIconSize + 2 * Tokens.spacingXs
    // Concentric with the icon (UI audit 2026-11-05 LOW): the app icon's corner (launcher.highlightRadiusScale of its side)
    // plus the highlight's inset around it; it had the icon's own corner, too tight for the larger plate.
    readonly property real highlightRadius: Tokens.launcherIconSize * Tokens.launcherHighlightRadiusScale + Tokens.spacingXs

    width: cellW
    height: cellH
    Accessible.role: Accessible.Button  // button-ok: a cell of the Apps grid
    Accessible.name: info.name
    Accessible.focused: selected
    Accessible.onPressAction: root.activated()

    // The plate of Mist under an app the Store may remove, in the delete mode: the card role's corner round the icon and its name,
    // the panel class over the Apps panel's overlay (no shadow: it lies in the panel). The mode is told by these plates and their
    // buttons, never by motion.
    Material {
        objectName: "appsRemovePlate"
        visible: root.editing && root.removable
        mistClass: "panel"
        shadowEnabled: false
        x: Tokens.spacingXs
        y: root.iconTop - Tokens.spacingXs
        width: root.cellW - 2 * Tokens.spacingXs
        height: Math.min(root.cellH - y, Tokens.launcherIconSize + Tokens.launcherLabelGap + root.labelHeight + 2 * Tokens.spacingXs)
        radius: Tokens.launcherRemovePlateRadius
    }

    Rectangle {
        // Hover highlight: a plate (a fill), never the selection's ring, so the pointer's app and the keyboard's read apart by
        // their form (UI audit of 2026-12-12, K11).
        objectName: "appsHoverPlate"
        x: PixelGrid.snap((root.cellW - width) / 2, root.pixelRatio)
        y: root.iconTop - Tokens.spacingXs
        width: root.highlightSize
        height: root.highlightSize
        radius: root.highlightRadius
        // Hover shows at once and fades out in motion.fast (owner decision Q-46; UI audit of 2026-12-12, K2).
        opacity: area.containsMouse ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            id: hoverFade
            NumberAnimation {
                duration: hoverFade.targetValue > 0 ? 0 : Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
        color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)
    }

    Item {
        // The selection: the one selection ring (SelectionRing, docs/design-system.md section 12.13) round the icon's box,
        // concentric with it, in the horizon line's colour or the text colour where that falls short on the Mist. It shows while
        // the keyboard or a query owns the selection (UI audit of 2026-12-12, K11: it was the hover plate with a focus ring).
        objectName: "appsSelection"
        visible: root.selected
        x: PixelGrid.snap((root.cellW - width) / 2, root.pixelRatio)
        y: root.iconTop - Tokens.spacingXs
        width: root.highlightSize
        height: root.highlightSize

        SelectionRing {
            shapeRadius: root.highlightRadius
        }
    }

    TintedIcon {
        x: PixelGrid.snap((root.cellW - width) / 2, root.pixelRatio)
        y: root.iconTop
        size: Tokens.launcherIconSize
        source: ThemeIcons.appIcon(root.info.rec.icon, "application-x-executable")
        fallback: "app"
        fallbackLabel: root.info.name
        asynchronous: true
    }

    // The app's name: two lines at most, then an ellipsis and the whole name in the shared tooltip on hover or while the
    // keyboard's selection is on the cell (R-8.5; UI audit of 2026-12-12, T11).
    ElidedText {
        hostFocused: root.selected
        x: Tokens.spacingXs
        y: root.iconTop + Tokens.launcherIconSize + Tokens.launcherLabelGap
        width: root.cellW - 2 * Tokens.spacingXs
        height: root.labelHeight
        text: root.info.name
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        maximumLineCount: Tokens.launcherLabelLines
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.launcherLabelSize * Tokens.launcherLabelLineHeight
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignTop
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.launcherLabelSize
        font.weight: Tokens.typographyMenuWeight
    }

    // The Remove button of an app the Store may remove, in the delete mode: the shared push button, its middle on the icon's foot,
    // above the cell's own pointer area. Its name says the app ("Remove “Files”"), so a screen reader hears which.
    Button {
        id: removeButton
        objectName: "appsRemove"

        visible: root.editing && root.removable
        z: 2
        x: PixelGrid.snap((root.cellW - width) / 2, root.pixelRatio)
        y: Math.round(root.iconTop + Tokens.launcherIconSize - height / 2)
        width: Math.min(implicitWidth, root.cellW - 2 * Tokens.spacingXs)
        push: true
        focusPolicy: Qt.NoFocus
        text: qsTr("Remove")
        Accessible.name: qsTr("Remove “%1”").arg(root.info.name)
        onClicked: root.deleteRequested()
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        // In the delete mode a click launches nothing (ADR-0046); a press held on an icon starts it. The right button opens the
        // app's menu (A13), whose Remove Apps… starts it too; in the delete mode it does nothing.
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                if (!root.editing)
                    root.menuRequested(area.mapToItem(null, mouse.x, mouse.y));
            } else if (!root.editing) {
                root.activated();
            }
        }
        onPressAndHold: mouse => {
            if (mouse.button === Qt.LeftButton && !root.editing)
                root.holdStarted();
        }
        pressAndHoldInterval: Tokens.launcherHoldDelay
    }
}
