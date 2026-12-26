pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.lib
import qs.services
import "AgentLink.js" as Logic

// The channel of Act (ADR-0094 D-6; docs/specs/act.md): the person's own agent runs packaging/bin/grassfield-mcp, which asks here with
// `agent open <id> <socket>`; the answer comes at once: "accepted", "off" (the switch, off by default), "locked", "busy" (enough of
// them are open) or "refused" (not a request of the program's form). Accepted, the shell connects to the program's one-time socket,
// reads who asks, and answers one request per line from a closed list. The channel ends with either side, when the switch is turned off
// and when the session locks. What is asked and answered is never logged.
Singleton {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") ?? ""
    readonly property bool enabled: Settings.agentsEnabled
    // The open channels (Channel below).
    property var channels: []

    // The tools: name -> (args, channel) => the answer, an object, or a word of docs/specs/act.md for a refusal.
    readonly property var tools: ({
        read_desktop: () => Desktop.states()
    })

    // One request of `channel`, answered with a line.
    function answer(channel: var, asked: var): string {
        if (SessionState.refuses("agent"))
            return Logic.error(asked.n, "locked");
        if (!Object.prototype.hasOwnProperty.call(root.tools, asked.tool))
            return Logic.error(asked.n, "unknown");
        const value = root.tools[asked.tool](asked.args, channel);
        return typeof value === "string" ? Logic.error(asked.n, value) : Logic.result(asked.n, value);
    }

    function closeAll(): void {
        for (const c of root.channels)
            c.end();
    }

    onEnabledChanged: if (!root.enabled)
        root.closeAll()

    Connections {
        target: SessionState
        function onLockedChanged(): void {
            if (SessionState.locked)
                root.closeAll();
        }
    }

    // One per request, destroyed when it ends, as the screen-sharing picker's (SharePicker.qml says why). Quickshell 0.3.2's Socket must
    // not be closed from inside its own signals (tests/ci/socket_errors.py): what a signal decides is done in a later turn.
    component Channel: Socket {
        id: sock

        required property string requestId
        // Who asks, by its own word; "" before its first line, then never "" (`greeted`).
        property string name: ""
        property bool greeted: false
        property bool over: false
        property string buffer: ""

        function end(): void {
            if (over)
                return;
            over = true;
            buffer = "";
            root.channels = root.channels.filter(c => c !== sock);
            if (greeted)
                console.info("grassfield: agent channel closed, " + root.channels.length + " open");
            Qt.callLater(sock.drop);
        }

        function drop(): void {
            sock.connected = false;
            Qt.callLater(() => sock.destroy());
        }

        function lost(): void {
            if (!sock.connected)
                sock.end();
        }

        function reply(line: string): void {
            sock.write(line + "\n");
            sock.flush();
        }

        function received(data: string): void {
            if (over)
                return;
            const got = Logic.split(buffer + data);
            if (got === null) {
                end();
                return;
            }
            buffer = got.rest;
            for (const line of got.lines) {
                if (over)
                    return;
                take(line);
            }
        }

        function take(line: string): void {
            if (!greeted) {
                const who = Logic.hello(line, requestId);
                if (who === null) {
                    end();
                    return;
                }
                greeted = true;
                name = who.name;
                deadline.stop();
                console.info("grassfield: agent channel open, " + root.channels.length + " open");
                reply(Logic.ready());
                return;
            }
            const asked = Logic.request(line);
            if (asked === null)
                end();
            else
                reply(root.answer(sock, asked));
        }

        // The connection and the first line within 2 s.
        readonly property Timer deadline: Timer {
            interval: 2000
            running: true
            onTriggered: sock.end()
        }

        parser: SplitParser {
            splitMarker: ""
            onRead: data => sock.received(data)
        }
        onConnectedChanged: Qt.callLater(sock.lost)
        Component.onCompleted: {
            sock.error.connect(() => Qt.callLater(sock.lost));
            sock.connected = true;
        }
    }

    Component {
        id: channelComponent
        Channel {}
    }

    IpcHandler {
        target: "agent"

        // The request of packaging/bin/grassfield-mcp (security.md "IPC surface"). It runs nothing and answers nothing about the session but
        // these words; the switch comes first, so that a session without agents says nothing else.
        function open(id: string, socket: string): string {
            if (!root.enabled)
                return "off";
            if (SessionState.refuses("agent"))
                return "locked";
            if (!Logic.validOpen(id, socket, root.runtimeDir)) {
                console.info("grassfield: agent request refused: not the program's form");
                return "refused";
            }
            if (root.channels.length >= Logic.MAX_CHANNELS)
                return "busy";
            const channel = channelComponent.createObject(root, {
                requestId: id,
                path: socket
            });
            root.channels = root.channels.concat([channel]);
            return "accepted";
        }

        // Test hook: the open channels.
        function status(): string {
            if (!Mode.dev)
                return Mode.refused;
            return JSON.stringify({enabled: root.enabled, channels: root.channels.map(c => ({name: c.name, greeted: c.greeted}))});
        }
    }
}
