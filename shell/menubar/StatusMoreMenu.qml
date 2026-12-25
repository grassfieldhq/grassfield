pragma ComponentBehavior: Bound
import QtQuick
import QtQml
import Grassfield.Ui
import qs.services
import "StatusLogic.js" as Logic

// The status overflow's menu (popup kind "statusmore", payload {items}; docs/specs/menubar.md 7a): one row per status item the bar
// has no room for, in the bar's order: {text, iconName?, detail?, run} for one of the shell's own, {text, tray} for an
// application's. An application's item does what its icon does: its menu is the row's submenu (with "Open" first where a click on
// the icon opens the application), and an item without a menu is activated.
PopupMenu {
    id: root

    readonly property var items: Popups.data.items !== undefined ? Popups.data.items : []
    // Bumped when a tray item's menu node comes or goes: `model` reads the nodes, which are not properties.
    property int nodesRevision: 0

    accessibleName: qsTr("More status items")
    currentIndex: -1
    model: {
        void root.nodesRevision;
        return root.items.map((it, i) => {
            if (it.tray === undefined)
                return {text: it.text, iconName: it.iconName, detail: it.detail, run: it.run};
            const row = {text: it.text, imageSource: root.pictureOf(it.tray), enabled: TrayHost.alive(it.tray)};
            const node = nodes.objectAt(i) as TrayMenuNode;
            if (!row.enabled || !it.tray.hasMenu || !node)
                return Object.assign(row, {tray: it.tray});
            const own = Logic.clickAction(it.tray, "left") === "activate" ? [{text: qsTr("Open"), tray: it.tray}, {separator: true}] : [];
            return Object.assign(row, {submenu: own.concat(node.rows)});
        });
    }

    function pictureOf(tray: var): string {
        const own = ThemeIcons.trayIcon(tray ? tray.icon : "");
        return own !== "" ? own : ThemeIcons.source("application-x-executable");
    }

    onCloseRequested: Popups.close()
    onMenuStepRequested: direction => Popups.stepMenu(direction)
    onActivated: item => {
        Popups.close();
        if (item.run)
            item.run();
        else if (item.entry)
            item.entry.triggered();
        else if (item.tray && TrayHost.alive(item.tray))
            item.tray.activate();
    }

    // The menu each application exports (none for the shell's own items).
    Instantiator {
        id: nodes
        model: root.items
        onObjectAdded: root.nodesRevision++
        onObjectRemoved: root.nodesRevision++

        delegate: TrayMenuNode {
            required property var modelData
            handle: modelData.tray !== undefined && modelData.tray !== null && modelData.tray.hasMenu ? modelData.tray.menu : null
            onRowsChanged: root.nodesRevision++
        }
    }
}
