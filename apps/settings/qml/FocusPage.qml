pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Calm.js" as Calm

// Settings > Calm (cahier des charges section 13, Q-42: Calm and the former Quiet are one mode, « Calme », with its schedule and
// its exceptions; Q-28 and Q-38 apply to it; docs/specs/settings.md): the mode's switch (calm.on), its schedule (calm.scheduled,
// calm.from, calm.until, calm.days; the shell turns it on and off, shell/notifications/CalmMode.js) and its allowed apps
// (calm.allowedApps: the senders seen, as Notifications lists them, each with its switch). The section id is "calm" ("focus" and
// "dnd", the former ids, open it: Main.paneOf).
SettingsPage {
    id: root

    required property var store
    // Settings Backend: reads notification-apps.json (the apps that have sent a notification, written by the shell).
    required property var backend

    title: qsTr("Calm")

    readonly property bool scheduled: root.store.value("calm.scheduled") === true
    readonly property var allowed: root.store.value("calm.allowedApps")
    // The senders the shell has seen and the apps already allowed, once each, by name.
    property var seenApps: []
    readonly property string appsFile: root.backend.configFile.replace(/[^/]*$/, "notification-apps.json")
    readonly property var apps: NotificationPrefs.appsToList(root.seenApps.concat(NotificationPrefs.normalizeNames(root.allowed)), [])

    function loadApps(): void {
        const f = root.backend.readText(root.appsFile);
        let names = [];
        if (f.exists && f.ok) {
            try {
                const parsed = JSON.parse(f.text);
                names = Array.isArray(parsed.apps) ? parsed.apps.filter(n => typeof n === "string") : [];
            } catch (e) {
                names = [];
            }
        }
        root.seenApps = names;
    }

    // An app's icon in the icon theme, guessed from its name (as Notifications does); a name that is not a plain icon name gets
    // the apps tile (the senders are untrusted).
    function iconFor(name: string): string {
        const id = String(name).trim().toLowerCase().replace(/\s+/g, "-");
        return /^[a-z0-9][a-z0-9._-]{0,127}$/.test(id) ? id : "";
    }

    // A time of the schedule in the region's short form ("10:00 PM", « 22:00 »).
    function timeText(minute: int): string {
        return new Date(2000, 0, 1, Math.floor(minute / 60), minute % 60).toLocaleTimeString(Qt.locale(), Locale.ShortFormat);
    }

    Component.onCompleted: {
        root.backend.watch(root.appsFile);
        root.loadApps();
    }

    Connections {
        target: root.backend

        function onFileChanged(p: string): void {
            if (p === root.appsFile)
                root.loadApps();
        }
    }

    SettingsGroup {
        footnote: qsTr("Calm holds back banners and alert sounds, except critical ones and those of the apps you allow. Notifications still collect in the Feed. Calm is also in Quick Settings and, while it is on, in the menu bar.")

        LargeRow {
            text: qsTr("Calm")
            glyph: "moon"
            tileColor: "purple"
            chevron: false

            Toggle {
                accessibleName: qsTr("Calm")
                checked: root.store.value("calm.on") === true
                onToggled: c => root.store.set("calm.on", c)
            }
        }
    }

    SettingsGroup {
        caption: qsTr("Schedule")
        footnote: qsTr("Turned off during its hours, Calm stays off until they start again.")

        SettingsRow {
            title: qsTr("Turn on automatically")

            Toggle {
                accessibleName: qsTr("Turn on automatically")
                checked: root.scheduled
                onToggled: c => root.store.set("calm.scheduled", c)
            }
        }

        SettingsRow {
            title: qsTr("From")

            ComboBox {
                anchors.verticalCenter: parent.verticalCenter
                inline: true
                enabled: root.scheduled
                accessibleName: qsTr("Calm starts at")
                model: Calm.timeChoices(root.store.value("calm.from"), m => root.timeText(m))
                value: String(root.store.value("calm.from"))
                onPicked: id => {
                    if (Calm.minuteOf(id) >= 0)
                        root.store.set("calm.from", Calm.minuteOf(id));
                }
            }
        }

        SettingsRow {
            title: qsTr("To")

            ComboBox {
                anchors.verticalCenter: parent.verticalCenter
                inline: true
                enabled: root.scheduled
                accessibleName: qsTr("Calm ends at")
                model: Calm.timeChoices(root.store.value("calm.until"), m => root.timeText(m))
                value: String(root.store.value("calm.until"))
                onPicked: id => {
                    if (Calm.minuteOf(id) >= 0)
                        root.store.set("calm.until", Calm.minuteOf(id));
                }
            }
        }

        SettingsRow {
            title: qsTr("Days")

            ComboBox {
                anchors.verticalCenter: parent.verticalCenter
                inline: true
                enabled: root.scheduled
                accessibleName: qsTr("Calm days")
                model: [{id: "everyDay", text: qsTr("Every Day")}, {id: "weekdays", text: qsTr("Weekdays")}, {id: "weekends", text: qsTr("Weekends")}]
                value: root.store.value("calm.days")
                onPicked: id => root.store.set("calm.days", id)
            }
        }
    }

    SettingsGroup {
        caption: qsTr("Allowed During Calm")
        footnote: root.apps.length === 0 ? qsTr("Apps appear here after they send a notification.") : qsTr("The apps turned on here still show their banners and play the notification sound while Calm is on.")

        Repeater {
            model: root.apps

            delegate: LargeRow {
                id: appRow

                required property string modelData

                text: appRow.modelData
                useAppIcon: true
                appIcon: root.iconFor(appRow.modelData)
                pictureX: Tokens.settingsAppRowIconX
                titleX: Tokens.settingsAppRowTitleX
                chevron: false

                Toggle {
                    accessibleName: qsTr("Allow %1 during Calm").arg(appRow.modelData)
                    checked: NotificationPrefs.allowedIn(root.allowed, appRow.modelData)
                    onToggled: c => root.store.set("calm.allowedApps", NotificationPrefs.withAllowed(root.allowed, appRow.modelData, c))
                }
            }
        }
    }
}
