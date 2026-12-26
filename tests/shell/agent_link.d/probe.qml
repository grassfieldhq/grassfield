import QtQuick
import Quickshell
import Quickshell.Io
import qs.agent
import qs.notifications
import qs.services

// The shell's side of Act under the real Quickshell (tests/shell/agent_link.sh drives it through `qs ipc` and grassfield-mcp). Loads
// AgentLink (IPC target agent); the target "probe" sets the session's lock as shell.qml's Binding does.
ShellRoot {
    Component.onCompleted: console.log("agent-probe: ready, agents " + (AgentLink.enabled ? "on" : "off"))

    IpcHandler {
        target: "probe"

        function lock(on: string): string {
            SessionState.locked = on === "on";
            return "ok";
        }

        function calm(on: string): string {
            Notifications.setCalm(on === "on");
            return "ok";
        }

        // The shell's side of every channel ends, as when it restarts.
        function end(unused: string): string {
            AgentLink.closeAll();
            return "ok";
        }
    }
}
