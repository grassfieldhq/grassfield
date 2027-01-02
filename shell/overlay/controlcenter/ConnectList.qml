pragma ComponentBehavior: Bound
import qs.overlay.controlcenter
import qs.services
import QtQuick
import Grassfield.Ui
import "Model.js" as Model

// Expanded Connect section (docs/specs/controlcenter.md; ADR-0103 lot C2): the paired devices, connected first, and what can be asked of
// each connected one from here. What a device may do is chosen in Settings; an action that it may not or cannot do is not shown.
Column {
    id: root

    width: parent ? parent.width : implicitWidth
    spacing: Tokens.spacingSm

    // The devices as shown: held in their order while the pointer or the keyboard is on them (Model.holdOrder, as the Bluetooth list).
    property var rows: Connect.devices
    readonly property bool held: hover.hovered || root.keyed
    // The keyboard is on one of them: a column is no focus scope, so its own activeFocus never says it (VQ-068).
    readonly property bool keyed: {
        for (let item = root.Window.activeFocusItem; item; item = item.parent) {
            if (item === root)
                return true;
        }
        return false;
    }
    function refreshRows(): void {
        root.rows = root.held ? Model.holdOrder(root.rows, Connect.devices, d => d.id) : Connect.devices;
    }
    onHeldChanged: root.refreshRows()

    Connections {
        target: Connect
        function onDevicesChanged() {
            root.refreshRows();
        }
    }

    HoverHandler {
        id: hover
    }

    function glyphOf(kind: string): string {
        switch (kind) {
        case "laptop":
            return "laptop";
        case "desktop":
            return "desktop";
        case "tv":
            return "display";
        }
        return "phone";
    }

    // One count for all, so that a new state of a device (its battery) keeps the rows and the focus on them.
    Repeater {
        model: root.rows.length

        delegate: Column {
            id: device

            required property int index
            readonly property var info: root.rows[index] ?? null
            readonly property string deviceId: info ? info.id : ""
            readonly property bool here: info !== null && info.reachable
            readonly property string status: !here ? qsTranslate("ConnectList", "Not connected") : info.battery >= 0 ? qsTr("%1%").arg(info.battery) : qsTr("Connected")
            readonly property bool asked: Connect.last !== null && Connect.last.device === device.deviceId

            objectName: "device"
            width: root.width

            Item {
                width: parent.width
                height: Tokens.panelCcRowHeight
                Accessible.role: Accessible.Heading
                Accessible.name: (device.info ? device.info.name : "") + ", " + device.status

                Row {
                    id: head
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.spacingSm
                    anchors.rightMargin: Tokens.spacingSm
                    spacing: Tokens.spacingSm

                    Icon {
                        id: glyph
                        anchors.verticalCenter: parent.verticalCenter
                        size: Tokens.menuIconSize
                        name: root.glyphOf(device.info ? device.info.kind : "")
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - glyph.width - charge.width - (bolt.visible ? bolt.width + parent.spacing : 0) - 2 * parent.spacing
                        text: device.info ? device.info.name : ""
                        font.weight: Tokens.typographyTitleWeight
                    }

                    Icon {
                        id: bolt
                        visible: device.here && device.info.charging
                        anchors.verticalCenter: parent.verticalCenter
                        size: Tokens.menuIconSize
                        name: "bolt"
                    }

                    Caption {
                        id: charge
                        anchors.verticalCenter: parent.verticalCenter
                        text: device.status
                        elide: Text.ElideNone
                    }
                }
            }

            ListRow {
                visible: Connect.can(device.deviceId, "ring")
                checkable: false
                iconName: "bell"
                text: qsTr("Ring")
                onActivated: Connect.ring(device.deviceId)
            }

            // Dim while nothing on the clipboard may leave (nothing copied here, or a copy that never does: CN-9), and says so.
            ListRow {
                visible: Connect.can(device.deviceId, "clipboard")
                enabled: Connect.clipboardReady
                opacity: enabled ? 1 : Tokens.materialDisabledOpacity
                checkable: false
                iconName: "clipboard"
                text: qsTr("Send Clipboard")
                trailing: !Connect.clipboardReady ? qsTr("Nothing to send") : device.asked && Connect.last.action === "clipboard" && Connect.last.done ? qsTr("Sent") : ""
                onActivated: Connect.sendClipboard(device.deviceId)
            }

            // The file chooser is a window: the panel gives the keyboard back first.
            ListRow {
                visible: Connect.can(device.deviceId, "files")
                checkable: false
                iconName: "document"
                text: qsTr("Send Files…")
                onActivated: {
                    Popups.close();
                    Connect.chooseFiles(device.deviceId);
                }
            }

            // A phone's messages and its own files (lot C6): their apps come forward on that phone.
            ListRow {
                visible: Connect.can(device.deviceId, "messages")
                checkable: false
                iconName: "message"
                text: qsTr("Open Its Messages")
                onActivated: {
                    Popups.close();
                    Connect.openMessages(device.deviceId);
                }
            }
            ListRow {
                visible: Connect.can(device.deviceId, "browse")
                checkable: false
                iconName: "folder"
                text: qsTr("Open Its Files")
                onActivated: {
                    Popups.close();
                    Connect.openFiles(device.deviceId);
                }
            }

            // Another Grassfield computer (lot C4): the panel that lists it takes the place of this one.
            ListRow {
                visible: Connect.can(device.deviceId, "session")
                checkable: false
                iconName: "desktop"
                text: qsTr("Resume Its Session…")
                onActivated: SessionResume.start(device.deviceId)
            }

            Caption {
                objectName: "failure"
                visible: device.asked && Connect.last.failed
                x: Tokens.spacingSm
                width: parent.width - 2 * x
                text: qsTr("“%1” did not answer.").arg(device.info ? device.info.name : "")
                wrapMode: Text.WordWrap
                maximumLineCount: 2
            }
        }
    }

    SettingsRow {
        section: "connect"
        text: qsTr("Connect Settings…")
    }
}
