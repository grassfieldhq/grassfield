pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.lib
import qs.platform
import "OnScreenKeyboard.js" as Logic

// The keyboard on the screen (docs/specs/settings.md, Accessibility > Keyboard; audit 2, A11-41): squeekboard, an optional package that
// Settings installs, shown at the foot of the screen while accessibility.onScreenKeyboard is on, typed on with the pointer or a finger.
// Settings and Quick Settings turn it on and off; off, nothing of it runs. It takes the layouts of the session, the one in use first.
// What it cannot do is said in Settings: it does not come up by itself (Omarchy's input methods hold that place), nor over the lock.
Singleton {
    id: root

    // The settings were read (shell.qml).
    property bool ready: false
    readonly property bool wanted: root.ready && Settings.onScreenKeyboard
    // Its package is there: what Quick Settings' tile needs. Looked for when Quick Settings opens (refresh).
    property bool installed: false
    readonly property string sources: Logic.sourcesText(InputSource.sources, InputSource.activeIndex)
    // What it was last told, "" before the first word and once it is off.
    property string told: ""

    function refresh(): void {
        look.running = true;
    }

    function apply(): void {
        // The session's layouts are not read yet: they come in a moment, and call again.
        if (root.wanted && InputSource.sources.length === 0)
            return;
        const next = root.wanted ? root.sources : "";
        if (next === root.told)
            return;
        root.told = next;
        if (Mode.dev) {
            console.info("dev guard: on-screen keyboard " + (root.wanted ? "on" : "off") + " suppressed");
            return;
        }
        service.running = false;
        service.command = ["sh", Quickshell.shellPath("services/on-screen-keyboard.sh")].concat(root.wanted ? ["on", next] : ["off"]);
        service.running = true;
    }

    onWantedChanged: root.apply()
    onSourcesChanged: {
        if (root.wanted)
            root.apply();
    }

    Process {
        id: service
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "")
                    console.warn("on-screen keyboard: " + text.trim());
            }
        }
    }

    Process {
        id: look
        command: ["sh", "-c", "command -v squeekboard >/dev/null"]
        onExited: code => root.installed = code === 0
    }
}
