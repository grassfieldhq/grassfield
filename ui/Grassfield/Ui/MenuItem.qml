import QtQuick

// One row of a PopupMenu. Highlight is driven by the owning menu (hover and keyboard share it).
Item {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    property string text: ""
    // An item's name for the label's "%1" (Compress “%1”, Glance at “%1”): drawn shortened in its middle to menu.nameMaxWidth,
    // its start and its end kept, so that a long file name never widens the menu (owner report 2026-11-07). The
    // accessible name keeps the whole name. Empty: the label is `text` as it is.
    property string name: ""
    property string shortcut: ""
    // Plain text in the right-hand column, before the shortcut: the Grassfield menu's "Settings…  1 update" (ADR-0033 U19).
    property string detail: ""
    property string iconName: ""
    // An application's own picture in the icon's place (a status item of the menu bar's overflow), "" for none.
    property string imageSource: ""
    // A tiling glyph ({zones, own}: TileGlyph) in the icon's place, or null (Window > Move & Resize, docs/specs/tiling.md TL25).
    property var glyph: null
    property bool highlighted: false
    property bool checked: false
    property bool hasSubmenu: false
    property bool destructive: false
    // The row's section holds a checkable row (set by the menu): the label starts after the check column, the check is drawn
    // in it. An icon shifts only its own row (icons stay on the rows that have one).
    property bool checkColumn: false

    signal clicked
    signal hovered
    // Where the pointer is over the row (its coordinates), as of the last `hovered`: the menu reads it to tell a pointer that
    // heads for an open submenu (submenu aim, MenuNav.aimsAtSubmenu).
    readonly property point pointer: root.pointerAt
    // Written before each `hovered`: a binding on the area's position would still hold the last one as the pointer enters.
    property point pointerAt: Qt.point(0, 0)

    readonly property color foreground: !enabled ? Appearance.withAlpha(Appearance.colors.text, Tokens.materialDisabledOpacity)
        : highlighted ? Appearance.colors.accentText
        : destructive ? Appearance.colors.danger
        : Appearance.colors.text

    // The detail and the shortcut: secondary beside the label, the row's own colour under the highlight and in a disabled row (dimmed
    // whole: a shortcut at full strength would say that the key works).
    readonly property color trailColor: root.enabled && !root.highlighted ? Appearance.colors.textSecondary : root.foreground

    // Where the icon (if any) and the label start: the check column or the plain inset, then the icon and its gap.
    readonly property real iconX: PixelGrid.snap(root.checkColumn || root.checked ? Tokens.menuCheckInset : Tokens.menuItemPadding, root.pixelRatio)
    readonly property real labelX: root.iconX + PixelGrid.snap(root.iconName !== "" || root.imageSource !== "" || root.glyph ? Tokens.menuIconSize + Tokens.spacingSm : 0, root.pixelRatio)

    // The shortcut and the chevron sit in their own right-aligned column (docs/specs/ui.md); the
    // minimum gap to the label is unchanged. Whole pixels, so that the menu's edges and right-aligned shortcuts are sharp.
    readonly property real trailRoom: trail.implicitWidth > 0 ? Tokens.menuShortcutGap + 2 * Tokens.spacingSm + trail.implicitWidth : 0
    implicitWidth: PixelGrid.snapUp(root.labelX + label.implicitWidth + root.trailRoom + Tokens.menuItemPadding, root.pixelRatio)
    implicitHeight: Tokens.menuItemHeight
    // The label as drawn, and as told to assistive technologies (the whole name).
    readonly property string shownText: root.name !== "" ? root.text.arg(nameMetrics.elidedText(root.name, Qt.ElideMiddle, Tokens.menuNameMaxWidth)) : root.text
    Accessible.role: Accessible.MenuItem
    Accessible.name: root.name !== "" ? root.text.arg(root.name) : root.text
    Accessible.description: root.detail !== "" && root.shortcut !== "" ? root.detail + ", " + root.shortcut : root.detail + root.shortcut
    Accessible.checkable: root.checked
    Accessible.checked: root.checked
    Accessible.focusable: true
    // The keyboard stays on the menu, which only moves the highlight: a screen reader hears the row the keys reached through this
    // state (R-8.2, docs/design-system.md section 11), greyed ones included.
    Accessible.focused: root.highlighted
    // An assistive technology's press (AT-SPI) acts only like the pointer and the keys would: never hidden or disabled (R12).
    Accessible.onPressAction: if (root.visible && root.enabled)
        root.clicked()

    // The highlight is concentric with the menu: its radius is the menu's less the menu padding around the rows (12 - 5 = 7), in
    // the accent with the accent's text (docs/design-system.md section 12.6).
    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusHighlight
        color: Appearance.colors.accent
        visible: root.highlighted && root.enabled
    }

    // The check, centred in the check column.
    Icon {
        visible: root.checked
        x: PixelGrid.snap((Tokens.menuCheckInset - Tokens.menuIconSize) / 2, root.pixelRatio)
        y: PixelGrid.snap((root.height - height) / 2, root.pixelRatio)
        size: Tokens.menuIconSize
        name: "checkmark"
        color: root.foreground
    }

    Icon {
        visible: root.iconName !== ""
        x: root.iconX
        y: PixelGrid.snap((root.height - height) / 2, root.pixelRatio)
        size: Tokens.menuIconSize
        name: root.iconName
        color: root.foreground
    }

    Image {
        visible: root.imageSource !== ""
        x: root.iconX
        y: PixelGrid.snap((root.height - height) / 2, root.pixelRatio)
        width: Tokens.menuIconSize
        height: width
        source: root.imageSource
        sourceSize: Qt.size(width * 2, height * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        opacity: root.enabled ? 1 : Tokens.materialDisabledOpacity
    }

    TileGlyph {
        visible: !!root.glyph
        x: root.iconX
        y: PixelGrid.snap((root.height - height) / 2, root.pixelRatio)
        width: Tokens.menuIconSize
        zones: root.glyph ? root.glyph.zones : []
        own: root.glyph && root.glyph.own !== undefined ? root.glyph.own : 0
        color: root.foreground
    }

    ElidedText {
        textFormat: Text.PlainText
        id: label
        x: root.labelX
        // A row narrower than its label (a menu at menu.maxWidth, the Sound menu's fixed width) shortens it in the middle, so a
        // long file or device name keeps its start and its end (UI audit 2026-11-05 U10).
        width: Math.max(0, root.width - root.labelX - root.trailRoom - Tokens.menuItemPadding)
        elide: Text.ElideMiddle
        // Beside the icon in every script (ElidedText).
        horizontalAlignment: Text.AlignLeft
        anchors.verticalCenter: parent.verticalCenter
        text: root.shownText
        color: root.foreground
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyMenuSize
        font.letterSpacing: Appearance.tracking(Tokens.typographyMenuSize)
        font.weight: Tokens.typographySmallWeight
    }

    FontMetrics {
        id: nameMetrics
        font: label.font
    }

    Row {
        id: trail
        anchors {
            right: parent.right
            // On the device grid, so the right-aligned chevron's right edge lands on a whole pixel (PixelGrid).
            rightMargin: PixelGrid.snap(Tokens.menuItemPadding, root.pixelRatio)
        }
        y: PixelGrid.snap((root.height - height) / 2, root.pixelRatio)
        spacing: Tokens.spacingSm

        Text {
            textFormat: Text.PlainText
            visible: root.detail !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.detail
            color: root.trailColor
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyMenuSize
            font.letterSpacing: Appearance.tracking(Tokens.typographyMenuSize)
            font.weight: Tokens.typographySmallWeight
        }

        Text {
            textFormat: Text.PlainText
            visible: root.shortcut !== ""
            anchors.verticalCenter: parent.verticalCenter
            // In the device's style: the text on a PC, keycap symbols on an Apple keyboard (MenuShortcut.label).
            text: MenuShortcut.label(root.shortcut, Appearance.shortcutStyle)
            color: root.trailColor
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyMenuSize
            font.letterSpacing: Appearance.tracking(Tokens.typographyMenuSize)
            font.weight: Tokens.typographySmallWeight
        }

        Icon {
            visible: root.hasSubmenu
            y: PixelGrid.snap((trail.height - height) / 2, root.pixelRatio)
            size: Tokens.menuIconSize
            name: "chevron-right"
            color: root.foreground
        }
    }

    // A disabled row still reports the pointer (the menu takes the highlight off the row it came from) but never clicks.
    MouseArea {
        id: rowArea
        anchors.fill: parent
        hoverEnabled: true
        // On a disabled row only a move counts: the position read on entering can still be the last one, so a pointer
        // resting there when the rows redraw would look like one that moved.
        onEntered: {
            root.pointerAt = Qt.point(rowArea.mouseX, rowArea.mouseY);
            if (root.enabled)
                root.hovered();
        }
        onPositionChanged: {
            root.pointerAt = Qt.point(rowArea.mouseX, rowArea.mouseY);
            root.hovered();
        }
        onClicked: if (root.enabled)
            root.clicked()
    }
}
