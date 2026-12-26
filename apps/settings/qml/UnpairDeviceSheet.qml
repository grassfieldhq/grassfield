import QtQuick
import Grassfield.Ui

// Connect > a device > Unpair…: the confirmation.
Sheet {
    id: root

    property string deviceId: ""
    property string name: ""

    signal unpair(string id)

    title: qsTr("Unpair “%1”?").arg(root.name)
    message: qsTr("The two devices forget each other. To use Connect between them again, pair them again.")
    confirmText: qsTr("Unpair")
    destructive: true

    function openFor(id: string, name: string): void {
        root.deviceId = id;
        root.name = name;
        root.open();
    }

    onAccepted: root.unpair(root.deviceId)
}
