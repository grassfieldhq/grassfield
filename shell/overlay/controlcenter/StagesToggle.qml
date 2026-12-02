import QtQuick
import qs.platform
import qs.services

// Quick Settings: the Plateaus switch (cahier des charges R-4.8.2: the UI name of Stages; docs/specs/stages.md), a 1x1 circle that
// exists only while the compositor plugin reports `stages-available` (nothing to switch otherwise). The file keeps its name
// until Quick Settings is reworked (lot 6; R-4.8.3). Off by default; the setting is persisted
// (windows.stages) and the shell pushes it to the plugin (platform/Compositor.qml). The host places it.
Module {
    id: root

    // The row, for the host's focus handling.
    readonly property alias row: stagesRow

    visible: StagesLink.available
    cols: 1

    RadioRow {
        id: stagesRow
        width: parent.width
        height: parent.height
        circleModule: true
        iconName: "overview"
        title: qsTr("Plateaus")
        subtitle: Settings.windowsStages ? qsTr("On") : qsTr("Off")
        on: Settings.windowsStages
        available: StagesLink.available
        onToggled: Settings.setStagesEnabled(!Settings.windowsStages)
    }
}
