pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Templates as T

// Horizontal slider on a QtQuick.Templates Control: the host owns the value. value is within [from, to]; moved(value) reports a
// user change. Its track is the horizon line (owner decision Q-53; docs/design-system.md sections 12.7 and 12.22): a line
// horizon.thickness thick in whole device pixels, filled in the horizon line's colour up to the knob over its track at
// horizon.trackOpacity; the pill knob and its target are unchanged, and the knob's place says the value with the line (Q-53: never
// the line alone). The knobless form (Quick Settings' levels) is the OSD's level: the whole range is the thin line, the level the line
// thickened to `trackHeight`, so the thickness tells the level with the colour (R-8.4).
T.Control {
    id: root

    property real from: 0
    property real to: 1
    property real value: 0
    property real stepSize: 0.05
    property string accessibleName: ""
    // The line's colour: the horizon line's (colors.accentLine, Q-53), only while the window looks key, inside an app window
    // (Appearance.accentShown, UI audit 2026-11-05 U17).
    readonly property bool keyLook: Appearance.accentShown(root.Window.window, root.Window.active)
    // Not key: a neutral grey (Appearance.inactiveFill).
    property color fillColor: root.keyLook ? Appearance.colors.accentLine : Appearance.inactiveFill
    // The white knob was outlined where it held under 3:1 on a wide fill (Accent.knobOutlined); on the horizon line it rests on
    // the surface, edged by its hairline and shadow as at the start of the travel, so it is never outlined for the fill.
    readonly property bool knobOutlined: false
    // Up/Down change the value too. Quick Settings turns this off: there the vertical arrows move focus between
    // modules, and a focused slider changes with Left/Right, Home/End only.
    property bool verticalKeys: true
    // The knobless level's thickness (Quick Settings passes controlSliderTrackCompact); a slider with a knob draws the horizon
    // line, horizon.thickness.
    property real trackHeight: Tokens.controlSliderTrack
    // Quick Settings module slider: no knob; the level is the horizon line thickened to trackHeight over the thin line of the whole
    // range (the level keeps a minimum of one cap so the slider never vanishes); the keyboard ring goes round the track.
    property bool knobless: false
    // The knobless level's colour: the horizon line's where it holds 3.5:1 on the Mist it lies on, else the text colour (the OSD's
    // rule: Accent.focusRing).
    readonly property color levelColor: Accent.focusRing(root.fillColor, Appearance.colors.materialTint, Appearance.colors.text, Tokens.controlFocusRingMinContrast)
    // A stepped slider (Keyboard's key repeat): this many stops, drawn as dots under the track; a change snaps to the
    // nearest and the keys move from one to the next. 0: continuous.
    property int stops: 0
    // Dots under the track at this many even places without stepping (Appearance's glass slider: one at each end).
    property int ticks: 0
    // Dots under the track at these values instead (a slider with named ends: Small near the start, Large at the end).
    property var tickValues: []

    // Emitted when the user changes the value (not when it is set from outside).
    signal moved(real value)
    // The pointer let go of the slider after a drag or a click (or the press was taken away): a host that throttles its
    // writes (Settings' ConfigStore) writes the last position now.
    signal released
    // The pointer holds the slider: a host that acts once per choice (Settings > Displays' resolution, a trial with a sheet)
    // acts at the release, and at once on a key.
    readonly property bool pressed: dragArea.pressed

    // `value` stays a pure input (external bindings survive). A user change is held in `local`
    // until the host sets a new value, so an unbound slider still follows the user.
    property real local: NaN
    readonly property real shown: isNaN(local) ? value : local
    // While the pointer holds the slider, a value from the host is a late echo of an earlier position (a sound server's or
    // a backlight's round trip): the fill keeps the user's value, and takes the host's at the release.
    property bool echoed: false
    onValueChanged: {
        if (dragArea.pressed)
            echoed = true;
        else
            local = NaN;
    }

    readonly property real position: to > from ? Math.max(0, Math.min(1, (shown - from) / (to - from))) : 0
    // Where the dots are, 0 to 1 along the knob's travel: the stops, the even ticks or the tick values.
    readonly property var dots: {
        const n = root.stops > 1 ? root.stops : root.ticks;
        if (n > 1)
            return Array.from({length: n}, (_, i) => i / (n - 1));
        return to > from ? root.tickValues.map(v => Math.max(0, Math.min(1, (v - from) / (to - from)))) : [];
    }
    readonly property real knobWidth: knobless ? 0 : Tokens.controlSliderKnobWidth
    // Disabled on its own (UI audit 2026-11-05 U18): the track and the white knob stay (a faded knob would show the fill through
    // it), the fill and the stops dim; inside a disabled container drawn dimmed, the container dims it once already
    // (Appearance.dimsDisabled).
    readonly property bool dimmed: Appearance.dimsDisabled(root)
    readonly property real travel: Math.max(0, width - knobWidth)
    // Device pixels: the stop dots and the knob's hairline land on whole pixels at every scale.
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    implicitWidth: Tokens.controlSliderDefaultWidth
    implicitHeight: Tokens.controlSliderHeight
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.role: Accessible.Slider
    Accessible.name: root.accessibleName
    Accessible.focusable: true
    Accessible.onIncreaseAction: if (root.visible && root.enabled)
        root.nudge(1)
    Accessible.onDecreaseAction: if (root.visible && root.enabled)
        root.nudge(-1)

    function clampValue(v: real): real {
        return Math.max(from, Math.min(to, v));
    }

    function commit(v: real): void {
        // A hidden or disabled slider reports nothing, whoever asks.
        if (!root.visible || !root.enabled)
            return;
        const k = root.stops > 1 && to > from ? Math.round((clampValue(v) - from) / (to - from) * (root.stops - 1)) : -1;
        const next = k >= 0 ? from + k * (to - from) / (root.stops - 1) : clampValue(v);
        if (next === shown)
            return;
        local = next;
        moved(next);
    }

    // Drops the held user value: the slider shows `value` again (a host that refused the change calls this).
    function reset(): void {
        local = NaN;
    }

    function nudge(direction: int): void {
        commit(shown + direction * (root.stops > 1 ? 1 / (root.stops - 1) : stepSize) * (to - from));
    }

    Keys.onPressed: event => {
        if (!root.visible || !root.enabled) {
            event.accepted = event.key === Qt.Key_Left || event.key === Qt.Key_Right || event.key === Qt.Key_Up || event.key === Qt.Key_Down || event.key === Qt.Key_Home || event.key === Qt.Key_End;
            return;
        }
        if (event.key === Qt.Key_Left || (verticalKeys && event.key === Qt.Key_Down)) {
            nudge(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || (verticalKeys && event.key === Qt.Key_Up)) {
            nudge(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Home) {
            commit(from);
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            commit(to);
            event.accepted = true;
        }
    }

    FocusGuard {}

    Rectangle {
        id: track
        objectName: root.knobless ? "sliderTrack" : "horizonTrack"
        // The horizon line on a device row (PixelGrid, ADR-0073); the knobless track keeps its thickness.
        readonly property real thickness: root.knobless ? root.trackHeight : PixelGrid.stroke(Tokens.horizonThickness, root.pixelRatio)
        y: PixelGrid.snap((root.height - track.thickness) / 2, root.pixelRatio)
        width: parent.width
        height: track.thickness
        radius: height / 2
        // The line's track: its colour at horizon.trackOpacity (raised under Increase Contrast, which outlines no 2 px line). The
        // knobless range is the same thin line, along the middle of the level's box.
        color: root.knobless ? "transparent" : Appearance.withAlpha(root.fillColor, Tokens.horizonTrackOpacity)

        Rectangle {
            objectName: "sliderRange"
            readonly property real thickness: PixelGrid.stroke(Tokens.horizonThickness, root.pixelRatio)
            visible: root.knobless
            y: PixelGrid.snap((track.height - height) / 2, root.pixelRatio)
            width: parent.width
            height: Math.min(track.height, thickness)
            radius: height / 2
            color: Appearance.withAlpha(root.levelColor, Tokens.horizonTrackOpacity)
        }

        Rectangle {
            objectName: root.knobless ? "sliderFill" : "horizonFill"
            // At the start the knob covers the fill; its round end would show a sliver of it (at Off: none).
            visible: root.knobless || root.position > 0
            width: root.knobless ? Math.max(parent.height, root.position * root.travel) : PixelGrid.snap(root.knobWidth / 2 + root.position * root.travel, root.pixelRatio)
            height: parent.height
            radius: height / 2
            color: root.knobless ? root.levelColor : root.fillColor
            opacity: root.dimmed ? Tokens.materialDisabledOpacity : 1
        }

        // The pointer over a knobless level: the hover ink over the track, as every control's (docs/design-system.md section 8).
        HoverInk {
            visible: root.knobless && opacity > 0
            radius: parent.radius
            hovered: root.hovered && root.enabled
            pressed: dragArea.pressed && root.enabled
        }

        // Increase Contrast outlines the knobless track, as the other controls: drawn after the fill, which would cover an outline
        // of the track itself (a knobless slider at its end shows no track at all).
        Rectangle {
            visible: Appearance.increaseContrast && root.knobless
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            border.width: PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio)
            border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)
        }

        FocusRing {
            shapeRadius: parent.radius
            visible: root.knobless && root.visualFocus
        }
    }

    Repeater {
        model: root.dots

        delegate: Rectangle {
            id: dot
            required property real modelData
            // On whole device pixels: a 2-pt dot at y 16.5 drew blurred (UI audit 2026-11-05, LOW).
            x: PixelGrid.snap(root.knobWidth / 2 + dot.modelData * root.travel - dot.width / 2, root.pixelRatio)
            y: PixelGrid.snap(root.height / 2 + Tokens.controlSliderStopOffset - dot.height / 2, root.pixelRatio)
            width: Tokens.controlSliderStopSize
            height: dot.width
            radius: dot.width / 2
            color: Appearance.withAlpha(Appearance.colors.text, Tokens.controlSliderStopOpacity)
            opacity: root.dimmed ? Tokens.materialDisabledOpacity : 1
        }
    }

    Rectangle {
        id: knob
        visible: !root.knobless
        width: Tokens.controlSliderKnobWidth
        height: Tokens.controlSliderKnob
        radius: height / 2
        x: root.position * root.travel
        anchors.verticalCenter: parent.verticalCenter
        // Pressed, the knob darkens a step while it is held (colors.knobPressed: the shadow colour over the knob, a token).
        color: dragArea.pressed && root.enabled ? Appearance.colors.knobPressed : Appearance.colors.knob
        // The switch knob's look (UI audit 2026-11-05, LOW: a ring here, a soft shadow there): a soft drop shadow and a
        // device-pixel edge in the shadow colour; the full outline where white holds under 3:1 on the fill, or with Increase
        // Contrast.
        border.width: root.knobOutlined || Appearance.increaseContrast ? PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio) : PixelGrid.hairline(root.pixelRatio)
        border.color: root.knobOutlined ? Appearance.colors.selectionText : Appearance.withAlpha(Appearance.colors.shadow, Tokens.materialBorderOpacity)

        RectangularShadow {
            anchors.fill: parent
            z: -1
            radius: parent.radius
            blur: Tokens.controlKnobShadowBlur
            offset: Qt.vector2d(0, Tokens.controlKnobShadowOffsetY)
            color: Appearance.withAlpha(Appearance.colors.shadow, Tokens.controlKnobShadowOpacity)
        }

        // The pointer over the slider: the knob takes the hover ink; held, it has its own pressed colour (above).
        HoverInk {
            radius: parent.radius
            hovered: root.hovered && root.enabled && !dragArea.pressed
        }

        FocusRing {
            shapeRadius: parent.radius
            visible: root.visualFocus
        }
    }

    MouseArea {
        id: dragArea
        anchors.fill: parent
        // At least density.minHit (24) tall, centred on the slider (R-5.4.3).
        anchors.topMargin: -Math.max(0, (Tokens.densityMinHit - root.height) / 2)
        anchors.bottomMargin: anchors.topMargin
        cursorShape: Qt.ArrowCursor
        function at(mouseX: real): void {
            root.forceActiveFocus();
            const t = root.travel > 0 ? (mouseX - root.knobWidth / 2) / root.travel : 0;
            root.commit(root.from + Math.max(0, Math.min(1, t)) * (root.to - root.from));
        }
        onPressed: mouse => at(mouse.x)
        onPositionChanged: mouse => {
            if (pressed)
                at(mouse.x);
        }
        // Released or taken away: the host's value shows again when it changed during the hold.
        onPressedChanged: {
            if (!pressed)
                root.released();
            if (!pressed && root.echoed) {
                root.echoed = false;
                root.local = NaN;
            }
        }
    }
}
