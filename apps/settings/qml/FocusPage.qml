import QtQuick

// Settings > Calm (cahier R-4.8.5: Concentration -> Calme / Calm; docs/specs/settings.md): the calm modes, each opening its
// sub-pane. Grassfield has one, Quiet (notifications.dnd); its row says whether it is on. The page id stays "focus" (R-4.8.3:
// a settings section id is kept).
SettingsPage {
    id: root

    required property var store

    // Opens a sub-pane by its section id (Main.qml).
    signal open(string id)

    title: qsTr("Calm")

    SettingsGroup {
        footnote: qsTr("Quiet is also in Quick Settings and, while it is on, in the menu bar.")

        SettingsRow {
            navigation: true
            title: qsTr("Quiet")
            subtitle: root.store.value("notifications.dnd") ? qsTr("On") : ""
            symbol: "moon"
            onClicked: root.open("dnd")
        }
    }
}
