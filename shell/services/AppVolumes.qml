pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "AppVolumes.js" as Logic

// The volume of each app that plays or has just played (A11-41; docs/specs/menubar.md, the Sound menu): the streams PipeWire has now,
// one row a program. An app that pauses keeps its stream for a while, so its row stays; WirePlumber remembers the level an app was given
// for the next time. PipeWire tells every change (Quickshell's service): nothing is asked, and the levels are followed only while a menu shows
// them (`users`).
Singleton {
    id: root

    property int users: 0
    readonly property bool active: root.users > 0
    onActiveChanged: root.shown.names = []

    readonly property var streams: !root.active || !Pipewire.nodes ? [] : Pipewire.nodes.values.filter(n => n.type === PwNodeType.AudioOutStream && n.audio)
    readonly property var rows: Logic.rows(root.streams.filter(n => Logic.shown(n.properties)).map(n => ({id: n.id, program: InputUse.programOf(n), volume: n.audio.volume, muted: n.audio.muted})), root.shown.names)
    // The order the rows are on screen in: a new app comes last, never between two under the pointer. A plain object: the rows read it and
    // it follows them, so its change tells nothing.
    readonly property var shown: ({names: []})
    onRowsChanged: root.shown.names = root.rows.map(r => r.program)

    function write(ids: var, what: string, change: var): bool {
        return Audio.backendWrite("app " + what, () => {
            for (const n of root.streams) {
                if (ids.indexOf(n.id) >= 0 && n.audio)
                    change(n.audio);
            }
        });
    }

    // A level above 0 gives a muted app its sound back, as the output's.
    function setVolume(ids: var, value: real): bool {
        return root.write(ids, "volume", audio => {
            audio.volume = Math.max(0, Math.min(1, value));
            if (value > 0 && audio.muted)
                audio.muted = false;
        });
    }

    function setMuted(ids: var, on: bool): bool {
        return root.write(ids, "mute", audio => {
            audio.muted = on;
        });
    }

    // An app's name and level are read once PipeWire bound its stream.
    PwObjectTracker {
        objects: root.streams
    }
}
