import QtQuick
import "WindowActions.js" as Actions

// One button of the capsule (WindowControls; cahier des charges R-4.1.3, R-4.1.7; docs/design-system.md, the Capsule
// component): a `window.capsuleButtonSize` square with its symbol, always visible. Under the pointer its disc fades in: Terre
// (`window.closeColor`) with a white symbol for close, the accent with the accent's text colour for minimize and zoom. A
// disabled button keeps its symbol dimmed and does nothing. Not in the Tab chain (the keyboard has Super+W, Super+M,
// Super+Alt+F and the Window menu); focusable for assistive technologies, which then see the focus ring.
Item {
    id: root

    // "close", "minimize" or "zoom".
    required property string role
    // The symbol (WindowGlyph.kind).
    required property string glyph
    required property string accessibleName
    required property string accessibleDescription
    // The window is key (Appearance.looksKey) and the pointer over the capsule: the capsule's state, for the symbol's ink.
    required property bool windowActive
    required property bool groupHovered
    property bool buttonEnabled: true
    readonly property bool pressed: press.pressed
    readonly property bool hovered: press.containsMouse && root.buttonEnabled
    // When the press began (ms since the epoch), for the long press of zoom.
    property real pressedAt: 0

    // alt: Option/Alt was held at the click.
    signal activated(bool alt)

    // The disc under the pointer and the symbol over it.
    readonly property color discColor: root.role === "close" ? Tokens.windowCloseColor : Appearance.colors.accent
    readonly property color discInk: root.role === "close" ? Tokens.windowCapsuleCloseGlyph : Appearance.colors.accentText
    readonly property color restInk: (root.windowActive || root.groupHovered) && root.buttonEnabled
        ? Appearance.colors.text : Appearance.withAlpha(Appearance.colors.text, Tokens.windowCapsuleInactiveGlyphOpacity)

    width: Tokens.windowCapsuleButtonSize
    height: Tokens.windowCapsuleButtonSize
    activeFocusOnTab: false
    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName
    Accessible.description: root.accessibleDescription
    Accessible.focusable: true
    // An assistive technology's press acts like the pointer would: never on a hidden or disabled button (R12).
    Accessible.onPressAction: if (root.visible && root.buttonEnabled)
        root.activated(false)

    // The disc fades in and out on motion.fast (docs/design-system.md section 8, "capsule tints, 120 ms"; at most reducedMax under
    // Reduce Motion, a fade either way) and darkens by window.capsulePressedShade while the button is pressed: the press shows on
    // the button itself, not only on the capsule (the UI audit of 2026-12-09, section 8.1).
    Rectangle {
        id: disc
        objectName: "disc"
        anchors.fill: parent
        radius: width / 2
        color: root.discColor
        opacity: root.hovered ? 1 : 0
        visible: root.hovered || opacity > 0
        Behavior on opacity {
            NumberAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }

        Rectangle {
            objectName: "pressShade"
            anchors.fill: parent
            radius: width / 2
            color: Appearance.colors.shadow
            opacity: root.pressed ? Tokens.windowCapsulePressedShade : 0
        }
    }

    // Keyboard focus ring (an assistive technology moved the focus here): the shared ring outside the button, never after a
    // click (KeyFocus; ADR-0039 step 7).
    KeyFocus {
        id: keyFocus
    }

    FocusRing {
        shapeRadius: width / 2
        visible: keyFocus.active
    }

    WindowGlyph {
        objectName: "glyph"
        anchors.centerIn: parent
        kind: root.glyph
        ink: root.hovered ? root.discInk : root.restInk
    }

    MouseArea {
        id: press
        anchors.fill: parent
        enabled: root.buttonEnabled
        hoverEnabled: true
        onPressed: root.pressedAt = Date.now()
        onClicked: mouse => {
            // A long press on zoom opens the layout menu (the compositor plugin, which sees the pointer rest there) and never zooms.
            if (root.role === "zoom" && !Actions.zoomOnRelease(Date.now() - root.pressedAt, Tokens.windowCapsuleMenuDelayMs))
                return;
            root.activated((mouse.modifiers & Qt.AltModifier) !== 0);
        }
    }
}
