pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import qs.platform
import qs.services
import "StatusLogic.js" as StatusLogic

// One of an application's own menus (T1/T2), opened from its title in the menu bar (popup kind "appbridge",
// payload {dbusId, window, title}). Items come from grassfield-menu-bridge through MenuBridge; choosing one runs the
// application's own action (DBusMenu Event "clicked"). Toggles and radio items show a check mark when on, disabled
// items are dimmed, shortcuts are the application's.
// The overflow menu is the same popup (payload {dbusId: -1, overflow: true, window, menus}): the titles the bar had no
// room for (UI audit 2026-12-09 § 10.2), each a row whose submenu is that title's menu.
PopupMenu {
    id: root

    readonly property int dbusId: Popups.data.dbusId !== undefined ? Popups.data.dbusId : -1
    readonly property string window: Popups.data.window !== undefined ? Popups.data.window : ""
    readonly property string title: Popups.data.title !== undefined ? Popups.data.title : ""
    readonly property bool overflow: Popups.data.overflow === true
    // The hidden titles the overflow menu holds: [{dbusId, title, enabled}].
    readonly property var overflowMenus: root.overflow && Array.isArray(Popups.data.menus) ? Popups.data.menus : []
    // Submenus announced with about-to-show while this menu is open (once each).
    property var shown: ({})
    // Items of the open submenu when it opened, to notice a new revision that changed them.
    property string openSubmenuJson: ""

    accessibleName: root.overflow ? qsTr("More menus") : qsTr("%1 menu").arg(root.title)
    currentIndex: -1
    model: MenuBridge.window !== root.window ? [] : root.overflow ? root.withOwn(MenuBridge.overflowModel(root.overflowMenus, MenuBridge.revision, root.keys)) : root.dbusId === root.windowMenuId ? root.joined(MenuBridge.popupModel(root.dbusId, MenuBridge.revision, root.keys)) : MenuBridge.popupModel(root.dbusId, MenuBridge.revision, root.keys)

    // Back and Forward by the keys the session has for them on this keyboard, asked when a menu holds one of them: the application's own,
    // Ctrl+[ or Alt+Left, do nothing on many keyboards or mean another thing here (docs/specs/shortcuts.md KS12).
    readonly property SessionKeys session: asked.item as SessionKeys
    readonly property var keys: {
        if (!root.session || (root.session.answered && root.session.list.length === 0))
            return null;
        const key = action => Bindings.keysOf(root.session.list, action, t => t, k => k)[0] ?? "";
        return {Back: key("Back"), Forward: key("Forward")};
    }

    Loader {
        id: asked
        active: MenuBridge.needsSessionKeys(MenuBridge.revision)
        sourceComponent: SessionKeys {}
    }

    // The application's own Window menu (its title's id, -1 for none): Grassfield's window commands stand at its end, after a line (the
    // bar had two menus of one name, L-12). They run as from Grassfield's own Window menu (AppMenus).
    readonly property int windowMenuId: Popups.data.windowMenuId !== undefined ? Popups.data.windowMenuId : -1
    readonly property string appId: Popups.data.appId ? Popups.data.appId : ""
    readonly property var ctx: root.windowMenuId >= 0 ? AppMenus.context(root.appId) : null

    function joined(rows: var): var {
        return StatusLogic.joinedWindowMenu(rows, AppMenus.model.windowMenu(root.ctx));
    }

    // In the overflow menu that menu is one title's submenu.
    function withOwn(rows: var): var {
        return root.windowMenuId < 0 ? rows : rows.map(r => r.dbusId === root.windowMenuId ? Object.assign({}, r, {enabled: true, submenu: root.joined(r.submenu || [])}) : r);
    }

    function submenuJson(index: int): string {
        const item = index >= 0 ? root.model[index] : null;
        // By what is shown: a row of Grassfield's holds its window, which has no text form.
        return item && item.submenu ? JSON.stringify(item.submenu, (key, value) => key === "ref" ? undefined : value) : "";
    }

    // Another title of the same app was chosen: the same popup now shows another menu.
    onDbusIdChanged: {
        root.shown = {};
        root.openIndex = -1;
        root.currentIndex = -1;
        root.markOverflowShown();
    }

    // The bar told the application about every hidden title when it opened the overflow menu (MenuBar.openOverflow).
    function markOverflowShown(): void {
        for (let i = 0; i < root.overflowMenus.length; i++)
            root.shown[root.overflowMenus[i].dbusId] = true;
    }

    // In the overflow menu a title's own submenus open one level down: tell the application about them too (AboutToShow).
    Connections {
        target: root.overflow ? root.submenuItem : null
        ignoreUnknownSignals: true

        function onOpenIndexChanged(): void {
            const sub = root.submenuItem as PopupMenu;
            const item = sub && sub.openIndex >= 0 ? sub.model[sub.openIndex] : null;
            if (!item || item.dbusId === undefined || root.shown[item.dbusId])
                return;
            root.shown[item.dbusId] = true;
            MenuBridge.aboutToShow(item.dbusId);
        }
    }

    onCloseRequested: Popups.close()
    onMenuStepRequested: direction => Popups.stepMenu(direction)
    // The menu closes first, then the action goes (MenuBridge.activate: once the window has the keyboard back when this
    // popup held it; a press, drag and release on the bar leaves the keyboard with the window, Popups.pointerHeld).
    onActivated: item => {
        if (item.dbusId === undefined) {
            AppMenus.run(item, root.appId, root.ctx);
            return;
        }
        const dbusId = item.dbusId;
        const keyboardHeld = !Popups.pointerHeld;
        Popups.close();
        MenuBridge.activate(dbusId, keyboardHeld);
    }

    // A first-level submenu opens: tell the application, which may fill or update it (AboutToShow).
    onOpenIndexChanged: {
        root.openSubmenuJson = submenuJson(root.openIndex);
        const item = root.openIndex >= 0 ? root.model[root.openIndex] : null;
        if (!item || item.dbusId === undefined || root.shown[item.dbusId])
            return;
        root.shown[item.dbusId] = true;
        MenuBridge.aboutToShow(item.dbusId);
    }

    // A new revision changed the open submenu's items: reopen it so it shows them.
    onModelChanged: {
        const index = root.openIndex;
        if (index < 0 || submenuJson(index) === root.openSubmenuJson)
            return;
        root.openIndex = -1;
        Qt.callLater(() => {
            root.openIndex = index;
        });
    }

    Component.onCompleted: {
        MenuBridge.popup = root;
        root.markOverflowShown();
    }
    Component.onDestruction: {
        if (MenuBridge.popup === root)
            MenuBridge.popup = null;
    }
}
