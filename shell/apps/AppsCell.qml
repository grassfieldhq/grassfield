pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.services

// One cell of the Apps grid: an application's icon or a folder's tile (its first four apps), the name under it (one or two lines,
// elided), a hover highlight and, on the selected cell, the shared selection ring round the icon (R-8.3). As a list (`list`), a row:
// the icon, the name and its line beside it. A click activates, the right button opens the item's menu, a drag moves it when the
// person's own arrangement is shown. In the delete mode (ADR-0046) nothing moves: an app the Store may remove stands on a plate of
// Mist with its Remove button.
Item {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    // Display item {key, id, name, detail, rec, folder, apps}.
    required property var info
    property real cellW: Tokens.launcherMinCellWidth
    property real cellH: Tokens.launcherCellHeight
    property bool list: false
    readonly property bool folder: root.info.folder === true
    readonly property string detail: root.info.detail ?? ""
    // The item can be dragged to another place; it is being dragged.
    property bool movable: false
    property bool dragged: false
    // A drag would land on this item (a folder, or an app that makes one).
    property bool dropTarget: false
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
    // The right button, at a point of the cell.
    signal menuRequested(real x, real y)
    // The pointer of a drag, in the cell's coordinates; its end (`dropped`: released, not given up).
    signal dragMoved(real x, real y)
    signal dragEnded(bool dropped)

    readonly property real labelHeight: Tokens.launcherLabelSize * Tokens.launcherLabelLineHeight * Tokens.launcherLabelLines
    readonly property real iconSize: root.list ? Tokens.launcherListIconSize : Tokens.launcherIconSize
    readonly property real iconTop: PixelGrid.snap(root.list ? (cellH - iconSize) / 2 : (cellH - iconSize - Tokens.launcherLabelGap - labelHeight) / 2, root.pixelRatio)
    readonly property real iconLeft: root.list ? Tokens.spacingMd : PixelGrid.snap((cellW - iconSize) / 2, root.pixelRatio)
    readonly property real highlightSize: Tokens.launcherIconSize + 2 * Tokens.spacingXs
    // Concentric with the icon (UI audit 2026-11-05 LOW): the app icon's corner (launcher.highlightRadiusScale of its side)
    // plus the highlight's inset around it; it had the icon's own corner, too tight for the larger plate.
    readonly property real highlightRadius: root.list ? Tokens.searchRowRadius : Tokens.launcherIconSize * Tokens.launcherHighlightRadiusScale + Tokens.spacingXs
    readonly property bool removing: root.editing && root.removable

    width: cellW
    height: cellH
    // The place it left keeps its mark while it is dragged.
    opacity: root.dragged ? Tokens.materialDisabledOpacity : 1
    Accessible.role: Accessible.Button  // button-ok: a cell of the Apps grid
    Accessible.name: root.folder ? qsTr("%1, folder").arg(info.name) : info.name
    Accessible.description: root.folder || root.list ? root.detail : ""
    Accessible.focused: selected
    Accessible.onPressAction: root.activated()

    // The plate of Mist under an app the Store may remove, in the delete mode: the card role's corner round the icon and its name,
    // the panel class over the Apps panel's overlay (no shadow: it lies in the panel). The mode is told by these plates and their
    // buttons, never by motion.
    Material {
        objectName: "appsRemovePlate"
        visible: root.removing
        mistClass: "panel"
        shadowEnabled: false
        x: Tokens.spacingXs
        y: root.list ? PixelGrid.snap(Tokens.spacingXs / 2, root.pixelRatio) : root.iconTop - Tokens.spacingXs
        width: root.cellW - 2 * Tokens.spacingXs
        height: root.list ? root.cellH - 2 * y : Math.min(root.cellH - y, Tokens.launcherIconSize + Tokens.launcherLabelGap + root.labelHeight + 2 * Tokens.spacingXs)
        radius: Tokens.launcherRemovePlateRadius
    }

    Rectangle {
        // Hover highlight: a plate (a fill), never the selection's ring, so the pointer's app and the keyboard's read apart by
        // their form (UI audit of 2026-12-12, K11).
        objectName: "appsHoverPlate"
        x: root.list ? 0 : PixelGrid.snap((root.cellW - width) / 2, root.pixelRatio)
        y: root.list ? 0 : root.iconTop - Tokens.spacingXs
        width: root.list ? root.cellW : root.highlightSize
        height: root.list ? root.cellH : root.highlightSize
        radius: root.highlightRadius
        // Hover shows at once and fades out in motion.fast (owner decision Q-46; UI audit of 2026-12-12, K2).
        opacity: area.containsMouse && !root.dragged ? 1 : 0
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
        x: root.list ? 0 : PixelGrid.snap((root.cellW - width) / 2, root.pixelRatio)
        y: root.list ? 0 : root.iconTop - Tokens.spacingXs
        width: root.list ? root.cellW : root.highlightSize
        height: root.list ? root.cellH : root.highlightSize

        SelectionRing {
            inside: root.list
            shapeRadius: root.highlightRadius
        }
    }

    // Where a drag would land.
    Item {
        x: root.iconLeft
        y: root.iconTop
        width: root.iconSize
        height: root.iconSize

        DropRing {
            active: root.dropTarget
            shapeRadius: root.iconSize * Tokens.launcherHighlightRadiusScale
        }
    }

    TintedIcon {
        visible: !root.folder
        x: root.iconLeft
        y: root.iconTop
        size: root.iconSize
        source: root.folder ? "" : ThemeIcons.appIcon(root.info.rec.icon, "application-x-executable")
        fallback: "app"
        fallbackLabel: root.info.name
        asynchronous: true
    }

    // A folder: its first four apps in a tile of an app's size and corner.
    Rectangle {
        objectName: "appsFolder"
        visible: root.folder
        x: root.iconLeft
        y: root.iconTop
        width: root.iconSize
        height: root.iconSize
        radius: root.iconSize * Tokens.launcherHighlightRadiusScale
        color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)

        Icon {
            visible: root.list
            anchors.centerIn: parent
            size: Tokens.launcherFolderIconSize
            name: "folder"
            color: Appearance.colors.text
        }

        Grid {
            visible: !root.list
            anchors.centerIn: parent
            columns: 2
            rows: 2
            spacing: Tokens.launcherFolderGap

            Repeater {
                model: root.folder && !root.list ? root.info.apps.slice(0, 4) : []

                TintedIcon {
                    required property var modelData

                    size: Tokens.launcherFolderIconSize
                    source: ThemeIcons.appIcon(modelData.rec.icon, "application-x-executable")
                    fallback: "app"
                    fallbackLabel: modelData.name
                    asynchronous: true
                }
            }
        }
    }

    // The app's name: two lines at most, then an ellipsis and the whole name in the shared tooltip on hover or while the
    // keyboard's selection is on the cell (R-8.5; UI audit of 2026-12-12, T11).
    ElidedText {
        visible: !root.list && !root.removing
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

    // As a list: the name in the body role over its line in the callout role, as a result of Search.
    Column {
        visible: root.list
        anchors.left: parent.left
        anchors.leftMargin: root.iconLeft + root.iconSize + Tokens.spacingMd
        anchors.right: parent.right
        anchors.rightMargin: Tokens.spacingMd + (root.removing ? removeButton.width + Tokens.spacingMd : 0)
        anchors.verticalCenter: parent.verticalCenter

        ElidedText {
            hostFocused: root.selected
            width: parent.width
            text: root.info.name
            textFormat: Text.PlainText
            maximumLineCount: 1
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyMenuWeight
        }

        ElidedText {
            visible: text !== ""
            width: parent.width
            text: root.detail
            textFormat: Text.PlainText
            maximumLineCount: 1
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCalloutSize
        }
    }

    // The Remove button of an app the Store may remove, in the delete mode: the shared push button in the place of the name, clear of
    // the icon (audit A4-33: it was written across the icon's foot and the name), at the row's end in a list, above the cell's own
    // pointer area. Its name says the app ("Remove “Files”"), so a screen reader hears which, and so does its tooltip.
    Button {
        id: removeButton
        objectName: "appsRemove"

        visible: root.removing
        z: 2
        x: root.list ? root.cellW - width - Tokens.spacingMd : PixelGrid.snap((root.cellW - width) / 2, root.pixelRatio)
        y: PixelGrid.snap(root.list ? (root.cellH - height) / 2 : root.iconTop + Tokens.launcherIconSize + Tokens.launcherLabelGap, root.pixelRatio)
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
        // A drag that began here stays here, whatever scrolls under it.
        preventStealing: dragging

        property bool dragging: false
        property point from: Qt.point(0, 0)

        onPressed: mouse => {
            from = Qt.point(mouse.x, mouse.y);
        }
        onPositionChanged: mouse => {
            if (!root.movable || root.editing || !(mouse.buttons & Qt.LeftButton))
                return;
            const far = Application.styleHints.startDragDistance;
            if (!dragging && Math.abs(mouse.x - from.x) < far && Math.abs(mouse.y - from.y) < far)
                return;
            dragging = true;
            root.dragMoved(mouse.x, mouse.y);
        }
        onReleased: {
            if (dragging) {
                // The click that ends a drag opens nothing (onClicked comes after).
                Qt.callLater(() => area.dragging = false);
                root.dragEnded(true);
            }
        }
        onCanceled: {
            if (dragging)
                root.dragEnded(false);
            dragging = false;
        }
        // In the delete mode a click launches nothing (ADR-0046); a press held on an icon starts it. The right button opens the item's
        // menu (audit A13-08).
        onClicked: mouse => {
            if (dragging)
                return;
            if (mouse.button === Qt.RightButton)
                root.menuRequested(mouse.x, mouse.y);
            else if (!root.editing || root.folder)
                root.activated();
        }
        onPressAndHold: mouse => {
            if (mouse.button === Qt.LeftButton && !root.editing && !dragging)
                root.holdStarted();
        }
        pressAndHoldInterval: Tokens.launcherHoldDelay
    }
}
