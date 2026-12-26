import QtQuick
import Grassfield.Ui

// One network of a pane's list (Wi-Fi > Known Networks, Other Networks), on Settings' one row (SettingsRow, activatable): a
// check mark for the current one in the leading column, the name, then a lock when it is secured, its signal and a (…) button
// with the row's actions. The row itself is the main action (a click, Space or Return: join it).
SettingsRow {
    id: root

    // The signal glyph (System.wifiGlyph).
    property string signalGlyph: ""
    property bool secured: false
    // Joining it: a spinner in the check column.
    property bool busy: false
    // Why the last try to join it failed, "" for none: the row's status line.
    property string failure: ""
    // The (…) menu: [{id, text, destructive?, enabled?, separator?}]; chosen ids come back as menuChosen(id).
    property var menuItems: []

    signal activated
    signal menuChosen(string id)

    activatable: true
    subtitle: root.failure
    dotColor: root.failure !== "" ? Appearance.colors.statusOff : "transparent"
    leadingWidth: Tokens.settingsRowSymbolSize
    Accessible.checkable: true
    Accessible.checked: root.checked
    onClicked: root.activated()

    leading: [
        Icon {
            visible: root.checked && !root.busy
            anchors.horizontalCenter: parent.horizontalCenter
            name: "checkmark"
            size: Tokens.settingsWifiGlyphSize
            color: root.selected ? Appearance.colors.selectionText : Appearance.colors.text
        },
        Spinner {
            visible: root.busy
            anchors.horizontalCenter: parent.horizontalCenter
        }
    ]

    Icon {
        visible: root.secured
        anchors.verticalCenter: parent.verticalCenter
        name: "lock-fill"
        size: Tokens.settingsWifiGlyphSize
        color: Appearance.colors.text
    }

    Icon {
        anchors.verticalCenter: parent.verticalCenter
        name: root.signalGlyph
        size: Tokens.settingsWifiSignalSize
        color: Appearance.colors.text
    }

    MoreButton {
        anchors.verticalCenter: parent.verticalCenter
        items: root.menuItems
        accessibleName: qsTr("Actions for %1").arg(root.title)
        onChosen: id => root.menuChosen(id)
    }
}
