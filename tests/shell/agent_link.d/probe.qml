import QtQuick
import Quickshell
import Quickshell.Io
import qs.agent
import qs.notifications
import qs.platform
import qs.search
import qs.services

// The shell's side of Act under the real Quickshell (tests/shell/agent_link.sh drives it through `qs ipc` and grassfield-mcp). Loads
// AgentLink (IPC target agent), with a stand-in for the compositor's windows; the target "probe" sets the session's lock as shell.qml's
// Binding does, and says what the person sees.
ShellRoot {
    Component.onCompleted: {
        Steps.windows = fakeWindows;
        console.log("agent-probe: ready, agents " + (AgentLink.enabled ? "on" : "off"));
    }

    // Two windows of one app and one of another, put away. Their titles are here to be looked for where they must not be.
    QtObject {
        id: fakeWindows

        property bool canTile: true
        property bool canArrange: true
        property var toplevels: ({
                values: [
                    {
                        appId: "zqpaper",
                        title: "zqx secret one",
                        address: "a1",
                        workspace: {
                            monitor: {
                                name: "DP-1"
                            }
                        }
                    },
                    {
                        appId: "zqpaper",
                        title: "zqx secret two",
                        address: "a2",
                        workspace: {
                            monitor: {
                                name: "DP-2"
                            }
                        }
                    },
                    {
                        appId: "zqmail",
                        title: "zqx secret three",
                        address: "b1",
                        workspace: null
                    }
                ]
            })
        property var calls: []

        function addressOf(top: var): string {
            return top.address;
        }
        function toplevelByAddress(address: string): var {
            return toplevels.values.find(t => t.address === address) ?? null;
        }
        function isMinimized(top: var): bool {
            return top.address === "b1";
        }
        function tile(top: var, place: string): bool {
            calls.push("tile " + top.address + " " + place);
            return true;
        }
        function arrange(top: var, layout: string): bool {
            calls.push("arrange " + top.address + " " + layout);
            return true;
        }
        function minimize(top: var): bool {
            calls.push("minimize " + top.address);
            return true;
        }
    }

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

        // How long the person has to answer.
        function patience(ms: int): string {
            Agreement.waitMs = ms;
            return "ok";
        }

        // Another popup opens, or the open one closes ("").
        function popup(kind: string): string {
            if (kind === "")
                Popups.close();
            else
                Popups.openCentered(kind, {}, "");
            return "ok";
        }

        // The window at `address` closes.
        function gone(address: string): string {
            fakeWindows.toplevels = {
                values: fakeWindows.toplevels.values.filter(t => t.address !== address)
            };
            return "ok";
        }

        // Presses the button of the shell's entry in In Progress.
        function press(unused: string): string {
            return String(MenuBridge.ongoingAction(Object.keys(MenuBridge.own)[0] ?? "", "stop"));
        }

        // What the person sees: the popup open, the entries of In Progress, whether Calm is on, and what was done to the windows.
        function sees(): string {
            return JSON.stringify({
                popup: Popups.kind,
                entries: Object.values(MenuBridge.ongoing.items).map(i => ({
                            title: i.title,
                            subtitle: i.subtitle,
                            app: i.app,
                            actions: i.actions
                        })),
                calm: Notifications.calm,
                windows: fakeWindows.calls
            });
        }
    }
}
