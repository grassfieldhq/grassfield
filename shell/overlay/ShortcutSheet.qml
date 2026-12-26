import QtQuick
import QtQuick.Window
import Grassfield.Ui
import qs.platform
import qs.platform.shortcuts
import qs.services

// The Shortcut Sheet (cahier des charges R-6.14.11, ADR-0079 section 6; docs/specs/menubar.md "Shortcut Sheet"): one key, Super+F1,
// shows every shortcut. On the left those of the app in front, read in its own menus through the menu bridge; on the right the
// session's (KeyTable: the same table as Settings, the person's own keys included) and, after them, the keys every app has here. An
// app that exports no menu shares none: the sheet says so, and the session's take both sides. It runs nothing and
// watches no key: the overlay gives it the keyboard as to any popup. Closed by Esc, a click outside, or its key again
// (MenuBar.qml, `menubar panel`); refused over the lock (Popups.open).
Dialog {
    id: root

    readonly property var appRows: MenuBridge.shortcutRows(MenuBridge.revision).map(r => ({group: r.group, text: r.text, keys: root.label(r.keys)}))
    readonly property string appName: MenuBridge.menus.length > 0 ? Apps.nameFor(MenuBridge.windowAppId) : Compositor.frontAppId !== "" ? Apps.nameFor(Compositor.frontAppId) : ""
    // Read when the sheet opens.
    readonly property var table: KeyTable.table()
    readonly property var accepted: Chords.resolve(root.table, KeyTable.chords)

    function label(keys: string): string {
        return MenuShortcut.label(keys, Appearance.shortcutStyle);
    }

    function rows(forwarded: bool, group: string): var {
        const tr = k => qsTranslate("Bindings", k);
        return root.table.filter(s => s.forwarded === forwarded).map(s => ({
                    group: group,
                    text: tr(Chords.uiName(s.description)),
                    keys: Chords.texts(s, root.accepted, tr).map(root.label).join(", ")
                }));
    }

    title: qsTr("Shortcut Sheet")
    message: root.appName !== "" && root.appRows.length === 0 ? qsTr("%1 does not share its shortcuts.").arg(root.appName) : ""
    sheet: true
    panelWidth: Math.min(Tokens.panelShortcutSheetWidth, root.Window.width - 2 * Tokens.panelPopupMargin)
    onRejected: Popups.close()

    // An application may fill a menu only once it is about to show (AboutToShow): each title's, as the bar does for the titles in its
    // overflow menu.
    Component.onCompleted: {
        for (const menu of MenuBridge.menus)
            MenuBridge.aboutToShow(menu.dbusId);
    }

    content: ShortcutColumns {
        id: view
        width: parent ? parent.width : 0
        focus: true
        pointer: Popups.openedByPointer
        columns: root.appRows.length > 0 ? [
            {title: root.appName, rows: root.appRows},
            {title: qsTr("Grassfield"), rows: root.rows(false, "").concat(root.rows(true, qsTr("In every app")))}
        ] : [
            {title: qsTr("Grassfield"), rows: root.rows(false, "")},
            {title: qsTr("In every app"), rows: root.rows(true, "")}
        ]
        // Whole rows of what the display leaves under the menu bar.
        listHeight: Math.max(Tokens.menuItemHeight, Math.min(Tokens.panelShortcutSheetListHeight, root.Window.height - Tokens.menubarHeight
            - Tokens.panelPopupMargin - 2 * root.pad - Tokens.panelSheetFooterHeight - view.headHeight
            - 2 * (Tokens.typographyBodyLineHeight + Tokens.spacingMd)))
    }

    buttons: Button {
        text: qsTr("Done")
        primary: true
        onClicked: Popups.close()
    }
}
