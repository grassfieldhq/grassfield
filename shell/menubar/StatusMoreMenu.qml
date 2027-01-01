pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import QtQml
import Grassfield.Ui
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
            return Object.assign(row, {submenu: root.lead(it.tray).concat(node.rows)});
        });
    }

    // The rows before an application's own in its submenu: "Open" and a separator where a click on the icon opens the application.
    function lead(tray: var): var {
        return Logic.clickAction(tray, "left") === "activate" ? [{text: qsTranslate("StatusMoreMenu", "Open"), tray: tray}, {separator: true}] : [];
    }

    function pictureOf(tray: var): string {
        const own = TrayHost.iconOf(tray).source;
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
            required property int index
            readonly property bool own: modelData.tray !== undefined && modelData.tray !== null
            handle: own && modelData.tray.hasMenu ? modelData.tray.menu : null
            // Its rows are this row's submenu, after the rows of `lead`: its own submenus are read as that submenu opens them.
            menu: own && root.openIndex === index ? root.submenuItem as PopupMenu : null
            offset: own ? root.lead(modelData.tray).length : 0
            onRowsChanged: root.nodesRevision++
        }
    }
}
