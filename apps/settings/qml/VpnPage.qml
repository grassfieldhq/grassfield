pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs
import Grassfield.Ui
import "System.js" as System

// VPN (docs/audits/settings-parity-2026-10-26.md § Network and VPN): the VPN and WireGuard profiles of
// NetworkManager, each with its state and a switch (`vpn.connect` through SystemService, so never in a dev session), or one
// group saying there are none. The page always says something: what it is reading, what it found, or that the network service does
// not answer. Add from File… hands a WireGuard or OpenVPN file to NetworkManager's import (Backend.importVpn; audit 2, A2a-09): the
// new VPN takes the file's name and is off until its switch is used; one that signs in with a name and a password asks for them then
// (VpnAccountSheet: NetworkManager keeps them; the session's password sheet asks for none, docs/specs/system-dialogs.md SC8). The (…)
// menu: Sign-in…, Rename…, Remove….
SettingsPage {
    id: root

    required property var backend
    required property var system

    signal setupRequested(string id)
    signal accountRequested(var vpn)
    signal renameRequested(var vpn)
    signal removeRequested(var vpn)

    title: qsTr("VPN")

    property bool answered: false
    property bool available: false
    // The uuid being switched, until the action ends.
    property string pending: ""
    // An import runs; the file's own name, which the new VPN takes; the uuid of the one just added, until the list has it (its sign-in
    // is asked for then).
    property bool importing: false
    property string importName: ""
    property string added: ""
    // Why the last file was not added, "" for none; it needs OpenVPN's plug-in.
    property string importProblem: ""
    property string importDetails: ""
    property bool needsOpenVpn: false
    property bool importOpenVpn: false

    // NetworkManager's plug-in for OpenVPN files, installed on its own (networkmanager-openvpn).
    readonly property string openVpnPlugin: "/usr/lib/NetworkManager/VPN/nm-openvpn-service.name"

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

    function addFrom(path: string): void {
        root.importProblem = "";
        root.importDetails = "";
        root.needsOpenVpn = false;
        root.importName = path.split("/").pop().replace(/\.[^.]*$/, "");
        root.importOpenVpn = !/^\s*\[interface\]\s*$/im.test(root.backend.readText(path).text);
        const problem = root.backend.importVpn(path, "vpn.import");
        root.importing = problem === "";
        if (problem !== "")
            root.importProblem = qsTr("“%1” was not added: %2").arg(path.split("/").pop()).arg(problem);
    }

    function rename(uuid: string, name: string): void {
        root.system.act("rename vpn", System.vpnRename(uuid, name, false), "vpn.act");
    }

    function remove(uuid: string): void {
        root.system.act("remove vpn", System.vpnRemove(uuid), "vpn.act");
    }

    function signIn(uuid: string, user: string, password: string): void {
        root.system.act("vpn sign-in", System.vpnAccount(uuid, user, password), "vpn.act");
    }

    function menuFor(vpn: var): var {
        return (vpn.account ? [{id: "account", text: qsTr("Sign-in…")}] : []).concat([{id: "rename", text: qsTr("Rename…")}, {separator: true}, {id: "remove", text: qsTr("Remove…")}]);
    }

    function menuChosen(vpn: var, id: string): void {
        if (id === "account")
            root.accountRequested(vpn);
        else if (id === "rename")
            root.renameRequested(vpn);
        else if (id === "remove")
            root.removeRequested(vpn);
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

        // Just before failed: NetworkManager's own words, behind Show Details.
        function onFailureDetail(tag: string, detail: string): void {
            if (tag === "vpn.import")
                root.importDetails = detail;
        }

        function onFailed(tag: string, reason: string): void {
            if (tag !== "vpn.import")
                return;
            // Without the plug-in NetworkManager cannot read an OpenVPN file: said with the way to get it.
            root.needsOpenVpn = root.importOpenVpn && !root.backend.readText(root.openVpnPlugin).exists;
            root.importProblem = root.needsOpenVpn ? qsTr("“%1” is an OpenVPN file: this computer needs one more piece of software to use it.").arg(root.importName)
                : qsTr("“%1” was not added: %2").arg(root.importName).arg(reason);
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "vpn.import") {
                root.importing = false;
                if (ok && System.validUuid(output)) {
                    root.added = output;
                    root.system.act("name vpn", System.vpnRename(output, root.importName, true), "vpn.act");
                }
                root.refresh();
                return;
            }
            if (tag === "vpn.state") {
                const st = ok ? System.parseNetState(output) : null;
                root.available = st !== null;
                root.answered = true;
                System.syncModel(vpnModel, st ? st.vpns.map(v => ({uuid: v.uuid, name: v.name, kind: v.kind, link: v.state, account: v.account, user: v.user})) : [], "uuid");
                // The one just added, once it has its name: its name and password are asked for at once when it needs them.
                const fresh = st ? st.vpns.find(v => v.uuid === root.added) : undefined;
                if (fresh !== undefined && !root.system.busy("vpn.act")) {
                    root.added = "";
                    if (fresh.account)
                        root.accountRequested(fresh);
                }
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
                required property bool account
                required property string user
                title: vpn.name
                readonly property string linkText: root.pending === vpn.uuid ? qsTr("Changing…") : root.statusText(vpn.link)
                subtitle: vpn.kind === "wireguard" ? qsTr("WireGuard · %1", "the kind of VPN · its state").arg(vpn.linkText) : qsTr("VPN · %1", "the kind of VPN · its state").arg(vpn.linkText)

                Toggle {
                    anchors.verticalCenter: parent.verticalCenter
                    accessibleName: vpn.name
                    enabled: root.pending === ""
                    checked: vpn.link === "connected" || vpn.link === "connecting"
                    onToggled: c => root.toggle(vpn.uuid, c)
                }

                MoreButton {
                    anchors.verticalCenter: parent.verticalCenter
                    items: root.menuFor({account: vpn.account})
                    accessibleName: qsTr("Actions for %1").arg(vpn.name)
                    onChosen: id => root.menuChosen({uuid: vpn.uuid, name: vpn.name, account: vpn.account, user: vpn.user}, id)
                }
            }
        }
    }

    ServiceNote {
        visible: root.answered && !root.available
        text: qsTr("VPN is not available: the network service does not answer.")
    }

    // Nothing about a list that could not be read (audit 2, A2a-11).
    SettingsGroup {
        objectName: "vpnEmpty"
        visible: vpnModel.count === 0 && (!root.answered || root.available)
        footnote: root.answered ? qsTr("Your company, your school or your VPN service gives you a file: .conf for WireGuard, .ovpn for OpenVPN.") : ""

        EmptyListRow {
            text: root.answered ? qsTr("No VPN configurations") : qsTr("Looking for VPN configurations…")
        }
    }

    // The push button under the list, right-aligned, as Printers'.
    Item {
        visible: root.available
        width: parent ? parent.width : implicitWidth
        height: Tokens.settingsPushRowGap - Tokens.settingsGroupGap + addButton.height

        Spinner {
            visible: root.importing
            anchors.right: addButton.left
            anchors.rightMargin: Tokens.spacingSm
            anchors.verticalCenter: addButton.verticalCenter
        }

        Button {
            id: addButton
            objectName: "vpnAdd"
            push: true
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            enabled: !root.importing
            text: qsTr("Add from File…")
            onClicked: files.open()
        }
    }

    StateMessage {
        objectName: "vpnImportProblem"
        visible: root.importProblem !== ""
        x: Tokens.spacingMd
        width: parent ? parent.width - 2 * Tokens.spacingMd : implicitWidth
        leading: true
        alert: visible
        text: root.importProblem
        details: root.needsOpenVpn ? "" : root.importDetails
        actionText: root.needsOpenVpn ? qsTr("Install…") : ""
        onActionTriggered: root.setupRequested("openvpn-setup")
    }

    FileDialog {
        id: files
        title: qsTr("Choose the VPN’s file")
        nameFilters: [qsTr("VPN configurations (*.conf *.ovpn)"), qsTr("All files (*)")]
        onAccepted: root.addFrom(System.localPath(files.selectedFile))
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
