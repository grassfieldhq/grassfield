import QtQuick

// General: a hub. Its heading and what it holds, then rows that open the sub-panes; the toolbar's back button returns here.
// Sharing holds Remote Login only (ADR-0045 OC-7). Not built (docs/specs/settings.md, the parity inventory): the
// Apple-only rows.
SettingsPage {
    id: root

    // Opens a sub-pane by its section id (Main.qml).
    signal open(string id)

    // Available updates (Software Update's red count, U19).
    property int updateCount: 0

    title: qsTr("General")
    // What the pane holds, under its heading (the one pane header form; UI audit of 2026-12-09, 5.10).
    headingDetail: qsTr("Manage your overall setup and preferences for this computer, such as storage, language, the date and time, and more.")


    SettingsGroup {
        SettingsRow {
            navigation: true
            title: qsTr("About")
            symbol: "info"
            onClicked: root.open("about")
        }
        SettingsRow {
            navigation: true
            title: qsTr("Updates")
            symbol: "arrow-down-circle"
            badge: root.updateCount
            onClicked: root.open("software-update")
        }
        SettingsRow {
            navigation: true
            title: qsTr("Storage")
            symbol: "drive"
            onClicked: root.open("storage")
        }
    }

    // Date & Time, Language & Region, Login Items, Default Apps and Sharing together: the computer's settings for its person.
    SettingsGroup {
        SettingsRow {
            navigation: true
            title: qsTr("Date & Time")
            symbol: "clock"
            onClicked: root.open("datetime")
        }
        SettingsRow {
            navigation: true
            title: qsTr("Language & Region")
            symbol: "globe"
            onClicked: root.open("language")
        }
        SettingsRow {
            navigation: true
            title: qsTr("Login Items")
            symbol: "list"
            onClicked: root.open("login")
        }
        // The apps for links, mail, the terminal and each kind of document (split from Desktop & Dock, UI audit 2026-12-09, 5.10).
        SettingsRow {
            navigation: true
            title: qsTr("Default Apps")
            symbol: "apps"
            onClicked: root.open("default-apps")
        }
        // ADR-0045 OC-7: Sharing holds Remote Login only (superseding the owner decision of 2026-10-26 for exactly that).
        SettingsRow {
            navigation: true
            title: qsTr("Sharing")
            symbol: "transfer"
            onClicked: root.open("sharing")
        }
    }
}
