import QtQuick

// The hover and pressed ink over a control's own shape (docs/design-system.md section 8, Hover; owner decision Q-46): it shows in the
// frame the pointer arrives and fades out in motion.fast; a press shows at once, stronger. Put it inside the shape, with its radius.
// The one form of a hover's ink, in the controls, the shell and the apps (VQ-096); what a hover shows that is not ink fades with HoverFade.
// Display only: it takes no input.
Rectangle {
    id: root

    property bool hovered: false
    property bool pressed: false
    // The ink: the appearance's hover neutral; the text's own colour on a ground that does not follow the appearance (the lock), or on a
    // mark drawn in it.
    property color ink: Appearance.colors.hover

    objectName: "hoverInk"
    anchors.fill: parent
    color: Appearance.withAlpha(root.ink, root.pressed ? Tokens.controlPressedOpacity : Tokens.materialHoverOpacity)
    opacity: root.hovered || root.pressed ? 1 : 0
    visible: opacity > 0

    Behavior on opacity {
        id: fade
        NumberAnimation {
            duration: fade.targetValue > 0 ? 0 : Appearance.duration(Tokens.motionFast)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }
}
