import QtQuick
import Grassfield.Ui

// A few words over a pane: the address of a link, what was just done. An opaque plate (only Highland Mist is translucent), so it reads
// on any text under it. It fades (a fade within motion.reducedMax under Reduce Motion).
Rectangle {
    id: root

    property bool shown: false
    property string text: ""
    property real maximumWidth: 0
    property int elide: Text.ElideRight
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    width: PixelGrid.snapUp(Math.min(root.maximumWidth, label.implicitWidth + 2 * Tokens.spacingSm), root.pixelRatio)
    height: PixelGrid.snapUp(label.implicitHeight + 2 * Tokens.spacingXs, root.pixelRatio)
    radius: Tokens.radiusControl
    color: Appearance.colors.windowBackground
    border.width: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
    border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    opacity: root.shown ? 1 : 0
    visible: opacity > 0
    Accessible.role: Accessible.AlertMessage
    Accessible.name: root.text

    // What it said stays while it fades out.
    onTextChanged: {
        if (root.text !== "")
            label.text = root.text;
    }

    Behavior on opacity {
        NumberAnimation {
            duration: Appearance.duration(Tokens.motionFast)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }

    ElidedText {
        id: label
        anchors.centerIn: parent
        width: parent.width - 2 * Tokens.spacingSm
        textFormat: Text.PlainText
        elide: root.elide
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
    }
}
