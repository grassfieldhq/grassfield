pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.services

// The volume of each app that plays or has just played (AppVolumes): the bar's Sound menu and Quick Settings' Sound detail, a row each
// (Grassfield.Ui's AppVolumeRow, which Settings > Sound shows too). The host titles it and leaves it out while `count` is 0. The levels are
// followed while the list exists.
Column {
    id: root

    readonly property int count: AppVolumes.rows.length

    width: parent ? parent.width : implicitWidth
    Component.onCompleted: AppVolumes.users++
    Component.onDestruction: AppVolumes.users--

    Repeater {
        model: ScriptModel {
            // Names, not objects: a level that changes does not make the row again under the pointer.
            values: AppVolumes.rows.map(r => r.program)
        }

        delegate: AppVolumeRow {
            id: row
            required property string modelData
            readonly property var app: AppVolumes.rows.find(r => r.program === row.modelData) ?? {ids: [], volume: 0, muted: false}

            width: root.width
            name: row.modelData
            volume: row.app.volume
            muted: row.app.muted
            onMoved: v => {
                if (!AppVolumes.setVolume(row.app.ids, v))
                    row.slider.reset();
            }
            onMuteToggled: AppVolumes.setMuted(row.app.ids, !row.app.muted)
        }
    }
}
