pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.lib
import qs.services // layering-exception: GF-087
import "PanelRotation.js" as Logic

// The picture turns when the computer turns (a 2-in-1 held as a tablet; Settings > Displays, displays.autoRotate, off by default; ADR-0095).
// Only while the setting is on, `monitor-sensor` (iio-sensor-proxy's own reader, on D-Bus) says how the computer is held; the built-in
// panel, its touch screen and its pen take that turn when it is the only display on. Rotation Lock (Quick Settings,
// displays.rotationLocked) keeps the picture as it is. Off again, the panel goes back to how Settings has it. Event-driven: the
// sensor speaks only when the computer turned. (Not "Rotation": QtQuick has a type of that name, which the consumers would get.)
Singleton {
    id: root

    // Set by shell.qml once the settings are read.
    property bool ready: false
    readonly property bool wanted: root.ready && Settings.autoRotate && !Mode.dev
    // The sensor is there and speaks: what Quick Settings' tile needs.
    property bool present: false
    readonly property bool available: root.wanted && root.present
    property string orientation: ""
    // The turn this shell gave the panel, -1 while it is as Settings has it, and that one.
    property int turn: -1
    property int home: 0

    function panel(): var {
        return Logic.panel(Hyprland.monitors.values.map(m => m.lastIpcObject));
    }

    function send(monitor: var, turn: int): bool {
        const request = Logic.request(monitor, turn);
        if (request === "")
            return false;
        Hyprland.dispatch(request);
        settled.restart();
        return true;
    }

    function follow(): void {
        // Not under the lock: Hyprland gives a lock screen that is up no new size, and it would be drawn squeezed. It turns as it opens.
        if (!root.available || Settings.rotationLocked || SessionState.locked || root.orientation === "")
            return;
        const turn = Logic.TURNS[root.orientation];
        const monitor = root.panel();
        if (monitor === null || turn === (root.turn >= 0 ? root.turn : monitor.transform))
            return;
        if (root.turn < 0)
            root.home = monitor.transform;
        if (root.send(monitor, turn))
            root.turn = turn;
    }

    // Back to how Settings has the panel.
    function goHome(): void {
        const monitor = root.panel();
        if (root.turn >= 0 && root.turn !== root.home && monitor !== null)
            root.send(monitor, root.home);
        root.turn = -1;
    }

    // Hyprland says nothing of a turn: the monitors are asked for again once it is done (the Displays pane, the panels' places).
    Timer {
        id: settled
        interval: 400
        onTriggered: {
            if (Hyprland.monitors.values.length > 0)
                Hyprland.refreshMonitors();
        }
    }

    onAvailableChanged: root.available ? root.follow() : root.goHome()
    onOrientationChanged: root.follow()

    Connections {
        target: Settings

        function onRotationLockedChanged(): void {
            root.follow();
        }
    }

    Connections {
        target: SessionState

        function onLockedChanged(): void {
            root.follow();
        }
    }

    // A config reload takes the panel back to its line in displays.conf: the turn it had is given again, locked or not.
    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "configreloaded" && root.available && root.turn >= 0)
                root.send(root.panel(), root.turn);
        }
    }

    Process {
        running: root.wanted
        command: ["monitor-sensor", "--accel"]
        stdout: SplitParser {
            onRead: line => {
                const said = Logic.readLine(line);
                if (said === null)
                    return;
                root.orientation = said.orientation;
                root.present = said.present;
            }
        }
        onExited: {
            root.present = false;
            root.orientation = "";
        }
    }
}
