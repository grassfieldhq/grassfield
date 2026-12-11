import QtQuick
import "WindowActions.js" as Actions

// The window controls of a Grassfield app window, drawn by the app itself (ADR-0015): one capsule (cahier des charges R-4.1.1
// to R-4.1.7; docs/design-system.md, the Capsule component), never three coloured dots. Place it at the window's top-left corner
// (side "left", the default) or so that its right edge is the window's (side "right", Settings > Desktop & Dock > Window
// controls). It sizes itself to the row of `style` ("unified": 52 px, "titlebar": 32 px), the capsule centred in the row and
// `window.capsuleInset*` from the side.
//
// Look (the compositor plugin's titlebar draws the same, from the window.* tokens): a `window.capsuleHeight` capsule holding
// three `window.capsuleButtonSize` buttons, × − and a square, their symbols always visible. Monochrome at rest: the text colour
// at `window.capsuleFillOpacity*` inside, at `window.capsuleOutlineOpacity` round it. A window that is not key keeps only the
// outline and dims the symbols to `window.capsuleInactiveGlyphOpacity`. Under the pointer the capsule takes the accent
// (`window.capsuleHoverTintOpacity`, outline `window.capsuleHoverOutlineOpacity`; `window.capsulePressedOpacity` while pressed) over
// motion.fast, and the button under the pointer fills: Terre with a white symbol for close, the accent for minimize and zoom. Option/Alt
// held over the capsule turns the zoom symbol into the full-screen arrows and the click into a true full screen. Resting on
// zoom for `window.capsuleMenuDelayMs`, or pressing it that long, opens the layout menu (halves, quarters, full screen,
// floating, send to a desktop: the compositor plugin, R-4.1.4); such a press never zooms. The capsule is hidden in full screen.
//
// Actions are plain xdg-toplevel requests made by Qt on `window` (WindowActions.js). Each button also emits a signal first; a
// handler that sets `handled` keeps the default action from running.
//
// Accessibility: each button is an Accessible button named Close, Minimize or Zoom with a press action. They are not in the
// Tab chain; the keyboard equivalents are the Window menu of the menu bar and Super+W, Super+M and Super+Alt+F.
Item {
    id: root

    // The QtQuick Window these controls belong to. Null: they draw and signal but act on nothing.
    property var window: null
    // "unified" or "titlebar".
    property string style: "unified"
    // "left" (the default) or "right": which side of the window the capsule sits on (windows.controlsSide).
    property string side: Appearance.controlsSide
    // Follows the window (held key while a shell menu or the Control Center is open: Appearance.looksKey); a host may override it.
    property bool active: root.window ? Appearance.looksKey(root.window, root.window.active) : true
    // A button the window cannot honour is dimmed and inert (minimize without the compositor plugin, ADR-0015 Q4).
    property bool canClose: true
    property bool canMinimize: true
    property bool canZoom: true
    // The pointer is over the capsule (a test or a screenshot may set it to pin the hover look).
    property bool hovered: groupHover.hovered || closeItem.hovered || minimizeItem.hovered || zoomItem.hovered
    // Option/Alt was held with the pointer over the capsule.
    property bool altHeld: false
    // Set by a signal handler to keep the default action from running.
    property bool handled: false

    readonly property bool fullScreen: Actions.isFullScreen(root.window)
    readonly property var geometry: Actions.capsuleGeometry(root.style, root.side, {
        height: Tokens.windowCapsuleHeight,
        button: Tokens.windowCapsuleButtonSize,
        padding: Tokens.windowCapsulePadding,
        gap: Tokens.windowCapsuleGap,
        insetUnified: Tokens.windowCapsuleInsetUnified,
        insetTitlebar: Tokens.windowCapsuleInsetTitlebar,
        unifiedHeight: Tokens.windowUnifiedHeight,
        titlebarHeight: Tokens.windowTitlebarHeight
    })
    // The room the controls take along their side of the toolbar: the capsule, its inset and the least gap before the toolbar's
    // own content (0 in full screen: no controls).
    readonly property real reserve: root.fullScreen ? 0 : root.geometry.extent + Tokens.windowTitleGap
    // Where the toolbar's own content may start on the left: after the capsule when it is on the left, 0 otherwise.
    readonly property real contentStart: root.side === "right" ? 0 : root.reserve
    readonly property alias closeButton: closeItem
    readonly property alias minimizeButton: minimizeItem
    readonly property alias zoomButton: zoomItem
    // The capsule's state, for tests and for screenshots: "rest", "inactive", "hover" or "pressed".
    readonly property string capsuleState: closeItem.pressed || minimizeItem.pressed || zoomItem.pressed ? "pressed"
        : root.hovered ? "hover" : root.active ? "rest" : "inactive"

    signal closeRequested
    signal minimizeRequested
    // fullScreen: Option/Alt was held.
    signal zoomRequested(bool fullScreen)

    function closeWindow(): void {
        root.handled = false;
        root.closeRequested();
        if (!root.handled && root.canClose)
            Actions.close(root.window);
    }

    function minimizeWindow(): void {
        root.handled = false;
        root.minimizeRequested();
        if (!root.handled && root.canMinimize)
            Actions.minimize(root.window);
    }

    function zoomWindow(fullScreen: bool): void {
        root.handled = false;
        root.zoomRequested(fullScreen);
        if (!root.handled && root.canZoom)
            Actions.zoom(root.window, fullScreen);
    }

    // (x, y), in this item's coordinates, is on the capsule. A press there is the controls', never the toolbar's drag or
    // double-click.
    function overControls(x: real, y: real): bool {
        if (root.fullScreen || !root.visible)
            return false;
        return x >= root.geometry.x0 && x <= root.geometry.x0 + root.geometry.width && y >= root.geometry.y0
            && y <= root.geometry.y0 + root.geometry.height;
    }

    implicitWidth: root.fullScreen ? 0 : root.geometry.extent
    implicitHeight: Actions.rowHeight(root.style, {titlebarHeight: Tokens.windowTitlebarHeight, unifiedHeight: Tokens.windowUnifiedHeight})
    visible: !root.fullScreen
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("Window controls")

    // The capsule: its fill and outline carry the state; the outline doubles with Increase Contrast.
    Rectangle {
        id: capsule
        objectName: "capsule"
        x: root.geometry.x0
        y: root.geometry.y0
        width: root.geometry.width
        height: root.geometry.height
        radius: Tokens.windowCapsuleRadius
        antialiasing: true
        readonly property color tone: root.capsuleState === "hover" || root.capsuleState === "pressed" ? Appearance.colors.accent : Appearance.colors.text
        readonly property real fillOpacity: root.capsuleState === "pressed" ? Tokens.windowCapsulePressedOpacity
            : root.capsuleState === "hover" ? Tokens.windowCapsuleHoverTintOpacity
            : root.capsuleState === "rest" ? (Appearance.dark ? Tokens.windowCapsuleFillOpacityDark : Tokens.windowCapsuleFillOpacityLight)
            : 0
        readonly property real outlineOpacity: (root.capsuleState === "hover" || root.capsuleState === "pressed" ? Tokens.windowCapsuleHoverOutlineOpacity : Tokens.windowCapsuleOutlineOpacity)
            * (Appearance.increaseContrast ? 2 : 1)
        color: Appearance.withAlpha(capsule.tone, capsule.fillOpacity)
        border.width: 1
        border.color: Appearance.withAlpha(capsule.tone, Math.min(1, capsule.outlineOpacity))
        // The tint comes and goes on motion.fast (docs/design-system.md section 8: "capsule tints, 120 ms"), a fade under Reduce Motion.
        Behavior on color {
            ColorAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
        Behavior on border.color {
            ColorAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }

        HoverHandler {
            id: groupHover
            onPointChanged: root.altHeld = (point.modifiers & Qt.AltModifier) !== 0
            onHoveredChanged: {
                if (!hovered)
                    root.altHeld = false;
            }
        }
    }

    CapsuleButton {
        id: closeItem
        x: root.geometry.x0 + root.geometry.padding
        y: root.geometry.y0 + root.geometry.padding
        role: "close"
        glyph: "close"
        accessibleName: qsTr("Close")
        accessibleDescription: qsTr("Closes the window")
        windowActive: root.active
        groupHovered: root.hovered
        buttonEnabled: root.canClose
        onActivated: root.closeWindow()
    }

    CapsuleButton {
        id: minimizeItem
        x: root.geometry.x0 + root.geometry.padding + root.geometry.pitch
        y: root.geometry.y0 + root.geometry.padding
        role: "minimize"
        glyph: "minimize"
        accessibleName: qsTr("Minimize")
        accessibleDescription: qsTr("Folds the window into the Dock")
        windowActive: root.active
        groupHovered: root.hovered
        buttonEnabled: root.canMinimize
        onActivated: root.minimizeWindow()
    }

    CapsuleButton {
        id: zoomItem
        x: root.geometry.x0 + root.geometry.padding + 2 * root.geometry.pitch
        y: root.geometry.y0 + root.geometry.padding
        role: "zoom"
        glyph: Actions.zoomGlyph(root.altHeld)
        accessibleName: qsTr("Zoom")
        accessibleDescription: qsTr("Fills the screen below the menu bar, or restores the window. Alt-click for full screen. Rest on it or hold it for the layout menu")
        windowActive: root.active
        groupHovered: root.hovered
        buttonEnabled: root.canZoom
        onActivated: alt => root.zoomWindow(alt)
    }
}
