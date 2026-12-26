import QtQuick

// The hover and pressed ink over a control's own shape (docs/design-system.md section 8, Hover; owner decision Q-46): it shows in the
// frame the pointer arrives and fades out in motion.fast; a press shows at once, stronger. Put it inside the shape, with its radius.
// Internal to the module (the switches, the slider). Display only: it takes no input.
Rectangle {
    id: root

    property bool hovered: false
    property bool pressed: false

    objectName: "hoverInk"
    anchors.fill: parent
    color: Appearance.withAlpha(Appearance.colors.hover, root.pressed ? Tokens.controlPressedOpacity : Tokens.materialHoverOpacity)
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
