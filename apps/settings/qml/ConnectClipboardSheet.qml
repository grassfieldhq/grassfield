import QtQuick
import Grassfield.Ui

// Connect > the question that follows a pairing (docs/specs/connect.md CN-7): the clipboard is closed for a new device until the person
// says yes. Not Now leaves it closed; its switch stays in the device's sheet.
Sheet {
    id: root

    property string deviceId: ""
    property string name: ""

    signal share(string id)

    title: qsTr("Share the clipboard with “%1”?").arg(root.name)
    message: qsTr("What you copy on one can be pasted on the other. A copied password never leaves this computer. You can change this at any time.")
    confirmText: qsTr("Share")
    cancelText: qsTr("Not Now")

    function openFor(id: string, name: string): void {
        root.deviceId = id;
        root.name = name;
        root.open();
    }

    onAccepted: root.share(root.deviceId)
}
