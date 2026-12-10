import QtQuick
import Grassfield.Ui

// One panel's way in and out, the shell's single owner of that motion (cahier des charges R-7.3, R-7.7; docs/design-system.md
// section 8, "Panel, sheet, Le Fil"; lot D). A panel binds its offset to `away` (a share of its travel to the edge it came from)
// and its opacity to `opacity`; the window that holds it stays mapped and keeps it loaded while `present`, takes input only
// while `interactive` (its mask and keyboard follow `shown`, never `present`), and keeps its blur while `blurred`.
//  * In: `enter` "panel" comes in from its edge over motion.panel on the panel curve (its slight overshoot takes `presence` a
//    little past 1); "fade" fades in over motion.fast; "none" is there at once (the menu bar's popovers, as its menus).
//  * Out: motion.normal (220, the exits of the scale) on the exit curve, back towards the edge (a panel that came in from it)
//    or a fade where it stands (`fades`: a centred panel, a popover).
//  * Reduce Motion: nothing slides; in and out are fades within motion.reducedMax (Appearance.duration).
//  * Open again during the exit: the way in starts from wherever the exit has got to (no jump); closed during the way in, the
//    exit starts from there too.
// The compositor does not fade these surfaces as well (one owner of the motion): config/hypr/grassfield/windows.lua gives their
// layers no_anim, or (the Overlay, whose menus keep the compositor's fade) the panel has left before its layer unmaps.
QtObject {
    id: root

    // The panel is open. False plays the exit; true again comes back from where the exit is.
    property bool shown: true
    // How it comes in: "panel", "fade" or "none" (above).
    property string enter: "panel"
    // It leaves by a fade where it stands rather than back towards its edge.
    property bool fades: false

    // The motion's roles (docs/design-system.md section 8): the exit's duration and curve, and the way in of a panel.
    readonly property int exitDuration: Tokens.motionNormal
    readonly property var exitCurve: Appearance.curveExit
    readonly property int enterDuration: enter === "panel" ? Tokens.motionPanel : enter === "fade" ? Tokens.motionFast : 0

    // 0: gone (at its edge, or faded out); 1: at rest.
    property real presence: 0
    // Whether it moves (a sliding panel without Reduce Motion), or only fades.
    readonly property bool slides: !fades && !Appearance.reduceMotion
    // How far towards its edge, a share of the travel: 0 at rest, 1 at the edge; a little under 0 on the panel curve's overshoot.
    readonly property real away: slides ? 1 - presence : 0
    readonly property real opacity: slides ? 1 : Math.max(0, Math.min(1, presence))
    // Leaving: closed, the exit still playing. Read from `presence`, not from the animation, so it holds in the very turn the
    // panel closes (before the exit has started).
    readonly property bool leaving: !shown && presence > 0
    // Keep the window mapped and the panel loaded and drawn.
    readonly property bool present: shown || leaving
    // Pointer and keys reach the panel only while it is open: never while it leaves.
    readonly property bool interactive: shown
    // The blur follows a sliding panel to its edge; a fading panel's blur goes as the fade starts, so it never outlives the Mist.
    readonly property bool blurred: shown || (leaving && slides)

    // The exit has ended (the panel is gone).
    signal finished

    function comeIn(): void {
        exitMotion.stop();
        const ms = Appearance.duration(root.enterDuration);
        if (ms <= 0 || root.presence >= 1) {
            enterMotion.stop();
            root.presence = 1;
            return;
        }
        enterMotion.duration = ms;
        enterMotion.restart();
    }

    function leave(): void {
        enterMotion.stop();
        if (root.presence <= 0) {
            root.presence = 0;
            root.finished();
            return;
        }
        exitMotion.duration = Appearance.duration(root.exitDuration);
        exitMotion.restart();
    }

    onShownChanged: shown ? comeIn() : leave()
    Component.onCompleted: {
        if (shown)
            comeIn();
    }

    readonly property NumberAnimation enterMotion: NumberAnimation {
        target: root
        property: "presence"
        to: 1
        // The panel curve for a panel (its overshoot), the standard curve for a fade and under Reduce Motion.
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.enter === "panel" && !Appearance.reduceMotion ? Tokens.motionCurvePanel : Tokens.motionCurveStandard
    }

    readonly property NumberAnimation exitMotion: NumberAnimation {
        target: root
        property: "presence"
        to: 0
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.curveExit
        onFinished: {
            if (root.presence <= 0)
                root.finished();
        }
    }
}
