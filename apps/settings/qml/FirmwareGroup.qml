pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Firmware.js" as Firmware

// Updates > Firmware (audit 2, A11-41): what waits for the parts of the computer, by fwupd. Without fwupd (Omarchy installs it with the
// first check) the row says what a check brings and opens Omarchy's own command behind the usual sheet; with it, the group lists what
// is known, Check Now brings the maker's list up to date, and Install… opens the same command. Read when the pane opens and when
// Settings is active again (the terminal closed): fwupd starts for the answer and stops by itself.
SettingsGroup {
    id: root

    required property var backend // null for a moment as the page goes
    required property var system
    property bool installed: false
    // Firmware.parseUpdates; null until fwupd answered, or when it did not.
    property var waiting: null
    property bool answered: false
    readonly property bool checking: root.system?.busy("firmware.act") ?? false

    signal setupRequested(string id)

    function read(): void {
        root.installed = root.backend?.hasCommand("fwupdmgr") ?? false;
        if (root.installed)
            root.backend.readOnlyQuery(Firmware.READ, "firmware.updates", 30000);
    }

    caption: qsTr("Firmware")
    footnote: qsTr("Firmware is the small program inside a part of the computer: what starts it, its battery, a dock, a mouse. Not every maker offers it here.")
    visible: root.backend?.hasCommand("omarchy-update-firmware") ?? false

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "firmware.updates") {
                root.waiting = ok ? Firmware.parseUpdates(output) : null;
                root.answered = true;
            } else if (tag === "firmware.act") {
                root.read();
            }
        }
    }

    ActiveAgain {
        onReturned: root.read()
    }

    Component.onCompleted: root.read()

    SettingsRow {
        place: "firmware"
        title: !root.installed ? qsTr("Firmware updates") : root.checking || !root.answered ? qsTr("Looking for firmware updates…")
            : root.waiting === null ? qsTr("Firmware updates could not be read") : root.waiting.length === 0 ? qsTr("No firmware update is waiting")
            : root.waiting.length === 1 ? qsTr("1 firmware update is waiting") : qsTr("%n firmware updates are waiting", "", root.waiting.length)
        subtitle: !root.installed ? qsTr("The first check installs one piece of software, then looks for updates.")
            : root.answered && root.waiting === null && !root.checking ? qsTr("Check again. If it goes on, restart the computer.") : ""

        Button {
            push: true
            enabled: !root.checking
            text: root.installed ? qsTr("Check Now") : qsTr("Check…")
            Accessible.name: qsTr("Check for firmware updates")
            onClicked: {
                if (root.installed)
                    root.system.act("check firmware", Firmware.REFRESH, "firmware.act");
                else
                    root.setupRequested("firmware");
            }
        }
        Button {
            push: true
            visible: root.waiting !== null && root.waiting.length > 0
            enabled: !root.checking
            text: qsTr("Install…")
            Accessible.name: qsTr("Install the firmware updates")
            onClicked: root.setupRequested("firmware")
        }
    }

    Repeater {
        model: root.waiting ?? []
        delegate: SettingsRow {
            required property var modelData
            title: modelData.name
            subtitle: modelData.vendor !== modelData.name ? modelData.vendor : ""
            valueText: modelData.from !== "" ? qsTr("%1 → %2").arg(modelData.from).arg(modelData.to) : modelData.to
        }
    }
}
