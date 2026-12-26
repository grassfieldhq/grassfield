pragma Singleton
import QtQuick
import Quickshell
import qs.platform

// The compositor and the launches of tests/shell/connect_resume.sh: run.py makes SessionResume.qml of the staged shell read this
// singleton where it reads Compositor and starts a program. Desktops 1 and 2 are on OFF-1 at first, 1 shown.
Singleton {
    id: root

    property int topologyRevision: 1
    readonly property string focusedScreenName: "OFF-1"
    property var spaces: [1, 2]
    property int shown: 1
    property var toplevels: ({values: []})
    // What was started, in order.
    property var started: []
    // [title, desktop] of what was moved.
    property var moved: []

    signal desktopAdded(int id)

    component Window: QtObject {
        property string appId
        property string title
        property int space
    }
    Component {
        id: window
        Window {}
    }

    function desktopsOn(screen: string, revision: int): var {
        return screen === "OFF-1" ? root.spaces.map((id, i) => ({id: id, number: i + 1, split: false, active: id === root.shown, appIds: []})) : [];
    }
    function spaceOf(toplevel: var): int {
        return toplevel.space;
    }
    function pidOf(toplevel: var): int {
        return 4242;
    }
    function hyprlandToplevel(toplevel: var): var {
        return toplevel;
    }
    function nextSpaceId(): int {
        return Math.max(...root.spaces) + 1;
    }
    function moveToplevelToSpace(toplevel: var, id: int): void {
        root.moved = root.moved.concat([[toplevel.title, id]]);
        toplevel.space = id;
        if (root.spaces.indexOf(id) < 0) {
            root.spaces = root.spaces.concat([id]);
            root.desktopAdded(id);
            Compositor.desktopAdded(id); // Desktops hears the real one
            root.topologyRevision++;
        }
    }
    // A window opens, on the desktop shown.
    function open(appId: string, title: string, space: int): void {
        root.toplevels = {values: root.toplevels.values.concat([window.createObject(root, {appId: appId, title: title, space: space || root.shown})])};
        root.topologyRevision++;
    }

    function launch(entry: var): void {
        root.started = root.started.concat([["launch", entry.id]]);
    }
    function openDetached(argv: var): void {
        root.started = root.started.concat([argv]);
    }
    function runCommands(entry: var, commands: var): void {
        root.started = root.started.concat(commands);
    }
}
