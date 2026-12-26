pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import qs.services
import qs.overlay.controlcenter
import "Model.js" as Model

// Expanded Bluetooth section (CC2): the paired devices with their battery when they say it. A click connects a device; on one that
// is connected it shows its details, with Disconnect as a button of its own (usage audit of 2026-12-24, U11).
Column {
    id: root

    // A row's height in whole device pixels (panel.ccRowHeight 34 is 42.5 at 1.25; PixelGrid, ADR-0073; UI audit of 2026-12-12, P9).
    readonly property real rowHeight: PixelGrid.snapUp(Tokens.panelCcRowHeight, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))

    width: parent ? parent.width : implicitWidth
    spacing: Tokens.spacingXs

    // Whether the list's height glides when it gains or loses rows (M6); off while Quick Settings swaps its content.
    property bool glide: true
    // The rows as shown: held in their order while the pointer or the keyboard is on the list, so a device that connects does
    // not jump to the top under the pointer (UI audit of 2026-12-12, M6; Model.holdOrder, keyed by the device). The sorted order
    // comes back when the list is let go.
    property var rows: BluetoothState.devices
    readonly property bool held: listHover.hovered || list.activeFocus
    function refreshRows(): void {
        root.rows = root.held ? Model.holdOrder(root.rows, BluetoothState.devices, r => r.dev ? r.dev.address : r.name) : BluetoothState.devices;
    }
    onHeldChanged: root.refreshRows()

    // The connected device whose details show under the list, "" for none.
    property string detailsAddress: ""
    readonly property var detailsRow: root.detailsAddress === "" ? null : (BluetoothState.devices.find(r => r.connected && r.dev && r.dev.address === root.detailsAddress) ?? null)
    onVisibleChanged: if (!visible)
        root.detailsAddress = ""

    // A device's charge as it is written, "" when it does not say.
    function battery(charge: real): string {
        const percent = Model.batteryPercent(charge);
        return percent >= 0 ? qsTr("%1%").arg(percent) : "";
    }

    function activateRow(row: var): void {
        const address = row.dev ? row.dev.address : "";
        if (!row.connected) {
            root.detailsAddress = "";
            BluetoothState.toggleDevice(row);
        } else {
            root.detailsAddress = root.detailsAddress === address ? "" : address;
        }
    }

    Connections {
        target: BluetoothState
        function onDevicesChanged() {
            root.refreshRows();
        }
    }

    // The list's state in the shared form (StateMessage); pairing happens in Settings, so the empty list says where.
    StateMessage {
        objectName: "bluetoothState"
        width: parent.width
        leading: true
        visible: !BluetoothState.available || !BluetoothState.enabled || BluetoothState.devices.length === 0
        text: !BluetoothState.available ? qsTr("Bluetooth is not available")
            : !BluetoothState.enabled ? qsTr("Bluetooth is off") : qsTr("No paired devices")
        detail: BluetoothState.available && BluetoothState.enabled ? qsTr("Pair a device in Bluetooth Settings.") : ""
    }

    ListView {
        id: list
        // Stops at its ends, as every scrolling view of Grassfield (UI audit of 2026-12-12, M10: no bounce here alone).
        boundsBehavior: Flickable.StopAtBounds
        width: parent.width
        height: Math.min(contentHeight, Tokens.panelCcListMaxRows * root.rowHeight)
        clip: true
        interactive: contentHeight > height
        visible: BluetoothState.enabled
        model: root.rows

        // A device paired or forgotten: the list grows or shrinks over motion.normal (M6); at once under Reduce Motion.
        Behavior on height {
            enabled: root.glide && !Appearance.reduceMotion
            NumberAnimation {
                duration: Appearance.duration(Tokens.motionNormal)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }

        HoverHandler {
            id: listHover
        }

        delegate: ListRow {
            required property var modelData

            width: list.width
            text: modelData.name
            trailing: modelData.connected ? (root.battery(modelData.battery) !== "" ? root.battery(modelData.battery) : qsTr("Connected")) : ""
            selected: modelData.connected
            accessibleName: [modelData.name, modelData.connected ? qsTr("connected") : qsTr("not connected"), root.battery(modelData.battery)].filter(s => s !== "").join(", ")
            onActivated: root.activateRow(modelData)
        }
    }

    ConnectedDetails {
        objectName: "bluetoothDetails"
        width: parent.width
        visible: root.detailsRow !== null
        name: root.detailsRow !== null ? root.detailsRow.name : ""
        facts: root.detailsRow === null ? "" : [qsTr("Connected"), root.detailsRow.battery >= 0 ? qsTr("Battery %1").arg(root.battery(root.detailsRow.battery)) : ""].filter(t => t !== "").join(" · ")
        onDisconnectRequested: {
            const row = root.detailsRow;
            root.detailsAddress = "";
            if (row !== null)
                BluetoothState.toggleDevice(row);
        }
    }

    SettingsRow {
        section: "bluetooth"
        text: qsTr("Bluetooth Settings…")
    }
}
