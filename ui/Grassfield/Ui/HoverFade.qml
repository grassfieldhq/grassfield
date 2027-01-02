import QtQuick

// The time of a hover (docs/design-system.md section 8, Hover; owner decision Q-46), for what a hover shows that is not ink (HoverInk): a
// close button, a picture's actions. In the frame the pointer arrives, and a fade in motion.fast when it goes:
// `HoverFade on opacity {}` over an opacity of 1 or 0.
Behavior {
    id: root

    NumberAnimation {
        duration: root.targetValue > 0 ? 0 : Appearance.duration(Tokens.motionFast)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.curve
    }
}
