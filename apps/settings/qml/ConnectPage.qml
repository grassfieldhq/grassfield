pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Connect.js" as Connect
import "System.js" as System

// Connect (docs/specs/connect.md; ADR-0093; cahier des charges section 6.14): the switch, My Devices (the paired ones: a click opens
// the device's sheet, with what it may do), Nearby Devices (Pair… shows a code to compare) and the devices added by address.
// Two sources: grassfield-connect-set says whether Connect is on for this account and whether the firewall lets the devices in, and
// turns it on or off (the only step that may ask for a password); Grassfield's own service on the session bus says what the
// devices are (`connect.state`) and does the rest. The engine behind it is never spoken to from here.
SettingsPage {
    id: root

    required property var backend
    required property var system

    // Main.qml opens the sheets; they read this page and hand the answers back.
    signal deviceRequested(string id)
    signal pairRequested(string id)
    signal clipboardRequested(string id, string name)
    signal addressRequested
    signal bluetoothRequested
    signal phoneRequested

    title: qsTr("Connect")
    headingDetail: qsTr("Share files, notifications and media controls with your phone, your tablet and your other computers, over your own network.")

    // {on, way} (Connect.parseWay), null until grassfield-connect-set answered or when it is not there.
    property var setting: null
    property bool settingAnswered: false
    // The service's answer (Connect.parseState), null until it answered.
    property var reading: null
    // One reading at a time, and one more after it when something changed meanwhile (as Bluetooth does).
    property bool asking: false
    property bool stale: false
    // A question sent from here (`pair`) is on its way until the service took it and was read again: until then an earlier refusal
    // is not this one's (ConnectPairSheet).
    // 0 no question, 1 sent, 2 taken by the service, 3 a reading made after that is on its way.
    property int pairingStep: 0
    readonly property bool pairingSent: root.pairingStep > 0
    // The devices whose question was shown already, until they stop asking.
    property var offered: []
    // The devices with a question pending in the last reading, or asked from here since: one that is paired in the next was just
    // paired, and its clipboard is asked about (CN-7).
    property var pendingBefore: []

    readonly property string turningNow: (root.backend.pendingActions ?? {})["connect.turn.act"] ?? ""
    readonly property bool turning: root.turningNow !== ""
    readonly property bool on: root.setting !== null && root.setting.on
    readonly property string way: root.setting !== null ? root.setting.way : ""
    // The engine answers: devices can come and go.
    readonly property bool live: root.on && root.reading !== null && root.reading.engine
    readonly property var devices: root.reading !== null ? root.reading.devices : []
    readonly property var phones: root.reading !== null ? root.reading.phones : []
    readonly property var alerts: root.reading !== null ? root.reading.alerts : Connect.parseAlerts(null)
    readonly property var addresses: root.reading !== null ? root.reading.addresses : []

    // The rows of the lists, keyed by the device: a reading updates, inserts and removes rows in place.
    ListModel {
        id: pairedModel
    }
    ListModel {
        id: nearbyModel
    }
    ListModel {
        id: callersModel
    }
    // Shown in the sheet that adds a phone too.
    readonly property ListModel alertsModel: ListModel {}

    onPhonesChanged: System.syncModel(callersModel, root.phones, "address")
    onAlertsChanged: System.syncModel(root.alertsModel, root.alerts.phones.map(p => ({address: p.address, name: p.name, allowed: p.on, place: p.state, messages: p.messages, reading: p.messagesState})), "address")

    onDevicesChanged: {
        System.syncModel(pairedModel, Connect.paired(root.devices), "device");
        System.syncModel(nearbyModel, Connect.nearby(root.devices), "device");
        root.offer();
        const paired = Connect.justPaired(root.devices, root.pendingBefore).find(d => d.usable.indexOf("clipboard") >= 0 && !d.allowed.clipboard);
        root.pendingBefore = Connect.pending(root.devices).concat(root.pairingSent ? root.pendingBefore : []);
        if (paired)
            root.clipboardRequested(paired.id, paired.name);
    }

    function deviceOf(id: string): var {
        return root.devices.find(d => d.id === id) ?? null;
    }

    function refresh(): void {
        root.asking = true;
        if (root.pairingStep === 2)
            root.pairingStep = 3;
        root.system.queryBus("connect.state", "connect.state");
    }

    function refreshSetting(): void {
        root.system.query(Connect.QUERY, "connect.set");
    }

    function turn(on: bool): void {
        root.system.act(on ? "connect on" : "connect off", Connect.turn(on), "connect.turn.act");
    }

    // A device that asks is answered here at once: its notification opened this pane.
    function offer(): void {
        const waiting = root.offered.filter(id => root.devices.some(d => d.id === id && d.pairing === "asking"));
        const next = Connect.asking(root.devices, waiting);
        root.offered = next !== "" ? waiting.concat([next]) : waiting;
        if (next !== "")
            root.pairRequested(next);
    }

    function pair(id: string): void {
        root.pairingStep = root.system.act("connect pair", Connect.pair(id), "connect.act") ? 1 : 0;
        if (root.pairingStep === 1)
            root.pendingBefore = root.pendingBefore.concat([id]);
    }

    function answer(id: string, yes: bool): void {
        root.system.act("connect answer", Connect.answer(id, yes), "connect.act");
    }

    function allow(id: string, permission: string, on: bool): void {
        root.system.act("connect permission", Connect.allow(id, permission, on), "connect.act");
    }

    function edge(id: string, where: string): void {
        root.system.act("connect edge", Connect.edge(id, where), "connect.act");
    }

    function ring(id: string): void {
        root.system.act("connect ring", Connect.ring(id), "connect.act");
    }

    function unpair(id: string): void {
        root.system.act("connect unpair", Connect.unpair(id), "connect.act");
    }

    function setAddress(address: string, add: bool): void {
        root.system.act(add ? "connect add address" : "connect remove address", Connect.address(address, add), "connect.act");
    }

    function setCalls(address: string, on: bool): void {
        root.system.act("connect calls", Connect.calls(address, on), "connect.act");
    }

    function setAlerts(address: string, on: bool): void {
        root.system.act("connect alerts", Connect.alerts(address, on), "connect.act");
    }

    function setTexts(address: string, on: bool): void {
        root.system.act("connect texts", Connect.texts(address, on), "connect.act");
    }

    function invite(on: bool): void {
        root.system.act("connect invite", Connect.invite(on), "connect.act");
    }

    function search(): void {
        root.system.act("connect search", Connect.refresh(), "connect.act");
    }

    // When a device was last there: the time today, the date before that.
    function when(seconds: double): string {
        const d = new Date(seconds * 1000);
        return d.toDateString() === new Date().toDateString() ? d.toLocaleTimeString(Qt.locale(), Locale.ShortFormat) : d.toLocaleDateString(Qt.locale(), Locale.ShortFormat);
    }

    function statusOf(d: var): string {
        if (!d.reachable)
            return d.lastSeen > 0 ? qsTr("Not Connected – last seen %1").arg(root.when(d.lastSeen)) : qsTr("Not Connected");
        return d.battery >= 0 ? qsTr("Connected – Battery %1 %").arg(d.battery) : qsTr("Connected");
    }

    // What stands under the switch: what turning it on does before it is done, how this computer is found after.
    readonly property string about: {
        if (!root.settingAnswered)
            return "";
        if (root.setting === null)
            return qsTr("Connect is not available: a part of Grassfield is missing.");
        if (root.turningNow === "connect on" && !root.on)
            return qsTr("Setting up Connect. This can take a few minutes.");
        if (!root.on)
            return root.way === "missing" ? qsTr("Turning on Connect installs KDE Connect, which speaks with your devices and also starts in the Omarchy session, and opens the firewall to private networks. An administrator’s password is needed.")
                : root.way === "closed" ? qsTr("Turning on Connect opens the firewall to private networks. An administrator’s password is needed.") : "";
        if (root.reading !== null && !root.reading.running)
            return qsTr("Connect is not running. Turn it off, then on again.");
        return root.reading !== null && root.reading.name !== "" ? qsTr("Other devices see this computer as “%1”.").arg(root.reading.name) : "";
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        // The service said something changed, came or went (Backend.busChanged, coalesced there).
        function onBusChanged(what: string): void {
            if (what !== "connect")
                return;
            if (root.asking)
                root.stale = true;
            else
                root.refresh();
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            switch (tag) {
            case "connect.state":
                root.asking = false;
                if (root.pairingStep === 3)
                    root.pairingStep = 0;
                if (root.stale) {
                    root.stale = false;
                    root.refresh();
                }
                // One reading that failed keeps what was read: nothing is emptied by a service that is late once.
                root.reading = (ok ? Connect.parseState(output) : null) ?? root.reading;
                break;
            case "connect.set":
                root.settingAnswered = true;
                root.setting = ok ? Connect.parseWay(output) : null;
                break;
            case "connect.act":
                if (root.pairingSent)
                    root.pairingStep = ok ? 2 : 0;
                if (root.asking)
                    root.stale = true;
                else
                    root.refresh();
                break;
            case "connect.turn.act":
                root.refreshSetting();
                root.refresh();
                break;
            }
        }
    }

    // A poll only while the service's signals are not followed (Backend.followBus: no bus, a test's backend).
    Timer {
        interval: Tokens.settingsSystemRefreshMs
        running: root.backend.connectSignals !== true
        repeat: true
        onTriggered: {
            if (!root.asking)
                root.refresh();
        }
    }

    // The firewall or the engine may have changed in a terminal meanwhile.
    ActiveAgain {
        onReturned: root.refreshSetting()
    }

    Component.onCompleted: {
        if (typeof root.backend.followBus === "function")
            root.backend.followBus("connect");
        root.refreshSetting();
        root.refresh();
    }

    // The devices nearby are asked once to show themselves, when the pane opens and when Connect starts; after that they say so.
    onLiveChanged: {
        if (root.live && !root.system.dev)
            root.search();
    }

    SettingsGroup {
        footnote: root.about
        busy: root.turning

        SettingsRow {
            title: qsTr("Connect")
            symbol: "phone"
            Toggle {
                accessibleName: qsTr("Connect")
                enabled: root.setting !== null && !root.turning
                checked: root.turning ? root.turningNow === "connect on" : root.on
                onToggled: c => root.turn(c)
            }
        }

        SettingsRow {
            visible: root.on && (root.way === "closed" || root.way === "missing") && !root.turning
            title: root.way === "missing" ? qsTr("KDE Connect was removed") : qsTr("The firewall is closed")
            subtitle: root.way === "missing" ? qsTr("Connect needs it to speak with your devices.") : qsTr("Your devices cannot reach this computer.")
            Button {
                push: true
                text: root.way === "missing" ? qsTr("Install…") : qsTr("Open…")
                Accessible.name: root.way === "missing" ? qsTr("Install KDE Connect") : qsTr("Open the firewall to private networks")
                onClicked: root.turn(true)
            }
        }

        SettingsRow {
            visible: root.on && root.way === "other"
            title: qsTr("The firewall is not managed here")
            subtitle: qsTr("Let UDP port 1716 and TCP ports 1716 to 1764 through for your private networks.")
        }
    }

    ErrorNote {
        system: root.system
        tag: "connect.turn.act"
    }

    SettingsGroup {
        visible: root.on
        caption: qsTr("My Devices")

        Repeater {
            model: pairedModel

            delegate: SettingsRow {
                id: mine

                required property string device
                required property string name
                required property string kind
                required property bool reachable
                required property int battery
                required property double lastSeen

                title: mine.name
                subtitle: root.statusOf({reachable: mine.reachable, battery: mine.battery, lastSeen: mine.lastSeen})
                symbol: Connect.glyph(mine.kind)
                navigation: true
                accessibleDetail: mine.subtitle
                onClicked: root.deviceRequested(mine.device)
            }
        }

        EmptyListRow {
            visible: pairedModel.count === 0
            text: qsTr("No paired devices")
        }
    }

    // The calls come over Bluetooth, from a phone paired in Bluetooth settings: any phone, with or without an app of Connect.
    SettingsGroup {
        visible: root.on && root.reading !== null && root.reading.running
        caption: qsTr("Calls")
        footnote: qsTr("A phone connected in Bluetooth shows its calls here. Its sound comes to this computer only when you answer here.")

        Repeater {
            model: callersModel

            delegate: SettingsRow {
                id: caller

                required property string address
                required property string name
                required property bool calls

                title: qsTr("Calls of “%1”").arg(caller.name)
                symbol: "phone"
                Toggle {
                    objectName: "calls-" + caller.address
                    accessibleName: caller.title
                    checked: caller.calls
                    onToggled: c => root.setCalls(caller.address, c)
                }
            }
        }

        SettingsRow {
            visible: root.phones.length === 0
            title: qsTr("No phone connected in Bluetooth")
            Button {
                push: true
                text: qsTr("Bluetooth…")
                Accessible.name: qsTr("Open Bluetooth settings")
                onClicked: root.bluetoothRequested()
            }
        }
    }

    // An iPhone gives its notifications and its messages by itself over Bluetooth: no app there, and none of the engine's network.
    SettingsGroup {
        visible: root.on && root.reading !== null && root.reading.running
        caption: qsTr("iPhone")
        footnote: qsTr("The notifications of an iPhone come here over Bluetooth, with nothing to install on it. One that is closed here stays on the iPhone. Its messages, SMS and iMessage, stay on it too: to be given them, this computer says over Bluetooth that it is a hands-free kit.")

        Repeater {
            model: root.alertsModel

            delegate: ConnectAlertRow {
                id: phone
                onTurned: on => root.setAlerts(phone.address, on)
            }
        }

        Repeater {
            model: root.alertsModel

            delegate: ConnectMessagesRow {
                id: messenger
                here: root.alerts.name
                onTurned: on => root.setTexts(messenger.address, on)
            }
        }

        SettingsRow {
            title: root.alerts.phones.length > 0 ? qsTr("Another iPhone") : qsTr("No iPhone added")
            subtitle: root.alerts.available ? "" : qsTr("This computer’s Bluetooth is off, or it cannot show itself to an iPhone.")
            Button {
                push: true
                enabled: root.alerts.available
                text: qsTr("Add iPhone…")
                onClicked: root.phoneRequested()
            }
        }
    }

    SettingsGroup {
        visible: root.live
        caption: qsTr("Nearby Devices")
        footnote: qsTr("On an Android phone or tablet, install KDE Connect and open it on the same network. On another computer, turn on Connect or open KDE Connect.")

        Repeater {
            model: nearbyModel

            delegate: SettingsRow {
                id: near

                required property string device
                required property string name
                required property string kind
                required property string pairing

                title: near.name
                subtitle: near.pairing === "asking" ? qsTr("Wants to pair with this computer") : near.pairing === "asked" ? qsTr("Waiting for its answer") : ""
                symbol: Connect.glyph(near.kind)
                Button {
                    push: true
                    primary: near.pairing === "asking"
                    text: near.pairing === "asking" ? qsTr("Answer…") : qsTr("Pair…")
                    Accessible.name: near.pairing === "asking" ? qsTr("Answer %1").arg(near.name) : qsTr("Pair with %1").arg(near.name)
                    onClicked: root.pairRequested(near.device)
                }
            }
        }

        SettingsRow {
            visible: nearbyModel.count === 0
            title: qsTr("No devices found")
            Button {
                push: true
                text: qsTr("Search Again")
                onClicked: root.search()
            }
        }
    }

    SettingsGroup {
        visible: root.live
        caption: qsTr("Devices by Address")
        footnote: qsTr("For a device that is not found by itself, for example on a network that keeps its devices apart.")

        Repeater {
            model: root.addresses

            delegate: SettingsRow {
                id: known

                required property string modelData

                title: known.modelData
                Button {
                    push: true
                    text: qsTr("Remove")
                    Accessible.name: qsTr("Remove %1").arg(known.modelData)
                    onClicked: root.setAddress(known.modelData, false)
                }
            }
        }

        SettingsRow {
            title: qsTr("Another device")
            Button {
                push: true
                text: qsTr("Add Address…")
                onClicked: root.addressRequested()
            }
        }
    }

    ErrorNote {
        system: root.system
        tag: "connect.act"
    }

    DevNote {
        system: root.system
    }
}
