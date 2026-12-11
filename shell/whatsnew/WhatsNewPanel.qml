pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// What's New (cahier des charges section 6.11, R-7.2, R-7.3, R-8.3; docs/design-system.md sections 8, 12.10 and 12.17;
// docs/specs/updates.md U40; UI audit 2026-12-09, 5.8): the alert the window shows after an update, in the one alert form
// (AlertFrame and AlertButtons of Grassfield.Ui: panel.alertWidth, radius.alert, the panel Mist with the alert's shadow). From the
// top: the Grassfield symbol in the alert's symbol frame, the bold title, the version, the release's new things (1 to 3), each
// after a short horizon line, and Continue. It is a simple alert, not something that grows from the Dock (R-7.2): it enters
// as an alert, from motion.alertFrom while it fades in (AlertFrame's entrance, when it first shows), and leaves by a fade on
// the exit curve; under Reduce Motion it fades where it stands within motion.reducedMax. The keys: Return, Enter or Space on
// Continue, Esc anywhere continue too; Tab reaches Continue, whose ring shows for the keyboard only. A screen reader reads a
// dialog named by its title, described by the version, a list of the new things and the button. Pure QtQuick and
// Grassfield.Ui (tests/unit/tst_whatsnew.qml); WhatsNewWindow.qml hosts it.
FocusScope {
    id: root

    // The version people read ("1.0.1") and the new things (1 to 3 lines of the signed notes, WhatsNewLogic.items).
    property string version: ""
    property var items: []
    // Set by the host once its window is mapped: the alert enters; cleared when it leaves (a fade).
    property bool shown: false
    // Latched once shown: the alert's entrance runs once; leaving fades it where it stands.
    property bool opened: false
    // The entrance is over (the host measures the Mist under the alert then).
    readonly property bool settled: root.opened && frame.scale === 1 && frame.opacity === 1 && root.opacity === 1

    signal continued

    readonly property Material surface: frame.surface as Material
    // The alert's frame (its entrance's scale; tests).
    readonly property Item frameItem: frame
    readonly property real cornerRadius: frame.cornerRadius

    onShownChanged: {
        if (!root.shown || root.opened)
            return;
        root.opened = true;
        frame.enter();
    }

    width: frame.width
    height: frame.height

    // Coming in, AlertFrame fades and grows the alert; leaving, the whole alert fades on the exit curve.
    opacity: root.shown ? 1 : 0

    Behavior on opacity {
        enabled: !root.shown
        NumberAnimation {
            duration: Appearance.duration(Tokens.motionFast)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curveExit
        }
    }

    Accessible.role: Accessible.Dialog
    Accessible.name: title.text
    Accessible.description: versionLine.text

    Keys.onEscapePressed: root.continued()
    Keys.onReturnPressed: root.continued()
    Keys.onEnterPressed: root.continued()

    AlertFrame {
        id: frame
        focus: true
        // Its entrance runs once, when the host first shows the alert (not when it is built, unseen: the alert's opacity is 0).
        entrance: root.opened

        Item {
            width: Tokens.panelAlertIconFrame
            height: Tokens.panelAlertIconFrame

            // The subject's symbol, as every alert shows (the Grassfield mark stays in its own few places, ADR-0040 IQ-B1 B).
            Icon {
                anchors.centerIn: parent
                size: Tokens.panelAlertIconGlyph
                name: "sparkle"
                color: Appearance.colors.accentGlass
            }
        }

        Text {
            id: title
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: qsTr("What’s New")
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyMenuBoldWeight
            Accessible.role: Accessible.Heading
            Accessible.name: title.text
        }

        ElidedText {
            id: versionLine
            width: parent.width
            textFormat: Text.PlainText
            text: qsTr("Grassfield %1").arg(root.version)
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographySmallWeight
            Accessible.ignored: true
        }

        Column {
            id: list
            width: parent.width
            spacing: Tokens.spacingSm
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

                    ElidedText {
                        id: thing
                        x: Tokens.spacingMd + Tokens.spacingSm
                        width: entry.width - x
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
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

        footer: AlertButtons {
            width: parent.width

            Button {
                id: continueButton
                capsule: true
                primary: true
                focus: true
                text: qsTr("Continue")
                onClicked: root.continued()
            }
        }
    }
}
