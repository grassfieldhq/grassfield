import QtQuick
import Grassfield.Ui

// A ring round a place of the screen, for the pointer's marks (PointerMarksWindow): the accent between two hairlines of the
// colour of its text. The two hold 4.5:1 beside each other, so the ring is seen whatever is under it (docs/design-system.md section 2).
Rectangle {
    id: root

    property real stroke: Tokens.presentationClickStroke

    width: 0
    height: width
    radius: width / 2
    color: "transparent"
    border.width: root.stroke + 2 * Tokens.presentationRingRim
    border.color: Appearance.colors.accentText

    Rectangle {
        anchors.fill: parent
        anchors.margins: Tokens.presentationRingRim
        radius: width / 2
        color: "transparent"
        border.width: root.stroke
        border.color: Appearance.colors.accent
    }
}
