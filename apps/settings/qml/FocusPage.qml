pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Calm.js" as Calm
import "Senders.js" as Senders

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
    readonly property var apps: NotificationPrefs.appsToList(root.seenApps.concat(NotificationPrefs.normalizeNames(root.allowed)).filter(n => Senders.isApp(n)), [])

    function loadApps(): void {
        const f = root.backend.readText(root.appsFile);
        root.seenApps = f.exists && f.ok ? Senders.names(f.text) : [];
    }

    // The apps' pictures by the names they go by (Senders.pictures), read off the GUI thread.
    property var pictures: ({})

    function iconFor(name: string): string {
        return Senders.iconFor(name, root.pictures);
    }

    // A time of the schedule in the region's short form ("10:00 PM", « 22:00 »).
    function timeText(minute: int): string {
        return new Date(2000, 0, 1, Math.floor(minute / 60), minute % 60).toLocaleTimeString(Qt.locale(), Locale.ShortFormat);
    }

    Component.onCompleted: {
        root.backend.watch(root.appsFile);
        root.loadApps();
        if (typeof root.backend.readDesktopEntries === "function")
            root.backend.readDesktopEntries(root.backend.applicationDirs, "calm.apps");
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        function onDesktopEntriesRead(tag: string, entries: var): void {
            if (tag === "calm.apps")
                root.pictures = Senders.pictures(entries);
        }

        function onFileChanged(p: string): void {
            if (p === root.appsFile)
                root.loadApps();
        }
    }

    SettingsGroup {
        footnote: qsTr("Calm holds back banners and alert sounds, except critical ones and those of the apps you allow. Notifications still collect in the Feed. Calm is also in Quick Settings and, while it is on, in the menu bar.")

        SettingsRow {
            title: qsTr("Calm")
            symbol: "moon"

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
            model: Senders.rows(root.apps)

            delegate: SettingsRow {
                id: appRow

                // {title, names}: the senders the row stands for (Senders.rows).
                required property var modelData

                title: appRow.modelData.title
                useAppIcon: true
                appIcon: root.iconFor(appRow.modelData.names[0])

                Toggle {
                    accessibleName: qsTr("Allow %1 during Calm").arg(appRow.modelData.title)
                    checked: appRow.modelData.names.every(n => NotificationPrefs.allowedIn(root.allowed, n))
                    onToggled: c => root.store.set("calm.allowedApps", appRow.modelData.names.reduce((list, n) => NotificationPrefs.withAllowed(list, n, c), root.allowed))
                }
            }
        }
    }
}
