pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "System.js" as System

// Bluetooth (docs/audits/settings-parity-2026-10-26.md § Bluetooth): a header group (the switch, then
// the computer's Bluetooth name), My Devices (the paired devices: a click connects one, and opens the sheet of one that is
// connected, where Disconnect is a button, U11; (i) opens it too, with Forget This Device…; while the pane is open the other devices
// see this computer, and the line under the switch says so only while it is true) and Nearby Devices (found while the pane is open: Connect pairs, trusts and connects; Settings
// registers no pairing agent, so a device that needs a PIN says so). BlueZ over D-Bus: one read-only state (`bt.state`), every
// action through SystemService, so never in a dev session (and no discovery there).
SettingsPage {
    id: root

    required property var backend
    required property var system

    // Main.qml opens the sheets and hands the answers back (connectDevice, forget).
    signal infoRequested(var device)
    signal forgetRequested(var device)

    title: qsTr("Bluetooth")
    headingDetail: qsTr("Connect accessories such as headphones, keyboards, mice and game controllers to this computer.")

    property bool answered: false
    // A reading is on its way (the timer does not ask again meanwhile: a slow service would stack readings until the
    // Backend's queue refuses those of every other pane), and how many readings in a row brought no answer: the first keeps
    // what was read (one timeout must not empty the pane), the second says the service is not there.
    property bool asking: false
    // The system bus said something changed while a reading was on its way: read once more after it.
    property bool stale: false
    property int misses: 0
    property var controller: ({present: false, powered: false, discovering: false, discoverable: false, alias: ""})
    property var devices: []
    property var nearby: []
    // MAC address being connected, disconnected or paired, until the action ends.
    property string pending: ""
    // This pane started a discovery (it stops it when it closes).
    property bool searching: false
    // This pane asked for the computer to be seen (it takes it back when it closes); BlueZ refused, so it is not asked again.
    property bool shown: false
    property bool showRefused: false

    readonly property bool on: root.controller.present && root.controller.powered

    // The rows of the lists, keyed by MAC address: a refresh updates, inserts and removes rows in place.
    ListModel {
        id: deviceModel
    }
    ListModel {
        id: nearbyModel
    }

    onDevicesChanged: System.syncModel(deviceModel, root.devices, "mac")
    onNearbyChanged: System.syncModel(nearbyModel, root.nearby, "mac")
    onOnChanged: {
        root.discover(root.on);
        // The radio off: nobody sees it, and there is nothing to take back.
        if (!root.on)
            root.shown = false;
    }

    // Seen by the other devices, or no longer. BlueZ ends it by itself after a few minutes; an open pane asks again.
    function show(on: bool): void {
        if (!root.system || typeof root.system.act !== "function" || root.system.dev || (on && root.showRefused) || (!on && !root.shown))
            return;
        root.shown = root.system.act(on ? "bluetooth visible" : "bluetooth hidden", System.btVisible(on), "bt.visible") && on;
    }

    function refresh(): void {
        root.asking = true;
        root.system.queryBus("bt.state", "bt.state");
    }

    function discover(on: bool): void {
        // The service can go first when the window closes: BlueZ then ends the discovery with the connection.
        if (!root.system || typeof root.system.act !== "function" || root.system.dev || on === root.searching)
            return;
        if (root.system.act(on ? "bluetooth search" : "bluetooth stop searching", System.btDiscover(on), "bt.discover"))
            root.searching = on;
    }

    function deviceOf(mac: string): var {
        return root.devices.find(d => d.mac === mac) ?? null;
    }

    // A paired device: connect it, or disconnect it.
    // Refused while a pairing still runs (one change at a time): that device keeps its "Connecting…".
    function connectDevice(dev: var): void {
        const running = root.pending;
        root.pending = dev.mac;
        if (!root.system.act("bluetooth " + (dev.connected ? "disconnect" : "connect"), System.btConnect(dev.mac, !dev.connected), "bt.act"))
            root.pending = running;
    }

    // A nearby device: pair, trust and connect it.
    function pair(mac: string): void {
        const running = root.pending;
        root.pending = mac;
        if (!root.system.act("bluetooth pair", System.btPair(mac), "bt.act"))
            root.pending = running;
    }

    // ForgetDeviceSheet's answer.
    function forget(dev: var): void {
        root.system.act("bluetooth forget", System.btForget(dev.mac), "bt.act");
    }

    function statusOf(dev: var): string {
        if (root.pending === dev.mac)
            return dev.connected ? qsTr("Disconnecting…") : qsTr("Connecting…");
        return dev.connected ? qsTr("Connected") : qsTr("Not Connected");
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        // A change on the system bus (Backend.busChanged, coalesced there): read again; a reading on its way reads once more after.
        function onBusChanged(what: string): void {
            if (what === "bt") {
                if (!root.asking)
                    root.refresh();
                else
                    root.stale = true;
            }
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            switch (tag) {
            case "bt.state":
                {
                    root.asking = false;
                    if (root.stale) {
                        root.stale = false;
                        root.refresh();
                    }
                    if (!ok && root.answered && root.misses < 1) {
                        root.misses++;
                        break;
                    }
                    root.misses = ok ? 0 : root.misses;
                    const state = ok ? System.parseBtState(output) : null;
                    root.controller = state ? {present: state.present, powered: state.powered, discovering: state.discovering, discoverable: state.discoverable,
                                                alias: state.alias}
                                            : {present: false, powered: false, discovering: false, discoverable: false, alias: ""};
                    root.devices = state ? state.devices : [];
                    root.nearby = state ? state.nearby : [];
                    root.answered = true;
                    // A search that did not start is asked for again, unless the adapter is searching already.
                    if (root.on && !root.searching && !root.controller.discovering)
                        root.discover(true);
                    if (root.on && !root.controller.discoverable)
                        root.show(true);
                }
                break;
            case "bt.visible":
                // BlueZ refused: said by the line under the switch (the name alone), and not asked again.
                if (!ok) {
                    root.shown = false;
                    root.showRefused = true;
                }
                root.refresh();
                break;
            case "bt.discover":
                // The search did not start: the pane is not searching, and the next reading asks again.
                if (!ok)
                    root.searching = false;
                break;
            case "bt.act":
                if (!root.system.busy("bt.act"))
                    root.pending = "";
                root.refresh();
                break;
            }
        }
    }

    // A poll only while the system bus's change signals are not followed (Backend.followBus: no bus, a test's backend).
    Timer {
        interval: Tokens.settingsSystemRefreshMs
        running: root.backend.busSignals !== true
        repeat: true
        onTriggered: {
            if (!root.asking)
                root.refresh();
        }
    }

    Component.onCompleted: {
        if (typeof root.backend.followBus === "function")
            root.backend.followBus("bt");
        root.refresh();
    }
    Component.onDestruction: {
        root.show(false);
        root.discover(false);
    }

    ServiceNote {
        visible: root.answered && !root.controller.present
        text: qsTr("Bluetooth is not available: no adapter was found or the Bluetooth service is not running.")
    }

    SettingsGroup {
        // The computer's Bluetooth name ("discoverable as …").
        footnote: !root.on || root.controller.alias === "" ? "" : root.controller.discoverable ? qsTr("While this page is open, other devices see this computer as “%1”.").arg(root.controller.alias)
            : qsTr("This computer’s Bluetooth name is “%1”.").arg(root.controller.alias)

        SettingsRow {
            title: qsTr("Bluetooth")
            symbol: "bluetooth"
            Toggle {
                accessibleName: qsTr("Bluetooth")
                enabled: root.controller.present
                checked: root.controller.powered
                onToggled: c => root.system.act("bluetooth " + (c ? "on" : "off"), System.btPower(c), "bt.act")
            }
        }
    }

    SettingsGroup {
        visible: root.on
        caption: qsTr("My Devices")

        Repeater {
            model: deviceModel

            delegate: BluetoothDeviceRow {
                id: row

                required property string mac
                required property string name
                required property bool connected
                // The role "icon" is read through the model: a row has an icon property of its own (the button's).
                required property var model
                required battery

                readonly property var dev: ({mac: row.mac, name: row.name, connected: row.connected, icon: row.model.icon, battery: row.battery})

                title: row.name
                status: root.statusOf(row.dev)
                symbol: System.btGlyph(row.model.icon)
                onActivated: row.connected ? root.infoRequested(row.dev) : root.connectDevice(row.dev)
                onInfoRequested: root.infoRequested(row.dev)
            }
        }

        EmptyListRow {
            visible: deviceModel.count === 0
            text: qsTr("No paired devices")
        }
    }

    SettingsGroup {
        visible: root.on
        caption: qsTr("Nearby Devices")
        busy: root.controller.discovering

        Repeater {
            model: nearbyModel

            delegate: BluetoothDeviceRow {
                id: near

                required property string mac
                required property string name
                required property var model

                nearby: true
                title: near.name
                symbol: System.btGlyph(near.model.icon)
                busy: root.pending === near.mac
                onConnectRequested: root.pair(near.mac)
            }
        }

        // The shared state form: the Spinner while the adapter looks, then the empty list's sentence.
        EmptyListRow {
            visible: nearbyModel.count === 0
            busy: root.controller.discovering
            text: root.controller.discovering ? qsTr("Searching…") : qsTr("No devices found")
        }
    }

    ErrorNote {
        system: root.system
        tag: "bt.act"
        what: qsTr("The Bluetooth change could not be made")
        advice: qsTr("Check that the device is on and near, then try again.")
    }

    DevNote {
        system: root.system
    }
}
