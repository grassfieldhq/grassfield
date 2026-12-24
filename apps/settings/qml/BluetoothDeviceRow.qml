import QtQuick
import Grassfield.Ui

// One device of the Bluetooth pane, on Settings' one row (SettingsRow): its symbol (System.btGlyph), its name and, for a paired
// device, a status line ("Connected – Battery 80 %") and an (i) button; a nearby device has a Connect button instead. A paired
// row itself connects the device, or shows a connected one's details (a click, Space or Return: activated).
SettingsRow {
    id: root

    property string status: ""
    // Percent, -1 when unknown.
    property int battery: -1
    property bool nearby: false
    // Joining it: the Connect button waits.
    property bool busy: false

    signal activated
    signal infoRequested
    signal connectRequested

    symbol: "bluetooth"
    activatable: !root.nearby
    subtitle: root.nearby ? "" : root.battery >= 0 ? root.status + " – " + qsTr("Battery %1 %").arg(root.battery) : root.status
    onClicked: root.activated()

    InfoButton {
        visible: !root.nearby
        anchors.verticalCenter: parent.verticalCenter
        accessibleName: qsTr("Details of %1").arg(root.title)
        onClicked: root.infoRequested()
    }

    Button {
        visible: root.nearby
        anchors.verticalCenter: parent.verticalCenter
        push: true
        enabled: !root.busy
        text: root.busy ? qsTr("Connecting…") : qsTr("Connect")
        Accessible.name: qsTr("Connect %1").arg(root.title)
        onClicked: root.connectRequested()
    }
}
