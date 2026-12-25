pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import qs.lib
import qs.services
import "../services/PointerMarksLogic.js" as Logic

// The pointer's marks (ADR-0066 slice A11, ADR-0079 section 5; docs/specs/capture-suite.md § 3.4): one Overlay surface per display, over
// everything but the lock, so a recording shows them too. Never takes input, never the keyboard; mapped only while a mark shows.
// Built by shell.qml while clicks are shown or the pointer is being found.
// Show Clicks: a press lights a ring that opens from the pointer and fades over motion.slow; under Reduce Motion a still ring that
// fades in motion.reducedMax.
// Find Pointer: a large ring closes on the pointer in motion.panel, stays a moment and fades; it goes with the pointer. Under Reduce
// Motion it is a still ring round it from the start.
Variants {
    id: root

    model: Screens.list

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        required property ShellScreen modelData

        // The display went away: its surface goes with it (Variants).
        readonly property var area: win.modelData ? ({x: win.modelData.x, y: win.modelData.y, width: win.modelData.width, height: win.modelData.height}) : null

        screen: modelData
        readonly property var findPlace: PointerMarks.finding ? Logic.placeOn(win.area, PointerMarks.findAt) : null
        visible: clicks.count > 0 || win.findPlace !== null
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
        WlrLayershell.namespace: "grassfield-pointer-marks"
        // qmllint disable missing-type
        // Empty input region: the click goes to what is under it.
        mask: Region {}
        // qmllint enable missing-type

        ListModel {
            id: clicks
        }

        Connections {
            target: PointerMarks

            function onClicked(x: real, y: real): void {
                const at = Logic.placeOn(win.area, {x: x, y: y});
                if (at)
                    clicks.append({cx: at.x, cy: at.y});
            }
            // Turned off or locked: what shows goes at once.
            function onClicksOnChanged(): void {
                if (!PointerMarks.clicksOn)
                    clicks.clear();
            }
        }

        Repeater {
            model: clicks

            PointerRing {
                id: ring

                required property int index
                required property real cx
                required property real cy
                // 0 when it lights, 1 when it is gone.
                property real phase: 0
                readonly property bool still: Appearance.reduceMotion

                Accessible.ignored: true
                x: ring.cx - width / 2
                y: ring.cy - width / 2
                width: Logic.around(Tokens.presentationClickSize, Settings.pointerSize) * (ring.still ? 1 : Tokens.presentationClickFrom + (1 - Tokens.presentationClickFrom) * ring.phase)
                opacity: 1 - ring.phase

                SequentialAnimation {
                    running: true
                    onFinished: clicks.remove(ring.index)

                    PauseAnimation {
                        duration: ring.still ? Tokens.presentationClickHoldMs : 0
                    }
                    NumberAnimation {
                        target: ring
                        property: "phase"
                        to: 1
                        duration: Appearance.duration(Tokens.motionSlow)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.motionCurveEnter
                    }
                }
            }
        }

        Loader {
            active: PointerMarks.finding
            sourceComponent: PointerRing {
                id: found

                // 0 as large as it starts, 1 closed on the pointer.
                property real phase: 0
                readonly property bool still: Appearance.reduceMotion
                readonly property real closed: Logic.around(Tokens.presentationFindSize, Settings.pointerSize)

                Accessible.ignored: true
                visible: win.findPlace !== null
                x: (win.findPlace?.x ?? 0) - width / 2
                y: (win.findPlace?.y ?? 0) - width / 2
                width: found.still ? found.closed : Tokens.presentationFindFrom + (found.closed - Tokens.presentationFindFrom) * found.phase
                stroke: Tokens.presentationFindStroke
                opacity: 0

                FrameAnimation {
                    running: true
                    onTriggered: PointerMarks.follow()
                }

                Connections {
                    target: PointerMarks

                    // Found again while the ring shows: a new ring, which fades in large, not the old one growing back.
                    function onFindsChanged(): void {
                        closing.stop();
                        found.opacity = 0;
                        found.phase = 0;
                        closing.start();
                    }
                }

                SequentialAnimation {
                    id: closing

                    running: true
                    onFinished: PointerMarks.findEnded()

                    ParallelAnimation {
                        NumberAnimation {
                            target: found
                            property: "opacity"
                            to: 1
                            duration: Appearance.duration(Tokens.motionFast)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Tokens.motionCurveEnter
                        }
                        NumberAnimation {
                            target: found
                            property: "phase"
                            to: 1
                            duration: Tokens.motionPanel
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Tokens.motionCurveEnter
                        }
                    }
                    PauseAnimation {
                        duration: Tokens.presentationFindHoldMs
                    }
                    NumberAnimation {
                        target: found
                        property: "opacity"
                        to: 0
                        duration: Appearance.duration(Tokens.motionNormal)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.motionCurveExit
                    }
                }
            }
        }
    }
}
