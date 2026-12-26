pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import qs.lib
import qs.platform
import qs.services
import "SwitcherModel.js" as Model

// App switcher surface (spec docs/specs/switcher.md): one overlay window per screen, mapped only on the controller's
// screen while a session runs. It takes the keyboard (exclusive) the moment the session starts, so that it sees the Super
// release itself, and stays transparent until the panel is due (quick switch). The panel is Grassfield's (UI audit of
// 2026-12-09, 5.8; owner decision Q-35): a centred Mist panel with the floating corner, one large icon per app (most recently
// used first), the horizon ring round the chosen one (the Overview's selection ring, in the horizon line's colour) and its
// name under the row in the headline role (Inter 13/600). Hover selects, a click activates.
Variants {
    id: root

    required property var controller

    model: Screens.list

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        required property ShellScreen modelData

        // Session running on this output: the surface is mapped and holds the keyboard.
        readonly property bool grabbing: root.controller.active && root.controller.screenName === (modelData ? modelData.name : "")
        readonly property bool shown: root.controller.shown && grabbing
        readonly property var layout: Model.grid(root.controller.apps.length, width - 2 * (Tokens.switcherEdgeMargin + Tokens.switcherPadding), Tokens.switcherPitch)
        readonly property int selected: root.controller.selected
        // The horizon ring's colour: the horizon line's (colors.accentLine) where it holds 3.5:1 on the panel's Mist, else the
        // text colour, as every ring falls back (docs/design-system.md sections 11 and 12.13; the Overview's ringColor).
        readonly property color ringColor: Accent.focusRing(Appearance.colors.accentLine, Appearance.colors.materialTint, Appearance.colors.text, Tokens.controlFocusRingMinContrast)

        screen: modelData
        // Mapped a moment longer than it holds the keyboard: a layer destroyed while Exclusive leaves the compositor with no
        // keyboard focus (the cancelled switch must give it back).
        visible: release.mapped
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: grabbing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "grassfield-switcher"
        // qmllint disable missing-type
        // The whole surface takes input during the switch; nothing once it ended: it stays mapped a moment for the
        // keyboard release, and a click then belongs to the window under it.
        mask: win.grabbing ? null : passThrough
        // The blur from the middle of the panel's fade, in and out (owner decision Q-47; UI audit of 2026-12-12, C3).
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && Appearance.blurShown(panel.opacity) ? blur : null
        // qmllint enable missing-type

        // The panel as drawn: it grows from switcher.fadeScale about its centre, and a Region that follows an item ignores the
        // item's scale (UI audit of 2026-12-12, O6). The panel's parent fills the window: its coordinates are the window's.
        Region {
            id: blur
            x: panel.x + panel.width * (1 - panel.scale) / 2
            y: panel.y + panel.height * (1 - panel.scale) / 2
            width: panel.width * panel.scale
            height: panel.height * panel.scale
            radius: Tokens.switcherPanelRadius * panel.scale
        }

        Region {
            id: passThrough
        }

        KeyboardRelease {
            id: release
            shown: win.grabbing
        }

        // Ended but still mapped (the hold): a press the compositor delivered before the empty mask landed (late whenever the
        // GUI thread was busy) is swallowed here, never handled by the tile under it.
        MouseArea {
            anchors.fill: parent
            z: 1000
            visible: !win.grabbing
            acceptedButtons: Qt.AllButtons
        }

        onGrabbingChanged: {
            if (grabbing)
                keys.forceActiveFocus();
        }

        // A click outside the panel cancels.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: root.controller.cancel()
        }

        Item {
            id: keys

            // Tab and Q/H are binds of the compositor config (they never reach a client); the rest comes through the grab.
            focus: true
            Keys.onReleased: event => {                // The modifier release (the compositor config's release bind is the second path).
                if (event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R || event.key === Qt.Key_Meta) {
                    event.accepted = true;
                    root.controller.release("");
                }
            }
            Keys.onPressed: event => {                event.accepted = true;
                switch (event.key) {
                case Qt.Key_Escape:
                    root.controller.cancel();
                    break;
                case Qt.Key_Left:
                case Qt.Key_Backtab:
                    root.controller.step(-1, true, "");
                    break;
                case Qt.Key_Right:
                    root.controller.step(1, true, "");
                    break;
                case Qt.Key_Tab:
                    root.controller.step((event.modifiers & Qt.ShiftModifier) !== 0 ? -1 : 1, true, "");
                    break;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    root.controller.release("");
                    break;
                default:
                    event.accepted = false;
                }
            }
        }

        Item {
            id: panel

            readonly property real cell: Tokens.switcherPitch
            readonly property real nameTop: Tokens.switcherPadding + win.layout.rows * cell + Tokens.switcherNameGap

            anchors.centerIn: parent
            width: win.layout.columns * cell + 2 * Tokens.switcherPadding
            height: nameTop + Tokens.switcherNameHeight + Tokens.switcherPadding
            opacity: win.shown ? 1 : 0
            scale: win.shown || Appearance.reduceMotion ? 1 : Tokens.switcherFadeScale
            Accessible.role: Accessible.List
            Accessible.name: qsTr("App Switcher")

            Behavior on opacity {
                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionFast)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curve
                }
            }

            Behavior on scale {
                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionFast)
                    // Arriving: the enter curve (ADR-0039 step 20).
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curveEnter
                }
            }

            // Swallows clicks on the panel itself.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            // The Switcher's panel: Highland Mist of the panel class (docs/design-system.md section 4.3), the floating corner.
            Material {
                mistClass: "panel"
                anchors.fill: parent
                radius: Tokens.switcherPanelRadius
            }

            Repeater {
                model: root.controller.apps

                delegate: Item {
                    id: tile

                    required property var modelData
                    required property int index
                    readonly property bool current: index === win.selected

                    x: Tokens.switcherPadding + (index % win.layout.columns) * panel.cell
                    y: Tokens.switcherPadding + Math.floor(index / win.layout.columns) * panel.cell
                    width: panel.cell
                    height: panel.cell
                    Accessible.role: Accessible.Button  // button-ok: an app's tile in the Switcher
                    Accessible.name: modelData.entry ? Apps.displayName(modelData.entry) : modelData.name
                    Accessible.focused: current
                    Accessible.onPressAction: root.controller.click(index)

                    // The selection: the one selection ring (SelectionRing) outside the card round the icon (the card itself
                    // is not drawn), the Overview's, so the chosen app is told by a shape, not a tint (R-8.4). The Switcher
                    // is driven by the keyboard from start to end: the ring is its keyboard place, shown in every mode,
                    // Increase Contrast included.
                    Item {
                        anchors.centerIn: parent
                        width: Tokens.switcherSelectionSize
                        height: width

                        SelectionRing {
                            objectName: "switcherRing"
                            shapeRadius: Tokens.switcherSelectionRadius
                            visible: tile.current
                            ringColor: win.ringColor
                        }
                    }

                    TintedIcon {
                        anchors.centerIn: parent
                        size: Tokens.switcherIconSize
                        source: ThemeIcons.appIcon(tile.modelData.icon, "application-x-executable")
                        asynchronous: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        // Selection follows the pointer when it moves, not when the panel appears under it.
                        onPositionChanged: root.controller.hover(tile.index)
                        onClicked: root.controller.click(tile.index)
                    }
                }
            }

            ElidedText {
                id: name

                readonly property real center: Tokens.switcherPadding + ((win.selected < 0 ? 0 : win.selected) % win.layout.columns + 0.5) * panel.cell
                readonly property real limit: panel.width - 2 * Tokens.switcherPadding

                width: Math.min(implicitWidth, limit)
                x: Math.max(Tokens.switcherPadding, Math.min(panel.width - Tokens.switcherPadding - width, center - width / 2))
                y: panel.nameTop
                height: Tokens.switcherNameHeight
                // The app's name in the shell's language (Apps.displayName), whatever DockModel copied.
                readonly property var app: root.controller.apps[win.selected]
                text: app ? (app.entry ? Apps.displayName(app.entry) : app.name) : ""
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: Appearance.colors.text
                // The headline role, Inter 13/600 (docs/design-system.md section 5).
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.switcherNameSize
                font.letterSpacing: Appearance.tracking(Tokens.switcherNameSize)
                font.weight: Tokens.typographyTitleWeight
            }
        }
    }
}
