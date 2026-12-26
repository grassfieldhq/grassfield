pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import qs.lib

// The trackpad off and on (A11-41; docs/specs/shortcuts.md KS12). Omarchy's own command does it (omarchy-device-touchpad: Hyprland's switch,
// kept in a file its configuration reads again); the keyboard's key runs it straight, Settings > Trackpad and Search ask for it here or
// there. This service follows that file, so that whoever changed it, the screen says it (Osd), and sees to it that nobody is left without a
// pointer: while the trackpad is off, the kernel's own notices say when the last mouse goes, and the trackpad comes back; so it does when a
// session starts without a mouse. Off with no mouse at all is the key's choice, or Search's: the keyboard turns it on again.
// Nothing runs while it is on.
Singleton {
    id: root

    readonly property string directory: Quickshell.env("HOME") + "/.local/state/omarchy/toggles/hypr"
    property bool off: false
    property bool known: false
    property var devices: ({mouse: false, stick: false, touchpad: false})
    // There is a trackpad, and something else to point with.
    readonly property bool present: root.devices.touchpad
    readonly property bool other: root.devices.mouse || root.devices.stick

    // What the screen says of a change (Osd).
    signal said(string text)

    // Omarchy's command; false in a dev session (the owner's trackpad is not ours).
    function setOff(off: bool): bool {
        if (!Mode.session) {
            console.info("dev guard: trackpad " + (off ? "off" : "on") + " suppressed");
            return false;
        }
        command.command = ["omarchy-device-touchpad", off ? "off" : "on"];
        command.running = true;
        return true;
    }

    function readDevices(): void {
        list.reload();
        list.waitForJob();
        root.devices = PointerDevices.pointers(list.text());
    }

    function take(off: bool): void {
        const first = !root.known;
        const changed = root.off !== off;
        root.known = true;
        root.off = off;
        root.readDevices();
        if (first && off && !root.other) {
            root.back();
            return;
        }
        if (first || !changed)
            return;
        root.said(!off ? (root.returning ? qsTr("Trackpad on: no mouse is connected") : qsTr("Trackpad on")) : root.other ? qsTr("Trackpad off") : qsTr("Trackpad off (Search turns it on)"));
        root.returning = false;
    }

    // No pointer is left: the trackpad comes back.
    property bool returning: false
    function back(): void {
        root.returning = true;
        root.setOff(false);
    }

    // The directory first, so that the file's first change is seen.
    Process {
        id: maker
        running: Mode.session
        command: ["mkdir", "-p", "--", root.directory]
        onRunningChanged: {
            if (!running)
                file.path = root.directory + "/touchpad-disabled-name";
        }
    }

    FileView {
        id: file
        printErrors: false
        watchChanges: true
        onLoaded: root.take(true)
        onLoadFailed: root.take(false)
        onFileChanged: reload()
    }

    FileView {
        id: list
        path: "/proc/bus/input/devices"
        blockLoading: true
        printErrors: false
    }

    Process {
        id: command
        // qmllint disable signal-handler-parameters
        onExited: code => {
            // qmllint enable signal-handler-parameters
            if (code !== 0) {
                root.returning = false;
                console.warn("grassfield: omarchy-device-touchpad failed (" + code + ")");
            }
            file.reload();
        }
    }

    // The kernel's notices, only while the trackpad is off.
    Process {
        running: root.off && Mode.session
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=input"]
        stdout: SplitParser {
            onRead: line => {
                if (/ (add|remove) /.test(line))
                    settle.restart();
            }
        }
    }
    Timer {
        id: settle
        interval: Tokens.motionNormal
        onTriggered: {
            const had = root.other;
            root.readDevices();
            if (root.off && had && !root.other)
                root.back();
        }
    }
}
