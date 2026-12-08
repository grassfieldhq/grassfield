pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import "Login.js" as Logic

// One output of the login screen (ADR-0071): the default Grassfield artwork under the lock screen's banded scrim, the date and
// the clock at the top, the account (initials, name, password field, one line of messages) near the bottom, the keyboard layout
// button at the foot. Only the primary output carries the account and the field (one keyboard focus, one field); the others
// show the artwork and the clock. A greeter, not a theme: it runs as the `greeter` user, which has no home and no settings, so
// it draws the dark palette (the lock screen's, whatever the appearance) in the Reduce Motion form (a fade, no shake), reads no
// wallpaper and no account picture (Grassfield.Ui's artwork and the initials), and runs no process but its one parent's
// (GreeterRoot's `hyprctl switchxkblayout`).
//
// The typed password: the TextInput's text is read once, in submit(), copied to a local, the field emptied, and the copy handed
// to Login.begin(). Nothing else reads the field's text (tests/ci/greeter_ui.py).
// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var login
    // The output's own account line and keyboard layouts (GreeterRoot).
    property string shownName: ""
    property bool primary: false
    property var layoutEntries: []
    property int layoutIndex: 0
    signal cycleLayout

    readonly property var colors: Tokens.colorDark
    readonly property bool unavailable: !root.login.available

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: Tokens.sessionGround
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "grassfield-greeter"
    WlrLayershell.keyboardFocus: root.primary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // The clock refreshes every second (the greeter has no wall clock service and no settings).
    property date now: new Date()
    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: root.now = new Date()
    }

    function submit(): void {
        if (root.login.busy || field.text.length === 0)
            return;
        const secret = field.text;
        field.text = "";
        root.login.begin(secret);
    }

    Connections {
        target: root.login

        function onClearCountChanged(): void {
            field.text = "";
            if (root.primary)
                field.forceActiveFocus();
        }
    }

    Component.onCompleted: {
        if (root.primary)
            field.forceActiveFocus();
    }

    // Everything fades in once (Reduce Motion's form: at most motion.reducedMax; the greeter has no setting to turn it off).
    FocusScope {
        id: content
        anchors.fill: parent
        focus: true
        opacity: 0
        Component.onCompleted: opacity = 1

        Behavior on opacity {
            NumberAnimation {
                duration: Appearance.duration(Tokens.lockFadeInMs)
            }
        }

        // Escape cancels whatever runs and empties the field (a key the field does not take reaches here).
        Keys.onEscapePressed: root.login.cancel()

        GrassfieldArtwork {
            anchors.fill: parent
        }

        // The banded scrim of the lock screen: dark under the two text bands, light between them.
        Rectangle {
            id: scrim
            anchors.fill: parent
            readonly property color dim: Qt.alpha(root.colors.shadow, Tokens.lockDimOpacity)
            readonly property color clear: Qt.alpha(root.colors.shadow, Tokens.lockScrimClearOpacity)
            readonly property real upperEdge: (dateClock.y + dateClock.height) / Math.max(1, height)
            readonly property real lowerEdge: account.y / Math.max(1, height)
            readonly property real feather: Tokens.lockScrimFeather / Math.max(1, height)
            readonly property bool banded: root.primary && lowerEdge - upperEdge > 2 * feather
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: scrim.dim
                }
                GradientStop {
                    position: scrim.banded ? scrim.upperEdge : 0
                    color: scrim.dim
                }
                GradientStop {
                    position: scrim.banded ? scrim.upperEdge + scrim.feather : 0
                    color: scrim.banded ? scrim.clear : scrim.dim
                }
                GradientStop {
                    position: scrim.banded ? scrim.lowerEdge - scrim.feather : 1
                    color: scrim.banded ? scrim.clear : scrim.dim
                }
                GradientStop {
                    position: scrim.banded ? scrim.lowerEdge : 1
                    color: scrim.dim
                }
                GradientStop {
                    position: 1
                    color: scrim.dim
                }
            }
        }

        Column {
            id: dateClock
            anchors.horizontalCenter: parent.horizontalCenter
            y: Tokens.lockTopMargin
            Accessible.role: Accessible.StaticText
            Accessible.name: Qt.locale().toString(root.now, "dddd d MMMM") + ", " + clockText.text

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: Qt.locale().toString(root.now, "dddd d MMMM")
                color: root.colors.text
                font.family: Tokens.typographyFamily
                font.pixelSize: Tokens.lockDateSize
                font.weight: Tokens.lockDateWeight
                Accessible.ignored: true
            }

            ClockText {
                id: clockText
                anchors.horizontalCenter: parent.horizontalCenter
                color: root.colors.text
                text: Qt.locale().toString(root.now, Qt.locale().timeFormat(Locale.ShortFormat).replace(/:ss|\.ss|\s*t$/g, ""))
                Accessible.ignored: true
            }
        }

        Column {
            id: account
            visible: root.primary
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: Tokens.lockBottomMargin
            }
            spacing: Tokens.spacingSm

            // The account's initials on a disc: the greeter user cannot read a picture from a home.
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Tokens.lockAvatarSize
                height: Tokens.lockAvatarSize
                radius: width / 2
                color: Qt.alpha(root.colors.fill, Tokens.lockAvatarFillOpacity)
                Accessible.ignored: true

                Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: Logic.initials(root.shownName)
                    color: root.colors.text
                    font.family: Tokens.typographyFamily
                    font.pixelSize: Tokens.lockInitialsSize
                    font.weight: Tokens.lockNameWeight
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: root.shownName
                color: root.colors.text
                font.family: Tokens.typographyFamily
                font.pixelSize: Tokens.typographyTitleSize
                font.weight: Tokens.lockNameWeight
                Accessible.role: Accessible.StaticText
                Accessible.name: qsTr("Account: %1").arg(root.shownName)
            }

            // The password field: the lock screen's dark inset, named for assistive technologies, with the shared focus ring.
            FocusScope {
                id: fieldBox
                anchors.horizontalCenter: parent.horizontalCenter
                width: Tokens.lockFieldWidth
                height: Tokens.lockFieldHeight
                opacity: root.unavailable ? Tokens.materialDisabledOpacity : 1
                Accessible.role: Accessible.EditableText
                Accessible.name: qsTr("Password")
                Accessible.passwordEdit: true
                Accessible.focusable: true

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Qt.alpha(root.colors.shadow, Tokens.lockFieldFillOpacity)
                }

                FocusRing {
                    shapeRadius: parent.height / 2
                    visible: field.activeFocus
                }

                TextInput {
                    id: field
                    anchors {
                        fill: parent
                        leftMargin: Tokens.spacingMd
                        rightMargin: Tokens.spacingMd
                    }
                    focus: true
                    activeFocusOnTab: true
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    passwordCharacter: "●"
                    passwordMaskDelay: 0
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhHiddenText
                    // Read-only (not disabled) while greetd works or is missing: the field keeps the keyboard, Escape still cancels.
                    readOnly: root.login.busy || root.unavailable
                    color: root.colors.text
                    selectionColor: root.colors.accent
                    selectedTextColor: root.colors.accentText
                    font.family: Tokens.typographyFamily
                    font.pixelSize: Tokens.typographyBodySize
                    clip: true
                    onAccepted: root.submit()

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: field.text.length === 0
                        textFormat: Text.PlainText
                        text: root.login.busy ? root.login.signingIn : qsTr("Enter Password")
                        color: root.colors.textSecondary
                        font: field.font
                        Accessible.ignored: true
                    }
                }
            }

            // One line under the field: what PAM or greetd said, else the busy state, else nothing. Said by a screen reader.
            Text {
                id: line
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(Tokens.lockMessageMaxWidth, implicitWidth)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                readonly property string shown: root.login.message !== "" ? root.login.message : (root.login.busy ? root.login.signingIn : "")
                text: shown !== "" ? shown : " "
                color: root.colors.text
                font.family: Tokens.typographyFamily
                font.pixelSize: Tokens.typographyCaptionSize
                opacity: shown !== "" ? 1 : 0
                Accessible.role: Accessible.AlertMessage
                Accessible.name: shown

                Behavior on opacity {
                    NumberAnimation {
                        duration: Appearance.duration(Tokens.motionNormal)
                    }
                }
            }
        }

        // The foot: the keyboard layout, a button that cycles through the layouts of the machine.
        Button {
            id: layoutButton
            visible: root.primary && root.layoutEntries.length > 1
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: Tokens.spacingLg
            }
            push: true
            text: Logic.layoutLabel(root.layoutEntries[root.layoutIndex])
            Accessible.name: qsTr("Keyboard layout: %1. Press to switch.").arg(layoutButton.text)
            onClicked: root.cycleLayout()
        }
    }
}
