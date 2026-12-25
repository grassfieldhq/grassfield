pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland // layering-exception: ADR-0021 security
import Quickshell.Io
import "../../platform/InputSource.js" as Sources

// The keyboard layout in use while the session is locked (the audit of 2026-12-24, A3-19): with two layouts or more the lock shows its
// code beside the field ("FR", "US", the menu bar's label), so a password typed on the wrong one is not a mystery, and a click takes
// the next one. Asks Hyprland once per lock and at each layout event; two fixed commands, nothing typed reaches them. Display
// only: nothing here can lock, unlock or keep the lock from engaging; without an answer nothing shows.
Scope {
    id: root

    // The session is locked: only then is anything asked.
    property bool wanted: false
    property var sources: []
    property int index: -1
    // xkb's English names of the layouts, by which Hyprland names the one in use.
    readonly property var names: Sources.parseNames(rules.text())
    readonly property string label: root.sources.length > 1 && root.index >= 0 && root.index < root.sources.length ? Sources.label(root.sources[root.index], root.sources) : ""

    onWantedChanged: root.ask()

    function ask(): void {
        if (!root.wanted)
            return;
        query.running = false;
        query.running = true;
    }

    function next(): void {
        if (root.wanted && root.sources.length > 1)
            step.running = true;
    }

    function read(text: string): void {
        const list = Sources.parseDevices(text);
        root.index = list.length > 0 ? Sources.activeIndex(list, root.names, Sources.parseActive(text), root.index) : -1;
        root.sources = list;
    }

    Process {
        id: query
        command: ["timeout", "-k", "1", "3", "hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: root.read(text)
        }
    }

    Process {
        id: step
        command: ["timeout", "-k", "1", "3", "hyprctl", "switchxkblayout", "all", "next"]
    }

    FileView {
        id: rules
        path: "/usr/share/X11/xkb/rules/base.lst"
        blockLoading: true
        printErrors: false
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "activelayout")
                root.ask();
        }
    }
}
