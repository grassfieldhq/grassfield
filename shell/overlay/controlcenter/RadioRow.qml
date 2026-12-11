import QtQuick
import Grassfield.Ui

// The row of a Quick Settings toggle (docs/design-system.md section 12.12): the disk with its glyph, the name and the state, an
// optional chevron; it fills its tile (ToggleTile), so its focus ring is the tile's. The disk says the state by its shape as well
// as its colour (R-8.4): a toggle that is on has a disk filled with the selection colour (the accent of the controls) and the
// glyph in the selection's text colour; off, the glyph stands alone on the tile. The state line says it in words.
// The disk toggles; the text and the chevron open the toggle's detail in place. Keyboard: Space toggles (Return too, except on an
// expandable row, where Return opens the detail); Left/Right move to the tile beside, and Right on the last tile of a row
// opens the detail.
NavItem {
    id: root

    property string iconName: ""
    property string title: ""
    property string subtitle: ""
    property bool on: false
    property bool expandable: false
    property bool expanded: false
    // False: the row is hidden (and so out of the Tab order): no hardware or service.
    property bool available: true
    // Left and right inset inside a 2x1 tile (the row fills the whole tile, so its focus ring does too).
    property real inset: 0
    // A 1x1 tile: the disk alone, centred; the name and the state are in the tooltip and the accessible name.
    property bool compact: false
    // A switch (role CheckBox, its state checked) or, false, a button that opens its detail (Appearance: role Button, never
    // checked; the UI audit of 2026-12-09, 5.4, R-8.3).
    property bool switches: true

    signal toggled
    signal expandToggled

    // The pointer is over the row (its tooltip shows on a 1x1 tile).
    readonly property bool pointerOver: hover.hovered
    // The pointer over the disk (the 1x1 tile is all disk), or over the name and state, which toggle or open the detail: each
    // shows the shared hover (the UI audit of 2026-12-09, 5.4: nothing answered the pointer).
    readonly property bool diskHovered: diskArea.containsMouse || (root.compact && compactArea.containsMouse)
    readonly property bool labelHovered: labelArea.containsMouse

    width: parent ? parent.width : implicitWidth
    height: Tokens.panelCcIconButton
    checkable: root.switches
    checked: root.switches && on
    accessibleName: subtitle !== "" ? title + ", " + subtitle : title
    ringRadius: Math.min(Tokens.quicksettingsRadiusTile, height / 2)
    visible: available
    onActivated: if (available) toggled()
    // The chevron's action (open the detail: the Wi-Fi networks, the sound devices) is an accessible action of its own:
    // increase opens the detail, decrease closes it (A11Y-09).
    Accessible.onIncreaseAction: if (expandable && available && !expanded)
        expandToggled()
    Accessible.onDecreaseAction: if (expandable && available && expanded)
        expandToggled()
    handlesArrow: true
    returnActivates: !expandable
    onConfirmed: if (expandable && available) expandToggled()
    onArrow: direction => {
        if (!root.navigate(direction, 0) && expandable && available && direction > 0 && !expanded)
            expandToggled();
    }

    HoverHandler {
        id: hover
    }

    Rectangle {
        id: disk
        objectName: "toggleDisk"
        x: root.compact ? (root.width - width) / 2 : root.inset
        anchors.verticalCenter: parent.verticalCenter
        width: Tokens.panelCcIconButton
        height: width
        radius: width / 2
        color: root.on ? Appearance.colors.selection : "transparent"

        Behavior on color {
            ColorAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }

        // Pressed: the shared pressed fill over the disk.
        // Hover and press: the shared fills over the disk, the hover fading in motion.fast.
        Rectangle {
            objectName: "diskHover"
            anchors.fill: parent
            radius: width / 2
            color: Appearance.withAlpha(Appearance.colors.hover, diskArea.pressed || compactArea.pressed ? Tokens.controlPressedOpacity : Tokens.materialHoverOpacity)
            opacity: root.diskHovered || diskArea.pressed || compactArea.pressed ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionFast)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curve
                }
            }
        }

        Icon {
            anchors.centerIn: parent
            size: Tokens.quicksettingsDiskGlyph
            name: root.iconName
            color: root.on ? Appearance.colors.selectionText : Appearance.colors.text
        }

        MouseArea {
            id: diskArea
            anchors.fill: parent
            enabled: root.available
            hoverEnabled: true
            cursorShape: Qt.ArrowCursor
            onClicked: root.toggled()
        }
    }

    // A 1x1 tile: the whole tile toggles (the disk is its only content).
    MouseArea {
        id: compactArea
        anchors.fill: parent
        visible: root.compact
        enabled: root.available
        hoverEnabled: true
        cursorShape: Qt.ArrowCursor
        onClicked: root.toggled()
    }

    Item {
        visible: !root.compact
        anchors.left: disk.right
        anchors.leftMargin: Tokens.spacingSm
        anchors.right: parent.right
        anchors.rightMargin: root.inset > 0 ? Tokens.spacingXs : 0
        height: parent.height

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            // The name: Inter 13/600, the headline role (docs/design-system.md section 5), across the whole width. A long name
            // wraps to a second line at the one size (French is about 30 % longer, R-8.5); only a word wider than the tile is
            // elided.
            Label {
                width: parent.width
                text: root.title
                font.pixelSize: Tokens.typographyHeadlineSize
                font.weight: Tokens.typographyTitleWeight
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            // The state: Inter 12/400, the callout role, in the secondary text colour, across the whole width. Fixed states wrap to
            // two lines; only a device or network name longer than that ends in an ellipsis. A toggle with a detail shows its
            // chevron right after the state, whenever the state leaves it room on its line (the detail is found without
            // hovering, and the chevron never takes room from a word: "Automatique" fills a 2x1 tile's line).
            Item {
                width: parent.width
                height: stateText.implicitHeight
                visible: root.subtitle !== ""

                Caption {
                    id: stateText
                    width: parent.width
                    text: root.subtitle
                    font.pixelSize: Tokens.typographyCalloutSize
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                }

                Icon {
                    id: chevron
                    objectName: "detailChevron"
                    visible: root.expandable && stateText.lineCount <= 1 && stateText.contentWidth + Tokens.spacingXs + width <= parent.width
                    x: stateText.contentWidth + Tokens.spacingXs
                    anchors.verticalCenter: stateText.verticalCenter
                    size: Tokens.panelCcChevron
                    name: root.expanded ? "chevron-down" : "chevron-right"
                    color: Appearance.colors.textSecondary
                }
            }
        }

        MouseArea {
            id: labelArea
            anchors.fill: parent
            enabled: root.available
            hoverEnabled: true
            cursorShape: Qt.ArrowCursor
            onClicked: root.expandable ? root.expandToggled() : root.toggled()
        }
    }
}
