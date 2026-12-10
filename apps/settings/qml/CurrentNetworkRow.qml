import QtQuick
import Grassfield.Ui
import "System.js" as System

// The current network under the Wi-Fi switch, on Settings' one row (SettingsRow): its name, a status line with its dot
// ("Connected"), then on the right a lock when it is secured, its signal and "Details…".
SettingsRow {
    id: root

    property string name: ""
    property string status: ""
    property bool secured: false
    property int strength: 0

    signal detailsRequested

    title: root.name
    subtitle: root.status
    dotColor: Appearance.colors.statusOn
    accessibleDetail: [root.secured ? qsTr("Secured") : qsTr("Open"), qsTr("Signal %1 %").arg(root.strength)].join(", ")

    Icon {
        visible: root.secured
        anchors.verticalCenter: parent.verticalCenter
        name: "lock-fill"
        size: Tokens.settingsWifiGlyphSize
        color: Appearance.colors.text
    }

    Icon {
        anchors.verticalCenter: parent.verticalCenter
        name: System.wifiGlyph(root.strength)
        size: Tokens.settingsWifiSignalSize
        color: Appearance.colors.text
    }

    Button {
        anchors.verticalCenter: parent.verticalCenter
        push: true
        text: qsTr("Details…")
        onClicked: root.detailsRequested()
    }
}
