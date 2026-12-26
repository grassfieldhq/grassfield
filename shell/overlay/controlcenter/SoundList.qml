pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import qs.services
import qs.overlay.controlcenter
import "Model.js" as Model

// Expanded Sound section (CC6): output devices (PipeWire sinks) and input devices (sources),
// the default one is checked; picking one makes it the default. An empty list says so in the shared state form (StateMessage);
// the last row opens Sound Settings.
Column {
    id: root

    readonly property var outputs: Model.audioRows(Audio.sinks, Audio.sink, Audio.describe)
    readonly property var inputs: Model.audioRows(Audio.sources, Audio.source, Audio.describe)

    width: parent ? parent.width : implicitWidth
    spacing: Tokens.spacingXs

    // The apps that play, their own levels, first: what one comes here for while something is too loud.
    SectionHeader {
        width: root.width
        inset: Tokens.spacingSm
        visible: apps.count > 0
        text: qsTr("Apps")
    }

    AppVolumeList {
        id: apps
        visible: apps.count > 0
    }

    // Each list's caption: Grassfield.Ui's one section header (docs/design-system.md section 12.21), at the rows' labels.
    SectionHeader {
        width: root.width
        inset: Tokens.spacingSm
        text: qsTr("Output")
    }

    StateMessage {
        width: root.width
        leading: true
        visible: root.outputs.length === 0
        text: qsTr("No output devices")
    }

    Repeater {
        model: root.outputs

        delegate: ListRow {
            required property var modelData

            width: root.width
            text: modelData.label
            selected: modelData.isDefault
            accessibleName: qsTr("Output: %1").arg(modelData.label)
            onActivated: Audio.select(modelData.node)
        }
    }

    SectionHeader {
        width: root.width
        inset: Tokens.spacingSm
        text: qsTr("Input")
    }

    StateMessage {
        width: root.width
        leading: true
        visible: root.inputs.length === 0
        text: qsTr("No input devices")
    }

    Repeater {
        model: root.inputs

        delegate: ListRow {
            required property var modelData

            width: root.width
            text: modelData.label
            selected: modelData.isDefault
            accessibleName: qsTr("Input: %1").arg(modelData.label)
            onActivated: Audio.selectSource(modelData.node)
        }
    }

    SettingsRow {
        section: "sound"
        text: qsTr("Sound Settings…")
    }
}
