pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.lib
import qs.platform.shortcuts
import qs.services // layering-exception: GF-087
import "ColorFilter.js" as Logic

// The colour filters (Settings > Accessibility > Display; accessibility.colorFilter, colorFilterKind, colorFilterStrength; ADR-0084).
// The shader of the chosen filter is written in $XDG_RUNTIME_DIR/grassfield (private, gone when the session ends), then Hyprland is
// asked to draw every picture through it: the desktop, the apps and the lock screen, on every display. Super+Alt+9 turns it off and on
// from anywhere (config/hypr/grassfield/bindings.lua, the `colorfilter` IPC target). A config reload takes the compositor back to its
// config: the filter is sent again. Captures and shared screens keep the true colours (Hyprland leaves the shader out of them), and
// Night Light goes on (it is the display's own colour correction, after the picture). Event-driven: nothing runs while it is on.
Singleton {
    id: root

    // Set by shell.qml once the settings are read (a default state is never sent before that).
    property bool ready: false
    readonly property bool on: root.ready && Settings.colorFilterOn
    readonly property string folder: Mode.stateHome !== "" ? Mode.stateHome : (Quickshell.env("XDG_RUNTIME_DIR") ?? "") !== "" ? Quickshell.env("XDG_RUNTIME_DIR") + "/grassfield" : ""
    readonly property string wanted: root.on && root.folder !== "" ? root.folder + "/" + Logic.fileName(Settings.colorFilterKind, Settings.colorFilterStrength) : ""
    // The file the writer made last: it is asked for once it is there.
    property string written: ""

    function apply(): void {
        if (!root.ready)
            return;
        if (root.wanted === "") {
            Hyprland.dispatch(Logic.offRequest());
            return;
        }
        if (root.written !== root.wanted) {
            if (!writer.running) {
                writer.file = root.wanted;
                writer.running = true;
            }
            return;
        }
        const request = Logic.onRequest(root.written);
        if (request !== "")
            Hyprland.dispatch(request);
    }

    // One write at a time; the slider may have moved on meanwhile.
    Process {
        id: writer
        property string file: ""
        command: ["sh", Quickshell.shellPath("services/write-private.sh"), root.folder, writer.file, Logic.shader(Settings.colorFilterKind, Settings.colorFilterStrength)]
        onExited: code => {
            if (code !== 0) {
                console.warn("grassfield: the colour filter could not be written (exit " + code + ")");
                return;
            }
            root.written = writer.file;
            root.apply();
        }
    }

    onWantedChanged: root.apply()
    onReadyChanged: root.apply()

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "configreloaded" && root.on)
                root.apply();
        }
    }

    IpcHandler {
        target: "colorfilter"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function toggle(): void {
            Settings.setColorFilter(!Settings.colorFilterOn);
        }
    }
}
