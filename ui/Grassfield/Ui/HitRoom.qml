import QtQuick

// The room above and under a control drawn less than density.minHit (24) tall, up to that height, which answers a click as the control
// does (R-5.4.3); the look and the layout are unchanged. Declared in the control, behind it: the control keeps its own presses (a
// containmentMask does not reach past an item's bounds). Internal to the module (the switch, a row's pop-up).
MouseArea {
    z: -1
    anchors.fill: parent
    anchors.topMargin: -Math.max(0, (Tokens.densityMinHit - parent.height) / 2)
    anchors.bottomMargin: anchors.topMargin
}
