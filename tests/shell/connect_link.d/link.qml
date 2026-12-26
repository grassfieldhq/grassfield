pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import qs.overlay
import qs.platform
import qs.services

// The shell's side of tests/shell/connect_link.sh: every 100 ms it writes what the shell sees and shows ("SEEN {json}"), and does what
// run.py asks of it through the file named by CONNECT_FAKE ("do": one JSON array a line).
ShellRoot {
    id: root

    property int done: 0
    property string seen: ""

    Window {
        id: win

        visible: true
        width: 420
        height: 900

        QuickSettings {
            id: quick
            x: 20
            y: 20
        }
    }

    TestCase {
        id: input

        name: "input"
        when: false
    }

    function each(item: var, out: var): var {
        for (const c of item.children) {
            if (!c.visible)
                continue;
            out.push(c);
            root.each(c, out);
        }
        return out;
    }
    // The rows of the opened detail: [text, trailing, enabled].
    function rows(): var {
        return root.each(quick, []).filter(i => i.trailingIcon !== undefined && i.text !== undefined);
    }
    function tile(): var {
        return root.each(quick, []).find(i => i.title === "Connect" && i.cols === 2) || null;
    }

    function act(what: var): void {
        switch (what[0]) {
        case "open":
            quick.open("connect");
            break;
        case "press":
            const row = root.rows().filter(r => r.text === what[1])[what[2] || 0];
            input.mouseClick(row);
            break;
        case "ongoing":
            MenuBridge.ongoingAction(what[1], what[2]);
            break;
        case "lock":
            SessionState.locked = what[1];
            break;
        case "quit":
            Qt.quit();
        }
    }

    Process {
        id: reader
        command: ["cat", Quickshell.env("CONNECT_FAKE") + "/do"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l !== "");
                while (root.done < lines.length)
                    root.act(JSON.parse(lines[root.done++]));
            }
        }
    }

    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            reader.running = true;
            const t = root.tile();
            const now = JSON.stringify({
                connected: Connect.connected,
                devices: Connect.devices,
                ready: Connect.clipboardReady,
                last: Connect.last,
                ongoing: Object.values(MenuBridge.ongoing.items).map(o => [o.title, o.source || ""]),
                tile: t ? t.subtitle : null,
                expanded: quick.expanded,
                rows: quick.expanded === "connect" ? root.rows().map(r => [r.text, r.trailing, r.enabled]) : [],
                locked: Connect.helperLocked
            });
            if (now === root.seen)
                return;
            root.seen = now;
            console.log("SEEN " + now);
        }
    }
}
