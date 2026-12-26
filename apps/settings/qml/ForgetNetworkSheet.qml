import QtQuick
import Grassfield.Ui

// Wi-Fi > Forget This Network…: the confirmation (asked before a known network and its password are removed).
Sheet {
    id: root

    property var net: null

    signal forget(var net)

    title: root.net ? qsTr("Forget Wi-Fi network “%1”?").arg(root.net.label) : ""
    // An open network has no password to remove (audit 2, A2a-11).
    message: root.net && root.net.secured ? qsTr("This computer will no longer join this network on its own, and its saved password is removed.")
        : qsTr("This computer will no longer join this network on its own.")
    confirmText: qsTr("Forget")
    destructive: true

    function openFor(net: var): void {
        root.net = net;
        root.open();
    }

    onAccepted: root.forget(root.net)
}
