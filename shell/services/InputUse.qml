pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.platform
import "InputUse.js" as Logic

// The microphone and the camera while a program uses them (docs/specs/menubar.md, "Microphone and camera in use"): the menu bar's
// indicator, as the one of screen sharing (SharePicker). PipeWire's links say it (InputUse.js); nothing is asked, nothing polls.
// A program that opens a camera's device file itself, past PipeWire, is not seen (the spec says so).
Singleton {
    id: root

    function describe(node: var): var {
        const props = node.properties ?? {};
        return {
            id: node.id,
            name: node.name,
            audio: (node.type & PwNodeType.Audio) !== 0,
            video: (node.type & PwNodeType.Video) !== 0,
            sink: node.isSink,
            stream: node.isStream,
            props: props
        };
    }

    // The linked pairs whose source is no program's stream (what a program plays is not an input).
    readonly property var pairs: (Pipewire.linkGroups ? Pipewire.linkGroups.values : []).filter(g => g.source !== null && g.target !== null && !g.source.isStream && !g.source.isSink)

    // [{kind, id, program}] now.
    readonly property var uses: Logic.streams(root.pairs.map(g => ({source: root.describe(g.source), target: root.describe(g.target)}))).map(u => {
        const pair = root.pairs.find(g => g.target.id === u.id);
        return {kind: u.kind, id: u.id, program: root.programOf(pair.target)};
    })
    readonly property var microphone: Logic.programs(root.uses, "microphone")
    readonly property var camera: Logic.programs(root.uses, "camera")
    readonly property bool active: root.uses.length > 0

    // The program behind a stream by the name the person knows: the application its sandbox names, the one whose window has its
    // process, the one its binary starts; else the name the program gives itself.
    function programOf(node: var): string {
        const p = node.properties ?? {};
        const text = key => p[key] !== undefined ? String(p[key]) : "";
        void Apps.revision;
        let entry = null;
        const id = text("pipewire.access.portal.app_id") || text("application.id");
        if (id !== "")
            entry = Apps.lookup(id);
        const pid = parseInt(text("application.process.id"), 10);
        if (!entry && pid > 0) {
            const window = (Compositor.toplevels ? Compositor.toplevels.values : []).find(t => Compositor.pidOf(t) === pid);
            if (window)
                entry = Apps.lookup(Compositor.appIdOf(window));
        }
        if (!entry && text("application.process.binary") !== "")
            entry = Apps.lookup(text("application.process.binary"));
        if (entry)
            return Apps.displayName(entry);
        return (text("application.name") || node.description || text("application.process.binary") || node.name || qsTr("A program")).slice(0, 64);
    }

    // The programs' own properties (their name, their process) are read once PipeWire bound the node.
    PwObjectTracker {
        objects: root.pairs.map(g => g.target)
    }
}
