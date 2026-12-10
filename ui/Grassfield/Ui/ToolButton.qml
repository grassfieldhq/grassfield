import QtQuick
import QtQuick.Templates as T
import QtQuick.Window

// Toolbar button (QtQuick.Templates ToolButton): a Grassfield symbolic icon (`iconName`), any glyph the app draws (put it
// inside as a child: it is centred), or a short caption (`text`). `accessibleName` is what assistive technology reads
// (the caption when empty). `checked` draws the pressed-in state; `radio` makes a checkable button one choice of a group
// of siblings (it cannot be unchecked by clicking it; role RadioButton), otherwise a checkable button is a toggle
// (role CheckBox). A bound `checked` follows its binding after every click (the button only reports the click).
T.ToolButton {
    id: root

    // A symbolic icon's name; "close-glyph" draws the one close symbol (CloseGlyph, R-4.9.2) at `closeVariant`.
    property string iconName: ""
    property string closeVariant: "regular"
    property real iconRotation: 0
    // "back" or "forward": the toolbar's navigation chevron (8 x 14 pt, drawn; the Back and Forward of a capsule) instead of an icon.
    property string navigation: ""
    property string accessibleName: ""
    // One choice of a group of sibling buttons.
    property bool radio: false
    // Fully rounded shape (a capsule group) instead of the control radius.
    property bool capsule: false
    // How far inside the button its hover, pressed and checked plate is drawn: a button of a toolbar group (ToolbarGroup)
    // draws it nested in the group, as the window capsule's buttons sit in theirs (docs/design-system.md section 12.9).
    property real plateInset: 0
    // Fill of a checked button (a capsule group draws its selected pill lighter than the group).
    property color checkedColor: Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity * Tokens.materialHoverActiveFactor)
    // Icon and caption colour (a button on the destructive banner uses destructiveText).
    property color tint: Appearance.colors.text
    property real buttonSize: Tokens.controlToolButtonSize
    // Its width without a caption (a toolbar group's buttons are wider than tall: toolbar.groupButtonWidth).
    property real buttonWidth: root.buttonSize
    property real glyphSize: Tokens.controlToolIconSize
    // Glyphs drawn by the app (a view glyph, a theme icon): centred in the button, in `glyphColor`.
    default property alias glyph: slot.data
    // What the tooltip under the button says while the pointer rests on it: an icon-only button names itself (macOS; ADR-0039
    // step 14). A host that shows its own tooltip for the button sets "".
    property string tooltip: root.text === "" ? root.accessibleName : ""
    // A press dismisses the tooltip until the pointer leaves (macOS): a button that opens a menu would otherwise keep its tooltip
    // on top of the menu, the pointer still resting on it.
    property bool tipDismissed: false
    onDownChanged: {
        if (root.down)
            root.tipDismissed = true;
    }
    onHoveredChanged: {
        if (!root.hovered)
            root.tipDismissed = false;
    }

    // Not key: a toolbar's glyphs dim, as macOS 27 (ADR-0039 step 17); disabled and not key dim together.
    readonly property bool windowInactive: root.Window.window !== null && !Appearance.looksKey(root.Window.window, root.Window.active)
    readonly property real dimAlpha: (root.enabled ? 1 : Tokens.materialDisabledOpacity) * (root.windowInactive ? Appearance.inactiveTextOpacity : 1)
    // Icon, caption and text colour of the button's own content, dimmed (disabled, not key).
    readonly property color foreground: root.dimAlpha === 1 ? root.tint : Appearance.withAlpha(root.tint, root.dimAlpha)
    // A glyph's colour, dimmed as `foreground` and a dark grey as macOS 27 draws toolbar glyphs (token control.toolGlyphOpacity).
    // The dimming is in the colour, never in an item opacity: Qt applies an opacity to each part of a glyph drawn from several
    // items, so their overlaps would draw darker. The glyphs of ViewGlyph, Glyph, Icon and ThemeIcon inside the button take it
    // by default (Appearance.glyphTint); a host that colours its own glyph uses this.
    readonly property color glyphColor: Appearance.withAlpha(root.tint, Tokens.controlToolGlyphOpacity * root.dimAlpha)

    implicitWidth: root.text !== "" ? Math.max(root.buttonWidth, caption.implicitWidth + 2 * Tokens.spacingSm) : root.buttonWidth
    implicitHeight: root.buttonSize
    autoExclusive: root.radio
    topInset: root.plateInset
    bottomInset: root.plateInset
    leftInset: root.plateInset
    rightInset: root.plateInset
    hoverEnabled: true
    // Tab reaches it, a click does not take the focus: a toolbar button never takes the focus from the view it acts on when
    // pressed with the pointer (Space after a click still goes to the view), and every control is reachable by keyboard,
    // toolbars included (docs/design-system.md section 16; UI audit T6). The ring shows on keyboard focus only.
    focusPolicy: Qt.TabFocus
    Accessible.role: root.checkable ? (root.radio ? Accessible.RadioButton : Accessible.CheckBox) : Accessible.Button
    Accessible.name: root.accessibleName !== "" ? root.accessibleName : root.text
    // An assistive technology's press (AT-SPI) acts only like the pointer and the keys would: never hidden or disabled (R12).
    Accessible.onPressAction: root.activate()
    Accessible.onToggleAction: root.activate()

    function activate(): bool {
        if (!root.visible || !root.enabled)
            return false;
        root.click();
        return true;
    }

    // Return and Enter act like Space (which the template handles itself); a hidden or disabled button that still holds the
    // focus swallows them (Space, Return, Enter, Select).
    Keys.onPressed: event => {
        const activation = ActivationKeys.activation(event.key);
        if (!root.visible || !root.enabled) {
            if (activation)
                event.accepted = true;
            return;
        }
        // Return, Enter and Select act like Space (which the template handles itself).
        if (activation && event.key !== Qt.Key_Space) {
            root.activate();
            event.accepted = true;
        }
    }

    FocusGuard {}

    background: Rectangle {
        radius: root.capsule ? height / 2 : Tokens.radiusControl
        // A checked button with no pill of its own (checkedColor transparent: the sidebar toggle in its capsule) keeps its hover
        // and pressed fill and draws no second outline under Increase Contrast.
        color: root.checked && root.checkedColor.a > 0 ? root.checkedColor
             : (root.enabled && root.down ? Appearance.withAlpha(Appearance.colors.hover, Tokens.controlPressedOpacity)
             : (root.enabled && root.hovered ? Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity) : "transparent"))
        border.width: Appearance.increaseContrast && root.checked && root.checkedColor.a > 0 ? Tokens.controlBorderWidth : 0
        border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)

        // Hover fades in and out in motion.fast (docs/design-system.md section 8, Hover); a press shows at once.
        Behavior on color {
            enabled: !root.down
            ColorAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
    }

    contentItem: Item {
        Icon {
            visible: root.iconName !== "" && root.iconName !== "close-glyph" && root.navigation === ""
            anchors.centerIn: parent
            name: root.iconName
            size: root.glyphSize
            color: root.glyphColor
            rotation: root.iconRotation
        }

        CloseGlyph {
            visible: root.iconName === "close-glyph" && root.navigation === ""
            anchors.centerIn: parent
            variant: root.closeVariant
            ink: root.glyphColor
        }

        NavChevron {
            visible: root.navigation !== ""
            anchors.centerIn: parent
            forward: root.navigation === "forward"
            color: root.glyphColor
        }

        Item {
            id: slot
            anchors.fill: parent
        }

        Text {
            id: caption
            textFormat: Text.PlainText
            visible: root.text !== ""
            anchors.centerIn: parent
            text: root.text
            color: root.foreground
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
        }
    }

    FocusRing {
        shapeRadius: root.capsule ? root.height / 2 : Tokens.radiusControl
        visible: root.visualFocus
    }

    // The tooltip, over the window's content (a toolbar's sibling content would cover it otherwise), centred under the button
    // and kept inside the window, after the shared delay.
    Tooltip {
        id: tip
        readonly property Item host: root.Window.contentItem ? root.Window.contentItem : root
        readonly property point place: tip.shown ? root.mapToItem(tip.host, root.width / 2, root.height + Tokens.spacingXs) : Qt.point(0, 0)
        parent: tip.host
        z: Number.MAX_SAFE_INTEGER
        x: Math.max(0, Math.min(tip.host.width - tip.width, tip.place.x - tip.width / 2))
        y: tip.place.y
        text: root.tooltip
        shown: root.tooltip !== "" && root.hovered && !root.down && !root.tipDismissed && root.visible
    }
}
