import qs.platform
import qs.services
import QtQuick
import Grassfield.Ui

// Grassfield menu (the Grassfield mark): About Grassfield, Settings, Help, Keyboard Shortcuts, Recents (RecentItems), Stop an App, Sleep/Hibernate/Restart/Shut Down,
// Lock Screen, Change User (with several accounts), Log Out; the lexicon's words (cahier R-4.8.5, docs/design-system.md section 13).
// About Grassfield and Settings… launch grassfield-settings (`--about` for the first; GRASSFIELD_SETTINGS_CMD overrides the
// command in dev). Lock Screen engages the session lock.
PopupMenu {
    id: root

    accessibleName: qsTr("Grassfield menu")
    Component.onCompleted: Power.readHibernate()
    currentIndex: -1

    model: [
        {id: "about", text: qsTr("About Grassfield")},
        {separator: true},
        // Software Update's releases after the label (ADR-0033 U19).
        {id: "settings", text: qsTr("Settings…"), detail: SoftwareUpdate.menuDetail},
        {id: "help", text: qsTr("Help")},
        {id: "shortcuts", text: qsTr("Keyboard Shortcuts"), shortcut: SessionConfig.menuShortcut("Keyboard shortcuts", "SUPER + slash", qsTr("Super+/"))},
        {separator: true},
        // Settings > Menu Bar > Recent items "None" hides the submenu.
        ...(Settings.menubarRecentItems > 0 ? [{id: "recentMenu", text: qsTr("Recents"), submenu: RecentItems.menu()}, {separator: true}] : []),
        {id: "forcequit", text: qsTr("Stop an App…"), shortcut: SessionConfig.menuShortcut("Force Quit Applications", "SUPER + ALT + ESCAPE", qsTr("Super+Alt+Esc"))},
        {separator: true},
        {id: "sleep", text: qsTr("Sleep")},
        // Only where the computer can and it is set up (Settings > Battery).
        ...(Power.canHibernate ? [{id: "hibernate", text: qsTr("Hibernate")}] : []),
        {id: "restart", text: qsTr("Restart…")},
        {id: "shutdown", text: qsTr("Shut Down…")},
        {separator: true},
        {id: "lock", text: qsTranslate("SystemMenu", "Lock Screen"), shortcut: SessionConfig.menuShortcut("Lock screen", "SUPER + CTRL + Q", qsTr("Super+Ctrl+Q"))},
        // Only where the lock offers it too: two accounts or more, and Grassfield's login screen (ADR-0096).
        ...(SessionState.changeUserOffered ? [{id: "changeuser", text: qsTr("Change User…")}] : []),
        {id: "logout", text: qsTr("Log Out…")}
    ]

    onCloseRequested: Popups.close()
    onMenuStepRequested: direction => Popups.stepMenu(direction)

    onActivated: (item, byPointer) => {
        switch (item.id) {
        case "recentApp":
            Apps.open(Apps.lookup(item.appId), "grassfield-overlay");
            Popups.close();
            break;
        case "recentDocument":
            Apps.openDetached(["xdg-open", item.path]);
            Popups.close();
            break;
        case "recentClear":
            RecentItems.clear();
            Popups.close();
            break;
        case "about":
            // Settings' About This Computer window (ADR-0040 ID-19).
            SettingsApp.openAbout();
            Popups.close();
            break;
        case "settings":
            SettingsApp.open("grassfield-overlay");
            Popups.close();
            break;
        case "help":
            Popups.withPointer(byPointer, () => Popups.openCentered("help", {}));
            break;
        case "shortcuts":
            Popups.withPointer(byPointer, () => Popups.openCentered("shortcuts", {}));
            break;
        case "forcequit":
            // Its list's ring shows on open after Return only, not after a click (Popups.openedByPointer).
            Popups.withPointer(byPointer, () => Popups.openCentered("forcequit", {}));
            break;
        case "sleep":
            Popups.close();
            Power.sleepNow();
            break;
        case "hibernate":
            Popups.close();
            Power.hibernateNow();
            break;
        // Restart, Shut Down and Log Out: no message, the dialog shows its countdown (ADR-0040 ID-21).
        case "restart":
            Popups.confirm(qsTranslate("SystemMenu", "Are you sure you want to restart your computer now?"), "", qsTranslate("SystemMenu", "Restart"), "restart", {}, true);
            break;
        case "shutdown":
            Popups.confirm(qsTranslate("SystemMenu", "Are you sure you want to shut down your computer now?"), "", qsTranslate("SystemMenu", "Shut Down"), "shutdown", {}, true);
            break;
        case "lock":
            Popups.close();
            SessionState.requestLock("menu");
            break;
        case "changeuser":
            // This session is locked first; the login screen comes on another console.
            Popups.close();
            SessionState.requestLock("change-user");
            break;
        case "logout":
            Popups.confirm(qsTranslate("SystemMenu", "Are you sure you want to quit all apps and log out?"), "", qsTranslate("SystemMenu", "Log Out"), "logout", {}, true);
            break;
        default:
            Popups.close();
        }
    }
}
