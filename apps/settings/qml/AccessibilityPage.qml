import QtQuick
import Grassfield.Ui

// Accessibility (docs/audits/settings-parity-2026-10-26.md § Accessibility): a header card, then the sub-panes by section as
// rows: Vision (Zoom, Display, Motion), Hearing (Alerts: the visual alert, cahier des charges section 13, Q-27), Physical and
// Motor (Keyboard). A row opens its sub-pane (open, Main.qml); the toolbar's back button returns here. Not built: a screen
// reader of its own, spoken text, voice and switch control, and the Speech and General sections.
SettingsPage {
    id: root

    // Opens a sub-pane by its section id (Main.qml).
    signal open(string id)

    title: qsTr("Accessibility")
    // What the pane holds, under its heading (the one pane header form; UI audit of 2026-12-09, 5.10).
    headingDetail: qsTr("Adapt this computer to the way you see, hear and move: zoom, the display, motion, alerts and the keyboard.")


    SettingsGroup {
        caption: qsTr("Vision")

        SettingsRow {
            navigation: true
            title: qsTr("Zoom")
            symbol: "zoom-in"
            onClicked: root.open("accessibility-zoom")
        }
        SettingsRow {
            navigation: true
            title: qsTr("Display")
            symbol: "eye"
            onClicked: root.open("accessibility-display")
        }
        SettingsRow {
            navigation: true
            title: qsTr("Motion")
            symbol: "motion"
            onClicked: root.open("accessibility-motion")
        }
    }

    SettingsGroup {
        caption: qsTr("Hearing")

        SettingsRow {
            navigation: true
            title: qsTr("Alerts")
            symbol: "flag"
            onClicked: root.open("accessibility-alerts")
        }
    }

    SettingsGroup {
        caption: qsTr("Physical and Motor")

        SettingsRow {
            navigation: true
            title: qsTr("Keyboard")
            symbol: "key"
            onClicked: root.open("accessibility-keyboard")
        }
    }
}
