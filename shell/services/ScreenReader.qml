pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.lib
import qs.platform
import qs.platform.shortcuts

// The screen reader (cahier des charges R-8.2; docs/specs/settings.md, Accessibility > Screen Reader): while accessibility.screenReader
// is on, Orca reads aloud what the keyboard and the pointer reach. Orca is an optional package that Settings installs; it brings its own
// voice and its own user service (orca.service, part of the graphical session: it ends with it, and systemd starts it again if it
// fails). This only starts and stops that service: at the start of the session once the settings are read, then on each change
// (Settings, or Super+F5). Off is left alone at the start: a person may run Orca by other means.
Singleton {
    id: root

    // The settings were read (shell.qml).
    property bool ready: false
    readonly property bool wanted: Settings.screenReader
    // What the service was last told, null before the first word.
    property var told: null
    // Super+F5 while Orca is not installed: Settings opens on the page that installs it (shell.qml).
    signal missing

    onReadyChanged: root.apply()
    onWantedChanged: root.apply()

    function apply(): void {
        if (!root.ready || root.told === root.wanted || (root.told === null && !root.wanted))
            return;
        root.told = root.wanted;
        // The development session's bus and systemd are the owner's: nothing of theirs is started or stopped from it (ADR-0019).
        if (Mode.dev) {
            console.info("dev guard: screen reader " + (root.wanted ? "on" : "off") + " suppressed");
            return;
        }
        service.running = false;
        service.command = ["systemctl", "--user", root.wanted ? "start" : "stop", "orca.service"];
        service.running = true;
    }

    Process {
        id: service
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "")
                    console.warn("screen reader: " + text.trim());
            }
        }
    }

    // Whether Orca is there, asked at each press: it may just have been installed.
    Process {
        id: look
        command: ["sh", "-c", "command -v orca >/dev/null && echo yes || echo no"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "yes")
                    Settings.setScreenReader(true);
                else
                    root.missing();
            }
        }
    }

    IpcHandler {
        target: "screenreader"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function toggle(): void {
            if (Settings.screenReader)
                Settings.setScreenReader(false);
            else
                look.running = true;
        }
    }
}
