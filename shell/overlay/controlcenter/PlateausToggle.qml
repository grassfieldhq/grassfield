import qs.platform
import qs.services
import QtQuick

// Quick Settings: the Plateaus switch (cahier des charges R-4.8.2; docs/specs/stages.md), a tile that exists only while the
// compositor plugin reports `stages-available` (nothing to switch otherwise). Off by default; the setting is persisted
// (windows.stages, a settings key that keeps its name, R-4.8.3) and the shell pushes it to the plugin (platform/Compositor.qml).
// The host places it.
ToggleTile {
    id: root

    iconName: "overview"
    title: qsTr("Plateaus")
    subtitle: Settings.windowsStages ? qsTr("On") : qsTranslate("PlateausToggle", "Off")
    toggleOn: Settings.windowsStages
    available: StagesLink.available
    onToggled: Settings.setStagesEnabled(!Settings.windowsStages)
}
