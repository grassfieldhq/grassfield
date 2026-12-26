pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "System.js" as System

// VPN (docs/audits/settings-parity-2026-10-26.md § Network and VPN): the VPN and WireGuard profiles of
// NetworkManager, each with its state and a switch (`vpn.connect` through SystemService, so never in a dev session), or one
// group saying there are none and how to add one. The page always says something: what it is reading, what it found, or that the
// network service does not answer. Creating or importing a configuration here is not built. A VPN that needs a secret it does not store
// fails with NetworkManager's reason (Grassfield is no secret agent, ADR-0030).
SettingsPage {
    id: root

    required property var backend
    required property var system

    title: qsTr("VPN")

    property bool answered: false
    property bool available: false
    // The uuid being switched, until the action ends.
    property string pending: ""

    ListModel {
        id: vpnModel
    }

    function refresh(): void {
        root.system.queryBus("net.state", "vpn.state");
    }

    function statusText(link: string): string {
        return link === "connected" ? qsTr("Connected") : link === "connecting" ? qsTr("Connecting…") : qsTr("Not connected");
    }

    // Refused while another VPN is being connected (one change at a time): that one keeps its "Changing…".
    function toggle(uuid: string, on: bool): void {
        const running = root.pending;
        root.pending = uuid;
        if (!root.system.act("vpn " + (on ? "on" : "off"), System.vpnConnect(uuid, on), "vpn.act"))
            root.pending = running;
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
            if (tag === "vpn.state") {
                const st = ok ? System.parseNetState(output) : null;
                root.available = st !== null;
                root.answered = true;
                System.syncModel(vpnModel, st ? st.vpns.map(v => ({uuid: v.uuid, name: v.name, kind: v.kind, link: v.state})) : [], "uuid");
            } else if (tag === "vpn.act") {
                if (!root.system.busy("vpn.act"))
                    root.pending = "";
                root.refresh();
            }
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

    SettingsGroup {
        visible: vpnModel.count > 0

        Repeater {
            model: vpnModel

            delegate: SettingsRow {
                id: vpn
                required property string uuid
                required property string name
                required property string kind
                required property string link
                title: vpn.name
                readonly property string linkText: root.pending === vpn.uuid ? qsTr("Changing…") : root.statusText(vpn.link)
                subtitle: vpn.kind === "wireguard" ? qsTr("WireGuard · %1", "the kind of VPN · its state").arg(vpn.linkText) : qsTr("VPN · %1", "the kind of VPN · its state").arg(vpn.linkText)

                Toggle {
                    accessibleName: vpn.name
                    enabled: root.pending === ""
                    checked: vpn.link === "connected" || vpn.link === "connecting"
                    onToggled: c => root.toggle(vpn.uuid, c)
                }
            }
        }
    }

    SettingsGroup {
        objectName: "vpnEmpty"
        visible: vpnModel.count === 0
        footnote: root.answered && !root.available ? qsTr("VPN is not available: the network service does not answer.")
            : root.answered ? qsTr("To add one, open Terminal and type: nmcli connection import type wireguard file followed by the path of the configuration file (or type openvpn, with NetworkManager’s OpenVPN plugin). It appears here at once.") : ""

        EmptyListRow {
            text: root.answered ? qsTr("No VPN configurations") : qsTr("Looking for VPN configurations…")
        }
    }

    ErrorNote {
        system: root.system
        tag: "vpn.act"
        what: qsTr("The VPN could not be switched")
        advice: qsTr("Check the internet connection, then try again.")
    }

    DevNote {
        system: root.system
    }
}
