pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Senders.js" as Senders

// Settings > Notifications (docs/audits/settings-parity-2026-10-26.md § Notifications): the header
// card, the Notifications panel (what it is, then how previews show and how long the panel keeps notifications), and the
// apps that have sent notifications, each opening its own sub-pane (appRequested; Main shows NotificationAppPage). Calm (Q-42)
// has its own pane.
SettingsPage {
    id: root

    required property var store
    // Settings Backend: reads notification-apps.json (the apps that have sent a notification, written by the shell).
    required property var backend

    signal appRequested(string name)

    title: qsTr("Notifications")
    // What the pane holds, under its heading (the one pane header form; UI audit of 2026-12-09, 5.10).
    headingDetail: qsTr("Choose how notifications appear, how long they are kept, and how each app’s notifications show.")

    // The senders the shell has seen (names only), refreshed when the shell rewrites the file.
    property var seenApps: []
    readonly property string appsFile: root.backend.configFile.replace(/[^/]*$/, "notification-apps.json")
    readonly property var overrides: root.store.value("notifications.appPreviews")
    // Seen apps and apps with an own setting, once each, by name.
    readonly property var apps: NotificationPrefs.appsToList(root.seenApps, root.overrides)
    readonly property var styles: root.store.value("notifications.appStyles")

    function loadApps(): void {
        const f = root.backend.readText(root.appsFile);
        root.seenApps = f.exists && f.ok ? Senders.names(f.text) : [];
    }

    // The apps' pictures by the names they go by (Senders.pictures), read off the GUI thread.
    property var pictures: ({})

    function iconFor(name: string): string {
        return Senders.iconFor(name, root.pictures);
    }

    function styleText(id: string): string {
        return id === "alerts" ? qsTr("Alerts") : id === "none" ? qsTr("None") : qsTr("Banners");
    }

    function previewText(id: string): string {
        return id === "always" ? qsTr("Always") : id === "unlocked" ? qsTr("When Unlocked") : qsTr("Never");
    }

    // What an app's notifications do, under its name: its alert style, and its previews
    // when it has its own setting.
    function summary(name: string): string {
        const style = root.styleText(NotificationPrefs.styleFor(root.styles, name));
        const previews = NotificationPrefs.valueFor(root.overrides, name);
        return previews === "default" ? style : qsTr("%1, previews: %2").arg(style).arg(root.previewText(previews));
    }

    Component.onCompleted: {
        root.backend.watch(root.appsFile);
        root.loadApps();
        if (typeof root.backend.readDesktopEntries === "function")
            root.backend.readDesktopEntries(root.backend.applicationDirs, "notifications.apps");
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        function onDesktopEntriesRead(tag: string, entries: var): void {
            if (tag === "notifications.apps")
                root.pictures = Senders.pictures(entries);
        }

        function onFileChanged(p: string): void {
            if (p === root.appsFile)
                root.loadApps();
        }
    }


    SettingsGroup {
        caption: qsTr("The Feed")
        captionDetail: qsTr("The Feed shows your notifications on the right of the screen. Click the clock in the menu bar to show or hide it.")

        SettingsRow {
            title: qsTr("Show previews")
            ComboBox {
                inline: true
                accessibleName: qsTr("Show previews")
                model: [{id: "always", text: qsTr("Always")}, {id: "unlocked", text: qsTr("When Unlocked")}, {id: "never", text: qsTr("Never")}]
                value: root.store.value("notifications.previews")
                onPicked: id => root.store.set("notifications.previews", id)
            }
        }

        // Grassfield's own: how long the panel keeps notifications after a restart (the text of an app whose previews are
        // Never is not kept).
        SettingsRow {
            title: qsTr("Keep history")
            ComboBox {
                inline: true
                accessibleName: qsTr("Keep history")
                model: [{id: "week", text: qsTr("1 Week")}, {id: "day", text: qsTr("1 Day")}, {id: "never", text: qsTr("Never")}]
                value: root.store.value("notifications.history")
                onPicked: id => root.store.set("notifications.history", id)
            }
        }
    }

    SettingsGroup {
        caption: qsTr("App Notifications")
        footnote: root.apps.length === 0 ? qsTr("Apps appear here after they send a notification.") : ""

        Repeater {
            model: root.apps

            delegate: SettingsRow {
                navigation: true
                required property string modelData

                title: Senders.shownName(modelData)
                subtitle: root.summary(modelData)
                useAppIcon: true
                appIcon: root.iconFor(modelData)
                onClicked: root.appRequested(modelData)
            }
        }
    }
}
