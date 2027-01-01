pragma Singleton
pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui
import "../lib/WindowSets.js" as Sets
import "../lib/WirelessOutput.js" as WirelessOutput
import "../platform/Minimized.js" as Minimized

// Mise en place (cahier R-6.14.9, ADR-0079 section 4.3; docs/specs/window-tools.md § 3): the person's sets of apps and where each one
// goes. Saved from the windows on the desktops, kept in grassfield.json (`windows.sets`: apps and places only), opened again from
// Search or the Overview (overlay/WindowSetsPanel): the windows already open are used first, the apps that miss one are started
// through Apps.launch, and each window goes to its place as it comes. An app that brings no window in windowSet.appWait is left aside
// and named in the Feed. Nothing opens by itself, and an opening ends when the session locks.
Singleton {
    id: root

    readonly property var sets: Settings.windowSets
    readonly property bool canAdd: Sets.canAdd(root.sets)

    // The set `name` opened without these apps (their names, one line).
    signal leftAside(string name, string apps)

    // ---- what is on the desktops ----

    // The displays, the main one first: {name, label, identity, area (the display below the menu bar), all, desktops, shown}.
    function screensNow(): var {
        const main = MainDisplay.screenName;
        const list = Screens.list.slice().sort((a, b) => (b.name === main ? 1 : 0) - (a.name === main ? 1 : 0));
        return list.map(s => {
            const all = Compositor.desktopsOn(s.name, Compositor.topologyRevision).filter(d => !d.split);
            return {
                name: s.name,
                label: WirelessOutput.is(s.name) ? qsTranslate("AppMenuModel", "Wireless Display") : s.model || s.name,
                identity: MainDisplay.described && !WirelessOutput.is(s.name) ? DisplayRole.keyOf(MainDisplay.displays, s.name) : s.name,
                area: {x: s.x, y: s.y + Tokens.menubarHeight, w: s.width, h: s.height - Tokens.menubarHeight},
                all: all,
                desktops: all.map(d => d.id)
            };
        });
    }

    // The desktop entry id of a window's app, "" for an app that could not be started again.
    function appOf(toplevel: var): string {
        const entry = toplevel && toplevel.appId ? Apps.lookup(toplevel.appId) : null;
        return entry ? String(entry.id) : "";
    }

    // The windows a set can hold: on a desktop that is not a Split View, of an app that can be started again, no dialog of another
    // window; the one at the back first. {key, toplevel, app, name, where, shown, place (as WindowSets.js keeps it)}.
    function windowsNow(): var {
        const out = [];
        const screens = root.screensNow();
        for (const s of screens) {
            for (const w of Compositor.windowsAcross(s.name)) {
                const at = s.desktops.indexOf(w.workspaceId);
                const app = at >= 0 && w.toplevel && !w.toplevel.parent ? root.appOf(w.toplevel) : "";
                if (app === "")
                    continue;
                const key = Minimized.normalizeAddress(w.address);
                const top = Compositor.hyprlandToplevel(w.toplevel);
                const desktop = Desktops.labelOf(s.all[at]);
                const box = {x: s.area.x + w.x, y: s.area.y - Tokens.menubarHeight + w.y, w: w.w, h: w.h};
                out.push({
                    key: key,
                    toplevel: w.toplevel,
                    app: app,
                    name: Apps.nameFor(w.toplevel.appId),
                    where: screens.length > 1 ? qsTr("%1, %2", "a desktop, then its display").arg(desktop).arg(s.label) : desktop,
                    shown: s.all[at].active,
                    order: top && top.lastIpcObject && top.lastIpcObject.focusHistoryID !== undefined ? top.lastIpcObject.focusHistoryID : 0,
                    place: Object.assign({app: app, display: s.identity, desktop: at + 1, frame: Sets.frameOf(box, s.area)}, TilingLink.tiles[key] ?? Sets.joinedPlace(TilingLink.joined, key))
                });
            }
        }
        return out.sort((a, b) => b.order - a.order).slice(-Sets.MAX_WINDOWS);
    }

    // What windowsNow reads is asked again of Hyprland and of the plugin.
    function refresh(): void {
        Compositor.refreshToplevels();
        TilingLink.refresh();
    }

    // The app names of a set, each once, the front one first.
    function appsOf(set: var): string {
        const names = set.windows.map(w => Apps.nameFor(w.app)).reverse();
        return root.listed(names);
    }

    function listed(names: var): string {
        return Qt.locale().createSeparatedList(names.filter((n, i) => names.indexOf(n) === i));
    }

    // ---- the list ----

    function suggestedName(): string {
        return Sets.freeName(root.sets, qsTr("Mise en Place %1"));
    }

    // Keeps `windows` (of windowsNow) as a new set.
    function save(name: string, windows: var): bool {
        const next = Sets.added(root.sets, name, windows.map(w => w.place), qsTranslate("WindowSets", "%1 %2"), Tokens.overviewDesktopNameMax);
        if (next === root.sets)
            return false;
        Settings.setWindowSets(next);
        return true;
    }

    function rename(id: string, name: string): void {
        const next = Sets.renamed(root.sets, id, name, qsTranslate("WindowSets", "%1 %2"), Tokens.overviewDesktopNameMax);
        Settings.setWindowSets(next);
        const set = Sets.find(next, id);
        if (set !== null)
            SessionConfig.renameCommands({["windowset." + id]: qsTranslate("BuiltinCommands", "Mise en Place: %1").arg(set.name)});
    }

    // The keys of its command in Search go with it: a later set may get its id.
    function remove(id: string): void {
        Settings.setWindowSets(Sets.removed(root.sets, id));
        SessionConfig.renameCommands({["windowset." + id]: ""});
    }

    // ---- opening ----

    // The set being opened: {name, steps, known, show}, null for none. A step is {place, goal, toplevel, reused, state, until}:
    //   queued    its app is to be started (one at a time for an app)
    //   waiting   started; its window has until `until` to come
    //   found     its window is there: out of the Dock and of full screen, then to its desktop
    //   moved     on its desktop: its tile or its frame next
    //   held      it has its frame on a desktop that is not shown; its tile comes when that desktop is
    //   done, left
    property var run: null
    readonly property var active: ["queued", "waiting", "found", "moved"]

    function open(id: string): bool {
        if (SessionState.refuses("window set"))
            return false;
        const set = Sets.find(root.sets, id);
        const screens = root.screensNow();
        if (!set || screens.length === 0)
            return false;
        const windows = root.windowsNow().concat(root.windowsAside());
        const keys = Sets.matched(set.windows, windows.map(w => ({key: w.key, app: w.app, display: w.place ? w.place.display : "", desktop: w.place ? w.place.desktop : 0})));
        const goals = Sets.targets(set.windows, screens, Compositor.nextSpaceId());
        const steps = set.windows.map((place, i) => {
            const own = windows.find(w => w.key === keys[i]);
            return {place: place, goal: goals[i], toplevel: own ? own.toplevel : null, reused: own !== undefined, state: own ? "found" : "queued", until: 0};
        });
        root.run = {name: set.name, steps: steps, known: root.toplevels(), show: Sets.shownFirst(goals).map(g => g.desktop)};
        for (const g of Sets.shownFirst(goals).filter(g => !g.fresh))
            root.showDesktop(g.desktop);
        root.advance();
        return true;
    }

    // The windows in the Dock or of a hidden app: they take a place too, after those on the desktops.
    function windowsAside(): var {
        return root.toplevels().filter(t => Compositor.isMinimized(t) || Compositor.isHidden(t)).map(t => ({key: Compositor.addressOf(t), toplevel: t, app: root.appOf(t), place: null})).filter(w => w.app !== "" && w.key !== "");
    }

    function toplevels(): var {
        return Compositor.toplevels ? Compositor.toplevels.values.slice() : [];
    }

    // Shows desktop `id` once, unless its display shows it already.
    function showDesktop(id: int): void {
        root.run.show = root.run.show.filter(d => d !== id);
        if (root.isShown(id))
            return;
        Compositor.focusSpace(id);
        // Without the plugin the focus goes back to the window the sheet or Search came over, and Hyprland shows its desktop with it.
        if (!Capabilities.has("overview-focus"))
            FocusReturn.skip();
    }

    // The desktop a window is on, 0 while Hyprland has not said.
    function desktopOf(toplevel: var): int {
        return Compositor.hyprlandToplevel(toplevel)?.workspace?.id ?? 0;
    }

    function isShown(id: int): bool {
        return Screens.names.some(name => Compositor.shownDesktopOn(name, Compositor.topologyRevision)?.id === id);
    }

    // One turn: starts what is to be started, takes the windows that came, and sends each on its way. One window at a time goes into
    // a layout of a desktop, so that the next one joins the group of those already there.
    function advance(): void {
        const run = root.run;
        if (!run)
            return;
        const now = Date.now();
        const there = root.toplevels();
        for (const s of run.steps.filter(s => s.toplevel && there.indexOf(s.toplevel) < 0)) {
            s.toplevel = null; // it closed: a first window that gave way to another, or the person's own doing
            s.state = !s.reused && root.active.indexOf(s.state) >= 0 ? "waiting" : "done";
        }
        for (const s of run.steps.filter(s => s.state === "waiting")) {
            s.toplevel = there.find(t => run.known.indexOf(t) < 0 && !run.steps.some(o => o.toplevel === t) && !t.parent && root.appOf(t) === s.place.app) ?? null;
            s.state = s.toplevel ? "found" : now >= s.until ? "left" : "waiting";
        }
        for (const s of run.steps.filter(s => s.state === "queued")) {
            if (!run.steps.some(o => o.state === "waiting" && o.place.app === s.place.app))
                root.start(s, now);
        }
        const busy = {};
        for (const s of run.steps) {
            const layout = s.goal.desktop + "|" + (s.place.layout ?? "");
            if (s.state === "held" && root.isShown(s.goal.desktop) && root.desktopOf(s.toplevel) !== s.goal.desktop) {
                s.state = "done"; // the person took it elsewhere meanwhile: it stays where they put it
            } else if (s.state === "found") {
                root.bring(s);
            } else if (s.state === "moved" || (s.state === "held" && root.isShown(s.goal.desktop))) {
                if (s.place.layout !== undefined && busy[layout])
                    continue;
                busy[layout] = true;
                root.put(s);
            }
        }
        root.settle();
    }

    function start(step: var, now: real): void {
        const entry = Apps.lookup(step.place.app);
        step.state = entry ? "waiting" : "left";
        step.until = now + Tokens.windowSetAppWait;
        if (entry)
            Apps.launch(entry);
    }

    // The window of `step` to its desktop. A new desktop is made by the first window that goes there, on the display it is on.
    function bring(step: var): void {
        const window = step.toplevel;
        const top = Compositor.hyprlandToplevel(window);
        if (Compositor.isMinimized(window)) {
            Compositor.restoreOne(window); // the windows joined to it may not be of this set
        } else if (!top || !top.lastIpcObject || !top.lastIpcObject.size) {
            Compositor.refreshToplevels(); // Hyprland describes it by the next turn
        } else if (window.fullscreen === true) {
            Compositor.toggleFullscreen(window);
        } else {
            const exists = Compositor.desktopsOn(step.goal.screen, Compositor.topologyRevision).some(d => d.id === step.goal.desktop);
            if (!exists && Compositor.windowScreenName(top) !== step.goal.screen)
                Compositor.moveToOutput(window, step.goal.screen);
            if (!top.workspace || top.workspace.id !== step.goal.desktop)
                Compositor.moveToSpace(top.address, step.goal.desktop);
            step.state = "moved";
        }
    }

    // The window of `step`, on its desktop, into its tile or its frame. A tile needs the plugin, a layout that still exists, and the
    // desktop shown (docs/specs/tiling.md TL9): until then the window has the tile's frame.
    function put(step: var): void {
        const window = step.toplevel;
        const place = step.place;
        if (root.run.show.indexOf(step.goal.desktop) >= 0) {
            root.showDesktop(step.goal.desktop);
            return; // its turn comes back once the desktop shows
        }
        const tiled = place.place !== undefined ? Compositor.canTile : place.layout !== undefined && Compositor.canLayouts && Layouts.layoutOf(place.layout) !== null;
        const shown = root.isShown(step.goal.desktop);
        const sent = tiled && shown && (place.place !== undefined ? Compositor.tile(window, place.place) : Compositor.putInZone(window, place.layout, place.zone, root.companionOf(step)));
        if (!sent && step.state !== "held") {
            const screen = root.screensNow().find(s => s.name === step.goal.screen);
            if (screen)
                Compositor.setFrame(window, Sets.boxOf(place.frame, screen.area));
        }
        if (shown && step.reused && step.state !== "held")
            Compositor.activate(window);
        step.state = tiled && !shown ? "held" : "done";
    }

    // The address of a window of this set already in the layout of `step` on its desktop, "" for none.
    function companionOf(step: var): string {
        const other = root.run.steps.find(o => {
            const tile = o !== step && o.toplevel && o.state === "done" && o.goal.desktop === step.goal.desktop ? TilingLink.tiles[Compositor.addressOf(o.toplevel)] : undefined;
            return tile !== undefined && tile.layout === step.place.layout && tile.zone !== step.place.zone;
        });
        return other ? Compositor.addressOf(other.toplevel) : "";
    }

    // The next turn, or the end: the apps that brought no window are said, the tiles to come stay.
    function settle(): void {
        const steps = root.run.steps;
        if (steps.some(s => root.active.indexOf(s.state) >= 0 || (s.state === "held" && root.isShown(s.goal.desktop)))) {
            turn.restart();
            return;
        }
        root.join(steps);
        const left = steps.filter(s => s.state === "left").map(s => Apps.nameFor(s.place.app));
        const name = root.run.name;
        const held = steps.filter(s => s.state === "held" || s.state === "done");
        root.run = held.some(s => s.state === "held") ? Object.assign({}, root.run, {steps: held}) : null;
        if (left.length > 0)
            root.leftAside(name, root.listed(left));
    }

    // The windows that were joined when the set was kept are joined again, once all of them are there.
    function join(steps: var): void {
        const screens = root.screensNow();
        for (const group of Sets.joinedReady(steps.filter(s => !s.joined))) {
            const screen = screens.find(s => s.name === group[0].goal.screen);
            if (!screen)
                continue;
            for (const s of group)
                s.joined = true;
            Compositor.groupJoin(group.map(s => ({address: Compositor.addressOf(s.toplevel), frame: Sets.boxOf(s.place.frame, screen.area)})));
        }
    }

    Timer {
        id: turn
        interval: Tokens.windowSetTurn
        onTriggered: root.advance()
    }

    Connections {
        target: Compositor

        // A desktop shows: the tiles kept for it.
        function onTopologyRevisionChanged(): void {
            if (root.run !== null && !turn.running && root.run.steps.some(s => s.state === "held" && root.isShown(s.goal.desktop)))
                turn.restart();
        }
    }

    Connections {
        target: SessionState

        function onLockedChanged(): void {
            if (SessionState.locked) {
                turn.stop();
                root.run = null;
            }
        }
    }
}
