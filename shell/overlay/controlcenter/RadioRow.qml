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
    // A switch (role CheckBox, its state checked) or, false, a button that opens its detail (Appearance: role Button, never
    // checked; the UI audit of 2026-12-09, 5.4, R-8.3).
    property bool switches: true

    signal toggled
    signal expandToggled

    // The pointer over the disk, or over the name and state, which toggle or open the detail: each
    // shows the shared hover (the UI audit of 2026-12-09, 5.4: nothing answered the pointer).
    readonly property bool diskHovered: diskArea.containsMouse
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

    Rectangle {
        id: disk
        objectName: "toggleDisk"
        x: root.inset
        anchors.verticalCenter: parent.verticalCenter
        width: Tokens.panelCcIconButton
        height: width
        radius: width / 2
        color: root.on ? Appearance.colors.selection : "transparent"

        Behavior on color {
            // Not while the appearance changes: the control changes with its window, in one frame (UI audit of 2026-12-12, M1).
            enabled: !Appearance.switching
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
            color: Appearance.withAlpha(Appearance.colors.hover, diskArea.pressed ? Tokens.controlPressedOpacity : Tokens.materialHoverOpacity)
            opacity: root.diskHovered || diskArea.pressed ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionFast)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curve
                }
            }
        }

        Icon {
            followsText: false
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

    Item {
        id: labels
        anchors.left: disk.right
        anchors.leftMargin: Tokens.spacingSm
        anchors.right: parent.right
        anchors.rightMargin: root.inset > 0 ? Tokens.spacingXs : 0
        height: parent.height

        FontMetrics {
            id: titleMetrics
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyHeadlineSize
            font.weight: Tokens.typographyTitleWeight
        }
        FontMetrics {
            id: stateMetrics
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCalloutSize
            font.weight: stateText.font.weight
        }

        // How much smaller the lines are drawn so that they stay inside the tile, off its edges: 1 at Text Size 1, and never under that
        // size ("Mode avion" on two lines over its state touched both edges at 1.3; audit of January 2027, VQ-009).
        readonly property real fit: {
            void titleMetrics.font;
            void stateMetrics.font;
            const lines = (text, metrics) => text === "" ? 0 : metrics.advanceWidth(text) > labels.width ? 2 : 1;
            const tall = lines(root.title, titleMetrics) * Tokens.typographyBodyLineHeight + lines(root.subtitle, stateMetrics) * Tokens.typographyCalloutLineHeight;
            const room = Math.max(root.height, Tokens.quicksettingsCell) - 2 * Tokens.spacingXs;
            return tall > room ? Math.min(1, Math.max(1 / Appearance.textScale, room / tall)) : 1;
        }

        // The size `text` is drawn at in `width`: its role's (`size`, what `metrics` measures), or for a word wider than the tile, which a
        // larger Text Size makes ("Apparence", "Automatique" at 1.3), as large as the tile lets it, never under the smallest text's
        // size at 1 (Caption, 11): a letter less high is read, a word cut is not.
        function fittedSize(text: string, metrics: FontMetrics, size: int, width: real): int {
            void metrics.font;
            const widest = text.split(/\s+/).reduce((w, word) => Math.max(w, metrics.advanceWidth(word)), 0);
            return width > 0 && widest > width ? Math.max(Math.round(Tokens.typographyCaptionSize / Appearance.textScale), Math.floor(size * width / widest)) : size;
        }

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            // The name: 13/600, the headline role (docs/design-system.md section 5), across the whole width. A long name
            // wraps to a second line at the one size (French is about 30 % longer, R-8.5); a word wider than the tile is drawn
            // smaller (fittedSize), and only past that elided.
            Label {
                id: titleText
                objectName: "toggleTitle"
                width: parent.width
                text: root.title
                font.pixelSize: Math.min(Math.round(Tokens.typographyHeadlineSize * labels.fit), labels.fittedSize(text, titleMetrics, Tokens.typographyHeadlineSize, width))
                font.weight: Tokens.typographyTitleWeight
                wrapMode: Text.WordWrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Math.round(Tokens.typographyBodyLineHeight * labels.fit)
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            // The state: 12/400, the callout role, in the secondary text colour, across the whole width. Fixed states wrap to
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
                    font.pixelSize: Math.min(Math.round(Tokens.typographyCalloutSize * labels.fit), labels.fittedSize(text, stateMetrics, Tokens.typographyCalloutSize, width))
                    wrapMode: Text.WordWrap
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Math.round(Tokens.typographyCalloutLineHeight * labels.fit)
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
