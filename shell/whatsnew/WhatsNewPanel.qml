pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// What's New (cahier des charges section 6.11, R-5.3.2, R-7.2, R-7.3, R-8.3; docs/design-system.md sections 4.3, 5, 8 and 12;
// docs/specs/updates.md U40): the panel the window shows after an update. A Highland Mist panel (class panel, the alert's
// shadow, radius.panel): the title in Fraunces (Heading), the version, the release's three new things, each after a short
// horizon line, and Continue. The keys: Return, Enter or Space on Continue, Esc anywhere continue too; Tab reaches Continue,
// whose ring shows for the keyboard only. A screen reader reads a dialog named by its title, described by the version, a list
// of the new things and the button. Pure QtQuick and Grassfield.Ui (tests/unit/tst_whatsnew.qml); WhatsNewWindow.qml hosts it.
FocusScope {
    id: root

    // The version people read ("1.0.1") and the new things (1 to 3 lines of the signed notes, WhatsNewLogic.items).
    property string version: ""
    property var items: []
    // Set by the host once its window is mapped: the panel sprouts in; cleared when it leaves (a fade).
    property bool shown: false
    // Latched once shown: leaving fades the panel where it stands, it does not shrink back.
    property bool opened: false
    // The entrance is over (the host measures the Mist under the panel then).
    readonly property bool settled: root.opened && root.scale === 1 && root.opacity === 1

    signal continued

    readonly property Material surface: material
    readonly property real cornerRadius: Tokens.radiusPanel

    onShownChanged: {
        if (root.shown)
            root.opened = true;
    }

    width: Tokens.panelDialogWidth
    height: column.implicitHeight + 2 * Tokens.spacingXl

    // The sprout (R-7.2): the panel grows from motion.sproutFrom of its size, passes it by motion.sproutOvershoot and settles
    // over motion.sproutDuration on motion.curveSprout, from its centre (nothing on screen started it); it fades in meanwhile
    // on the enter curve. Leaving: a fade on the exit curve. Reduce Motion (R-7.3): no growth, fades of at most
    // motion.reducedMax.
    scale: root.opened || Appearance.reduceMotion ? 1 : Tokens.motionSproutFrom
    opacity: root.shown ? 1 : 0

    Behavior on scale {
        enabled: !Appearance.reduceMotion
        NumberAnimation {
            duration: Tokens.motionSproutDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Tokens.motionCurveSprout
        }
    }

    Behavior on opacity {
        NumberAnimation {
            duration: Appearance.reduceMotion ? Tokens.motionReducedMax : root.shown ? Tokens.motionNormal : Tokens.motionFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown ? Tokens.motionCurveEnter : Tokens.motionCurveExit
        }
    }

    Accessible.role: Accessible.Dialog
    Accessible.name: heading.text
    Accessible.description: versionLine.text

    Keys.onEscapePressed: root.continued()
    Keys.onReturnPressed: root.continued()
    Keys.onEnterPressed: root.continued()

    Material {
        id: material
        anchors.fill: parent
        mistClass: "panel"
        elevation: "alert"
        radius: root.cornerRadius
    }

    Column {
        id: column
        x: Tokens.spacingXl
        y: Tokens.spacingXl
        width: root.width - 2 * Tokens.spacingXl
        spacing: Tokens.spacingLg

        Column {
            width: parent.width
            spacing: Tokens.spacingXs

            Heading {
                id: heading
                width: parent.width
                text: qsTr("What's New")
            }

            Text {
                id: versionLine
                width: parent.width
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: qsTr("Grassfield %1").arg(root.version)
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographySmallWeight
                Accessible.ignored: true
            }
        }

        Column {
            id: list
            width: parent.width
            spacing: Tokens.spacingMd
            Accessible.role: Accessible.List
            Accessible.name: qsTr("New in this version")

            Repeater {
                model: root.items

                delegate: Item {
                    id: entry

                    required property string modelData

                    width: list.width
                    height: thing.implicitHeight
                    Accessible.role: Accessible.ListItem
                    Accessible.name: entry.modelData

                    // The horizon line before each new thing (docs/design-system.md section 12): window.activeLineHeight of
                    // the accent line, level with the middle of the first line of text. It decorates; the text says it all.
                    Rectangle {
                        y: Math.round((thing.implicitHeight / Math.max(1, thing.lineCount) - height) / 2)
                        width: Tokens.spacingMd
                        height: Tokens.windowActiveLineHeight
                        radius: height / 2
                        color: Appearance.colors.accentLine
                    }

                    Text {
                        id: thing
                        x: Tokens.spacingMd + Tokens.spacingSm
                        width: entry.width - x
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        text: entry.modelData
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                        font.weight: Tokens.typographySmallWeight
                        Accessible.ignored: true
                    }
                }
            }
        }

        Button {
            id: continueButton
            width: parent.width
            capsule: true
            primary: true
            focus: true
            text: qsTr("Continue")
            onClicked: root.continued()
        }
    }
}
