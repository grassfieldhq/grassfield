pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Settings > Windows (cahier des charges section 6.3; split from Desktop & Dock, UI audit of 2026-12-09, 5.10): how a window
// minimizes, where its controls are and what a double click on its title bar does; tiling; Plateaus; the compositor extension
// they need. Every switch writes one key of the `windows` or `dock` group; the shell and the plugin read them live.
SettingsPage {
    id: root

    required property var store
    // The system backend (Backend, src/backend.h); null in the pane's own tests.
    property var backend: null
    // Why the Layout Editor did not open, "" otherwise.
    property string editorProblem: ""

    title: qsTr("Windows")

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "windows.layouts" && (!ok || output.trim() !== "ok"))
                root.editorProblem = output.trim() === "unavailable" ? qsTr("The Layout Editor needs the Grassfield compositor extension.") : qsTr("The Layout Editor could not open.");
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

        // The active layout's zones under a move (docs/specs/tiling.md TL39), and the row of layouts at the top (TL40).
        SettingsRow {
            id: shiftDragRow
            title: Appearance.shortcutStyle === "mac" ? qsTr("Hold ⇧ key while dragging windows to show the layout’s zones") : qsTr("Hold Shift key while dragging windows to show the layout’s zones")
            Toggle {
                accessibleName: shiftDragRow.title
                checked: root.store.value("windows.tilingShiftDrag")
                onToggled: c => root.store.set("windows.tilingShiftDrag", c)
            }
        }

        SettingsRow {
            title: qsTr("Show layouts when dragging windows to top of screen")
            Toggle {
                accessibleName: qsTr("Show layouts when dragging windows to top of screen")
                checked: root.store.value("windows.tilingStrip")
                onToggled: c => root.store.set("windows.tilingStrip", c)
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

        // The person's own layouts are drawn on the display itself, by the shell (docs/specs/tiling.md TL37).
        SettingsRow {
            title: qsTr("Window layouts")
            subtitle: root.editorProblem !== "" ? root.editorProblem : qsTr("Draw your own zones, up to eight in a layout. They come first in the layout menu.")
            Button {
                text: qsTr("Edit Layouts…")
                onClicked: {
                    root.editorProblem = "";
                    if (root.backend)
                        root.backend.askShellForLayoutEditor("windows.layouts");
                }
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

    // ADR-0009 amendment 2026-10-23 (audit GF-033): opt-in; off, a Hyprland update leaves the extension off until the user runs
    // grassfield-compositor-rebuild (the session's notice says so).
    SettingsGroup {
        caption: qsTr("Compositor Extension")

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
