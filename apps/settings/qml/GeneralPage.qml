import QtQuick
import Grassfield.Ui

// General: a hub. Its heading and what it holds, then rows that open the sub-panes; the toolbar's back button returns here.
// Sharing holds Remote Login only (ADR-0045 OC-7). Not built (docs/specs/settings.md, the parity inventory): the
// Apple-only rows.
SettingsPage {
    id: root

    // Opens a sub-pane by its section id (Main.qml).
    signal open(string id)

    // The machine (Main.qml's Backend and SystemService): null in a page made without them, which then has no choice of session.
    property var backend: null
    property SystemService system: null

    // Available updates (Software Update's red count, U19).
    property int updateCount: 0

    title: qsTr("General")
    // What the pane holds, under its heading (the one pane header form; UI audit of 2026-12-09, 5.10).
    headingDetail: qsTr("Manage your overall setup and preferences for this computer, such as storage, language, the date and time, and more.")

    // The session the next login opens ("grassfield" or "omarchy"; "" until read, and without grassfield-login: no row then).
    property string nextSession: ""
    readonly property string sessionTool: "/usr/lib/grassfield/grassfield-login"

    function readNextSession(): void {
        if (root.system !== null && root.backend !== null && typeof root.backend.programExists === "function" && root.backend.programExists(root.sessionTool))
            root.system.query([root.sessionTool, "get"], "session.next");
    }

    Component.onCompleted: root.readNextSession()

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        function onFinished(tag: string, ok: bool, output: string): void {
            const said = output.trim();
            if (tag === "session.next")
                root.nextSession = ok && (said === "grassfield" || said === "omarchy") ? said : "";
            else if (tag === "session.set")
                root.readNextSession();
        }
    }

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
        SettingsRow {
            navigation: true
            title: qsTr("Fonts")
            symbol: "document"
            onClicked: root.open("fonts")
        }
        // ADR-0045 OC-7: Sharing holds Remote Login only (superseding the owner decision of 2026-10-26 for exactly that).
        SettingsRow {
            navigation: true
            title: qsTr("Sharing")
            symbol: "transfer"
            onClicked: root.open("sharing")
        }
    }

    // The way to Omarchy, and back before logging out (usage audit of 24 December, A1-10). In Omarchy, "Grassfield at the Next Login"
    // in its launcher does the reverse.
    SettingsGroup {
        objectName: "nextLogin"
        visible: root.nextSession !== ""
        footnote: root.nextSession === "omarchy" ? qsTr("To come back, choose “Grassfield at the Next Login” among Omarchy’s apps, then log out.") : ""

        SettingsRow {
            title: qsTr("At the Next Login")
            subtitle: root.nextSession === "omarchy" ? qsTr("Omarchy opens once you log out and back in. Grassfield stays installed.") : qsTr("The session that opens when you log in.")
            symbol: "desktop"

            ComboBox {
                inline: true
                accessibleName: qsTr("At the Next Login")
                enabled: !root.system || !root.system.busy("session.set")
                model: [{id: "grassfield", text: "Grassfield"}, {id: "omarchy", text: "Omarchy"}]  // i18n-ignore: two product names
                value: root.nextSession
                onPicked: id => root.system.act("session", [root.sessionTool, "set", id], "session.set")
            }
        }
    }

    ErrorNote {
        system: root.system
        tag: "session.set"
    }
}
