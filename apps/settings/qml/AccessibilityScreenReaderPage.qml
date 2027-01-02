import QtQuick
import Grassfield.Ui

// Accessibility > Screen Reader (cahier des charges R-8.2; audit 2, A11-10: a blind person could not use Grassfield): Orca, the screen
// reader of the Linux desktops, reads aloud what the keyboard and the pointer reach. It is a package of the system's own repositories,
// not part of Grassfield: Install… asks Grassfield Store's installer for it (Backend.installScreenReader, its polkit dialog), and it
// brings its voice. The switch is accessibility.screenReader, which the shell follows (shell/services/ScreenReader.qml), as Super + F5
// does; Orca's own window sets the voice, the speed and the keys. What it cannot read yet is said here, not discovered.
SettingsPage {
    id: root

    required property var store
    required property var backend
    required property var system

    // The keys, as the person has them (Keyboard > Keyboard Shortcuts…); "" once switched off.
    ShortcutKeys {
        id: shortcutKeys
        backend: root.backend
    }
    readonly property string keys: shortcutKeys.keys("Turn the screen reader on or off", "SUPER + F5", qsTr("Super+F5"))

    title: qsTr("Screen Reader")
    headingDetail: qsTr("A voice reads what is on the screen as you move with the keyboard or the pointer.")

    readonly property string tag: "screenreader.act"
    readonly property bool installing: root.system.busy(root.tag)
    property bool installed: false

    function look(): void {
        root.installed = root.backend.hasCommand("orca");
    }

    function install(): void {
        root.system.clearError(root.tag);
        if (root.system.dev) {
            root.system.act("install the screen reader", ["pkexec"], root.tag);
            return;
        }
        root.backend.installScreenReader(root.tag);
    }

    Component.onCompleted: root.look()

    Connections {
        target: root.backend
        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === root.tag)
                root.look();
        }
    }

    SettingsGroup {
        visible: !root.installed

        SettingsRow {
            title: qsTr("Orca")
            symbol: "speaker"
            subtitle: root.installing ? qsTr("Installing… This can take a few minutes.") : qsTr("The screen reader is not installed. Installing it needs the internet and an administrator’s password.")

            Spinner {
                visible: root.installing
                anchors.verticalCenter: parent.verticalCenter
            }
            Button {
                visible: !root.installing
                push: true
                primary: true
                text: qsTr("Install…")
                Accessible.name: qsTr("Install the screen reader")
                onClicked: root.install()
            }
        }
    }

    ErrorNote {
        system: root.system
        tag: root.tag
        what: qsTr("The screen reader could not be installed")
        advice: ""
    }

    SettingsGroup {
        footnote: root.keys !== "" ? qsTr("%1 turns the screen reader on or off from anywhere.").arg(root.keys) : ""

        SettingsRow {
            title: qsTr("Screen reader")
            subtitle: qsTr("It starts at once, and with each session.")
            Toggle {
                enabled: root.installed
                accessibleName: qsTr("Screen reader")
                checked: root.installed && root.store.value("accessibility.screenReader") === true
                onToggled: c => root.store.set("accessibility.screenReader", c)
            }
        }

        SettingsRow {
            title: qsTr("Voice, speed and keys")
            Button {
                enabled: root.installed
                push: true
                text: qsTr("Orca Settings…")
                onClicked: root.system.launch("screen reader preferences", ["orca", "--setup"])
            }
        }
    }

    SettingsGroup {
        caption: qsTr("What It Does Not Read Yet")

        SettingsRow {
            title: qsTr("The login screen")
            subtitle: qsTr("It has no voice: the screen reader starts once you are logged in.")
        }
        SettingsRow {
            title: qsTr("Some apps")
            subtitle: qsTr("An app is read only as far as its makers described it.")
        }
    }

    DevNote {
        system: root.system
    }
}
