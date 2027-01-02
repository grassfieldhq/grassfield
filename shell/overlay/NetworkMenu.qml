import qs.services
import QtQuick
import Grassfield.Ui
import "controlcenter/Model.js" as Model

// Network status menu: Wi-Fi power, the state of the connection, the networks in reach, then the settings of the link in use. A
// network chosen here opens Quick Settings on its Wi-Fi list, which joins it there: the password, the progress and a refusal are
// said in that one place (WifiList.qml). Without the network service the Wi-Fi switch is hidden, never left dead, and the state line
// says so in plain words; Settings explains (docs/specs/ui.md, States: the shell hides the control, Settings explains). The
// service's name goes to the journal, never into the menu.
PopupMenu {
    id: root

    readonly property bool wifiUsable: Connectivity.available && Connectivity.wifiDevice !== null
    readonly property bool wifiOn: root.wifiUsable && Connectivity.wifiEnabled

    // The networks as listed: the scan's own order, held while a row is highlighted, so that none moves under the pointer or the
    // keyboard; past panel.ccListMaxRows the last row leads to the whole list.
    property var nets: []
    readonly property bool listed: root.wifiOn && root.nets.length > 0

    function refresh(): void {
        root.nets = root.currentIndex >= 0 ? Model.holdOrder(root.nets, Connectivity.networks) : Connectivity.networks;
    }

    function networkRow(net: var): var {
        return {
            id: "network",
            network: net.name,
            // "%1" and `name`: a long network name is shortened in its middle.
            text: "%1",
            name: net.name,
            iconName: Model.signalIcon(net.strength),
            checked: net.connected,
            detail: net.connecting ? qsTr("Connecting") : net.secured ? "" : qsTr("Not secured")
        };
    }

    accessibleName: qsTr("Network")
    currentIndex: -1

    model: Model.oneRule([
        {id: "wifi", text: Connectivity.wifiEnabled ? qsTr("Turn Wi-Fi Off") : qsTr("Turn Wi-Fi On"), visible: root.wifiUsable},
        {separator: true, visible: root.wifiUsable},
        // One line per fact: the network in use is the checked row of the list, not said twice.
        {id: "state", text: Connectivity.available ? Connectivity.description : qsTr("The network is not available"), enabled: false,
            visible: !(root.listed && !Connectivity.signInNeeded && !Connectivity.wiredConnected && root.nets.some(n => n.connected))},
        {id: "wired", text: qsTr("Ethernet: connected"), enabled: false, visible: Connectivity.wiredConnected && Connectivity.signInNeeded},
        {id: "signin", text: qsTr("Open the Sign-In Page…"), visible: Connectivity.signInNeeded},
        ...(root.wifiOn ? [{separator: true}, {id: "networks", text: qsTr("Wi-Fi Networks"), header: true}] : []),
        ...(root.wifiOn && !root.listed ? [{id: "none", text: root.waiting ? qsTr("Searching for networks…") : qsTr("No networks found"), enabled: false}] : []),
        ...(root.wifiOn ? root.nets.slice(0, Tokens.panelCcListMaxRows).map(root.networkRow) : []),
        {id: "more", text: qsTr("More Networks…"), visible: root.wifiOn && root.nets.length > Tokens.panelCcListMaxRows},
        {separator: true},
        {id: "settings", text: root.wifiSettings ? qsTr("Wi-Fi Settings…") : qsTr("Network Settings…")}
    ].filter(i => i.visible !== false))

    // The settings of the link in use: the network's own page on the cable.
    readonly property bool wifiSettings: !Connectivity.available || (root.wifiUsable && !Connectivity.wiredConnected)

    // The scan answers within quicksettings.wifiScanTimeoutMs, or there is nothing in reach.
    property bool waiting: true

    Timer {
        interval: Tokens.quicksettingsWifiScanTimeoutMs
        running: root.waiting
        onTriggered: root.waiting = false
    }

    Component.onCompleted: {
        if (!Connectivity.available)
            console.warn("grassfield-shell: network menu: NetworkManager is not the network backend; the Wi-Fi switch is hidden");
        if (root.wifiOn)
            Connectivity.setScanning(true);
        root.refresh();
    }
    // Quick Settings opened from here asks for the scan of its own after this menu went.
    Component.onDestruction: {
        if (Popups.kind !== "controlcenter")
            Connectivity.setScanning(false);
    }

    Connections {
        target: Connectivity

        function onNetworksChanged(): void {
            root.refresh();
        }
    }

    // Quick Settings on its Wi-Fi list; `network` (none: "") is joined there as a click on its row would.
    function openList(network: string): void {
        Popups.open("controlcenter", Popups.screenName, Popups.anchorX, Popups.anchorY, "right", {section: "wifi", network: network});
    }

    onCloseRequested: Popups.close()
    onMenuStepRequested: direction => Popups.stepMenu(direction)

    onActivated: (item, byPointer) => {
        if (item.id === "network" || item.id === "more") {
            Popups.withPointer(byPointer, () => root.openList(item.id === "network" ? item.network : ""));
            return;
        }
        if (item.id === "wifi")
            Connectivity.setWifiEnabled(!Connectivity.wifiEnabled);
        Popups.close();
        if (item.id === "signin")
            Connectivity.openSignIn();
        if (item.id === "settings")
            SettingsApp.openSection(root.wifiSettings ? "wifi" : "network");
    }
}
