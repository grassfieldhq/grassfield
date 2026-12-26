pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Updates > System Snapshots (audit 2, A11-41): what they are, make one, see them, and the two steps to go back. Everything goes through
// Omarchy's own command in its terminal, behind the usual sheet: only an administrator may read or make a snapshot (snapper), and going
// back is a question asked there. `configured` (SoftwareUpdateState.snapshots): snapper has a disk to work on; without it the row says so.
SettingsGroup {
    id: root

    required property var backend
    required property bool configured
    readonly property bool available: root.configured && !!root.backend && root.backend.hasCommand("omarchy-snapshot") && root.backend.hasCommand("snapper")

    signal setupRequested(string id)

    caption: qsTr("System Snapshots")

    SettingsRow {
        place: "snapshots"
        title: qsTr("Snapshots of the system")
        subtitle: root.available ? qsTr("A picture of the system and its apps, saved before each update; the last five are kept. Your documents are not in it.")
            : qsTr("This computer saves no snapshots: its start-up disk was not prepared for them when Omarchy was installed.")

        Button {
            push: true
            visible: root.available
            text: qsTr("Show…")
            Accessible.name: qsTr("Show the snapshots")
            onClicked: root.setupRequested("snapshot-list")
        }
        Button {
            push: true
            visible: root.available
            text: qsTr("Make One…")
            Accessible.name: qsTr("Make a snapshot now")
            onClicked: root.setupRequested("snapshot-create")
        }
    }

    SettingsRow {
        visible: root.available
        title: qsTr("Go back after a bad update")
        subtitle: qsTr("Restart, and choose a snapshot in the start-up menu. When everything works again, come back here to keep it for good.")

        Button {
            push: true
            text: qsTr("Restore…")
            Accessible.name: qsTr("Restore a snapshot")
            onClicked: root.setupRequested("snapshot-restore")
        }
    }
}
