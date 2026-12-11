pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Grassfield.Ui
import qs.services

// Menu bar item: it acts on the press (a menu opens on mouse down), its plate shows only while it is pressed or its popup is
// open (no hover highlight in the bar), `entered` lets the bar switch menus on hover while one
// is open. Keyboard focusable, and reached by the bar's keyboard cycle (its focus ring: navFocused).
Item {
    id: root

    property string accessibleName: ""
    property bool active: false
    // Opens one of the bar's menus: the bar switches to it on hover while another menu is open (menu tracking).
    property bool opensMenu: false
    // The popup kind this item opens ("network", "volume", ...) for the keyboard cycle (Left/Right in an open menu, Ctrl+F8); empty: not in it.
    property string menuKind: ""
    // Padding on each side of the content (titles: menubar.itemPadding, status glyphs: menubar.statusItemPadding).
    property real padding: Tokens.menubarItemPadding
    // Padding on the left when it differs (the clock sits a status glyph's padding from the last glyph).
    property real leftPadding: root.padding
    // Highlight colour (the bar passes the dark palette's while it has no background of its own).
    property color tint: Appearance.colors.hover
    // Soft shadow under the content (gate A2) while the bar is drawn straight on the wallpaper, in this colour.
    property bool shadowed: false
    property color shadowColor: Appearance.darkColors.shadow
    default property alias content: row.data
    readonly property bool hovered: hover.hovered
    // The bar's keyboard focus ring is on this item (the cycle of MenuBar.navEntries with no menu open: popup kind "barnav").
    // The bar never holds the keyboard itself: the overlay does, and names the item.
    readonly property bool navFocused: Popups.kind === "barnav" && Popups.data.button === root

    signal activated
    signal entered
    signal scrolled(real delta)
    signal scrolledHorizontally(real delta)
    // A press with the right or middle button ("right" | "middle"); the left one is `activated`.
    signal auxPressed(string button)

    implicitWidth: row.implicitWidth + root.leftPadding + root.padding
    implicitHeight: Tokens.menubarHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName
    Accessible.focusable: true
    Accessible.onPressAction: root.activated()

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space || event.key === Qt.Key_Down) {
            root.activated();
            event.accepted = true;
        }
    }

    // The open item's plate (the UI audit of 2026-12-09, 5.1): the menus' highlight shape (radius.menu less menu.padding, 7), its
    // edge menubar.highlightPad beyond the content whatever the item (a title, a status glyph, the clock), so every plate of the
    // bar has one margin.
    Rectangle {
        id: plate
        objectName: "barHighlight"
        x: contentBox.x - Tokens.menubarHighlightPad
        y: Tokens.menubarHoverInsetTop
        width: contentBox.width + 2 * Tokens.menubarHighlightPad
        height: root.height - Tokens.menubarHoverInsetTop - Tokens.menubarHoverInsetBottom
        radius: Tokens.radiusHighlight
        color: Appearance.withAlpha(root.tint, root.active ? Tokens.materialHoverOpacity * Tokens.materialHoverActiveFactor : Tokens.materialHoverOpacity)
        opacity: tap.pressed || root.active ? 1 : 0

        // The highlight appears at once with its menu and fades only when it goes (audit F6, C-23).
        Behavior on opacity {
            id: highlightFade

            NumberAnimation {
                duration: highlightFade.targetValue > 0 ? 0 : Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
    }

    // One ring, the shared controls' (outside the highlight's capsule), for the keyboard only (ADR-0039 step 25, G7): it was
    // two rings inside the capsule, shown on any focus.
    Item {
        id: ringBox
        x: plate.x
        y: plate.y
        width: plate.width
        height: plate.height

        FocusRing {
            shapeRadius: plate.radius
            visible: barFocus.active || root.navFocused
        }
    }

    KeyFocus {
        id: barFocus
    }

    // Content with a faint soft shadow (gate A2) while the bar is drawn straight on the wallpaper: dark under light text, light
    // under dark text (the bar picks the colour from its adaptive tone). Off while a material is behind the bar.
    Item {
        id: contentBox
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: (root.leftPadding - root.padding) / 2
        width: row.implicitWidth
        height: row.implicitHeight

        Row {
            id: row
            anchors.centerIn: parent
            spacing: Tokens.spacingXs
            layer.enabled: root.shadowed
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: root.shadowColor
                shadowOpacity: Tokens.menubarTextShadowOpacity
                shadowBlur: Tokens.menubarTextShadowBlur
                shadowVerticalOffset: Tokens.menubarTextShadowOffsetY
            }
        }
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.ArrowCursor
        onHoveredChanged: if (hovered)
            root.entered()
    }

    TapHandler {
        id: tap
        // No forceActiveFocus: the bar never has the keyboard (keyboard focus None), and a pointer press left the focus ring
        // drawn on the title until another item took the focus (the ring is for keyboard navigation only, CLAUDE.md §4).
        // The menu this press opens must map while the button is known to be down (Popups.pointerHeld, cleared by the bar on the release).
        onPressedChanged: if (pressed) {
            Popups.pointerHeld = true;
            root.activated();
        }
    }

    // Right and middle presses (the left button is the TapHandler above).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.ArrowCursor
        onPressed: mouse => root.auxPressed(mouse.button === Qt.RightButton ? "right" : "middle")
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            if (event.angleDelta.y !== 0)
                root.scrolled(event.angleDelta.y);
            if (event.angleDelta.x !== 0)
                root.scrolledHorizontally(event.angleDelta.x);
        }
    }
}
