pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.lib
import "DrawingLogic.js" as Logic

// A computer that draws without a graphics card (a virtual machine, a card without its driver): the Mist, its blur and the motions are
// drawn by the processor and everything drags. Once per login, after grassfield.json was read, `omarchy-hw-software-rendering` (Omarchy
// 4.6, the renderer Hyprland itself got) says which it is, and DrawingLogic.js what to write: the Opaque level and reduced motion, once,
// with `material.lowered`, by which Settings > Appearance says why. They are the ordinary settings: the person sets them back there.
// With `lowered` and the Opaque level the compositor blurs nothing (platform/Compositor.qml). An Omarchy without the command changes
// nothing. In a dev session nothing runs (ADR-0019 dev guard).
Singleton {
    id: root

    // "waiting", "asking" or "asked": the shell's start-up line names it (which also creates this singleton at start).
    readonly property string state: probe.running ? "asking" : root.asked ? "asked" : "waiting"
    property bool asked: false

    function ask(): void {
        if (root.asked || !Settings.loaded)
            return;
        root.asked = true;
        if (Mode.dev)
            console.info("dev guard: the graphics card is not looked for");
        else
            probe.running = true;
    }

    Component.onCompleted: root.ask()

    Connections {
        target: Settings
        function onLoadedChanged(): void {
            root.ask();
        }
    }

    Process {
        id: probe
        command: ["omarchy-hw-software-rendering"]
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            const software = Logic.answer(exitCode);
            const now = {lowered: Settings.materialLowered, level: Settings.mistLevel, reduceMotion: Settings.reduceMotion};
            const changes = Logic.changes(software, now);
            console.info("grassfield: this session draws with " + (software === null ? "an unknown renderer" : software ? "the processor" : "a graphics card") + ", " + Object.keys(changes).length + " setting(s) changed");
            if (Object.keys(changes).length > 0)
                Settings.applyDrawing(changes);
        }
        // qmllint enable signal-handler-parameters
    }
}
