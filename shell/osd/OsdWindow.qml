pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import qs.lib
import qs.platform

// The OSD (spec docs/specs/osd.md): volume, the microphone, brightness, keyboard brightness and the input source, shown on the active display
// (Compositor.activeScreenName, Q-22), a brightness change on the display that changed (Osd.screenName). Grassfield's own form
// (UI audit of 2026-12-09, 5.8; owner decision Q-35): the first card of the Feed's column, as wide as a banner, at the column's
// inset under the menu bar (the banners make room for it), Highland Mist of the panel class with the floating corner; the kind's
// glyph and name, the level in words at the row's end, and under them the level drawn as the horizon line: the Dock's 2 px line
// across the card, thickening to 4 px over the level's length, in the horizon line's colour. Never takes input.
Variants {
    id: root

    model: Screens.list

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        required property ShellScreen modelData

        // The OSD shows on the active display, as the banners offset for it; a brightness change shows on the display that
        // changed (Osd.screenName, ADR-0045 OC-4), which is the active one but for the built-in panel driven from another.
        readonly property bool primary: modelData !== null && modelData.name === Osd.screenName
        readonly property int pad: Tokens.osdTopInset

        // The card is in view (shown, or fading out).
        readonly property bool showing: Osd.shown || card.opacity > 0
        // A full-screen window on this output: a mapped overlay surface, even an empty one, would keep the compositor from
        // scanning the window out directly (games, video), so the idle surface is unmapped there.
        readonly property bool fullscreenHere: modelData !== null && Compositor.fullscreenOn(modelData.name, Compositor.topologyRevision)
        // The level line's colour: the horizon line's (colors.accentLine) where it holds 3.5:1 on the card's Mist, else the text
        // colour, as every ring and line on the Mist falls back (docs/design-system.md section 11).
        readonly property color lineColor: Accent.focusRing(Appearance.colors.accentLine, Appearance.colors.materialTint, Appearance.colors.text, Tokens.controlFocusRingMinContrast)
        readonly property bool levelKind: Osd.kind !== "inputsource" && Osd.kind !== "microphone" && Osd.kind !== "unfit" && Osd.kind !== "notice"

        screen: modelData
        // Mapped on the display the OSD shows on, empty and without input while hidden, for as long as shell.qml keeps this window
        // (30 s after the card last hid, ADR-0056 amendment 2): a key press in a burst only fades the card in, it does not map a
        // surface and wait for its first frame; the first one after the 30 s builds the window again.
        visible: primary && (showing || !fullscreenHere)
        anchors {
            top: true
            right: true
        }
        implicitWidth: Tokens.osdWidth + 2 * win.pad
        implicitHeight: card.y + card.height + win.pad
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "grassfield-osd"
        // qmllint disable missing-type
        // Empty input region: clicks go through.
        mask: Region {}
        // The blur from the middle of the card's fade, in and out (owner decision Q-47; UI audit of 2026-12-12, C3): it no longer outlives the card's fade out.
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && win.visible && Appearance.blurShown(card.opacity) ? blur : null
        // qmllint enable missing-type

        Region {
            id: blur
            item: card
            radius: Tokens.osdRadius
        }

        Item {
            id: card
            x: win.pad
            // The column's inset under the menu bar, as the Feed and the banners.
            y: Tokens.menubarHeight + Tokens.osdTopInset
            width: Tokens.osdWidth
            height: Tokens.osdHeight
            opacity: Osd.shown ? 1 : 0
            Accessible.role: Accessible.ProgressBar
            Accessible.name: Osd.kind === "notice" ? Osd.label : Osd.kind === "unfit" ? kindName.text : Osd.kind === "microphone" ? (Osd.muted ? qsTr("Microphone off") : qsTr("Microphone on")) : Osd.kind === "inputsource" ? qsTr("Input source %1").arg(Osd.label) : Osd.kind === "keyboard" ? qsTr("Keyboard brightness %1%").arg(Math.round(Osd.level * 100)) : Osd.kind === "brightness" ? qsTr("Brightness %1%").arg(Math.round(Osd.level * 100)) : qsTr("Volume %1%").arg(Math.round(Osd.level * 100))

            Behavior on opacity {
                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionNormal)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curve
                }
            }

            // The OSD: the panel class (docs/design-system.md section 4.3), the floating corner of the Feed's column.
            Material {
                mistClass: "panel"
                anchors.fill: parent
                radius: Tokens.osdRadius
            }

            // The row: the kind's glyph and name, the level in words at its end. Without a level (the input source) the row is the
            // card's middle.
            Item {
                id: row
                x: Tokens.spacingLg
                y: win.levelKind ? Tokens.spacingMd : (card.height - height) / 2
                width: card.width - 2 * Tokens.spacingLg
                height: Tokens.osdRowHeight

                Icon {
                    followsText: false
                    id: glyph
                    anchors.verticalCenter: parent.verticalCenter
                    size: Tokens.osdIconSize
                    name: Osd.iconName
                }

                // The kind's name, or the input source's: the headline role (docs/design-system.md section 5).
                ElidedText {
                    id: kindName
                    objectName: "osdKindName"
                    anchors {
                        left: glyph.right
                        leftMargin: Tokens.spacingSm
                        right: value.visible ? value.left : parent.right
                        rightMargin: value.visible ? Tokens.spacingSm : 0
                        verticalCenter: parent.verticalCenter
                    }
                    textFormat: Text.PlainText
                    text: Osd.kind === "unfit" ? qsTr("%1 is too large for that place").arg(Osd.label) : Osd.kind === "inputsource" || Osd.kind === "notice" ? Osd.label : Osd.kind === "microphone" ? qsTr("Microphone") : Osd.kind === "keyboard" ? qsTr("Keyboard Brightness") : Osd.kind === "brightness" ? qsTr("Brightness") : qsTr("Volume")
                    maximumLineCount: 1
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyHeadlineSize
                    font.letterSpacing: Appearance.tracking(Tokens.typographyHeadlineSize)
                    font.weight: Tokens.typographyTitleWeight
                }

                // The level in words (tabular figures, the callout role in the secondary colour): the line's length is not the
                // only telling of it. Muted, the glyph says it and no number shows. The microphone has no level: On or Off.
                Text {
                    id: value
                    objectName: "osdValue"
                    anchors {
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    visible: Osd.kind === "microphone" || win.levelKind && !Osd.muted
                    textFormat: Text.PlainText
                    text: Osd.kind === "microphone" ? (Osd.muted ? qsTr("Off") : qsTr("On")) : qsTr("%1%").arg(Math.round(Osd.level * 100))
                    color: Appearance.colors.textSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCalloutSize
                    font.letterSpacing: Appearance.tracking(Tokens.typographyCalloutSize)
                    font.features: {"tnum": 1}
                }
            }

            // The level as the horizon line (docs/design-system.md section 12.4): the whole range is the Dock's line, the level the
            // line thickened over its length, both in the horizon line's colour; the thickness, not only the colour, tells the
            // level (R-8.4). Muted: the line alone.
            Item {
                id: horizon
                objectName: "osdHorizon"
                visible: win.levelKind
                x: Tokens.spacingLg
                width: card.width - 2 * Tokens.spacingLg
                height: Tokens.osdLevelThickness
                y: card.height - Tokens.spacingMd - height

                Rectangle {
                    id: line
                    objectName: "osdLine"
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: Tokens.osdLineThickness
                    radius: height / 2
                    color: win.lineColor
                }

                Rectangle {
                    id: level
                    objectName: "osdLevel"

                    // The kind the line shows now: when another kind arrives (volume after brightness), the line takes the new
                    // level at once instead of sliding from the previous kind's (LOW, UI audit 2026-11-05). Osd sets the
                    // kind before the level; the Behavior is enabled again once that level is in.
                    property bool steady: true
                    readonly property string kind: Osd.kind

                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * (Osd.muted ? 0 : Math.min(1, Osd.level / Osd.full))
                    height: Tokens.osdLevelThickness
                    radius: height / 2
                    visible: width > 0
                    color: win.lineColor

                    onKindChanged: {
                        level.steady = false;
                        Qt.callLater(() => level.steady = true);
                    }

                    // Under Reduce Motion the level jumps; the OSD itself still fades in and out (ADR-0039 step 5).
                    Behavior on width {
                        enabled: !Appearance.reduceMotion && level.steady
                        NumberAnimation {
                            duration: Appearance.duration(Tokens.motionFast)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }
                }
            }
        }
    }
}
