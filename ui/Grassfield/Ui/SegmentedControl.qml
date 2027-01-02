pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Templates as T

// Segmented choice of 2-4 options (QtQuick.Templates Control + one AbstractButton per segment): a light track with the
// selected segment as a raised pill and ordinary text (the accent marks selection in lists and menus only). model: [{id, text}];
// value is the selected id (the host owns it: the control only reports `picked(id)`); Left/Right/Up/Down step through the
// segments. Each segment is a RadioButton for assistive technology.
T.Control {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    property var model: []
    property string value: ""
    property string accessibleName: ""
    // The segments share the control's width equally (Battery's Last 24 Hours / Last 10 Days).
    property bool fill: false
    // The selected segment in the selection colour with its text colour, filling its place, instead of the raised pill, and a
    // hairline between two unselected segments (Battery, Sound, Trackpad).
    property bool prominent: false

    // The accent only while the window looks key, inside an app window (Appearance.accentShown, UI audit 2026-11-05 U17).
    readonly property bool keyLook: Appearance.accentShown(root.Window.window, root.Window.active)

    signal picked(string id)

    readonly property int currentIndex: {
        for (let i = 0; i < root.model.length; i++) {
            if (root.model[i].id === root.value)
                return i;
        }
        return -1;
    }

    implicitWidth: row.implicitWidth
    // As tall as a push button and a pop-up button (UI audit 2026-11-05 U19).
    implicitHeight: Tokens.controlButtonHeight
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.role: Accessible.Grouping
    Accessible.name: root.accessibleName
    Accessible.description: root.currentIndex >= 0 ? root.model[root.currentIndex].text : ""
    Accessible.focusable: true

    // Where segment `n` starts in fill mode, on the device grid (PixelGrid, ADR-0073).
    function edge(n: int): real {
        return PixelGrid.snap(root.width * n / root.model.length, root.pixelRatio);
    }

    function step(direction: int): void {
        if (root.model.length === 0)
            return;
        const next = Math.max(0, Math.min(root.model.length - 1, (root.currentIndex < 0 ? 0 : root.currentIndex) + direction));
        if (next !== root.currentIndex)
            root.picked(root.model[next].id);
    }

    Keys.onPressed: event => {
        if (!root.visible || !root.enabled) {
            event.accepted = ActivationKeys.navigation(event.key);
            return;
        }
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
            root.step(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
            root.step(1);
            event.accepted = true;
        }
    }

    // The selected pill sits this far inside the track, on whole pixels, with a concentric radius.
    readonly property real pillInset: PixelGrid.snap(Tokens.controlSegmentPillInset, root.pixelRatio)

    background: Rectangle {
        radius: Tokens.radiusControl
        color: Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity)
        border.width: Appearance.increaseContrast ? PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio) : 0
        border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)

        // One selection pill that slides to the chosen segment (UI audit 2026-11-05 LOW: it jumped from segment to
        // segment), raised by the switch knob's soft shadow. Prominent (tabs): it fills the segment's whole place, with
        // the track's corners, in the selection colour. It slides only when the choice changes, not while the row lays out.
        Rectangle {
            id: pill
            // itemAt() tells nobody when a segment arrives: in a page built by an asynchronous Loader (Settings, back on a
            // page) the segments come after this binding ran, and the choice stayed without its pill. `segments.made` counts them.
            readonly property Item segment: root.currentIndex >= 0 && segments.made > 0 && segments.count > root.currentIndex ? segments.itemAt(root.currentIndex) : null
            readonly property real inset: root.prominent ? 0 : root.pillInset
            property bool sliding: false
            visible: pill.segment !== null
            x: (pill.segment ? pill.segment.x : 0) + pill.inset
            y: pill.inset
            width: Math.max(0, (pill.segment ? pill.segment.width : 0) - 2 * pill.inset)
            height: parent.height - 2 * pill.inset
            radius: Tokens.radiusControl - pill.inset
            // A raised pill: white in the light appearance, a lighter grey in the dark one, with a fine edge. In the dark it is one plate
            // over the track, a thinner one on the shell's Mist, which can be brighter than a window: its text holds 4.5:1 (A2).
            readonly property color raised: Appearance.dark ? Appearance.withAlpha(Appearance.colors.fill, Appearance.windowSurface ? Tokens.materialFillOpacity : Tokens.controlSegmentPillOpacityMistDark)
                : Appearance.colors.windowBackground
            // Prominent in a window that is not key: the neutral grey of the other controls, and in the dark the raised pill's, on which text reads.
            color: !root.prominent ? pill.raised : root.keyLook ? Appearance.colors.selection : Appearance.dark ? pill.raised : Appearance.inactiveFill
            border.width: root.prominent ? 0 : PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio)
            border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Appearance.separatorOpacity)

            RectangularShadow {
                visible: !root.prominent
                anchors.fill: parent
                z: -1
                radius: parent.radius
                blur: Tokens.controlKnobShadowBlur
                offset: Qt.vector2d(0, Tokens.controlKnobShadowOffsetY)
                color: Appearance.withAlpha(Appearance.colors.shadow, Tokens.controlKnobShadowOpacity)
            }

            Behavior on x {
                enabled: pill.sliding && !Appearance.reduceMotion
                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionNormal)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curve
                    onRunningChanged: if (!running)
                        pill.sliding = false
                }
            }
            Behavior on width {
                enabled: pill.sliding && !Appearance.reduceMotion
                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionNormal)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curve
                }
            }
        }
    }

    // Not the first choice, before any segment is there: the pill is drawn in its place, it does not come from the left.
    onCurrentIndexChanged: pill.sliding = segments.made > 0

    contentItem: Row {
        id: row

        Repeater {
            id: segments

            // Segments that arrived or left: read by the pill, which asks for its segment again.
            property int made: 0

            model: root.model
            onItemAdded: segments.made++
            onItemRemoved: segments.made++

            delegate: T.AbstractButton {
                id: segment

                required property var modelData
                required property int index
                readonly property bool selected: segment.index === root.currentIndex

                // An equal share of the control, from one whole device pixel to another: 301 pixels in three make 100, 101 and 100.
                width: root.fill && root.model.length > 0 ? root.edge(segment.index + 1) - root.edge(segment.index) : PixelGrid.snapUp(label.implicitWidth + 2 * Tokens.spacingLg, root.pixelRatio)
                height: root.height
                text: segment.modelData.text
                hoverEnabled: true
                // One tab stop for the whole control (the arrow keys move inside it).
                focusPolicy: Qt.NoFocus
                // The button's own state, which is what it tells assistive technology (it writes over what is set there). The host owns
                // the value: a click asks for it, and the state is the value's again.
                checkable: true
                checked: segment.selected
                onToggled: segment.checked = Qt.binding(() => segment.selected)
                Accessible.role: Accessible.RadioButton
                Accessible.name: segment.modelData.text
                Accessible.onPressAction: if (segment.visible && segment.enabled && root.visible && root.enabled)
                    root.picked(segment.modelData.id)
                Accessible.onToggleAction: if (segment.visible && segment.enabled && root.visible && root.enabled)
                    root.picked(segment.modelData.id)
                onClicked: {
                    root.forceActiveFocus();
                    root.picked(segment.modelData.id);
                }

                background: Item {
                    // The hover and press shades of a segment that is not selected (the selected one is the track's pill).
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: root.prominent ? 0 : root.pillInset
                        radius: Tokens.radiusControl - anchors.margins
                        color: Appearance.withAlpha(Appearance.colors.hover, segment.down ? Tokens.controlPressedOpacity : Tokens.materialHoverOpacity)
                        visible: !segment.selected && root.enabled && (segment.hovered || segment.down)
                    }

                    // Prominent: a hairline between two unselected segments (tabs).
                    Rectangle {
                        visible: root.prominent && segment.index > 0 && !segment.selected && segment.index - 1 !== root.currentIndex
                        y: PixelGrid.snap((parent.height - height) / 2, root.pixelRatio)
                        width: PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio)
                        height: Tokens.controlSegmentDividerHeight
                        color: Appearance.withAlpha(Appearance.colors.text, Tokens.controlSegmentDividerOpacity)
                    }
                }

                // In fill mode the segments share the control's width: a label longer than its segment ends in an ellipsis
                // (it never runs onto the next segment) and the whole text shows in a tooltip (R-8.5); its accessible name is whole.
                leftPadding: root.fill ? Tokens.spacingSm : 0
                rightPadding: root.fill ? Tokens.spacingSm : 0

                Tooltip {
                    id: tip
                    readonly property Item host: segment.Window.contentItem ? segment.Window.contentItem : segment
                    readonly property point place: tip.shown ? segment.mapToItem(tip.host, segment.width / 2, segment.height + Tokens.spacingXs) : Qt.point(0, 0)
                    parent: tip.host
                    z: Number.MAX_SAFE_INTEGER
                    x: Math.max(0, Math.min(tip.host.width - tip.width, tip.place.x - tip.width / 2))
                    y: tip.place.y
                    text: segment.text
                    shown: label.truncated && segment.hovered && !segment.down && segment.visible
                }

                contentItem: Text {
                    id: label
                    textFormat: Text.PlainText
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    text: segment.text
                    opacity: Appearance.dimsDisabled(root) ? Tokens.materialDisabledOpacity : 1
                    color: segment.selected && root.prominent && root.keyLook ? Appearance.colors.selectionText : Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyMenuSize
                    font.weight: Tokens.typographyMenuWeight
                }
            }
        }
    }

    FocusGuard {}

    FocusRing {
        visible: root.visualFocus
    }
}
