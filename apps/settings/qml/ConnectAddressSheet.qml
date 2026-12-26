import QtQuick
import Grassfield.Ui
import "Connect.js" as Connect

// Connect > Add Address…: a device the network does not announce, by its host name or its IP address (docs/specs/connect.md). The
// service checks it again and says when it is not one (ErrorNote).
Sheet {
    id: root

    signal add(string address)

    title: qsTr("Add a device by address")
    message: qsTr("Type its host name or its IP address, as its network settings show it.")
    confirmText: qsTr("Add")
    withField: true
    placeholder: qsTr("Host name or IP address")

    function openEmpty(): void {
        root.setField("");
        root.open();
    }

    confirmHandler: text => {
        if (Connect.address(text, true) === null)
            return qsTr("This is not a host name or an IP address.");
        root.add(text.trim());
        return "";
    }
}
