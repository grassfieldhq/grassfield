pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import QtQuick.Effects
import Grassfield.Ui
import "StatusLogic.js" as Logic

// Menu bar item: it acts on the press (a menu opens on mouse down), its plate shows only while it is pressed or its popup is
// open (no hover highlight in the bar), `entered` lets the bar switch menus on hover while one
// is open. Keyboard focusable, and reached by the bar's keyboard cycle (its focus ring: navFocused).
Item {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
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
    // What a ring round this item goes round, and its corner (the focus ring, a drop ring).
    readonly property alias ringShape: ringBox
    readonly property real ringRadius: Math.min(plate.radius, ringBox.height / 2)
    readonly property bool hovered: hover.hovered
    // The bar's keyboard focus ring is on this item (the cycle of MenuBar.navEntries with no menu open: popup kind "barnav").
    // The bar never holds the keyboard itself: the overlay does, and names the item.
    readonly property bool navFocused: Popups.kind === "barnav" && Popups.data.button === root

    signal activated
    signal entered
    // The wheel in whole notches (120 each, a mouse wheel's own unit): a touchpad sends a small gesture as twenty small amounts,
    // which add up to one notch (StatusLogic.wheelNotches; each of them was taken for a notch, S1-07).
    signal scrolled(real delta)
    signal scrolledHorizontally(real delta)
    // A press with the right or middle button ("right" | "middle"); the left one is `activated`.
    signal auxPressed(string button)

    // Whole device pixels (PixelGrid, ADR-0073; UI audit of 2026-12-12, P2): a text's width, the half-pixel status padding
    // (menubar.statusItemPadding 8.5) and the clock's changing width no longer leave every item to its right on a fraction.
    implicitWidth: PixelGrid.snapUp(row.implicitWidth + root.leftPadding + root.padding, root.pixelRatio)
    implicitHeight: Tokens.menubarHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button  // button-ok: the menu bar's item, the bar's own shared component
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

    // One ring, the shared controls', for the keyboard only (ADR-0039 step 25, G7). It stands off the shape as everywhere, and the
    // bar's surface ends at the bar's edges: the shape it goes round is lower than the plate by what the ring and its gap take, so
    // the whole ring is drawn (it was cut at its top and bottom, R-8.3).
    Item {
        id: ringBox
        x: plate.x
        y: ring.outset
        width: plate.width
        height: root.height - 2 * ring.outset

        FocusRing {
            id: ring
            shapeRadius: root.ringRadius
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
        // On the device grid, its size whole device pixels: the shadow layer below then maps one texel to one device pixel, so
        // the labels and glyphs it carries are not resampled soft (P2).
        x: PixelGrid.snap((root.width - width) / 2 + (root.leftPadding - root.padding) / 2, root.pixelRatio)
        y: PixelGrid.snap((root.height - height) / 2, root.pixelRatio)
        width: PixelGrid.snapUp(row.implicitWidth, root.pixelRatio)
        height: PixelGrid.snapUp(row.implicitHeight, root.pixelRatio)

        // A glyph and the words beside it stand on one line at every Text Size: a host with both centres each on the row.
        Row {
            id: row
            y: PixelGrid.snap((contentBox.height - implicitHeight) / 2, root.pixelRatio)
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
        property real restY: 0
        property real restX: 0

        onWheel: event => {
            const y = Logic.wheelNotches(restY, event.angleDelta.y);
            restY = y.rest;
            if (y.delta !== 0)
                root.scrolled(y.delta);
            const x = Logic.wheelNotches(restX, event.angleDelta.x);
            restX = x.rest;
            if (x.delta !== 0)
                root.scrolledHorizontally(x.delta);
        }
    }
}
