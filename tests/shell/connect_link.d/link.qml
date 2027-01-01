pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Grassfield.Ui
import qs.notifications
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

    // A notification as Quickshell gives it, that names an application of this computer.
    component Notice: QtObject {
        property int id: 7
        property bool tracked: false
        property string appName: "Viewer"
        property string appIcon: ""
        property string summary: "A picture"
        property string body: ""
        property var actions: []
        property int urgency: NotificationUrgency.Normal
        property real expireTimeout: -1
        property string image: ""
        property bool resident: true
        property string desktopEntry: "org.grassfield.Preview"
        property bool hasInlineReply: false
        property string inlineReplyPlaceholder: ""
        property var hints: ({})

        signal closed(int reason)
    }
    Component {
        id: maker

        Notice {}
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

    // The files held in the menu bar (HeldFiles), as their item says them.
    function held(): var {
        const item = MenuBridge.ongoing.items[HeldFiles.entry];
        return {paths: HeldFiles.paths.length, text: item?.text ?? "", actions: (item?.actions ?? []).map(a => a.id), subtitle: item?.subtitle ?? ""};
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
        case "authorizing":
            SessionState.authorizing = what[1];
            break;
        case "notice":
            Notifications.accept(maker.createObject(root, {id: what[1], hints: what[2]}));
            break;
        // Stability audit ST-C12: what is asked with a callback, and how long it may wait.
        case "limit":
            Connect.answerSeconds = what[1];
            break;
        case "people":
            Connect.people(what[1], found => console.log("ANSWER people " + JSON.stringify(found)));
            break;
        case "page":
            Connect.sendPage(what[1], what[2], error => console.log("ANSWER page " + JSON.stringify(error)));
            break;
        case "hold":
            HeldFiles.hold(what[1]);
            break;
        case "held":
            MenuBridge.ongoingAction(HeldFiles.entry, what[1]);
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
                locked: Connect.helperLocked,
                held: root.held(),
                senders: Notifications.history.map(e => [e.origin, Notifications.senderEntry(e.key)?.id ?? ""]),
                messages: Apps.listed().some(e => e.id === "org.grassfield.Messages"),
                others: Apps.listed().map(e => e.id).filter(id => id !== "org.grassfield.Messages")
            });
            if (now === root.seen)
                return;
            root.seen = now;
            console.log("SEEN " + now);
        }
    }
}
