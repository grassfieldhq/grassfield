import QtQuick
import Grassfield.Ui

// An iPhone, whose messages come over Bluetooth by themselves (docs/specs/connect.md CN-21): its switch, and what to do on it when it
// does not give them, in the pane and in the sheet that adds one.
SettingsRow {
    id: root

    required property string address
    required property string name
    required property bool messages
    required property string reading // Connect.TEXT_STATES
    // This computer's name, as the iPhone lists it.
    required property string here

    signal turned(bool on)

    title: qsTr("Messages of “%1”").arg(root.name)
    subtitle: !root.messages ? "" : root.reading === "ready" ? qsTr("Read and answered in Messages and in their notifications") : root.reading === "waiting" ? qsTr("Asking the iPhone…")
        : root.reading === "refused" ? qsTr("On the iPhone, open Settings › Bluetooth, tap the “i” next to “%1” and allow messages and contacts. If neither is there, forget “%1” on it, then add the iPhone here again.").arg(root.here)
        : qsTr("Not Connected")
    symbol: "phone"

    Toggle {
        objectName: "texts-" + root.address
        accessibleName: root.title
        checked: root.messages
        onToggled: c => root.turned(c)
    }
}
