import qs.services
import QtQuick
import Grassfield.Ui
import "Indicators.js" as Indicators

// Remove from Dock (docs/design-system.md section 8 "Remove from Dock"; UI audit 2026-12-09 T5.4 and 10.3): the icon let go
// outside the Dock dissolves into Mist where it was let go. It fades out over motion.normal on the exit curve while a veil of the
// Dock's Mist (the hover veil's shape) rises behind it and goes with it. Nothing moves or grows: no burst, no
// "poof" (CLAUDE.md section 3). Reduce Motion: the icon fades within motion.reducedMax, no veil (Indicators.dissolvePlan). The
// removal sound (dock-remove, section 9) starts with it, so the two are one event. Dock.qml creates it over the tiles at the
// icon's place; it destroys itself when it is done.
Item {
    id: root
    objectName: "dockDissolve"

    // The icon as the tile drew it.
    property string source: ""
    property string fallbackLabel: ""
    property real size: 0
    property bool darkAppearance: false
    property real surfaceLuma: -1
    readonly property var plan: Indicators.dissolvePlan(Appearance.reduceMotion, Tokens.motionNormal, Tokens.motionReducedMax)
    readonly property bool running: anim.running
    property real iconAmount: 1
    property real veilAmount: 0

    width: root.size
    height: root.size

    // Starts the dissolve and its sound.
    function start(): void {
        Sounds.play("dock-remove");
        anim.start();
    }

    Material {
        objectName: "dockDissolveVeil"
        readonly property var r: Indicators.veilRect(0, 0, root.size, Tokens.dockVeilInset)
        visible: root.plan.veil
        x: r.x
        y: r.y
        width: r.w
        height: r.h
        mistClass: "dock"
        radius: Indicators.veilRadius(Tokens.dockVeilRadius, root.size, Tokens.dockIconSize)
        shadowEnabled: false
        opacity: root.veilAmount
    }

    TintedIcon {
        objectName: "dockDissolveIcon"
        anchors.fill: parent
        darkAppearance: root.darkAppearance
        surfaceLuma: root.surfaceLuma
        size: root.size
        source: root.source
        fallback: "app"
        fallbackLabel: root.fallbackLabel
        opacity: root.iconAmount
    }

    // retarget-ok: the dissolve is an item made for this one removal and destroyed when it ends: it never starts again
    ParallelAnimation {
        id: anim

        onFinished: root.destroy()

        NumberAnimation {
            target: root
            property: "iconAmount"
            from: 1
            to: 0
            duration: root.plan.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curveExit
        }

        SequentialAnimation {
            NumberAnimation {
                target: root
                property: "veilAmount"
                from: 0
                to: root.plan.veil ? 1 : 0
                duration: root.plan.duration / 2
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
            NumberAnimation {
                target: root
                property: "veilAmount"
                to: 0
                duration: root.plan.duration / 2
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curveExit
            }
        }
    }
}
