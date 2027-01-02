pragma ComponentBehavior: Bound
pragma Translator: "GreeterScreen" // docs/specs/i18n.md
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import "Login.js" as Logic

// One output of the login screen (ADR-0071): the lock face of the lock screen on the default Grassfield artwork. The face is
// Grassfield.Ui's (ADR-0071, amendment of the shared lock face), the very components the lock screen draws: Highland Mist of the
// lock class in two reliefs (LockMist), the date and the clock (LockClock), the initials (AccountPicture), the password field
// (PasswordField with the lock's settings), the line under it with the Caps Lock hint (LockMessage) and the wrong-password cue
// (ShakeCue). Only the primary output carries the account and the field (one keyboard focus, one field); the others show the
// artwork, the Mist and the clock. At the foot: the keyboard layout (by name), Change User (with several accounts), Restart and
// Shut Down, or, while somebody's session is open on this computer, a line that says why they are not there (ADR-0096).
// Several person accounts (owner decision Q-31, ADR-0071 A-14): the account column starts as the account picker
// (AccountPicker.qml, the same pieces: the initials over the name), on the launcher's default account; Return chooses, and the
// column becomes that account's face and field. Escape on the empty field, or Change User, goes back to the picker.
// A greeter, not a theme: it runs as the `greeter` user, which has no home and no settings, so it draws the dark palette (the lock
// face's, whatever the appearance) in the Reduce Motion form (a fade, no shake), reads no wallpaper and no account picture
// (Grassfield.Ui's artwork and the initials), and runs no process of its own: its parent's fixed commands (shell.qml) are
// asked for through signals.
//
// The typed password: PasswordField holds it (Grassfield.Ui, the lock's own field and discipline: on Return, submit() copies the
// text once, empties the field and hands the copy over); this screen gives the copy to Login.begin() and reads nothing else of the
// field (tests/ci/greeter_ui.py).
// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var login
    // The output's own account line and keyboard layouts (shell.qml).
    property string shownName: ""
    // The account the picker starts on (the launcher's default, Logic.defaultIndex).
    property int defaultAccount: 0
    property bool primary: false
    property var layoutEntries: []
    property int layoutIndex: 0
    // XKB's names of the layouts (Logic.xkbNames), {} until read.
    property var layoutNames: ({})
    // The same in the screen's language, index for index (Logic.layoutTitles); [] without a translation.
    property var layoutTitles: []
    readonly property string layoutName: root.layoutTitles[root.layoutIndex] || Logic.layoutLabel(root.layoutEntries[root.layoutIndex], root.layoutNames)
    // Whether Restart and Shut Down are offered: "yes", "no" (somebody's session is open), "" (not known yet: neither).
    property string power: ""
    signal cycleLayout
    signal restart
    signal shutDown

    // The lock face's palette: the dark one, through Appearance as the lock reads it (outside dev it is Tokens.colorDark).
    readonly property var colors: Appearance.darkColors
    readonly property bool unavailable: !root.login.available
    // Several accounts and none chosen yet: the account column is the picker.
    readonly property bool choosing: root.login.canChoose && root.login.user === ""
    // The account column's keyboard target, where Tab comes back to: the picker's tile while choosing, else the password field.
    readonly property Item formItem: root.choosing ? picker.currentTile : field
    // Where Tab goes after the column (Show Details, when there are details, else the foot's first capsule), and back before the foot.
    readonly property Item footFirst: layoutButton.visible ? layoutButton : (changeUserButton.visible ? changeUserButton : restartButton)
    readonly property Item afterForm: detailsButton.visible ? detailsButton : root.footFirst
    readonly property Item beforeFoot: detailsButton.visible ? detailsButton : root.formItem
    // Show Details is open (closed again whenever the details change).
    property bool detailsShown: false
    // The foot's capsules: the password field's dark inset.
    readonly property color footFill: Appearance.withAlpha(root.colors.shadow, Tokens.lockFieldFillOpacity)
    // Their keyboard ring: the lock face's white ring.
    readonly property color footRing: Appearance.withAlpha(root.colors.text, Tokens.lockFocusRingOpacity)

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

    // The hills at this hour, in the dark set (owner decision Q-197, ADR-0131): the fixed hours of the time-of-day rule (TimeOfDay.js),
    // which ask for nothing but the clock: this screen reads no time zone table. Near sunrise and sunset the desktop, which follows the
    // zone's sun, may be one hour of the day ahead or behind.
    readonly property double minute: Math.floor(root.now.getTime() / 60000) * 60000
    readonly property string variant: TimeOfDay.at(root.minute, null, TimeOfDay.rules(Tokens)).phase + ".dark"

    Connections {
        target: root.login

        function onClearCountChanged(): void {
            field.clear();
            if (root.primary && !root.choosing)
                field.forceActiveFocus();
        }

        // An account chosen: its field takes the keyboard; back to the picker: the tile the keyboard was on.
        function onUserChanged(): void {
            if (root.primary)
                root.focusForm();
        }

        function onDetailsChanged(): void {
            root.detailsShown = false;
        }

        // A refused password: the field's cue that does not rest on colour (here its Reduce Motion form, a fade).
        function onFailed(): void {
            if (root.primary)
                cue.restart();
        }
    }

    Component.onCompleted: {
        if (root.primary)
            root.focusForm();
    }

    // The keyboard to what the account column shows: the picker's tile, else the password field.
    function focusForm(): void {
        if (root.choosing)
            picker.focusCurrent();
        else
            field.forceActiveFocus();
    }

    // The two buttons go when somebody's session opens: a press already asked for is forgotten, and the keyboard, if it was on one of
    // them, goes back to the form.
    onPowerChanged: {
        root.disarmPower();
        if (root.primary && root.power !== "yes")
            Qt.callLater(root.keepKeyboard);
    }
    function keepKeyboard(): void {
        if (!root.formItem.activeFocus && !detailsButton.activeFocus && !layoutButton.activeFocus && !changeUserButton.activeFocus)
            root.focusForm();
    }

    // Restart and Shut Down ask twice (ADR-0071): neither is armed any more.
    function disarmPower(): void {
        restartButton.armed = false;
        shutDownButton.armed = false;
    }

    // Escape: an armed Restart or Shut Down goes back to rest first; otherwise the attempt is cancelled and the field emptied;
    // with several accounts, an Escape on the empty field goes back to the picker (the field takes the first Escape while it holds
    // text, and an attempt under way is cancelled first).
    function backOut(): void {
        if (restartButton.armed || shutDownButton.armed)
            root.disarmPower();
        else if (root.login.canChoose && !root.choosing && !root.login.busy)
            root.login.unchoose();
        else
            root.login.cancel();
    }

    // A capsule of the foot: the password field's dark inset, the lock face's white ring (lock.focusRingOpacity: 3:1 over the
    // Mist on any wallpaper; the accent ring is not). Reached with Tab; a click never takes the keyboard from the field.
    component FootButton: Button {
        push: true
        fillColor: root.footFill
        focusRingColor: root.footRing
        focusPolicy: Qt.TabFocus
    }

    // Restart or Shut Down, asked twice: the first press arms the button, which then says what a second press does ("Restart
    // now?", announced to assistive technologies as its new name); a second press within lock.powerConfirmMs confirms. Escape,
    // the keyboard leaving it, a click elsewhere, typing, the other button or the window's end disarm it. The new word fades in
    // (motion.fast, a fade at most motion.reducedMax under Reduce Motion, which the greeter always draws).
    component PowerButton: FootButton {
        id: power

        property string restText: ""
        property string armedText: ""
        property string restName: ""
        property string armedName: ""
        property bool armed: false
        // The second press, within the window: the one way to the command (shell.qml's fixed argv).
        signal confirmed

        text: power.armed ? power.armedText : power.restText
        Accessible.name: power.armed ? power.armedName : power.restName
        onClicked: {
            if (power.armed) {
                power.armed = false;
                power.confirmed();
            } else {
                root.disarmPower();
                power.armed = true;
            }
        }
        onActiveFocusChanged: {
            if (!power.activeFocus)
                power.armed = false;
        }
        onArmedChanged: {
            if (power.armed)
                armedWindow.restart();
            else
                armedWindow.stop();
            wordFade.restart();
        }

        Timer {
            id: armedWindow
            interval: Tokens.lockPowerConfirmMs
            onTriggered: power.armed = false
        }

        NumberAnimation {
            id: wordFade
            target: power.contentItem
            property: "opacity"
            from: 0
            to: 1
            duration: Appearance.duration(Tokens.motionFast)
        }
    }

    // Soft drop shadow under the white text, as the lock draws it (decoration only: the Mist carries the contrast).
    component TextShadow: MultiEffect {
        shadowEnabled: true
        shadowColor: root.colors.shadow
        shadowOpacity: Tokens.lockTextShadowOpacity
        shadowBlur: Tokens.lockTextShadowBlur
        shadowVerticalOffset: Tokens.lockTextShadowOffsetY
    }

    // Everything fades in once, and out to the ground once the password is accepted, before the session starts (Reduce Motion's form: at
    // most motion.reducedMax; the greeter has no setting to turn it off). A session that cannot start brings it back.
    FocusScope {
        id: content
        anchors.fill: parent
        focus: true
        property bool entered: false
        opacity: content.entered && !root.login.launching ? 1 : 0
        Component.onCompleted: content.entered = true

        Behavior on opacity {
            NumberAnimation {
                duration: root.login.launching ? root.login.leaveMs : Appearance.duration(Tokens.lockFadeInMs)
            }
        }

        // Escape disarms Restart or Shut Down, else cancels whatever runs and empties the field (the field takes the first Escape
        // while it holds text).
        Keys.onEscapePressed: root.backOut()

        GrassfieldArtwork {
            anchors.fill: parent
            variant: root.variant
        }

        // Highland Mist of the lock class, banded under the two text columns as on the lock (the whole surface is the near plane
        // above the clock; on an output without the account, down to the bottom edge).
        LockMist {
            anchors.fill: parent
            upperY: dateClock.y + dateClock.height
            lowerY: root.primary ? account.y : height
            variant: root.variant
        }

        // Any click focuses the password field, as on the lock, or the picker's tile (and leaves an armed Restart or Shut Down).
        MouseArea {
            anchors.fill: parent
            enabled: root.primary
            onPressed: {
                root.disarmPower();
                root.focusForm();
            }
        }

        LockClock {
            id: dateClock
            anchors.horizontalCenter: parent.horizontalCenter
            y: Tokens.lockTopMargin
            layer.enabled: true
            layer.effect: TextShadow {}
            date: root.now
            textColor: root.colors.text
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

            // Several accounts, none chosen: the picker, on the launcher's default account (owner decision Q-31).
            AccountPicker {
                id: picker
                visible: root.choosing
                anchors.horizontalCenter: parent.horizontalCenter
                accounts: root.login.accounts
                currentIndex: root.defaultAccount
                maxWidth: root.width - 2 * Tokens.lockBottomMargin
                textColor: root.colors.text
                fillColor: root.colors.fill
                ringColor: root.footRing
                shadowColor: root.colors.shadow
                tabTarget: root.afterForm
                backtabTarget: shutDownButton
                onChosen: index => {
                    root.disarmPower();
                    root.login.choose(index);
                }
            }

            // The account's initials: the greeter user cannot read a picture from a home.
            AccountPicture {
                visible: !root.choosing
                anchors.horizontalCenter: parent.horizontalCenter
                name: root.shownName
                loginName: root.login.user
                textColor: root.colors.text
                fillColor: Appearance.withAlpha(root.colors.fill, Tokens.lockAvatarFillOpacity)
            }

            Text {
                visible: !root.choosing
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: root.shownName
                color: root.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyTitleSize
                font.weight: Tokens.lockNameWeight
                layer.enabled: true
                layer.effect: TextShadow {}
                Accessible.role: Accessible.StaticText
                Accessible.name: qsTr("Account: %1").arg(root.shownName)
            }

            Item {
                id: fieldBox
                visible: !root.choosing
                anchors.horizontalCenter: parent.horizontalCenter
                width: Tokens.lockFieldWidth
                height: Tokens.lockFieldHeight

                // The lock's field, with the lock's settings: the dark inset, white dots and caret, the secondary placeholder
                // centred, the return arrow, no focus ring (it holds the keyboard; its caret is the cue, UI audit U23).
                // Read-only while greetd works; disabled without greetd (nothing to log in with; Escape still reaches the screen).
                PasswordField {
                    id: field
                    x: 0
                    width: parent.width
                    height: parent.height
                    enabled: !root.unavailable
                    busy: root.login.busy
                    busyText: root.login.signingIn
                    submitName: qsTr("Log In")
                    showSubmit: true
                    radius: Tokens.lockFieldRadius
                    fontSize: Tokens.typographyBodySize
                    textColor: root.colors.text
                    placeholderColor: root.colors.textSecondary
                    placeholderAlignment: Text.AlignHCenter
                    fillColor: Appearance.withAlpha(root.colors.shadow, Tokens.lockFieldFillOpacity)
                    focusRing: false
                    selectionColor: root.colors.accent
                    selectedTextColor: root.colors.accentText
                    KeyNavigation.tab: root.afterForm
                    onEdited: root.disarmPower()
                    onSubmitted: password => root.login.begin(password)
                }

                ShakeCue {
                    id: cue
                    target: field
                    fadeTarget: fieldBox
                }
            }

            // The sentence for what happened (Login: a wrong password, a refusal, the service's or the session's failure, PAM's
            // information lines), else the Caps Lock hint; wrapped at lock.messageMaxWidth. The busy state is the field's own
            // placeholder ("Signing in…"), said once, as the lock says "Checking…".
            LockMessage {
                anchors.horizontalCenter: parent.horizontalCenter
                // A refused password typed with another layout than the computer's own: the keys may be why, and the button that
                // changed them is easily forgotten at the foot of the screen.
                message: root.login.message === root.login.wrongPassword && root.layoutIndex > 0
                    ? root.login.message + " " + qsTr("The keyboard is set to %1.").arg(root.layoutName) : root.login.message
                capsLock: field.capsLock
                wrapWidth: Tokens.lockMessageMaxWidth
                textColor: root.colors.text
            }

            // Show Details (UI audit 2026-12-09, 10.5; the StateMessage rule): the login service's or PAM's own words behind the
            // sentence, never in its place. A foot capsule, reached with Tab after the field.
            FootButton {
                id: detailsButton
                visible: root.login.details !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.detailsShown ? qsTr("Hide Details") : qsTr("Show Details")
                Accessible.name: root.detailsShown ? qsTr("Hide the login service’s details") : qsTr("Show the login service’s details")
                KeyNavigation.tab: root.footFirst
                KeyNavigation.backtab: root.formItem
                onClicked: {
                    root.disarmPower();
                    root.detailsShown = !root.detailsShown;
                }
            }

            Text {
                visible: root.detailsShown && root.login.details !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(Tokens.lockMessageMaxWidth, Math.max(Tokens.lockFieldWidth, implicitWidth))
                textFormat: Text.PlainText
                text: root.login.details
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                color: root.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.lockMessageSize
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
        }

        // The foot: the keyboard layout by name (a button that cycles through the machine's layouts), Restart and Shut Down.
        // Capsules in the password field's dark inset (the lock face's one control form; a Button's own light fill would not
        // hold A2 over a light wallpaper), named, reached with Tab, pressed with Return or Space.
        Row {
            visible: root.primary
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: Tokens.spacingLg
            }
            spacing: Tokens.spacingLg

            FootButton {
                id: layoutButton
                visible: root.layoutEntries.length > 1
                // It says what it changes: a bare "French" read as the language, and a click then changed the keys of the password.
                text: qsTr("Keyboard: %1").arg(root.layoutName)
                leftPadding: Tokens.controlPushPadding + Tokens.lockFootGlyphSize + Tokens.spacingXs
                rightPadding: Tokens.controlPushPadding
                implicitWidth: PixelGrid.snapUp(implicitContentWidth + leftPadding + rightPadding, pixelRatio)
                Accessible.name: qsTr("Keyboard layout: %1. Press to switch.").arg(root.layoutName)
                KeyNavigation.tab: changeUserButton.visible ? changeUserButton : restartButton
                KeyNavigation.backtab: root.beforeFoot
                onClicked: {
                    root.disarmPower();
                    root.cycleLayout();
                }

                Icon {
                    x: Tokens.controlPushPadding
                    anchors.verticalCenter: parent.verticalCenter
                    size: Tokens.lockFootGlyphSize
                    name: "keyboard"
                    color: root.colors.text
                    Accessible.ignored: true
                }
            }

            // Several accounts, one chosen: back to the picker (as Escape on the empty field).
            FootButton {
                id: changeUserButton
                visible: root.login.canChoose && !root.choosing
                // Not while greetd checks a password or starts the session (Escape's rule, Login.unchoose).
                enabled: !root.login.busy
                text: qsTr("Change User")
                Accessible.name: qsTr("Change user: choose another account")
                KeyNavigation.tab: restartButton
                KeyNavigation.backtab: layoutButton.visible ? layoutButton : root.beforeFoot
                onClicked: {
                    root.disarmPower();
                    root.login.unchoose();
                }
            }

            PowerButton {
                id: restartButton
                visible: root.power === "yes"
                restText: qsTr("Restart")
                armedText: qsTr("Restart now?")
                restName: qsTr("Restart the computer")
                armedName: qsTr("Restart now? Press again to restart the computer.")
                KeyNavigation.tab: shutDownButton
                KeyNavigation.backtab: changeUserButton.visible ? changeUserButton : (layoutButton.visible ? layoutButton : root.beforeFoot)
                onConfirmed: root.restart()
            }

            PowerButton {
                id: shutDownButton
                visible: root.power === "yes"
                restText: qsTr("Shut Down")
                armedText: qsTr("Shut down now?")
                restName: qsTr("Shut down the computer")
                armedName: qsTr("Shut down now? Press again to shut down the computer.")
                KeyNavigation.tab: root.formItem
                KeyNavigation.backtab: restartButton
                onConfirmed: root.shutDown()
            }

            // Why they are not there. It does not say whose session it is.
            Text {
                objectName: "greeterPowerNote"
                visible: root.power === "no"
                height: Tokens.controlButtonHeight
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                text: qsTr("A session is open: the computer cannot be shut down from here.")
                color: root.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.lockMessageSize
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
        }
    }
}
