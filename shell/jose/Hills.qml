pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Grassfield.Ui
import "Ridge.js" as Ridge

// The hills that rise from a line while the microphone is open (docs/design-system.md section 12.30): the horizon becomes the land. Grassfield does not hear the microphone, the
// dictation tool does: they breathe slowly and follow no voice. Under Reduce Motion they stand still. Nothing runs while they are down.
Item {
    id: root

    property bool up: false
    readonly property var colours: ArtworkLogic.scenePalette(Tokens, Appearance.dark, Appearance.increaseContrast).hills

    property real level: root.up ? 1 : 0
    Behavior on level {
        NumberAnimation {
            duration: Appearance.reduceMotion ? 0 : Tokens.motionPanel
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Tokens.motionCurveEnter
        }
    }
    property real phase: 0
    NumberAnimation on phase {
        from: 0
        to: 2 * Math.PI
        duration: Tokens.joseHillsMs
        loops: Animation.Infinite
        // Round and round: a curve would stop it at each turn.
        easing.type: Easing.Linear
        running: root.level > 0 && root.visible && !Appearance.reduceMotion
    }

    implicitHeight: Tokens.joseHillsHeight
    visible: root.level > 0
    opacity: Appearance.reduceMotion && !root.up ? 0 : 1
    clip: true
    Accessible.ignored: true

    Repeater {
        model: 3

        Shape {
            id: hill
            required property int index
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.colours[hill.index]
                PathSvg {
                    path: Ridge.swell(hill.index, root.phase, root.level, root.width, root.height)
                }
            }
        }
    }
}
