import QtQuick
import Grassfield.Ui

// Accessibility > Hearing > Alerts (cahier des charges section 11 and section 13, Q-27): the alert sound has a visual form.
// With "Flash the screen edge on an alert sound" on (accessibility.visualAlert, off by default), every alert bell also lights
// the edge of the active display in Highland Mist, never more than three times a second (shell/services/VisualAlert.qml,
// shell/osd/EdgeFlashWindow.qml; docs/specs/osd.md § Visual alert). Live in the shell.
SettingsPage {
    id: root

    required property var store

    title: qsTr("Alerts")

    SettingsGroup {
        SettingsRow {
            title: qsTr("Flash the screen edge on an alert sound")
            subtitle: qsTr("The edge of the active display lights up briefly with each alert sound, even when the alert volume is off.")
            Toggle {
                accessibleName: qsTr("Flash the screen edge on an alert sound")
                checked: root.store.value("accessibility.visualAlert") === true
                onToggled: c => root.store.set("accessibility.visualAlert", c)
            }
        }
    }
}
