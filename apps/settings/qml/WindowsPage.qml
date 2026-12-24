pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Extension.js" as Extension

// Settings > Windows (cahier des charges section 6.3; split from Desktop & Dock, UI audit of 2026-12-09, 5.10): how a window
// minimizes, where its controls are and what a double click on its title bar does; tiling; Plateaus; the compositor extension
// they need. Every switch writes one key of the `windows` or `dock` group; the shell and the plugin read them live.
SettingsPage {
    id: root

    required property var store
    // SystemService (Main.qml); null in a test without it: no state row, no Repair.
    property var system: null

    // The extension was repaired, for the next login (Main.qml's Log Out sheet).
    signal logOutRequested

    title: qsTr("Windows")

    // ---- The compositor extension: whether one is built for the installed Hyprland, and its repair (usage audit, U12) ----
    readonly property string repairTag: "extension.act"
    property var extension: Extension.values("")
    readonly property string extensionState: Extension.stateOf(root.extension)
    // How the last repair of this page ended: "", loaded, built, failed.
    property string repaired: ""
    readonly property bool repairing: root.system !== null && root.system.busy(root.repairTag)

    function readExtension(): void {
        if (root.system !== null)
            root.system.query([Extension.TOOL, "--status"], "extension.status");
    }

    function repair(): void {
        root.repaired = "";
        root.system.act("compositor extension repair", [Extension.TOOL, "--session"], root.repairTag);
    }

    Component.onCompleted: root.readExtension()

    Connections {
        target: root.system !== null ? root.system.backend : null
        ignoreUnknownSignals: true

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "extension.status") {
                root.extension = Extension.values(ok ? output : "");
            } else if (tag === root.repairTag) {
                root.repaired = ok ? Extension.outcomeOf(Extension.values(output)) : "failed";
                root.readExtension();
            }
        }
    }

    SettingsGroup {
        SettingsRow {
            title: qsTr("Minimized window animation")
            ComboBox {
                inline: true
                accessibleName: qsTr("Minimized window animation")
                // The fold (cahier des charges R-4.3.1), or a plain shrink; a stored "funnel" (the retired Genie) reads as the fold.
                model: [{id: "fold", text: qsTr("Fold")}, {id: "shrink", text: qsTr("Shrink")}]
                value: root.store.value("dock.minimizeEffect")
                onPicked: id => root.store.set("dock.minimizeEffect", id)
            }
        }

        // The side of the window controls (cahier des charges R-4.1.5): left by default, keeping the habit; right as a choice.
        SettingsRow {
            title: qsTr("Window controls")
            subtitle: qsTr("The capsule with close, minimize and zoom, on every window.")
            ComboBox {
                inline: true
                accessibleName: qsTr("Window controls")
                model: [{id: "left", text: qsTr("On the left")}, {id: "right", text: qsTr("On the right")}]
                value: root.store.value("windows.controlsSide")
                onPicked: id => root.store.set("windows.controlsSide", id)
            }
        }

        SettingsRow {
            title: qsTr("Window title bar double-click action")
            ComboBox {
                inline: true
                accessibleName: qsTr("Window title bar double-click action")
                // Fill (TL32; the default, ADR-0036 D78): the window takes the whole usable area of its display, tiled with
                // the margins, and a second double-click brings back its size. Zoom does the same since D78 (TL35).
                model: [{id: "fill", text: qsTr("Fill")}, {id: "zoom", text: qsTr("Zoom")}, {id: "minimize", text: qsTr("Minimize")}, {id: "none", text: qsTr("No Action")}]
                value: root.store.value("windows.titlebarDoubleClick")
                onPicked: id => root.store.set("windows.titlebarDoubleClick", id)
            }
        }
    }

    SettingsGroup {
        caption: qsTr("Tiling")
        footnote: qsTr("Needs the Grassfield compositor extension.")

        SettingsRow {
            title: qsTr("Drag windows to left or right edge of screen to tile")
            Toggle {
                accessibleName: qsTr("Drag windows to left or right edge of screen to tile")
                checked: root.store.value("windows.tilingEdges")
                onToggled: c => root.store.set("windows.tilingEdges", c)
            }
        }

        SettingsRow {
            title: qsTr("Drag windows to menu bar to fill screen")
            Toggle {
                accessibleName: qsTr("Drag windows to menu bar to fill screen")
                checked: root.store.value("windows.tilingMenuBar")
                onToggled: c => root.store.set("windows.tilingMenuBar", c)
            }
        }

        // The key as the menus name it (keyboard.shortcutStyle, owner decision 2026-10-26): its symbol in the "mac" style,
        // the PC key's name otherwise (parity matrix M38).
        SettingsRow {
            id: optionDragRow
            title: Appearance.shortcutStyle === "mac" ? qsTr("Hold ⌥ key while dragging windows to tile") : qsTr("Hold Alt key while dragging windows to tile")
            Toggle {
                accessibleName: optionDragRow.title
                checked: root.store.value("windows.tilingOptionDrag")
                onToggled: c => root.store.set("windows.tilingOptionDrag", c)
            }
        }

        SettingsRow {
            title: qsTr("Tiled windows have margins")
            Toggle {
                accessibleName: qsTr("Tiled windows have margins")
                checked: root.store.value("windows.tilingMargins")
                onToggled: c => root.store.set("windows.tilingMargins", c)
            }
        }

        SettingsRow {
            title: qsTr("Show layouts when hovering over the zoom button")
            Toggle {
                accessibleName: qsTr("Show layouts when hovering over the zoom button")
                checked: root.store.value("windows.tilingLayouts")
                onToggled: c => root.store.set("windows.tilingLayouts", c)
            }
        }

        SettingsRow {
            title: qsTr("Suggest windows to fill the rest of a layout")
            Toggle {
                accessibleName: qsTr("Suggest windows to fill the rest of a layout")
                checked: root.store.value("windows.tilingSuggestions")
                onToggled: c => root.store.set("windows.tilingSuggestions", c)
            }
        }

        SettingsRow {
            title: qsTr("Bring tile groups forward together")
            Toggle {
                accessibleName: qsTr("Bring tile groups forward together")
                checked: root.store.value("windows.tilingGroups")
                onToggled: c => root.store.set("windows.tilingGroups", c)
            }
        }
    }

    SettingsGroup {
        footnote: qsTr("Needs the Grassfield compositor extension. The Plateaus switch is also in Quick Settings.")

        SettingsRow {
            // cahier des charges section 6.5 and R-4.8.2: the window groups staged on plates in tiers, each with its name.
            title: qsTr("Plateaus")
            subtitle: qsTr("Keep the windows of one app in front and stage the other recent apps on plates behind them, each with its name.")
            Toggle {
                accessibleName: qsTr("Plateaus")
                checked: root.store.value("windows.stages")
                onToggled: c => root.store.set("windows.stages", c)
            }
        }
    }

    // ADR-0009 amendment 2026-10-23 (audit GF-033): opt-in; off, a Hyprland update leaves the extension off until the person
    // repairs it, here or from the session's notice. The first row says how it is, and repairs it: the same build the shell runs,
    // in the person's own cache; without the compiler, the tools first, in Omarchy's terminal.
    SettingsGroup {
        id: extensionGroup
        objectName: "extensionGroup"
        caption: qsTr("Compositor Extension")

        readonly property string hyprland: Extension.hyprland(root.extension) !== "" ? qsTr("Hyprland %1").arg(Extension.hyprland(root.extension)) : qsTr("this version of Hyprland")

        SettingsRow {
            id: extensionRow
            objectName: "extensionState"
            visible: root.system !== null && root.extensionState !== "unknown"
            title: root.repairing ? qsTr("Repairing the extension…")
                : root.repaired === "loaded" ? qsTr("The extension is repaired and in use")
                : root.repaired === "built" ? qsTr("The extension is repaired: log out to use it")
                : root.extensionState === "ready" ? qsTr("The extension works with %1").arg(extensionGroup.hyprland)
                : root.extensionState === "stale" ? qsTr("The extension is from an older version of Grassfield")
                : root.extensionState === "missing" ? qsTr("The extension is not installed")
                : qsTr("The extension is not built for %1").arg(extensionGroup.hyprland)
            subtitle: root.repairing ? qsTr("It is built in the background. This can take a few minutes; you can go on working.")
                : root.repaired === "failed" && root.extensionState !== "ready" ? (root.extension.tools === "missing" ? qsTr("The tools that build it are missing. Install them, then repair it.") : qsTr("The repair did not work. Restart your computer, then try again."))
                : root.repaired === "loaded" || root.repaired === "built" || root.extensionState === "ready" ? ""
                : root.extensionState === "missing" ? qsTr("Install the grassfield-compositor package to get window titlebars, minimize and global menus.")
                : qsTr("Window titlebars, minimize and global menus are off until it is repaired.")
            dotColor: root.repairing || root.extensionState === "ready" ? "transparent" : Appearance.colors.statusWarn

            Spinner {
                visible: root.repairing
                anchors.verticalCenter: parent.verticalCenter
            }

            Button {
                objectName: "extensionTools"
                visible: !root.repairing && root.extension.tools === "missing" && root.extensionState !== "ready"
                anchors.verticalCenter: parent.verticalCenter
                push: true
                text: qsTr("Install the Tools…")
                onClicked: root.system.launch("build tools", ["omarchy-launch-floating-terminal-with-presentation", Extension.INSTALL_TOOLS])
            }

            Button {
                objectName: "extensionRepair"
                visible: !root.repairing && root.repaired !== "built" && (root.extensionState === "mismatch" || root.extensionState === "stale")
                anchors.verticalCenter: parent.verticalCenter
                push: true
                text: qsTr("Repair")
                Accessible.name: qsTr("Repair the compositor extension")
                onClicked: root.repair()
            }

            Button {
                objectName: "extensionLogOut"
                visible: !root.repairing && root.repaired === "built"
                anchors.verticalCenter: parent.verticalCenter
                push: true
                text: qsTr("Log Out…")
                onClicked: root.logOutRequested()
            }
        }

        SettingsRow {
            title: qsTr("Rebuild the compositor extension after Hyprland updates")
            subtitle: qsTr("Window titlebars, minimize and global menus need it. After an update of Hyprland, Grassfield builds it again in the background.")
            Toggle {
                accessibleName: qsTr("Rebuild the compositor extension after Hyprland updates")
                checked: root.store.value("windows.rebuildExtension")
                onToggled: c => root.store.set("windows.rebuildExtension", c)
            }
        }
    }
}
