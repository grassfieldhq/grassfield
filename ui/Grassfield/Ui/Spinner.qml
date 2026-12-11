import QtQuick
import QtQuick.Shapes
import Grassfield.Ui

// The indeterminate progress indicator of every app (ADR-0039 D4, shared since step 23): beside a section title while
// something is under way, in a view that loads (Files, the Store). Grassfield's one busy form, the horizon arc
// (docs/design-system.md sections 10 and 12.7; UI audit 2026-12-10, section 10.3): a pale track with a short arc of the
// horizon line's weight that turns on it, the same arc as the progress ring's waiting state and the busy pointer (wait,
// progress). It turns only while running and visible; under Reduce Motion it stands still with the arc resting at the top,
// where the track and the arc still say "under way" (a progress motion of the ambient class, docs/design-system.md section 8).
Item {
    id: root

    property bool running: true
    // The arc's turn in degrees, 0 at rest (the arc from the top, clockwise); observable by tests.
    readonly property real angle: arc.rotation
    readonly property real stroke: Tokens.controlSpinnerStroke
    // The arc's colour: the selection colour, as the progress ring's arc and every "on" control; a surface of its own (a
    // widget's sky) passes its ink.
    property color color: Appearance.colors.selection

    implicitWidth: Tokens.controlSpinnerSize
    implicitHeight: Tokens.controlSpinnerSize
    Accessible.role: Accessible.ProgressBar
    Accessible.name: qsTr("In progress")

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: "transparent"
            strokeColor: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
            strokeWidth: root.stroke
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: (Math.min(root.width, root.height) - root.stroke) / 2
                radiusY: radiusX
                startAngle: 0
                sweepAngle: 360
            }
        }
    }

    Shape {
        id: arc
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.color
            strokeWidth: root.stroke
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: (Math.min(root.width, root.height) - root.stroke) / 2
                radiusY: radiusX
                startAngle: -90
                sweepAngle: Tokens.controlSpinnerSweep
            }
        }

        RotationAnimation on rotation {
            id: turn
            running: root.running && root.visible && !Appearance.reduceMotion
            from: 0
            to: 360
            duration: Tokens.controlSpinnerTurnMs
            loops: Animation.Infinite
            // Back at rest when it stops (Reduce Motion, hidden, not running): the still form is always the same picture.
            onRunningChanged: {
                if (!running)
                    arc.rotation = 0;
            }
        }
    }
}
