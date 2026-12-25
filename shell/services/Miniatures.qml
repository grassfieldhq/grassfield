pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.lib
import qs.platform
import "ClipboardLogic.js" as ClipboardLogic
import "MiniaturesLogic.js" as Logic

// Live Miniature (cahier R-6.14.9, ADR-0079 section 4.2; docs/specs/window-tools.md § 2): which windows have one, at most
// miniature.maxOpen, and where each is. The Window menu, the capsule's menu and Search open and close them; shell/miniature draws
// them. Nothing is stored: a miniature goes with its window, and with the shell. While the session is locked none shows and none
// reads its window (`paused`); they come back after it. A window hidden from captures is refused.
Singleton {
    id: root

    // The miniatures (MiniatureEntry), the oldest first, those that are leaving included; the ones that stay.
    property var items: []
    readonly property var open: root.items.filter(m => !m.leaving)
    readonly property bool paused: SessionState.locked

    // A part of `toplevel` is to be chosen with a frame (shell/miniature/PartPickerHost).
    signal partRequested(var toplevel)

    readonly property var least: ({w: Tokens.miniatureWidthMin, h: Tokens.miniatureHeightMin})

    component MiniatureEntry: QtObject {
        id: entry

        property var toplevel: null
        // The window's size, and the part of it that shows ({x, y, w, h} in fractions of the window; null: the whole of it).
        property real windowWidth: 0
        property real windowHeight: 0
        property var part: null
        // Its longer side, its size, its place on its display.
        property real side: Tokens.miniatureSide
        readonly property var size: Logic.sizeFor(entry.windowWidth, entry.windowHeight, entry.part, entry.side, root.least)
        property var at: ({x: 0, y: 0})
        property string screenName: ""
        // Closed: its picture stops first, then it fades, then it goes (docs/specs/window-tools.md WT12).
        property bool leaving: false
        readonly property Timer gone: Timer {
            running: entry.leaving
            interval: Appearance.duration(Tokens.motionFast) + Tokens.focusReturnReleaseHoldMs
            onTriggered: root.remove(entry)
        }
    }
    Component {
        id: entryComponent
        MiniatureEntry {}
    }

    function entryOf(toplevel: var): var {
        return root.open.find(m => m.toplevel === toplevel) ?? null;
    }

    function nameOf(toplevel: var): string {
        return !toplevel ? "" : toplevel.title !== "" ? toplevel.title : Apps.nameFor(toplevel.appId);
    }

    // ---- opening and closing ----

    // Opens one of `toplevel`: of `part`, or of the whole of it (null). One it has already takes the part instead.
    function show(toplevel: var, part: var): void {
        root.ask(toplevel, () => root.add(toplevel, part));
    }

    function choosePart(toplevel: var): void {
        root.ask(toplevel, () => root.partRequested(toplevel));
    }

    function add(toplevel: var, part: var): void {
        const entry = root.entryOf(toplevel);
        if (entry) {
            root.reshape(entry, () => entry.part = Logic.validPart(part));
            return;
        }
        const top = Compositor.hyprlandToplevel(toplevel);
        const box = top && top.lastIpcObject && top.lastIpcObject.size ? top.lastIpcObject.size : [0, 0];
        const name = top ? Compositor.windowScreenName(top) : "";
        const made = entryComponent.createObject(root, {
            toplevel: toplevel,
            part: Logic.validPart(part),
            windowWidth: box[0],
            windowHeight: box[1],
            screenName: root.displayNamed(name)
        });
        const taken = root.open.filter(m => m.screenName === made.screenName).map(m => ({x: m.at.x, y: m.at.y, w: m.size.w, h: m.size.h}));
        made.at = Logic.restPlace(made.size, root.displayOf(made), root.keptOf(made), taken, Tokens.spacingLg);
        root.items = root.items.concat([made]);
    }

    function close(entry: var): void {
        if (entry)
            entry.leaving = true;
    }

    function closeAll(): void {
        root.open.forEach(m => root.close(m));
    }

    function remove(entry: var): void {
        root.items = root.items.filter(m => m !== entry);
        // After the change has gone round: its window reads it until then.
        Qt.callLater(() => entry.destroy());
    }

    // The window comes forward, wherever it is, with its tile group (the click on a miniature).
    function bringForward(entry: var): void {
        if (!SessionState.refuses("miniature") && entry && entry.toplevel)
            Compositor.activateWithGroup(entry.toplevel);
    }

    // Whether `toplevel` may have one, answered by Hyprland: `then` runs when it may.
    function ask(toplevel: var, then: var): void {
        if (SessionState.refuses("miniature") || !toplevel)
            return;
        if (root.open.length >= Tokens.miniatureMaxOpen && !root.entryOf(toplevel)) {
            root.refuse(qsTr("%n live miniature(s) are open", "", root.open.length), qsTr("Close one of them, then try again."));
            return;
        }
        Compositor.askHiddenFromCaptures(toplevel, hidden => {
            if (SessionState.refuses("miniature") || !root.stillThere(toplevel))
                return;
            if (hidden || ClipboardLogic.isProtectedClass(toplevel.appId, Clipboard.protectedClasses || []))
                root.refuse(qsTr("“%1” can’t have a live miniature").arg(root.nameOf(toplevel)), qsTr("This window is hidden from screen captures."));
            else
                then();
        });
    }

    // Said once the menu that asked has closed: a notice is a popup too.
    function refuse(title: string, message: string): void {
        Qt.callLater(() => Popups.notice(title, message, "display"));
    }

    function stillThere(toplevel: var): bool {
        return toplevel && Compositor.toplevels ? Compositor.toplevels.values.indexOf(toplevel) >= 0 : false;
    }

    // A window that closes takes its miniature with it.
    Connections {
        target: Compositor.toplevels

        function onValuesChanged(): void {
            root.open.filter(m => !root.stillThere(m.toplevel)).forEach(m => root.close(m));
        }
    }

    // ---- places ----

    // `name` when that display is there, else the active one, else any.
    function displayNamed(name: string): string {
        return [name, Compositor.activeScreenName].find(n => Screens.names.indexOf(n) >= 0) ?? Screens.names[0] ?? "";
    }

    function screenOf(entry: var): var {
        return Screens.list.find(s => s.name === entry.screenName) ?? null;
    }

    function displayOf(entry: var): var {
        const screen = root.screenOf(entry);
        return screen ? {w: screen.width, h: screen.height} : {w: 0, h: 0};
    }

    // What the menu bar and the Dock keep of its display.
    function keptOf(entry: var): var {
        const dock = Settings.dockFootprintFor(entry.screenName, false);
        return {left: dock.left, right: dock.right, bottom: dock.bottom, top: Tokens.menubarHeight};
    }

    function moveTo(entry: var, x: real, y: real): void {
        entry.at = Logic.clampPlace({x: x, y: y}, entry.size, root.displayOf(entry), root.keptOf(entry), Tokens.spacingLg);
    }

    // `change` changes its size: the corner nearest to the display's stays where it is.
    function reshape(entry: var, change: var): void {
        const before = entry.size;
        change();
        const at = Logic.placeAfterResize(entry.at, before, entry.size, root.displayOf(entry));
        root.moveTo(entry, at.x, at.y);
    }

    // Larger (`steps` > 0) or smaller by steps of miniature.sideStep.
    function grow(entry: var, steps: real): void {
        root.reshape(entry, () => entry.side = Logic.clampSide(entry.side + steps * Tokens.miniatureSideStep, Tokens.miniatureSideMin, Tokens.miniatureSideMax));
    }

    // The window has another size (its picture says so).
    function windowResized(entry: var, w: real, h: real): void {
        if (w > 0 && h > 0 && Math.abs(w / h - entry.windowWidth / Math.max(1, entry.windowHeight)) > 0.001) {
            root.reshape(entry, () => {
                entry.windowWidth = w;
                entry.windowHeight = h;
            });
        }
    }

    // Let go with the pointer at (x, y), layout coordinates, held at `grip` {x, y} of its corner: on another display it goes there.
    function dropped(entry: var, x: real, y: real, grip: var): void {
        const screen = Screens.list.find(s => x >= s.x && x < s.x + s.width && y >= s.y && y < s.y + s.height);
        if (!screen || screen.name === entry.screenName)
            return;
        entry.screenName = screen.name;
        root.moveTo(entry, x - screen.x - grip.x, y - screen.y - grip.y);
    }

    // A display that went away gives its miniatures to the active one; a new size keeps them on it.
    Connections {
        target: Screens

        function onListChanged(): void {
            for (const entry of root.open) {
                if (Screens.names.length === 0)
                    return;
                entry.screenName = root.displayNamed(entry.screenName);
                root.moveTo(entry, entry.at.x, entry.at.y);
            }
        }
    }
}
