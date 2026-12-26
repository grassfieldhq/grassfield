pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.platform
import qs.platform.shortcuts
import "PointerMarksLogic.js" as Logic

// The pointer's marks (ADR-0066 slices D1 and A11, ADR-0079 section 5; docs/specs/capture-suite.md § 3.4), which
// shell/osd/PointerMarksWindow.qml draws. Nothing is asked for and nothing shows while the session is locked (the plugin says nothing
// then either).
// Show Clicks: whether the plugin is asked where the clicks are, and the places it says: while a recording runs with
// capture.showClicks on, or all the time with accessibility.showClicks on.
// Find Pointer: a shake (the plugin's report, accessibility.findPointer), the key or Search closes a ring on the pointer.
Singleton {
    id: root

    // Without the plugin's capability the choice is not offered anywhere (ADR-0066 D-8).
    readonly property bool canShowClicks: PointerReports.canClicks
    readonly property bool clicksOn: root.canShowClicks && Logic.clicksWanted(Settings.showClicks, Settings.captureShowClicks, CaptureState.recording, SessionState.locked)
    readonly property bool shakeOn: PointerReports.canShake && Logic.shakeWanted(Settings.findPointer, SessionState.locked)

    // A pointer button was pressed there (layout coordinates).
    signal clicked(real x, real y)

    // The ring of Find Pointer shows, round the place `findAt` ({x, y}, layout coordinates). `finds` counts them: a new one while the
    // ring shows closes it again.
    property bool finding: false
    property var findAt: null
    property int finds: 0
    // The key or Search waits for the pointer's place; one request at a time.
    property bool findWanted: false
    property bool asking: false

    // The key and Search: Hyprland says where the pointer is (no plugin needed).
    function find(): void {
        if (SessionState.locked)
            return;
        root.findWanted = true;
        root.locate();
    }

    // The ring goes with the pointer while it shows: the window asks at each frame.
    function follow(): void {
        if (root.finding)
            root.locate();
    }

    function findEnded(): void {
        root.finding = false;
        root.findAt = null;
    }

    function locate(): void {
        if (root.asking)
            return;
        root.asking = true;
        PointerReports.ask(at => {
            root.asking = false;
            const wanted = root.findWanted;
            root.findWanted = false;
            if (!at || SessionState.locked)
                return;
            if (wanted)
                root.found(at);
            else if (root.finding)
                root.findAt = at;
        });
    }

    function found(at: var): void {
        root.findAt = at;
        root.finding = true;
        root.finds++;
    }

    Binding {
        target: PointerReports
        property: "clicks"
        value: root.clicksOn
    }

    Binding {
        target: PointerReports
        property: "shake"
        value: root.shakeOn
    }

    Connections {
        target: PointerReports

        function onClicked(x: real, y: real): void {
            if (root.clicksOn)
                root.clicked(x, y);
        }

        function onShaken(x: real, y: real): void {
            if (root.shakeOn)
                root.found({x: x, y: y});
        }
    }

    Connections {
        target: SessionState

        function onLockedChanged(): void {
            root.findWanted = false;
            root.findEnded();
        }
    }

    IpcHandler {
        target: "pointer"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        // Super+Alt+9 (bindings.lua): a ring closes on the pointer.
        function find(): void {
            root.find();
        }
    }
}
