import QtQuick
import Grassfield.Ui

// Calm > Quiet (cahier R-4.8.5: Ne pas déranger -> Silence / Quiet; the sub-pane, its switch beside its tile and name; the
// toolbar's back button returns): notifications.dnd. The file and the section id ("dnd") keep their names (R-4.8.3).
SettingsPage {
    id: root

    required property var store

    title: qsTr("Quiet")

    SettingsGroup {
        footnote: qsTr("Silences banners except critical ones; notifications still collect in the Feed.")

        LargeRow {
            text: qsTr("Quiet")
            glyph: "moon"
            tileColor: "purple"
            chevron: false

            Toggle {
                accessibleName: qsTr("Quiet")
                checked: root.store.value("notifications.dnd")
                onToggled: c => root.store.set("notifications.dnd", c)
            }
        }
    }
}
