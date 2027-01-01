import QtQuick
import Grassfield.Ui

// Context menu of the desktop (docs/specs/desktop.md). `choose` carries the action id (an Open With item: "openWith:<entry id>",
// a Clean Up By item: "cleanUpBy:<key>").
// kind "icon", for the selection: Open, Open With ▸, Move to Trash, Get Info, Rename, Compress, Duplicate, Make Alias,
// Glance (our quick preview, Space), Copy.
// kind "volume", for a memory stick or an external drive: Open, Eject.
// kind "group", for a group of files of one kind: Open or Close, Group by Kind.
// kind "desktop", on the empty desktop: Undo of the last change made here (named), New Folder, Paste Item(s) when the clipboard holds files, a
// picture or a text, Get Info (of the desktop folder), Change Wallpaper…, Edit Widgets…, Clean Up, Clean Up By ▸ (and Keep This Order),
// Group by Kind, Icon Size ▸.
PopupMenu {
    id: root

    property string kind: "desktop"
    property int count: 1
    // The single selected name ("" for several), for the row "Compress "name"".
    property string singleName: ""
    // The wallpaper on this screen is the online daily picture: the menu offers its attribution.
    property bool aboutWallpaper: false
    // The icons are on the screen of this menu. Only there are New Folder and Paste (they show their result, and open a rename
    // field, on that screen), Clean Up and Clean Up By offered; another display, or hidden items, offers none of them.
    property bool itemsHere: true
    // Shortcut hints only when the matching desktop keyboard actions are enabled (IconsView.fileKeyActions).
    property bool showKeyHints: false
    // Files on the clipboard (text/uri-list), 0 when none: the desktop menu then offers Paste.
    property int pasteCount: 0
    // What else the clipboard holds that Paste makes a file of: "image", "text" or "".
    property string pasteContent: ""
    // Apps that open the selection, the default first: [{id, name}].
    property var openWithApps: []
    // The list of those apps is in. Until then, and when there is none, the row Open With stands greyed in its place: a row that came
    // later moved Move to Trash under the pointer (audit of 2026-12-25; R-7.7).
    property bool openWithReady: true
    // The size of the icons ("small", "medium", "large") and the order they keep by themselves ("none", or a key of Align By).
    property string iconSize: "medium"
    property string keptOrder: "none"
    // The files are grouped by kind (desktop.groupKinds); in a group's own menu: it is open.
    property bool groupKinds: false
    property bool groupOpen: false
    // The last change of the desktop that can be taken back (DesktopFiles.lastChange), null for none: the desktop's menu offers it by name.
    property var undoable: null
    signal choose(string action)

    function undoText(change: var): string {
        switch (change.kind === "made" ? change.what : change.kind) {
        case "rename":
            return qsTr("Undo Rename");
        case "trash":
            return qsTr("Undo Move to Trash");
        case "move":
            return qsTr("Undo Move");
        case "folder":
            return qsTr("Undo New Folder");
        case "copy":
            return qsTr("Undo Duplicate");
        case "link":
            return qsTr("Undo Make Link");
        case "archive":
            return qsTr("Undo Compress");
        }
        return qsTr("Undo Paste");
    }

    accessibleName: qsTr("Desktop menu")
    // No row highlighted until the pointer or a key selects one: opening the menu chooses nothing.
    currentIndex: -1

    function iconItems(): var {
        const several = count > 1;
        const items = [
            {
                id: "open",
                text: qsTranslate("IconMenu", "Open"),
                shortcut: showKeyHints ? "Ctrl+O" : ""
            }
        ];
        if (openWithApps.length === 0) {
            items.push({
                id: "openWithMenu",
                text: qsTr("Open With"),
                detail: openWithReady ? qsTr("No app") : "",
                enabled: false
            });
        } else {
            items.push({
                id: "openWithMenu",
                text: qsTr("Open With"),
                submenu: openWithApps.map((app, i) => ({
                            id: "openWith:" + app.id,
                            text: i === 0 ? qsTr("%1 (default)").arg(app.name) : app.name
                        }))
            });
        }
        items.push({
            separator: true
        }, {
            id: "trash",
            text: qsTr("Move to Trash"),
            shortcut: showKeyHints ? qsTr("Ctrl+Backspace") : "",
            destructive: true
        }, {
            separator: true
        }, {
            id: "getInfo",
            text: qsTr("Show Card"),
            shortcut: showKeyHints ? "Ctrl+I" : ""
        }, {
            id: "rename",
            text: qsTr("Rename"),
            shortcut: showKeyHints ? qsTr("Return") : "",
            enabled: !several
        }, {
            id: "compress",
            text: several ? qsTr("Compress %n Items", "", count) : qsTr("Compress “%1”"),
            // A long name is drawn shortened in its middle (menu.nameMaxWidth, MenuItem.name): the menu keeps its width.
            name: several ? "" : singleName
        }, {
            id: "duplicate",
            text: qsTr("Duplicate"),
            shortcut: showKeyHints ? "Ctrl+D" : ""
        }, {
            id: "alias",
            text: qsTr("Make Link")
        }, {
            id: "quickLook",
            text: several ? qsTr("Glance at %n Items", "", count) : qsTr("Glance at “%1”"),
            name: several ? "" : singleName,
            shortcut: showKeyHints ? qsTr("Space") : ""
        }, {
            separator: true
        }, {
            id: "copy",
            text: several ? qsTr("Copy %n Items", "", count) : qsTr("Copy"),
            shortcut: showKeyHints ? "Ctrl+C" : ""
        });
        return items;
    }

    function volumeItems(): var {
        return [
            {
                id: "open",
                text: qsTranslate("IconMenu", "Open"),
                shortcut: showKeyHints ? "Ctrl+O" : ""
            },
            {
                separator: true
            },
            {
                id: "eject",
                text: qsTr("Eject “%1”"),
                name: singleName,
                iconName: "eject"
            }
        ];
    }

    function groupKindsRow(): var {
        return {
            id: "groupKinds",
            text: qsTr("Group by Kind"),
            checked: groupKinds
        };
    }

    function groupItems(): var {
        return [
            {
                id: "open",
                text: groupOpen ? qsTr("Close") : qsTranslate("IconMenu", "Open"),
                shortcut: showKeyHints ? qsTr("Return") : ""
            },
            {
                separator: true
            },
            groupKindsRow()
        ];
    }

    function pasteText(): string {
        if (pasteCount > 0)
            return pasteCount > 1 ? qsTr("Paste %n Items", "", pasteCount) : qsTr("Paste Item");
        return pasteContent === "image" ? qsTr("Paste Picture") : qsTr("Paste Text");
    }

    function desktopItems(): var {
        const items = [];
        if (itemsHere && undoable) {
            items.push({
                id: "undo",
                text: undoText(undoable),
                shortcut: showKeyHints ? "Ctrl+Z" : ""
            }, {
                separator: true
            });
        }
        if (itemsHere) {
            items.push({
                id: "newFolder",
                text: qsTr("New Folder")
            });
        }
        if (itemsHere && (pasteCount > 0 || pasteContent !== "")) {
            items.push({
                id: "paste",
                text: pasteText(),
                shortcut: showKeyHints ? "Ctrl+V" : ""
            });
        }
        if (items.length > 0) {
            items.push({
                separator: true
            });
        }
        items.push({
            id: "getInfo",
            text: qsTr("Show Card"),
            shortcut: showKeyHints ? "Ctrl+I" : ""
        }, {
            id: "wallpaper",
            text: qsTr("Change Wallpaper…")
        });
        if (aboutWallpaper) {
            items.push({
                id: "aboutWallpaper",
                text: qsTr("About This Wallpaper")
            });
        }
        items.push({
            id: "editWidgets",
            text: qsTr("Edit Widgets…")
        });
        if (!itemsHere)
            return items;
        items.push({
            separator: true
        }, {
            id: "cleanUp",
            text: qsTr("Align"),
            enabled: keptOrder === "none" && !groupKinds
        }, {
            id: "cleanUpByMenu",
            text: qsTr("Align By"),
            submenu: [["name", qsTr("Name")], ["kind", qsTr("Kind")], ["modified", qsTr("Date Modified")], ["created", qsTr("Date Created")], ["size", qsTr("Size")]].map(row => ({
                        id: "cleanUpBy:" + row[0],
                        text: row[1],
                        checked: keptOrder === row[0]
                    })).concat([
                {
                    separator: true
                },
                {
                    // Checked: the icons go back to this order by themselves when a file comes or goes. Unchecked: each stays where it is put.
                    id: "keepOrder",
                    text: qsTr("Keep This Order"),
                    checked: keptOrder !== "none"
                }
            ])
        }, groupKindsRow(), {
            id: "iconSizeMenu",
            text: qsTr("Icon Size"),
            submenu: [["small", qsTranslate("IconMenu", "Small")], ["medium", qsTranslate("IconMenu", "Medium")], ["large", qsTranslate("IconMenu", "Large")]].map(row => ({
                        id: "iconSize:" + row[0],
                        text: row[1],
                        checked: iconSize === row[0]
                    }))
        });
        return items;
    }

    model: kind === "icon" ? iconItems() : kind === "volume" ? volumeItems() : kind === "group" ? groupItems() : desktopItems()

    onActivated: item => root.choose(String(item.id))
}
