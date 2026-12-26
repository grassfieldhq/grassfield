import QtQuick
import QtQuick.Effects
import QtQuick.Templates as T

// On/off switch on a QtQuick.Templates Control: the host owns the value. checked is set from outside; toggled() reports a user
// request to flip it (Space, a click, an accessibility toggle; Return and Enter outside a sheet: in one they press its default
// button). Switch is the self-toggling stock sibling.
T.Control {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    property bool checked: false
    property string accessibleName: ""
    // The large switch of a pane's header row (Wi-Fi, Bluetooth): a 44 x 20 track, a 26 x 16 knob.
    property bool large: false

    signal toggled(bool checked)

    // Whole device pixels at every scale (PixelGrid, ADR-0073): the track, the knob and its inset.
    implicitWidth: PixelGrid.snap(root.large ? Tokens.controlToggleLargeWidth : Tokens.controlToggleWidth, root.pixelRatio)
    implicitHeight: PixelGrid.snap(root.large ? Tokens.controlToggleLargeHeight : Tokens.controlToggleHeight, root.pixelRatio)
    // Disabled on its own: the track stays (an off switch remains visible,
    // on white too), the knob fades, and the accent when on. Inside a disabled container drawn dimmed (Settings' blocked page),
    // the container dims it once already (Appearance.dimsDisabled, UI audit 2026-11-05 U18).
    readonly property bool dimmed: Appearance.dimsDisabled(root)
    // On, the track takes the selection colour, the fill of a checked box and a default button (ADR-0039 step 11, D-Q4); the
    // white knob is outlined in the fill's mark colour where it holds under 3:1 there (Accent.knobOutlined).
    // The accent only while the window looks key, inside an app window (Appearance.accentShown, UI audit 2026-11-05 U17).
    readonly property bool keyLook: Appearance.accentShown(root.Window.window, root.Window.active)
    readonly property bool knobOutlined: root.checked && root.keyLook && Accent.knobOutlined(String(Appearance.colors.knob), String(Appearance.colors.selection), Tokens.controlKnobMinContrast)
    // The edge of an off switch (the knob fades by itself when disabled, so its own edge is not dimmed twice).
    readonly property real offEdge: Tokens.controlOffEdgeOpacity * (root.dimmed ? Tokens.materialDisabledOpacity : 1)
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.role: Accessible.CheckBox
    Accessible.name: root.accessibleName
    Accessible.checkable: true
    Accessible.checked: root.checked
    Accessible.focusable: true
    // A hidden or disabled Toggle ignores every activation path, assistive technology included.
    Accessible.onToggleAction: if (root.visible && root.enabled)
        root.toggled(!root.checked)
    Accessible.onPressAction: if (root.visible && root.enabled)
        root.toggled(!root.checked)

    Keys.onPressed: event => {
        if (!root.visible || !root.enabled) {
            if (ActivationKeys.activation(event.key))
                event.accepted = true;
            return;
        }
        // In a sheet Return is the default button's; on a page, which has none, it flips the switch as Space does.
        if (ActivationKeys.handReturn(root, event, () => root.toggled(!root.checked)))
            return;
        if (ActivationKeys.activation(event.key)) {
            root.toggled(!root.checked);
            event.accepted = true;
        }
    }

    // Off, light: black at control.toggleOffTrackOpacity (UI audit 2026-11-05 U35).
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? (root.keyLook ? Appearance.withAlpha(Appearance.colors.selection, root.dimmed ? Tokens.materialDisabledOpacity : 1)
                                            : Appearance.withAlpha(Appearance.colors.fill, Appearance.inactiveFillOpacity * (root.dimmed ? Tokens.materialDisabledOpacity : 1)))
                            : Appearance.withAlpha(Appearance.colors.fill, Appearance.dark ? Appearance.fillOpacity : Tokens.controlToggleOffTrackOpacity)
        // Off, the track alone is barely apart from its backdrop: an edge at 3:1 on every surface (A2, control.offEdgeOpacity), dimmed
        // with a disabled switch. Increase Contrast outlines it on too, as the other controls.
        border.width: Appearance.increaseContrast || !root.checked ? PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio) : 0
        border.color: Appearance.withAlpha(Appearance.colors.materialBorder, root.checked ? Tokens.materialBorderOpacity : root.offEdge)

        // The pointer over the switch, and a press, as every control.
        HoverInk {
            radius: parent.radius
            hovered: areaHover.hovered && root.enabled
            pressed: pressArea.pressed && root.enabled
        }

        Behavior on color {
            // Not while the appearance changes: the control changes with its window, in one frame (UI audit of 2026-12-12, M1).
            enabled: !Appearance.switching
            ColorAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
    }

    FocusGuard {}

    FocusRing {
        shapeRadius: root.height / 2
        visible: root.visualFocus
    }

    Rectangle {
        readonly property real inset: PixelGrid.snapDown((root.height - height) / 2, root.pixelRatio)
        width: PixelGrid.snap(root.large ? Tokens.controlToggleLargeKnobWidth : Tokens.controlToggleKnobWidth, root.pixelRatio)
        height: PixelGrid.snap(root.large ? Tokens.controlToggleLargeKnobHeight : Tokens.controlToggleKnobHeight, root.pixelRatio)
        radius: height / 2
        y: inset
        x: root.checked ? root.width - width - inset : inset
        color: Appearance.colors.knob
        // Off in the light appearance the knob, whose side is the state, has the track's edge: white on the light track is 1.3:1
        // without it. Increase Contrast outlines it always. On a fill where white holds under 3:1, the fill's mark colour does.
        border.width: Appearance.increaseContrast || root.knobOutlined || (!root.checked && !Appearance.dark) ? PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio) : 0
        border.color: root.knobOutlined ? Appearance.colors.selectionText : Appearance.withAlpha(Appearance.colors.materialBorder, root.checked ? Tokens.materialBorderOpacity : root.offEdge)
        opacity: root.dimmed ? Tokens.controlToggleDisabledKnobOpacity : 1

        // The knob's soft drop shadow, which sets it apart from a light off track (ADR-0039 step 28, G9 with
        // Increase Contrast off): drawn under the knob (z -1) and faded with it.
        RectangularShadow {
            anchors.fill: parent
            z: -1
            radius: parent.radius
            blur: Tokens.controlKnobShadowBlur
            offset: Qt.vector2d(0, Tokens.controlKnobShadowOffsetY)
            color: Appearance.withAlpha(Appearance.colors.shadow, Tokens.controlKnobShadowOpacity)
        }

        // Under Reduce Motion the knob jumps to its side; the track's colour still crossfades (ADR-0039 step 5).
        Behavior on x {
            enabled: !Appearance.reduceMotion
            NumberAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
    }

    // A hit target of at least density.minHit (24) px in height, centred on the track (R-5.4.3): the room above and under it answers
    // too. A row that holds one switch takes the click on its whole length (Settings' rows).
    MouseArea {
        id: pressArea
        objectName: "toggleHitArea"
        anchors.fill: parent
        anchors.topMargin: -Math.max(0, (Tokens.densityMinHit - root.height) / 2)
        anchors.bottomMargin: anchors.topMargin
        cursorShape: Qt.ArrowCursor

        // Over the whole target. Not the area's own hover, which a tap on a touch screen would leave on.
        HoverHandler {
            id: areaHover
        }
        onClicked: {
            root.forceActiveFocus();
            root.toggled(!root.checked);
        }
    }
}
