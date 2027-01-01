pragma ComponentBehavior: Bound
pragma Singleton
import qs.lib
import QtQuick
import Quickshell
import Grassfield.Ui
import Quickshell.Io
import Quickshell.Bluetooth
import "../overlay/controlcenter/Model.js" as Model // layering-exception: GF-087

// Bluetooth through Quickshell.Bluetooth (BlueZ). Absent without an adapter.
// In a GRASSFIELD_DEV session nothing is changed (the nested shell shares the owner's radios).
Singleton {
    id: root

    // Quickshell looks for BlueZ once, the first time anything reads its Bluetooth object, and never again: a computer without an
    // adapter at the login has no bluetoothd then, and an adapter plugged in later had no tile until the shell started again
    // (A4-22). So that object is read only once org.bluez is on the system bus; from then on it follows the adapters itself.
    property bool bluezReady: VisualFixtures.active
    Process {
        // Ends when the name has an owner, at once if it has one; no poll. pdeathsig: it goes with the shell even on SIGKILL.
        id: bluezWait
        command: ["setpriv", "--pdeathsig", "KILL", "--", "gdbus", "wait", "--system", "org.bluez"]
        running: !VisualFixtures.active
        // However it ends (glib's tool missing, no system bus): Quickshell's own look, as before.
        onRunningChanged: {
            if (!running)
                root.bluezReady = true;
        }
    }

    // Quickshell.Bluetooth's qmldir does not declare its Quickshell dependency, so qmllint cannot
    // resolve its model types (the runtime can).
    // qmllint disable unresolved-type
    readonly property var adapter: root.bluezReady ? Bluetooth.defaultAdapter : null
    // Visual-test fixture (GRASSFIELD_DEV and GRASSFIELD_VISUAL_FIXTURES): adapter on, no devices.
    readonly property bool available: VisualFixtures.active || adapter !== null
    readonly property bool enabled: VisualFixtures.active || (available && adapter.enabled)
    readonly property bool devSession: Mode.dev
    signal devSuppressed(string what)

    // Paired devices as rows {name, paired, connected, battery, dev}.
    readonly property var devices: {
        if (VisualFixtures.active)
            return [];
        const all = root.bluezReady && Bluetooth.devices ? Bluetooth.devices.values : [];
        const rows = [];
        for (let i = 0; i < all.length; i++) {
            const d = all[i];
            rows.push({
                name: d.name !== "" ? d.name : d.address,
                paired: d.paired,
                connected: d.connected,
                battery: d.batteryAvailable ? d.battery : -1,
                dev: d
            });
        }
        return Model.sortDevices(rows);
    }
    // qmllint enable unresolved-type
    readonly property int connectedCount: devices.filter(d => d.connected).length

    readonly property string description: {
        if (!available)
            return qsTr("No adapter");
        if (!enabled)
            return qsTranslate("BluetoothState", "Off");
        if (connectedCount === 1)
            return devices.find(d => d.connected).name;
        return connectedCount > 1 ? qsTr("%n devices", "", connectedCount) : qsTr("On");
    }

    function guarded(what: string): bool {
        if (!devSession)
            return false;
        console.info("dev guard: " + what + " suppressed");
        devSuppressed(what);
        return true;
    }

    function setEnabled(on: bool): void {
        if (guarded("bluetooth toggle"))
            return;
        if (available)
            adapter.enabled = on;
    }

    function toggleDevice(row: var): void {
        if (guarded(row.connected ? "bluetooth disconnect" : "bluetooth connect"))
            return;
        root.pending = {dev: row.dev, name: row.name, connect: !row.connected, moved: false};
        pendingTimer.restart();
        if (row.connected)
            row.dev.disconnect();
        else
            row.dev.connect();
    }

    // The connection or disconnection asked for last and not settled yet ({dev, name, connect, moved}), null for none. It failed
    // when the device fell back to where it was after moving (Connecting, then Disconnected), or has not arrived after
    // quicksettings.bluetoothConnectTimeoutMs: then the shell's failure notice says so (Failures), never silence (UI audit
    // 2026-12-09, section 10.6). Quickshell's connect() and disconnect() return nothing; the device's state is the answer.
    property var pending: null

    function settle(failed: bool, why: string): void {
        const p = root.pending;
        root.pending = null;
        pendingTimer.stop();
        if (failed && p)
            Failures.report(p.connect ? "bluetoothConnect" : "bluetoothDisconnect", p.name, why);
    }

    Timer {
        id: pendingTimer
        interval: Tokens.quicksettingsBluetoothConnectTimeoutMs
        onTriggered: {
            if (root.pending)
                root.settle(root.pending.dev.connected !== root.pending.connect, "no answer from the device in time");
        }
    }

    // qmllint disable unresolved-type
    Connections {
        target: root.pending ? root.pending.dev : null
        ignoreUnknownSignals: true

        function onStateChanged(): void {
            const p = root.pending;
            if (!p)
                return;
            const s = p.dev.state;
            if (s === BluetoothDeviceState.Connecting || s === BluetoothDeviceState.Disconnecting)
                p.moved = true;
            else if (p.connect ? s === BluetoothDeviceState.Connected : s === BluetoothDeviceState.Disconnected)
                root.settle(false, "");
            else if (p.moved)
                root.settle(true, "the device went back to " + BluetoothDeviceState.toString(s));
        }
    }
    // qmllint enable unresolved-type
}
