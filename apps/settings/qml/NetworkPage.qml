pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "System.js" as System

// Network (docs/audits/settings-parity-2026-10-26.md § Network and VPN): the services as rows of one group with their state,
// the connected ones and the Firewall first, the others under Other Services. NetworkManager over D-Bus, read
// only (`net.state`); Wi-Fi opens the Wi-Fi pane, an Ethernet service a sheet with its addresses (NetworkDetailsSheet, through
// Main.qml). The Firewall row shows ufw's or firewalld's state (ufw: its unit and ENABLED= of /etc/ufw/ufw.conf); changing it
// needs root and is not built. First, Airplane Mode (AirplaneGroup), where there is a radio.
SettingsPage {
    id: root

    required property var backend
    required property var system

    signal openRequested(string id)
    signal detailsRequested(string name, var device)

    title: qsTr("Network")

    property var net: null
    property bool answered: false
    // ufw's own switch (true, false or null when unknown).
    property var ufwEnabled: null

    readonly property bool firewallOn: root.net !== null && root.net.firewall.active && (root.net.firewall.name !== "ufw" || root.ufwEnabled === true)

    ListModel {
        id: activeModel
    }
    ListModel {
        id: otherModel
    }

    // The scalar fields of a service, for the models (the device itself stays in `state`).
    function row(service: var): var {
        return {sid: service.id, kind: service.kind, number: service.number, link: service.status};
    }

    function setState(st: var): void {
        root.net = st;
        root.answered = true;
        const services = System.networkServices(st, null);
        System.syncModel(activeModel, services.active.map(root.row), "sid");
        System.syncModel(otherModel, services.other.map(root.row), "sid");
        if (st && st.firewall.name === "ufw")
            root.ufwEnabled = System.ufwEnabled(root.backend.readText("/etc/ufw/ufw.conf").text);
    }

    function deviceOf(id: string): var {
        return root.net ? (root.net.devices.find(d => d.name === id) ?? null) : null;
    }

    function nameOf(kind: string, number: int): string {
        if (kind === "wifi")
            return qsTr("Wi-Fi");
        return number > 0 ? qsTr("Ethernet %1").arg(number) : qsTr("Ethernet");
    }

    function statusText(status: string): string {
        switch (status) {
        case "connected":
            return qsTr("Connected");
        case "connecting":
            return qsTr("Connecting…");
        case "unplugged":
            return qsTr("Cable unplugged");
        case "off":
            return qsTr("Off");
        }
        return qsTr("Not connected");
    }

    function dotOf(status: string): color {
        return status === "connected" ? Appearance.colors.statusOn : status === "connecting" ? Appearance.colors.statusWarn
            : status === "off" ? Appearance.windowSecondary : Appearance.colors.statusOff;
    }

    function open(id: string, kind: string, number: int): void {
        if (kind === "wifi")
            root.openRequested("wifi");
        else
            root.detailsRequested(root.nameOf(kind, number), root.deviceOf(id));
    }

    function refresh(): void {
        root.system.queryBus("net.state", "net.state");
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        // A change on the system bus (Backend.busChanged, coalesced there): read again; a reading on its way reads once more after.
        function onBusChanged(what: string): void {
            if (what === "nm") {
                root.refresh();
            }
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "net.state")
                root.setState(ok ? System.parseNetState(output) : null);
        }
    }

    // A poll only while the system bus's change signals are not followed (Backend.followBus: no bus, a test's backend).
    Timer {
        interval: Tokens.settingsSystemRefreshMs
        running: root.backend.busSignals !== true
        repeat: true
        onTriggered: root.refresh()
    }

    Component.onCompleted: {
        if (typeof root.backend.followBus === "function")
            root.backend.followBus("nm");
        root.refresh();
    }

    // One service, a navigation row of the one anatomy (SettingsRow): its symbol, its name, a status line with its dot.
    component ServiceRow: SettingsRow {
        id: service
        required property string sid
        required property string kind
        required property int number
        required property string link
        navigation: true
        title: root.nameOf(service.kind, service.number)
        symbol: service.kind === "wifi" ? "wifi-3" : "network-wired"
        subtitle: root.statusText(service.link)
        dotColor: root.dotOf(service.link)
        accessibleDetail: service.subtitle
        onClicked: root.open(service.sid, service.kind, service.number)
    }

    AirplaneGroup {
        backend: root.backend
        system: root.system
    }

    // The services in use and the firewall, in one group.
    SettingsGroup {
        visible: activeModel.count > 0 || root.net !== null

        Repeater {
            model: activeModel
            delegate: ServiceRow {}
        }

        SettingsRow {
            visible: root.net !== null
            title: qsTr("Firewall")
            symbol: "shield"
            subtitle: root.net === null || root.net.firewall.name === "" ? qsTr("Not installed") : root.firewallOn ? qsTr("Active") : qsTr("Inactive")
            dotColor: root.firewallOn ? Appearance.colors.statusOn : Appearance.windowSecondary
            accessibleDetail: subtitle
        }
    }

    SettingsGroup {
        visible: otherModel.count > 0
        caption: qsTr("Other Services")

        Repeater {
            model: otherModel
            delegate: ServiceRow {}
        }
    }

    // The missing service, in the shared state form (StateMessage, at the start of the column).
    StateMessage {
        visible: root.answered && root.net === null
        x: Tokens.settingsRowInset
        width: parent.width - Tokens.settingsRowInset
        leading: true
        text: qsTr("The network is not available: the network service does not answer.")
    }
}
