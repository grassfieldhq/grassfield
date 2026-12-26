pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui

// Two displays, their desktops, their windows and the apps, as services/WindowSets asks for them of Compositor, Screens, MainDisplay,
// Layouts and Apps (tests/shell/window_sets_service.sh). What it is asked to do is done to its own windows, and written in `calls`.
Singleton {
    id: root

    property var calls: []
    property int topologyRevision: 0
    readonly property var list: [{name: "OFF-1", model: "Built-in", x: 0, y: 0, width: 1920, height: 1080}, {name: "OFF-2", model: "Studio", x: 1920, y: 0, width: 1600, height: 900}]
    readonly property var names: ["OFF-1", "OFF-2"]
    readonly property string screenName: "OFF-1"
    readonly property bool described: true
    readonly property var displays: [{name: "OFF-1", make: "A", model: "Built-in", serial: "1"}, {name: "OFF-2", make: "B", model: "Studio", serial: "2"}]

    // {workspace id: display}, and what each display shows.
    property var desktops: ({1: "OFF-1", 2: "OFF-1", 3: "OFF-2"})
    property var shown: ({"OFF-1": 1, "OFF-2": 3})
    property var windows: []
    readonly property var toplevels: ({values: root.windows.map(w => w.handle)})
    property var tiles: ({})
    property bool canTile: true
    property bool canLayouts: true
    readonly property var installed: ({"web": "Web", "mail": "Mail", "files": "Files", "slow": "Slow"})

    component Handle: QtObject {
        property string appId: ""
        property string title: ""
        property var parent: null
        property bool fullscreen: false
    }
    Component {
        id: handle
        Handle {}
    }

    function add(address: string, app: string, desktop: int, box: var, more: var): var {
        const made = handle.createObject(root, Object.assign({appId: app, title: "Private title of " + address}, more ?? {}));
        const w = {address: address, handle: made, desktop: desktop, box: box, minimized: false, order: 0};
        for (const o of root.windows)
            o.order++;
        root.windows = root.windows.concat([w]);
        return w;
    }
    function of(toplevel: var): var {
        return root.windows.find(w => w.handle === toplevel) ?? null;
    }
    function at(address: string): var {
        return root.windows.find(w => w.address === address) ?? null;
    }
    function close(address: string): void {
        root.windows = root.windows.filter(w => w.address !== address);
    }
    function call(text: string): bool {
        root.calls = root.calls.concat([text]);
        return true;
    }

    // ---- Apps, Layouts ----
    function lookup(id: string): var {
        return root.installed[id] !== undefined ? {id: id} : null;
    }
    function launch(entry: var): void {
        root.call("launch " + entry.id);
    }
    function nameFor(id: string): string {
        return root.installed[id] ?? id;
    }
    function layoutOf(id: string): var {
        return id === "user-1" ? {id: id} : null;
    }

    // ---- Compositor ----
    function desktopsOn(screen: string, revision: int): var {
        return Object.keys(root.desktops).map(Number).filter(id => root.desktops[id] === screen).sort((a, b) => a - b).map((id, i) => ({id: id, active: root.shown[screen] === id, split: false, number: i + 1, appIds: []}));
    }
    function shownDesktopOn(screen: string, revision: int): var {
        return root.desktopsOn(screen, revision).find(d => d.active) ?? null;
    }
    function windowsAcross(screen: string): var {
        const s = root.list.find(o => o.name === screen);
        return root.windows.filter(w => !w.minimized && root.desktops[w.desktop] === screen).map(w => ({address: w.address, toplevel: w.handle, appId: w.handle.appId, title: w.handle.title, x: w.box.x - s.x, y: w.box.y - s.y, w: w.box.w, h: w.box.h, workspaceId: w.desktop, fullscreen: false, tags: []}));
    }
    function hyprlandToplevel(toplevel: var): var {
        const w = root.of(toplevel);
        return w ? {address: w.address, workspace: {id: w.minimized ? -98 : w.desktop}, lastIpcObject: {at: [w.box.x, w.box.y], size: [w.box.w, w.box.h], floating: true, focusHistoryID: w.order}} : null;
    }
    function addressOf(toplevel: var): string {
        return root.of(toplevel)?.address ?? "";
    }
    function windowScreenName(top: var): string {
        return root.desktops[root.at(top.address).desktop];
    }
    function isMinimized(toplevel: var): bool {
        return root.of(toplevel)?.minimized === true;
    }
    function isHidden(toplevel: var): bool {
        return false;
    }
    function nextSpaceId(): int {
        return Math.max(...Object.keys(root.desktops).map(Number)) + 1;
    }
    function refreshToplevels(): void {
    }
    function focusSpace(id: int): void {
        root.call("show " + id);
        root.shown = Object.assign({}, root.shown, {[root.desktops[id]]: id});
        root.topologyRevision++;
    }
    function unminimize(toplevel: var): void {
        const w = root.of(toplevel);
        w.minimized = false;
        w.desktop = root.shown[root.desktops[w.desktop]]; // back on the desktop its display shows
        root.call("restore " + root.addressOf(toplevel));
    }
    function toggleFullscreen(toplevel: var): void {
        toplevel.fullscreen = !toplevel.fullscreen;
        root.call("unfull " + root.addressOf(toplevel));
    }
    function moveToOutput(toplevel: var, screen: string): bool {
        root.of(toplevel).desktop = root.shown[screen];
        return root.call("output " + root.addressOf(toplevel) + " " + screen);
    }
    function moveToSpace(address: string, id: int): bool {
        const w = root.at(address);
        if (root.desktops[id] === undefined)
            root.desktops = Object.assign({}, root.desktops, {[id]: root.desktops[w.desktop]});
        w.desktop = id;
        root.topologyRevision++;
        return root.call("move " + address + " " + id);
    }
    function tile(toplevel: var, place: string): bool {
        root.tiles = Object.assign({}, root.tiles, {[root.addressOf(toplevel)]: {place: place}});
        return root.call("tile " + root.addressOf(toplevel) + " " + place);
    }
    function putInZone(toplevel: var, layout: string, zone: int, withAddress: string): bool {
        root.tiles = Object.assign({}, root.tiles, {[root.addressOf(toplevel)]: {layout: layout, zone: zone}});
        return root.call("zone " + root.addressOf(toplevel) + " " + layout + " " + zone + (withAddress !== "" ? " with " + withAddress : ""));
    }
    function setFrame(toplevel: var, box: var): bool {
        root.of(toplevel).box = box;
        return root.call("frame " + root.addressOf(toplevel) + " " + [box.x, box.y, box.w, box.h].join(","));
    }
    function activate(toplevel: var): void {
        root.call("activate " + root.addressOf(toplevel));
    }
}
