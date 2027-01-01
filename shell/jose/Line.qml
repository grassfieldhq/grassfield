pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The horizon over José's field (docs/design-system.md section 12.30): a quiet track at rest, the sweep while an answer is awaited, and dots that go from one side to the other while it is awaited from
// the internet. Under Reduce Motion the line and the dots stand still. Never alone: the head of the panel says the same in words.
Item {
    id: root

    property bool waiting: false
    property bool away: false
    property string accessibleName: ""
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real step: 2 * Tokens.spacingXs

    implicitHeight: PixelGrid.stroke(Tokens.horizonThickness, root.pixelRatio)
    clip: true

    Rectangle {
        anchors.fill: parent
        visible: !root.waiting
        color: Appearance.withAlpha(Appearance.colors.accentLine, Tokens.horizonTrackOpacity)
    }

    HorizonProgress {
        objectName: "joseLine"
        anchors.fill: parent
        visible: root.waiting && !root.away
        indeterminate: visible
        accessibleName: root.accessibleName
    }

    Row {
        id: dots
        objectName: "joseDots"
        visible: root.waiting && root.away
        spacing: Tokens.spacingXs
        Accessible.role: Accessible.ProgressBar
        Accessible.name: root.accessibleName

        property real shift: 0
        x: dots.shift - root.step

        // Steady, as what it stands for: it goes on at one pace, each dot taking the place of the next (tests/ci/motion_curves.py).
        NumberAnimation on shift {
            running: dots.visible && !Appearance.reduceMotion
            from: 0
            to: root.step
            duration: Tokens.motionSlow
            loops: Animation.Infinite
            easing.type: Easing.Linear
        }

        Repeater {
            model: dots.visible ? Math.ceil(root.width / root.step) + 1 : 0

            Rectangle {
                width: Tokens.spacingXs
                height: root.height
                radius: height / 2
                color: Appearance.colors.accentLine
            }
        }
    }
}
