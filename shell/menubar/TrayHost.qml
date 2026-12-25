pragma Singleton
import QtQuick
import Quickshell
import qs.lib
import Quickshell.Services.SystemTray
import qs.platform
import qs.services
import "../platform/MenuBridge.js" as Bridge
import "StatusLogic.js" as Logic

// StatusNotifierItem host (third-party status items). grassfield-menu-bridge owns the watcher (Quickshell's own when it does not
// run), Quickshell's SystemTray is the host; the bar draws `items`, one slot per live, active item with an icon. Items are identified by their object
// (one per service and path), never by id: Chromium and Electron apps register several items with the same id.
//
// A dev session on the owner's session bus never touches SystemTray (the host would try to own the owner's
// org.kde.StatusNotifierWatcher); the nested session runs on its own bus (GRASSFIELD_PRIVATE_BUS=1), as the
// notification server does.
Singleton {
    id: root

    readonly property bool enabled: Mode.ownBus
    readonly property var items: root.enabled ? SystemTray.items.values.filter(Logic.trayShown) : []

    // What an item shows: {source ("" when there is nothing to show), symbolic, pending (its picture is on the way)}. A named icon goes through
    // ThemeIcons; for pixels the app sent, the checked picture the bridge made of them (MenuBridge.trayItems), or the icon it names
    // beside an overlay. Quickshell's own picture of them is never loaded (docs/specs/security-images.md, A10-10).
    function iconOf(item: var): var {
        let icon = item ? String(item.icon || "") : "";
        if (icon.startsWith("image://qspixmap/")) {
            const entry = Bridge.trayEntry(MenuBridge.trayItems, root.enabled ? SystemTray.items.values : [], item);
            if (entry && entry.picture !== "")
                return {source: "file://" + entry.picture, symbolic: false, pending: false};
            if (!entry && MenuBridge.connected)
                return {source: "", symbolic: false, pending: true};
            icon = entry && entry.name !== "" ? "image://icon/" + entry.name + (entry.path !== "" ? "?path=" + entry.path : "") : "";
        }
        const source = icon !== "" ? ThemeIcons.trayIcon(icon) : "";
        return {source: source, symbolic: source !== "" && Logic.symbolicIcon(icon), pending: false};
    }

    function alive(item: var): bool {
        return root.items.indexOf(item) >= 0;
    }
}
