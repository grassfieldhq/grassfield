import QtQuick
import Grassfield.Ui

// Accessibility (docs/audits/settings-parity-2026-10-26.md § Accessibility): a header card, then the sub-panes by section as
// rows: Vision (Screen Reader, Zoom, Display, Motion), Hearing (Alerts: the visual alert, cahier des charges section 13, Q-27),
// Physical and Motor (Keyboard). A row opens its sub-pane (open, Main.qml); the toolbar's back button returns here. Then what Grassfield
// does not have, said to the person who looks for it (audit 2, A8-22: the search leads here for these words) and never a switch that
// does nothing.
SettingsPage {
    id: root

    // Opens a sub-pane by its section id (Main.qml).
    signal open(string id)

    title: qsTr("Accessibility")
    // What the pane holds, under its heading (the one pane header form; UI audit of 2026-12-09, 5.10).
    headingDetail: qsTr("Adapt this computer to the way you see, hear and move: a screen reader, zoom, text size, motion, alerts and the keyboard.")


    SettingsGroup {
        caption: qsTr("Vision")

        SettingsRow {
            navigation: true
            title: qsTr("Screen Reader")
            symbol: "volume-3"
            onClicked: root.open("accessibility-screen-reader")
        }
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
            symbol: "keyboard"
            onClicked: root.open("accessibility-keyboard")
        }
    }

    SettingsGroup {
        caption: qsTr("Not Available Yet")

        SettingsRow {
            title: qsTr("On-screen keyboard")
            subtitle: qsTr("Typing with the pointer or by touch alone is not possible yet.")
        }
        SettingsRow {
            title: qsTr("Live captions")
            subtitle: qsTr("Grassfield does not write down what is said. A video’s own captions work in its app.")
        }
        SettingsRow {
            title: qsTr("Colour filters")
            subtitle: qsTr("There is no filter for colour blindness yet. Nothing in Grassfield is told by colour alone.")
        }
    }
}
