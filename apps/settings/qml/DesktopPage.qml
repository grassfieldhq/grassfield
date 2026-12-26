pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs
import Grassfield.Ui

// Settings > Desktop & Dock (cahier des charges R-4.2.6 and section 6.2): the Dock (its form; then Size, its position and hiding
// for the display chosen; how it behaves), the folders kept in the Dock (Grassfield's own), and the Desktop (its items and the
// Screen Corners… sheet: screenCornersRequested, Main opens it). The windows' settings are in Windows (WindowsPage) and the
// default apps in General > Default Apps (DefaultAppsPage): the pane held nine groups (UI audit of 2026-12-09, 5.10).
SettingsPage {
    id: root

    required property var store
    // The Settings backend (the displays' list); null in a test.
    property var backend: null

    signal screenCornersRequested

    // ---- which display the Dock's size, position and hiding are for (owner 2026-11-22) ----
    // All Displays (the top-level dock keys, the default) or one display whose entry of `dock.outputs` overrides those settings
    // (DisplayScopeState, DisplayScope). What the Dock holds and how it behaves (apps, folders, clicks) is the same everywhere.
    DisplayScopeState {
        id: dockScope
        store: root.store
        backend: root.backend
        group: "dock"
        schema: SettingsContract.DOCK_SCHEMA
    }
    property alias displays: dockScope.displays
    property alias displayId: dockScope.displayId
    readonly property int displayCount: dockScope.displayCount
    function scoped(field: string): var {
        return dockScope.scoped(field);
    }
    function setScoped(fields: var, soon: bool): void {
        dockScope.setScoped(fields, soon);
    }
    function useAllDisplays(): void {
        dockScope.useAllDisplays();
    }

    title: qsTr("Desktop & Dock")

    // The Dock's form (cahier des charges R-4.2.6; docs/design-system.md section 12.4): the Horizon line (the default), the Mist
    // shelf or Open air (Q-58: nothing under the icons but their own lines), applied live. One form for every display, so it opens
    // the Dock's settings in a group of its own, above the group whose rows follow the display chosen (the settings that are the
    // same everywhere stay outside the ScopeGroup). There is no magnification, not even as an option (R-4.2.1).
    SettingsGroup {
        caption: qsTr("Dock")

        SettingsRow {
            title: qsTr("Dock form")
            ComboBox {
                inline: true
                accessibleName: qsTr("Dock form")
                model: [{id: "horizon", text: qsTr("Horizon line")}, {id: "shelf", text: qsTr("Mist shelf")}, {id: "open", text: qsTr("Open air")}]
                value: root.store.value("dock.form")
                onPicked: id => root.store.set("dock.form", id)
            }
        }
    }

    // The settings that can differ per display (owner 2026-11-22): size, position and auto-hide follow the display chosen in the
    // pop-up that opens the group (with several displays); everything below it is the same on every display.
    ScopeGroup {
        scope: dockScope
        title: qsTr("Dock settings for")
        appliesToOne: qsTr("Size, Position and Automatically hide apply to %1 only.")
        appliesToAll: qsTr("Size, Position and Automatically hide apply to every display that has no setting of its own.")

        SettingsRow {
            title: qsTr("Size")
            wide: true

            LabelledSlider {
                width: parent.width
                title: qsTr("Size")
                labels: [{text: qsTr("Small"), at: 0}, {text: qsTr("Large"), at: 1}]
                slider.from: Tokens.dockSizeMin
                slider.to: Tokens.dockSizeMax
                slider.stepSize: 1 / (Tokens.dockSizeMax - Tokens.dockSizeMin)
                slider.ticks: 2
                slider.value: root.scoped("size")
                slider.onReleased: root.store.flush()
                onMoved: v => root.setScoped({"size": Math.round(v)}, true)
            }
        }

        SettingsRow {
            title: qsTr("Dock position on screen")
            ComboBox {
                inline: true
                accessibleName: qsTr("Dock position on screen")
                model: [{id: "left", text: qsTr("Left")}, {id: "bottom", text: qsTr("Bottom")}, {id: "right", text: qsTr("Right")}]
                value: root.scoped("position")
                onPicked: id => root.setScoped({"position": id}, false)
            }
        }

        SettingsRow {
            title: qsTr("Automatically hide and show the Dock")
            Toggle {
                accessibleName: qsTr("Automatically hide and show the Dock")
                checked: root.scoped("autohide")
                onToggled: c => root.setScoped({"autohide": c}, false)
            }
        }
    }

    // How the Dock behaves, the same on every display.
    SettingsGroup {
        caption: qsTr("Behaviour")

        SettingsRow {
            title: qsTr("Minimize windows into app icon")
            Toggle {
                accessibleName: qsTr("Minimize windows into app icon")
                checked: root.store.value("dock.minimizeIntoApp")
                onToggled: c => root.store.set("dock.minimizeIntoApp", c)
            }
        }

        // With several displays: one Dock on each display (default) or one Dock that moves to the display where the pointer last
        // reached its edge. Every other Dock setting above applies to each Dock that is shown.
        SettingsRow {
            visible: root.displayCount > 1
            title: qsTr("Show the Dock on all displays")
            subtitle: qsTr("Off: the Dock is on one display at a time, the one where the pointer last reached its edge.")
            Toggle {
                accessibleName: qsTr("Show the Dock on all displays")
                checked: root.store.value("dock.allDisplays")
                onToggled: c => root.store.set("dock.allDisplays", c)
            }
        }

        SettingsRow {
            title: qsTr("Click an open app’s icon to minimize its windows")
            Toggle {
                accessibleName: qsTr("Click an open app’s icon to minimize its windows")
                checked: root.store.value("dock.clickMinimizes")
                onToggled: c => root.store.set("dock.clickMinimizes", c)
            }
        }

        SettingsRow {
            title: qsTr("Animate opening apps")
            Toggle {
                accessibleName: qsTr("Animate opening apps")
                checked: root.store.value("dock.animateOpening")
                onToggled: c => root.store.set("dock.animateOpening", c)
            }
        }

        SettingsRow {
            title: qsTr("Show indicators for open apps")
            Toggle {
                accessibleName: qsTr("Show indicators for open apps")
                checked: root.store.value("dock.showIndicators")
                onToggled: c => root.store.set("dock.showIndicators", c)
            }
        }

        // The Dock knows each window's desktop (cahier des charges R-4.2.5): on, the lines and window counts tell the current
        // desktop's windows only; the Dock menus list every window under its desktop's name. Off by default.
        SettingsRow {
            title: qsTr("Show only the windows of the current desktop")
            subtitle: qsTr("An app with no window on this desktop has no line. Its menu lists its windows by desktop.")
            Toggle {
                accessibleName: qsTr("Show only the windows of the current desktop")
                checked: root.store.value("dock.currentDesktopOnly")
                onToggled: c => root.store.set("dock.currentDesktopOnly", c)
            }
        }

        // Whether apps stay in the Dock after they quit (the owner's question, 2026-11-07): a switch, which says so under
        // its title. Off, an app that is not kept in the Dock leaves it when it quits; the Dock follows the switch at once.
        SettingsRow {
            title: qsTr("Show recent apps in Dock")
            subtitle: qsTr("Apps you quit that are not kept in the Dock stay in their own section until newer ones replace them.")
            Toggle {
                accessibleName: qsTr("Show recent apps in Dock")
                checked: root.store.value("dock.showRecents")
                onToggled: c => root.store.set("dock.showRecents", c)
            }
        }

        // Windows' End Task (owner AQ5, ADR-0038 AM63): the Dock menu of a running app gains End Task, its Option + Force Quit.
        SettingsRow {
            title: qsTr("Show End Task in Dock menus")
            Toggle {
                accessibleName: qsTr("Show End Task in Dock menus")
                checked: root.store.value("dock.endTask")
                onToggled: c => root.store.set("dock.endTask", c)
            }
        }
    }

    // Folders kept in the Dock as stacks (dock.folders). Dragging a folder onto the Dock's right section adds one too.
    readonly property var dockFolders: store.value("dock.folders")

    function urlToPath(u: url): string {
        const s = u.toString();
        return s.indexOf("file://") === 0 ? decodeURIComponent(s.substring(7)) : "";
    }

    function addDockFolder(path: string): void {
        if (path === "" || dockFolders.indexOf(path) >= 0 || dockFolders.length >= 12)
            return;
        store.set("dock.folders", dockFolders.concat([path]));
    }

    function openAddFolder(): void {
        addFolderDialog.open();
    }

    function removeDockFolder(path: string): void {
        store.set("dock.folders", dockFolders.filter(f => f !== path));
    }

    FolderDialog {
        id: addFolderDialog
        title: qsTr("Choose a folder for the Dock")
        onAccepted: root.addDockFolder(root.urlToPath(selectedFolder))
    }

    SettingsGroup {
        caption: qsTr("Folders in the Dock")
        footnote: qsTr("A folder in the Dock opens as a stack. You can also drag a folder to the right of the divider in the Dock.")

        Repeater {
            model: root.dockFolders

            delegate: SettingsRow {
                id: folderRow
                required property string modelData
                title: modelData
                Button {
                    push: true
                    text: qsTr("Remove")
                    Accessible.name: qsTr("Remove %1 from the Dock").arg(folderRow.modelData)
                    onClicked: root.removeDockFolder(folderRow.modelData)
                }
            }
        }

        SettingsRow {
            title: qsTr("Add a folder")
            Button {
                push: true
                text: qsTr("Add Folder…")
                onClicked: root.openAddFolder()
            }
        }
    }

    // The desktop: its items, and the corners of the screen (a sheet).
    SettingsGroup {
        caption: qsTr("Desktop")

        SettingsRow {
            title: qsTr("Show items")
            CheckBox {
                text: qsTr("On Desktop")
                accessibleName: qsTr("Show items on the desktop")
                checked: root.store.value("desktop.showIcons")
                onToggled: root.store.set("desktop.showIcons", checked)
            }
        }

        // What else stands there: a memory stick, an external drive in use.
        SettingsRow {
            title: qsTr("Show drives")
            CheckBox {
                text: qsTr("On Desktop")
                accessibleName: qsTr("Show memory sticks and external drives on the desktop")
                enabled: root.store.value("desktop.showIcons")
                checked: root.store.value("desktop.showVolumes")
                onToggled: root.store.set("desktop.showVolumes", checked)
            }
        }

        // One tile for each kind of file, which opens in place (IconsView.groupTiles); also in the desktop's own menu.
        SettingsRow {
            title: qsTr("Group files")
            CheckBox {
                text: qsTr("By Kind")
                accessibleName: qsTr("Group the desktop’s files by kind")
                enabled: root.store.value("desktop.showIcons")
                checked: root.store.value("desktop.groupKinds")
                onToggled: root.store.set("desktop.groupKinds", checked)
            }
        }

        SettingsRow {
            title: qsTr("Icon size")
            SegmentedControl {
                accessibleName: qsTr("Icon size on the desktop")
                enabled: root.store.value("desktop.showIcons")
                model: [{id: "small", text: qsTr("Small")}, {id: "medium", text: qsTr("Medium")}, {id: "large", text: qsTr("Large")}]
                value: root.store.value("desktop.iconSize")
                onPicked: id => root.store.set("desktop.iconSize", id)
            }
        }

        SettingsRow {
            title: qsTr("Screen corners")
            Button {
                push: true
                text: qsTr("Screen Corners…")
                onClicked: root.screenCornersRequested()
            }
        }
    }
}
