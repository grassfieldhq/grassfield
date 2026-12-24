import QtQuick
import Grassfield.Ui
import qs.services

// Network status menu: Wi-Fi power and the current connection, then Wi-Fi Settings. Without the network service the Wi-Fi switch
// is hidden, never left dead, and the state line says so in plain words; Settings explains (docs/specs/ui.md, States: the shell
// hides the control, Settings explains). The service's name goes to the journal, never into the menu.
PopupMenu {
    id: root

    readonly property bool wifiUsable: Connectivity.available && Connectivity.wifiDevice !== null

    accessibleName: qsTr("Network")
    currentIndex: -1

    model: [
        {id: "wifi", text: Connectivity.wifiEnabled ? qsTr("Turn Wi-Fi Off") : qsTr("Turn Wi-Fi On"), visible: root.wifiUsable},
        {separator: true, visible: root.wifiUsable},
        {id: "state", text: Connectivity.available ? Connectivity.description : qsTr("The network is not available"), enabled: false},
        {id: "wired", text: qsTr("Ethernet: connected"), enabled: false, visible: Connectivity.wiredConnected},
        {id: "signin", text: qsTr("Open the Sign-In Page…"), visible: Connectivity.signInNeeded},
        {separator: true},
        {id: "settings", text: root.wifiUsable || !Connectivity.available ? qsTr("Wi-Fi Settings…") : qsTr("Network Settings…")}
    ].filter(i => i.visible !== false)

    Component.onCompleted: if (!Connectivity.available)
        console.warn("grassfield-shell: network menu: NetworkManager is not the network backend; the Wi-Fi switch is hidden")

    onCloseRequested: Popups.close()
    onMenuStepRequested: direction => Popups.stepMenu(direction)

    onActivated: item => {
        if (item.id === "wifi")
            Connectivity.setWifiEnabled(!Connectivity.wifiEnabled);
        Popups.close();
        if (item.id === "signin")
            Connectivity.openSignIn();
        if (item.id === "settings")
            SettingsApp.openSection(root.wifiUsable || !Connectivity.available ? "wifi" : "network");
    }
}
