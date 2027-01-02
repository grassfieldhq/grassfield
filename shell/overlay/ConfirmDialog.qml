import qs.platform
import qs.services
import QtQuick
import Quickshell.Io
import Grassfield.Ui
import "../services/PopupKinds.js" as PopupKinds

// Confirmation for destructive session actions. Payload (Popups.data): title, message,
// confirmLabel, action, args, destructive. Destructive actions focus Cancel first.
// Log Out, Restart and Shut Down count down instead of showing a message (ADR-0040 ID-21): left alone, the dialog
// confirms itself after session.exitCountdownSeconds. Their action is the default button: Return does now what waiting does (audit
// of 2026-12-25: Return cancelled what doing nothing would have done). Nothing is lost by it: every app is asked to close and may
// refuse (grassfield-session-end); only a command in a terminal cannot, so the dialog names those that run (TerminalJobs). Closing it stops the count: Cancel, Esc, another popup in its place, and
// the lock (Lock.qml closes every popup as it locks, so a countdown never ends the session from behind the lock screen).
Dialog {
    id: root

    readonly property var info: Popups.data

    // The glyph follows the action: power for restart and shut down, the person for log out, the cross for Force Quit, the bin for
    // Empty Trash, the clipboard for Clear History…; an action without a symbol here shows the information symbol (its subject is
    // unknown: power would claim one). Never the Grassfield mark (ADR-0040 IQ-B1 B: a dialog shows its subject's symbol).
    readonly property var glyphs: ({"restart": "power", "shutdown": "power", "logout": "person", "forcequit": "close-glyph", "emptytrash": "trash", "clearclipboard": "clipboard", "removewindowset": "arrange"})
    icon: glyphs[info.action] ?? "info"
    // Quit is about an application: its own icon, and the names of the windows that will close.
    readonly property var quitting: info.action === "quitapp" ? info.args : null
    appSubject: quitting !== null
    subjectName: quitting ? quitting.name : ""
    appIcon: {
        const entry = quitting ? Apps.lookup(quitting.appId) : null;
        return entry ? ThemeIcons.appIcon(entry.icon, "") : "";
    }
    title: info.title ? info.title : ""
    message: countsDown ? PopupKinds.countdownMessage(info.action, secondsLeft) : (info.message ? info.message : "")

    // Never while there is a reason not to (Popups.confirm's `warned`): the dialog waits for an answer then.
    readonly property bool countsDown: PopupKinds.countsDown(info.action) && info.warned !== true
    property int secondsLeft: Tokens.sessionExitCountdownSeconds

    // Each confirmation starts its own count (Restart, then Shut Down from Search, reuses this dialog).
    onInfoChanged: secondsLeft = Tokens.sessionExitCountdownSeconds

    Timer {
        interval: 1000 // one second of the countdown
        repeat: true
        // Only while it is the popup open: never during its fade-out after Cancel or Esc (Popups.leavingKind).
        running: root.countsDown && root.secondsLeft > 0 && Popups.kind === "confirm"
        onTriggered: {
            root.secondsLeft--;
            if (root.secondsLeft <= 0)
                root.confirm();
        }
    }

    // Cancel is the default of an action that loses something and never happens by itself.
    readonly property bool cancelFirst: info.destructive === true && !countsDown

    // The commands that run in the open terminals, by name; read once, when the dialog opens.
    property var jobs: []

    Process {
        running: root.countsDown
        command: TerminalJobs.LISTING
        stdout: StdioCollector {
            onStreamFinished: root.jobs = TerminalJobs.running(text, (Compositor.toplevels ? Compositor.toplevels.values : []).map(t => Compositor.pidOf(t)))
        }
    }

    content: [
        Text {
            objectName: "confirmJobs"
            width: parent ? parent.width : 0
            visible: root.countsDown && root.jobs.length > 0
            text: root.jobs.length === 1 ? qsTr("A command is still running in a terminal: %1. It will be stopped.").arg(root.jobs[0])
                : qsTr("Commands are still running in terminals: %1. They will be stopped.").arg(TerminalJobs.sentence(root.jobs))
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyMenuWeight
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
        },
        Column {
            objectName: "confirmWindows"
            width: parent ? parent.width : 0
            visible: root.quitting !== null
            spacing: Tokens.spacingXs

            Repeater {
                model: root.quitting ? root.quitting.named.titles.concat(root.quitting.named.more > 0 ? [qsTr("and %n more", "", root.quitting.named.more)] : []) : []

                ElidedText {
                    required property string modelData
                    width: parent ? parent.width : 0
                    text: modelData
                    textFormat: Text.PlainText
                    color: Appearance.colors.textSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                    font.weight: Tokens.typographySmallWeight
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyBodyLineHeight
                }
            }
        }
    ]

    function confirm(): void {
        const action = info.action;
        const args = info.args;
        Popups.close();
        Power.run(action, args);
    }

    onRejected: Popups.close()

    buttons: [
        Button {
            id: cancel
            text: qsTr("Cancel")
            focus: root.cancelFirst
            // A destructive action is never the default (docs/specs/system-dialogs.md section 3): Cancel is, drawn as such.
            primary: root.cancelFirst
            onClicked: Popups.close()
        },
        Button {
            text: root.info.confirmLabel ? root.info.confirmLabel : qsTr("OK")
            primary: !root.cancelFirst
            destructive: root.cancelFirst
            focus: !root.cancelFirst
            onClicked: root.confirm()
        }
    ]
}
