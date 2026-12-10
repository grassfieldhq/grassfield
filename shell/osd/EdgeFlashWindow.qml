pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import qs.lib
import qs.platform
import qs.services

// The visual alert's flash (cahier des charges section 11 and section 13, Q-27; docs/specs/osd.md § Visual alert): a band of
// Highland Mist (the panel class, as the OSD) Tokens.osdAlertEdge wide along the four edges of the display VisualAlert names,
// with the horizon line (Appearance.colors.accentLine, Tokens.osdAlertLine) along its inner side. It comes in over
// motion.fast on the entrance curve and leaves over motion.normal on the exit curve; under Reduce Motion each is a fade of at
// most 100 ms (Appearance.duration). The colour is not the message: the flash itself is, and the alert sound plays with it.
// Never takes input, never the keyboard; mapped only while a flash shows, so an idle display (a full-screen game, a video) has
// no surface of it. Built by shell.qml while the setting is on.
Variants {
    id: root

    model: Screens.list

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        required property ShellScreen modelData

        readonly property bool primary: modelData !== null && modelData.name === VisualAlert.screenName
        // The band is in view (coming in, held, or fading out).
        readonly property bool showing: VisualAlert.shown || frame.opacity > 0

        screen: modelData
        visible: primary && showing
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "grassfield-visual-alert"
        // qmllint disable missing-type
        // Empty input region: clicks go through.
        mask: Region {}
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && win.visible ? blur : null
        // qmllint enable missing-type

        // The band's four sides, one blur region.
        Region {
            id: blur
            Region {
                item: sideTop
            }
            Region {
                item: sideBottom
            }
            Region {
                item: sideLeft
            }
            Region {
                item: sideRight
            }
        }

        Item {
            id: frame
            anchors.fill: parent
            opacity: VisualAlert.shown && win.primary ? 1 : 0
            Accessible.ignored: true

            Behavior on opacity {
                NumberAnimation {
                    duration: Appearance.duration(VisualAlert.shown ? Tokens.motionFast : Tokens.motionNormal)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: VisualAlert.shown ? Tokens.motionCurveEnter : Tokens.motionCurveExit
                }
            }

            // The sides do not overlap: the top and the bottom span the display, the left and the right fill between them.
            Material {
                id: sideTop
                mistClass: "panel"
                radius: 0
                shadowEnabled: false
                highlightEnabled: false
                borderEnabled: false
                x: 0
                y: 0
                width: frame.width
                height: Tokens.osdAlertEdge
            }
            Material {
                id: sideBottom
                mistClass: "panel"
                radius: 0
                shadowEnabled: false
                highlightEnabled: false
                borderEnabled: false
                x: 0
                y: frame.height - Tokens.osdAlertEdge
                width: frame.width
                height: Tokens.osdAlertEdge
            }
            Material {
                id: sideLeft
                mistClass: "panel"
                radius: 0
                shadowEnabled: false
                highlightEnabled: false
                borderEnabled: false
                x: 0
                y: Tokens.osdAlertEdge
                width: Tokens.osdAlertEdge
                height: frame.height - 2 * Tokens.osdAlertEdge
            }
            Material {
                id: sideRight
                mistClass: "panel"
                radius: 0
                shadowEnabled: false
                highlightEnabled: false
                borderEnabled: false
                x: frame.width - Tokens.osdAlertEdge
                y: Tokens.osdAlertEdge
                width: Tokens.osdAlertEdge
                height: frame.height - 2 * Tokens.osdAlertEdge
            }

            // The horizon line along the band's inner side.
            Rectangle {
                anchors.fill: parent
                anchors.margins: Tokens.osdAlertEdge
                color: "transparent"
                border.width: Tokens.osdAlertLine
                border.color: Appearance.colors.accentLine
            }
        }
    }
}
