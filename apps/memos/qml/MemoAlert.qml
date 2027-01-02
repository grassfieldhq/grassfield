import QtQuick
import Grassfield.Ui

// A question inside a memo (docs/specs/memos.md): too small for a sheet of its own, the memo asks on its own paper, under its strip: a title, a
// line under it and two buttons. It fades in and out (docs/design-system.md section 9.2; a memo's whole area is too small for a move), and
// takes the keyboard and the pointer from the moment it is asked until it is answered.
Rectangle {
    id: root

    // The question is asked now.
    property bool shown: false
    property string title: ""
    property alias detail: detailText.text
    property alias detailName: detailText.objectName
    // The default button goes on top when they stack (never one that loses something).
    property alias defaultOnTop: buttons.defaultOnTop
    property alias buttonsName: buttons.objectName
    default property alias answers: buttons.data

    visible: root.shown || root.opacity > 0
    enabled: root.shown
    focus: root.shown
    opacity: root.shown ? 1 : 0

    Behavior on opacity {
        NumberAnimation {
            duration: Appearance.duration(Tokens.motionFast)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }

    // The text below is not reachable through the question.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Column {
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            margins: Tokens.memosTextMargin
        }
        spacing: Tokens.spacingSm

        Text {
            width: parent.width
            text: root.title
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            horizontalAlignment: Text.AlignHCenter
            color: Tokens.memosInk
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyTitleWeight
        }

        Text {
            id: detailText
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            horizontalAlignment: Text.AlignHCenter
            color: Tokens.memosInk
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }

        // An alert's buttons share its full width, or stack when a label needs more (docs/design-system.md section 12.10).
        AlertButtons {
            id: buttons
            width: parent.width
        }
    }
}
