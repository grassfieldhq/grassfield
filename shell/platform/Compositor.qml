pragma ComponentBehavior: Bound
pragma Singleton
import qs.lib
import qs.platform.shortcuts
import "showdesktop"
import qs.services // layering-exception: GF-087
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Grassfield.Ui
import "EventEcho.js" as EventEcho
import "LayerWait.js" as LayerWait
import "HyprReplies.js" as HyprReplies
import "Minimized.js" as Minimized
import "QuickLook.js" as QuickLook
import "ShowDesktop.js" as ShowDesktop
import "ScreenChoice.js" as ScreenChoice
import "SpaceGeometry.js" as SpaceGeometry
import "StagesFront.js" as StagesFront
import "WindowTiling.js" as WindowTiling
import "../lib/DesktopNames.js" as DesktopNames
import "../lib/WindowLayouts.js" as WindowLayouts


// Compositor state and actions for the shell (master-prompt 5.2: the only place, together
// with Capabilities, that talks to the compositor). Event-driven; never polls hyprctl.
Singleton {
    id: root

    // Live toplevel list (foreign-toplevel protocol: reliable app ids, no title matching).
    readonly property var toplevels: ToplevelManager.toplevels
    // Hyprland's request socket, for a HyprQuery made outside this folder; "" without Hyprland.
    readonly property string requestPath: Hyprland.requestSocketPath || ""
    readonly property var focusedToplevel: ToplevelManager.activeToplevel
    readonly property string focusedAppId: focusedToplevel ? focusedToplevel.appId : ""

    // Quick Look (Glance, platform/QuickLook.js) belongs to the app that opened it: while it has the focus the menu
    // bar and the app menus stay with the window that was in front before it. `regularToplevel` is the last focus that was not
    // a quick look. `front` is who was in front before it ("desktop" or "window", QuickLook.frontAfter): a quick look opened from the
    // desktop belongs to the desktop. Anything that acts on the focused window keeps using focusedToplevel.
    readonly property bool quickLookFocused: !!focusedToplevel && QuickLook.isQuickLook(focusedToplevel.appId)
    readonly property bool quickLookOpen: {
        const list = toplevels ? toplevels.values : [];
        return list.some(t => QuickLook.isQuickLook(t.appId));
    }
    property var regularToplevel: null
    property string front: "window"
    // A quick look is open (focused or not, a shell popup may hold the keyboard) and the desktop is what it belongs to.
    readonly property bool quickLookFromDesktop: front === "desktop" && (quickLookFocused || quickLookOpen)
    readonly property var frontToplevel: {
        // A window that names no app (Chromium's own little ones: the video out of a page, the bar "Stop sharing") is part of the one in
        // front before it: the menu bar said "Desktop" over it, and the app's menus were gone (audit of 2026-12-25, A4-42).
        const nameless = !!focusedToplevel && focusedToplevel.appId === "";
        if (!quickLookFocused && !nameless)
            return focusedToplevel;
        if (front === "desktop")
            return nameless ? focusedToplevel : null;
        const list = toplevels ? toplevels.values : [];
        return regularToplevel && list.indexOf(regularToplevel) >= 0 ? regularToplevel : nameless ? focusedToplevel : null;
    }
    readonly property string frontAppId: frontToplevel ? appIdOf(frontToplevel) : ""

    // Last Stages state (StagesFront.parse of the reply StagesLink fetched: the `stages` event is only a change notice) or
    // null (Stages off, not active, or its state unknown). Set by applyStagesState only.
    property var stagesState: null
    // Window class the bar names while Hyprland has no active window under Stages (an Exclusive layer holds the keyboard
    // after a swap): the front app of the last Stages state while its window still exists, else "". Display only: no
    // window has the keyboard. Never set with Stages off.
    readonly property string stagesFrontAppId: {
        const live = [];
        const list = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        for (let i = 0; i < list.length; i++)
            live.push(list[i].address);
        return StagesFront.select(root.stagesState, !!root.focusedToplevel, Capabilities.pluginPresent, root.focusedScreenName, live);
    }

    // StagesLink hands over each Stages state it fetched (`hyprctl grassfield-stages`), "" when there is none.
    function applyStagesState(text: string): void {
        root.stagesState = text === "" ? null : StagesFront.parse(text);
    }

    readonly property var focusedWorkspace: Hyprland.focusedWorkspace
    // Outputs whose active workspace holds no window: glass over them sees only the wallpaper (services/Backdrop.qml, ADR-0024
    // G-3). Empty without Hyprland, and then every glass takes the worst case.
    readonly property var bareOutputs: Hyprland.monitors.values.filter(m => m.activeWorkspace && m.activeWorkspace.toplevels.values.length === 0).map(m => m.name)
    // Output with keyboard/pointer focus ("" when unknown): target of keyboard-driven shell UI.
    readonly property string focusedScreenName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    // The output of the active window ("" with none): a window on a display wins over where the pointer happens to be.
    readonly property string activeWindowScreenName: Hyprland.activeToplevel && Hyprland.activeToplevel.workspace && Hyprland.activeToplevel.workspace.monitor
        ? Hyprland.activeToplevel.workspace.monitor.name : ""
    // Where a surface opens when nobody named an output (Super+Ctrl+H, IPC, keyboard): the active display (Q-22: the active window's
    // output, else the pointer's), the first output only as a last resort (ScreenChoice.js). Every such surface uses this rule.
    readonly property string activeScreenName: ScreenChoice.pick("", ScreenChoice.active(activeWindowScreenName, focusedScreenName, Screens.names), Screens.names)

    // A layer surface with this namespace was unmapped (`closelayer` event). The app switcher activates its target only
    // after its own exclusive surface is gone: Hyprland refuses to focus a window while one exists (FocusState.cpp).
    signal layerClosed(string namespace)

    // Something happened in the session that can take the pointer or the focus away from an interaction in progress (the Dock's
    // drag): a window opened or closed, another window, workspace or monitor became active, a monitor came or went, a layer
    // opened or closed (a surface unmapping hands the pointer back, whatever its client, shell banners included). Over-reporting is intended; `event` is the Hyprland event name.
    signal interrupted(string event)

    // A window asked for attention (Hyprland's `urgent` event, relayed here: only the platform layer reads compositor events).
    // `address` is lower-case hex without 0x. The Dock bounces the app's icon until the app is activated.
    signal attention(string address)

    // An application rang the bell (Hyprland's `bell` event, xdg-system-bell-v1: GTK 4's error bell); `address` is the
    // window's, lower-case hex without 0x, or "" (ADR-0047 B-5). Sounds plays the alert sound.
    signal bell(string address)

    // A window opened (Hyprland's `openwindow`), `address` the same: never one that was there when the shell started.
    signal windowOpened(string address)

    // A window closed (Hyprland's `closewindow`), `address` lower-case hex without 0x. The clipboard history drops a paste
    // aimed at it: a new window can reuse the address (ADR-0034 §4).
    signal windowClosed(string address)

    // Address of a toplevel as Hyprland names it (lower-case hex without 0x), "" when Hyprland does not know it (yet).
    function addressOf(toplevel: var): string {
        const top = hyprlandToplevel(toplevel);
        return top ? Minimized.normalizeAddress(top.address) : "";
    }
    readonly property var interruptingEvents: ["openwindow", "closewindow", "movewindowv2", "activewindowv2", "workspacev2", "createworkspacev2", "destroyworkspacev2", "moveworkspacev2", "activespecialv2", "focusedmonv2", "monitoraddedv2", "monitorremovedv2", "openlayer", "closelayer", "fullscreen"]

    // Windows currently in the hidden-app workspace, as toplevel handles (see hiddenWindows).
    function isHidden(toplevel: var): bool {
        return hiddenWindows(0).some(w => w.toplevel === toplevel);
    }

    // Re-reads Hyprland's window list (pid and other IPC data are only fetched for windows that
    // existed at shell start or on this request). Call before showing data that needs the pid.
    function refreshToplevels(): void {
        Hyprland.refreshToplevels();
    }

    // Hyprland's object of each foreign-toplevel handle (stability audit of 2026-12-30, ST-C10): made again when a window comes
    // or goes or gets its handle, so that hyprlandToplevel, which every window list calls for every window (and through
    // appIdOf once more per window), no longer copies and walks Hyprland's whole list each time. The first of the list wins,
    // as the walk below.
    readonly property var byHandle: Minimized.handleIndex(Hyprland.toplevels ? Hyprland.toplevels.values : [])

    // Hyprland-side object of a foreign-toplevel handle (address, pid, workspace), or null.
    function hyprlandToplevel(toplevel: var): var {
        if (toplevel) {
            // Believed only while it still names this handle; anything else (a window newer than the index, one that left) is
            // looked for as before.
            const known = Minimized.byHandle(root.byHandle, toplevel);
            if (known)
                return known;
        }
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        for (let i = 0; i < all.length; i++) {
            if (all[i].wayland === toplevel)
                return all[i];
        }
        return null;
    }

    // Client PID of a toplevel (from Hyprland's window data), 0 if unknown. Reactive: bindings
    // re-evaluate when refreshToplevels() delivers new data.
    function pidOf(toplevel: var): int {
        const top = hyprlandToplevel(toplevel);
        const data = top ? top.lastIpcObject : null;
        return data && data.pid ? data.pid : 0;
    }

    // The window of Wayland app id `appClass` whose xdg-toplevel tag (its ADR-0015 role: Hyprland's `xdgTag`) is `tag`, as a
    // toplevel handle, or null. From Hyprland's window data, which a window's opening has re-read (requestWindowRefresh):
    // Settings' About This Computer window (role "info", SettingsApp.openAbout).
    function taggedToplevel(appClass: string, tag: string): var {
        const tops = root.toplevels ? root.toplevels.values : [];
        for (let i = 0; i < tops.length; i++) {
            const top = hyprlandToplevel(tops[i]);
            if (Minimized.hasTag(top ? top.lastIpcObject : null, appClass, tag))
                return tops[i];
        }
        return null;
    }

    // The windows Hyprland reported, as {pid and cls (from its list: 0 and "" until it was read for that window), title (live,
    // from its events), idleInhibit (its list's inhibitingIdle)} (NotResponding, Activity Monitor's projection).
    function knownWindows(): var {
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        return all.map(t => {
            const d = t.lastIpcObject;
            return {
                pid: d && d.pid ? d.pid : 0,
                cls: d && d.class ? d.class : "",
                title: t.title ?? "",
                idleInhibit: !!(d && d.inhibitingIdle === true)
            };
        });
    }

    // The processes a copy may come from (Clipboard): {x11: the one of the X11 window in front, 0 for none, windows: every one that
    // has a window}.
    function copySources(): var {
        const front = hyprlandToplevel(focusedToplevel);
        const data = front ? front.lastIpcObject : null;
        return {
            x11: data && data.xwayland === true && data.pid ? data.pid : 0,
            windows: Array.from(new Set(knownWindows().map(w => w.pid).filter(p => p > 0)))
        };
    }

    // The toplevel handles Hyprland reported, in knownWindows()' order (AM61: the windows `activity quit` closes).
    function knownToplevels(): var {
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        return all.map(t => t.wayland);
    }

    function normalAddress(address: string): string {
        return Minimized.normalizeAddress(address);
    }

    // ---- The windows a window opened: file panels, questions, dialogs (docs/specs/dock.md 3b, docs/specs/menubar.md) ----
    // Such a window belongs to the application that opened it, whatever application id it carries (a file panel is drawn by
    // Files' own process, a question of LibreOffice by another part of it): the Dock, the menu bar, the menus and the switcher
    // read appIdOf. The plugin tells who opened what (TilingLink.parents); without it a window counts for itself.

    // The window at the root of `toplevel`'s openers, itself when no window opened it.
    function ownerOf(toplevel: var): var {
        const address = addressOf(toplevel);
        const owner = WindowTiling.ownerAddress(TilingLink.parents, address);
        return owner === "" || owner === address ? toplevel : toplevelByAddress(owner) ?? toplevel;
    }

    function appIdOf(toplevel: var): string {
        const owner = ownerOf(toplevel);
        return owner ? WindowTiling.questionOf(owner.appId) || owner.appId : "";
    }

    // A question of Grassfield's own that has no tile in the Dock (WindowTiling.js, questionOf).
    function isQuestion(toplevel: var): bool {
        return !!toplevel && WindowTiling.questionOf(toplevel.appId) !== "";
    }

    // A window that opened a moment ago and may still turn out to be another window's.
    function arriving(toplevel: var): bool {
        return TilingLink.arriving[addressOf(toplevel)] === true;
    }

    // The window that must stand over `toplevel`: the panel or question it waits for, null for none.
    function panelOf(toplevel: var): var {
        const address = WindowTiling.panelAddress(TilingLink.parents, addressOf(toplevel));
        return address !== "" ? toplevelByAddress(address) : null;
    }

    // A window that is never put away by itself: the panel another window waits for, or a file panel (its xdg-toplevel tag).
    function isPanel(toplevel: var): bool {
        const own = TilingLink.parents[addressOf(toplevel)];
        if (own && own.modal)
            return true;
        const top = hyprlandToplevel(toplevel);
        return !!top && !!top.lastIpcObject && top.lastIpcObject.xdgTag === "file-panel";
    }

    // Activate a toplevel; the panel it waits for comes with it, in front of it and with the keyboard.
    function activate(toplevel: var): void {
        activateAlone(toplevel);
        activateAlone(panelOf(toplevel));
    }

    // Activate (focus, un-minimize) a toplevel through the protocol. A window parked by hide()
    // is first moved back to the focused workspace.
    function activateAlone(toplevel: var): void {
        if (!toplevel)
            return;
        // Show Desktop ends: every window goes back first, then the chosen one gets the focus (both requests go through the
        // same dispatch channel, in this order, so the focus is not lost to the windows that are still moving).
        if (root.endShowDesktop()) {
            const chosen = hyprlandToplevel(toplevel);
            if (chosen)
                dispatchRequest(Minimized.focusWindowRequest(chosen.address));
        }
        if (isMinimized(toplevel)) {
            unminimize(toplevel);
            return;
        }
        const top = hyprlandToplevel(toplevel);
        const parkedOn = top && top.workspace ? top.workspace.name : "";
        if (parkedOn === hiddenWorkspace) {
            // Back to the desktop it was hidden from, then to the front there: both on the same channel, in this order.
            dispatchRequest(moveRequest(top.address, root.homeOf(top.address)));
            dispatchRequest(Minimized.focusWindowRequest(top.address));
            return;
        }
        if (parkedOn === minimizedWorkspace && root.focusedWorkspace)
            dispatchRequest(moveRequest(top.address, String(root.focusedWorkspace.id)));
        toplevel.activate();
    }

    // Activate once a shell layer surface is gone. Hyprland refuses to focus a window while an Exclusive layer surface exists
    // (the switcher waits for `closelayer` for the same reason), and a popup menu that is closing still has its surface for a
    // moment: a window chosen from a menu is activated, its tile group coming forward with it (TL29), when the compositor
    // reports `namespace` unmapped, or after Tokens.dockMenuLayerWait if that event never comes and the surface is not known to be mapped. One pending request at a
    // time (the latest wins). `unlessFront`: nothing when a window of that application is in front by then (a notification's own
    // action opened the one it is about).
    property var pendingActivation: null

    function activateAfterLayer(toplevel: var, namespace: string, unlessFront = false): void {
        if (!toplevel)
            return;
        pendingActivation = {toplevel: toplevel, namespace: namespace, members: null, unlessFront: unlessFront};
        layerWaitTimer.restart();
    }

    // The same for the Dock menu's Show Tile Group (showTileGroup): `members` the group's addresses.
    function showTileGroupAfterLayer(toplevel: var, namespace: string, members: var): void {
        if (!toplevel)
            return;
        pendingActivation = {toplevel: toplevel, namespace: namespace, members: members};
        layerWaitTimer.restart();
    }

    // The same for the Dock menu's Window Layout…: the window comes forward, then its tiling popover opens over it (openTilingPopover).
    function arrangeAfterLayer(toplevel: var, namespace: string): void {
        if (!toplevel)
            return;
        pendingActivation = {toplevel: toplevel, namespace: namespace, members: null, layouts: true};
        layerWaitTimer.restart();
    }

    // The same for anything that opens a window or a panel (a notice of the shell clicked in the Feed).
    // `expected`: the shell has just asked for that surface, so it may be mapped after this call: its `closelayer` is waited for, even
    // when its `openlayer` has not come (a late compositor said both long after dock.menuLayerWait, and the window was refused).
    function runAfterLayer(namespace: string, run: var, expected = false): void {
        pendingActivation = {toplevel: null, namespace: namespace, members: null, run: run, expected: expected};
        layerWaitTimer.restart();
    }

    // The same for a menu's "Bring All to Front": every shown window of an app, the most recent one last.
    function bringAllAfterLayer(appId: string, namespace: string): void {
        pendingActivation = {toplevel: null, namespace: namespace, members: null, appId: appId};
        layerWaitTimer.restart();
    }

    function runPendingActivation(): void {
        const p = pendingActivation;
        pendingActivation = null;
        layerWaitTimer.stop();
        // The lock engaged while the menu's surface went away (integrator review of cd74af2): nothing moves behind it.
        if (!p || SessionState.refuses("menu activation"))
            return;
        if (p.unlessFront && root.focusedToplevel && appIdOf(root.focusedToplevel) === appIdOf(p.toplevel))
            return;
        if (p.run)
            p.run();
        else if (p.appId)
            bringAllToFront(p.appId);
        else if (p.members)
            showTileGroup(p.toplevel, p.members);
        else
            activateWithGroup(p.toplevel);
        if (p.layouts === true)
            openTilingPopover(p.toplevel);
    }

    // The surfaces mapped now, by namespace (openlayer and closelayer events). Whether something that waits for one of them to go
    // waits once more when its timer fires for the `round`th time (LayerWait.js).
    property var openLayers: Object.create(null)
    function waitsForLayer(namespace: string, round: int, expected = false): bool {
        return LayerWait.waitsMore(root.openLayers, namespace, round, expected);
    }

    Timer {
        id: layerWaitTimer
        property int round: 0
        interval: Tokens.dockMenuLayerWait
        onTriggered: {
            const p = root.pendingActivation;
            if (root.waitsForLayer(p ? p.namespace : "", ++layerWaitTimer.round, p !== null && p.expected === true))
                layerWaitTimer.start();
            else
                root.runPendingActivation();
        }
    }

    onPendingActivationChanged: layerWaitTimer.round = 0

    onLayerClosed: namespace => {
        if (pendingActivation && pendingActivation.namespace === namespace)
            runPendingActivation();
    }

    // Name of the special workspace used by hide().
    readonly property string hiddenWorkspace: "special:hidden"

    // Lua request moving a window ("" when the address or workspace is invalid: the single
    // validator lives in Minimized.js, so every caller is protected).
    function moveRequest(address: string, workspace: string): string {
        return Minimized.moveRequest(address, workspace);
    }

    // Dispatches a request built by the validating builders; "" (rejected input) is dropped.
    function dispatchRequest(request: string): bool {
        if (request === "")
            return false;
        Hyprland.dispatch(request);
        return true;
    }

    // Hide (the app menu's Hide): park the window on a special workspace nobody toggles. The desktop it leaves is remembered: it
    // comes back there (audit of 2026-12-24, U7: Show All piled every window up on the desktop in front).
    function hide(toplevel: var): void {
        const top = hyprlandToplevel(toplevel);
        if (!top)
            return;
        const from = spaceOf(toplevel);
        if (from > 0)
            root.hiddenFrom.set(Minimized.normalizeAddress(top.address), from);
        dispatchRequest(moveRequest(top.address, hiddenWorkspace));
    }

    // The desktop each hidden window was hidden from (address -> workspace id), forgotten when the window closes. In memory: after a
    // restart of the shell a hidden window comes back to the desktop in front.
    property var hiddenFrom: new Map()

    function homeOf(address: string): string {
        return Minimized.homeWorkspace(root.hiddenFrom, address, root.focusedWorkspace ? root.focusedWorkspace.id : 0);
    }

    // ---- Minimize (ADR-0002, master-prompt 5.6) ----

    // Special workspace used by the fallback minimize (no plugin).
    readonly property string minimizedWorkspace: "special:minimized"
    // Windows minimized by the shell: [{toplevel, address, appId, title}] (see Minimized.js).
    property var minimized: []
    // Per-screen Docks by screen name: each Dock instance registers itself (an object with
    // tileRect(index, adding) -> {x, y, w, h} in global layout coordinates, or null) and unregisters
    // on destruction. There is one visible Dock at a time (on the output where the pointer last reached its
    // edge): the Dock publishes that output in `dockScreenName`, and a window animates toward that Dock.
    property var dockOwners: ({})
    property string lastDockRectProblem: ""
    property string dockScreenName: ""

    function registerDock(screenName: string, owner: var): void {
        root.dockOwners[screenName] = owner;
    }

    function unregisterDock(screenName: string, owner: var): void {
        if (root.dockOwners[screenName] === owner)
            delete root.dockOwners[screenName];
    }

    // Dock tile rectangle of the minimized slot `index` (on the Dock's screen, else on `screenName`) (`adding`: a tile that does not
    // exist yet, appended before the Trash). Empty ({0,0,0,0}) without a Dock there: the plugin then
    // hides/shows the window without animation.
    // With "minimize into application icon" (dock.minimizeIntoApp) the rectangle is the tile of the window's app.
    // `intoApp`: this window goes into its app's icon whatever the setting says (a minimize from a click on the app's tile).
    function dockRect(screenName: string, index: int, adding: bool, toplevel: var, intoApp: var): var {
        const owner = root.dockOwners[root.dockScreenName] || root.dockOwners[screenName];
        const rect = Minimized.finiteRect(owner ? owner.tileRect(index, adding, toplevel, intoApp === true) : null);
        if (!rect) {
            // The plugin then hides or shows the window without animation: say why (once per reason, not per call).
            const why = !owner ? "no Dock registered for " + (root.dockScreenName || screenName) + " (registered: " + Object.keys(root.dockOwners).join(",") + ")" : "the Dock of " + (root.dockScreenName || screenName) + " has no tile rectangle for slot " + index;
            if (why !== root.lastDockRectProblem) {
                root.lastDockRectProblem = why;
                console.warn("grassfield-shell: dockRect empty: " + why);
            }
        }
        return rect || {x: 0, y: 0, w: 0, h: 0};
    }

    // An app launched from its Dock tile (`key`, the tile's key; `entry`, its desktop entry): with the plugin's "sprout" its
    // first window grows from that tile (owner decision Q-54, R-7.2; ADR-0078). Under Reduce Motion nothing is sent: the
    // window fades in place, as every new window without a visible source does. Sent before the launch, so the plugin knows
    // the tile when the window maps.
    function announceLaunch(key: string, entry: var): void {
        if (!entry)
            return;
        const owner = root.dockOwners[root.dockScreenName] || root.dockOwners[root.focusedScreenName];
        root.announceFrom(entry.id, entry.startupClass, owner ? owner.appTileRect(key) : null);
    }

    // The same from any icon the person just opened (`rect`, in layout coordinates): a folder of the desktop, whose window in Files
    // grows from it.
    function announceFrom(id: string, startupClass: string, rect: var): void {
        if (!Capabilities.has("sprout") || Settings.reduceMotion)
            return;
        const call = Minimized.sproutCall(id, startupClass, rect);
        if (call !== "")
            dispatchRequest(call);
    }

    // Where the windows go when they close, by Dock (Minimized.homesText): the plugin is told once per change, however many Docks and
    // tiles moved with it, and again when it announces itself. Only while windows leave as drops.
    readonly property bool wantsHomes: Capabilities.has("drop") && root.minimizeEffect === "drop"
    property var dockHomes: ({})
    property string sentHomes: ""

    // `homes`: [{address, rect}], the windows whose icon is in the Dock of that display.
    function setHomes(screenName: string, homes: var): void {
        const text = Minimized.homesText(homes);
        if ((root.dockHomes[screenName] || "") === text)
            return;
        if (text === "")
            delete root.dockHomes[screenName];
        else
            root.dockHomes[screenName] = text;
        Qt.callLater(root.pushHomes);
    }

    // A plugin that announces itself starts with none.
    function sendHomesAgain(): void {
        root.sentHomes = "";
        Qt.callLater(root.pushHomes);
    }

    function pushHomes(): void {
        const call = Capabilities.has("drop") ? Minimized.homesCall(Object.keys(root.dockHomes).sort().map(name => root.dockHomes[name])) : "";
        if (call === root.sentHomes)
            return;
        root.sentHomes = call;
        dispatchRequest(call);
    }

    // Name of the monitor a window is on ("" if unknown).
    function windowScreenName(top: var): string {
        return top && top.workspace && top.workspace.monitor ? top.workspace.monitor.name : "";
    }

    // Plugin minimize/restore call (gfc/1, ADR-0007) toward/from a Dock tile. Only validated hex
    // addresses and numbers are interpolated (Minimized.windowCall).
    function pluginWindowCall(verb: string, address: string, rect: var): string {
        return Minimized.windowCall(verb, address, rect);
    }

    // Minimize a window. With the plugin ("minimize" capability) the plugin hides it with an
    // animation toward the Dock; otherwise it is parked on special:minimized. Both use the same
    // hidden state, so the shell records it either way and rebuilds the record from it.
    // The windows joined to it go with it (TL43).
    function minimize(toplevel: var): bool {
        return minimizeJoined(toplevel, false);
    }

    // A click on an app's Dock tile: the window goes into the app icon, no tile is added, so the Dock does not move under the
    // pointer and the next click on the same spot brings it back. Other minimizes follow dock.minimizeIntoApp.
    function minimizeIntoAppIcon(toplevel: var): bool {
        return minimizeJoined(toplevel, true);
    }

    function minimizeJoined(toplevel: var, intoApp: bool): bool {
        joinSteps.finish();
        const others = root.joinedWith(toplevel, t => !isMinimized(t));
        if (!doMinimize(toplevel, intoApp))
            return false;
        joinSteps.add(others.map(t => () => root.doMinimize(t, intoApp)));
        return true;
    }

    // Slot of a record among the minimized tiles the Dock shows (records minimized into the app icon have none).
    function tileSlot(rec: var): int {
        return root.minimized.filter(r => !r.intoApp).indexOf(rec);
    }

    function doMinimize(toplevel: var, intoApp: bool): bool {
        if (!toplevel || Minimized.has(root.minimized, toplevel))
            return false;
        // A window in full screen or a member of a Split View Desktop is not minimized (ADR-0036 D56, D61): the Window
        // menu greys Minimize, the plugin greys its light, and Super+M or a request does nothing.
        if (toplevel.fullscreen || root.inSplit(toplevel)) {
            console.info("grassfield: minimize refused: a window in full screen or on a Split View Desktop");
            return false;
        }
        // A panel stays with the window that waits for it, and that window with its panel: put away, the panel would leave a
        // window that answers nothing, and nobody would know why.
        if (isPanel(toplevel) || panelOf(toplevel) !== null) {
            console.info("grassfield: minimize refused: a panel, or the window that waits for it");
            return false;
        }
        const top = hyprlandToplevel(toplevel);
        const address = top ? Minimized.normalizeAddress(top.address) : "";
        if (address === "")
            return false;
        // Rectangle of the tile this window gets (appended after the existing minimized tiles),
        // computed before the list changes.
        const tile = dockRect(windowScreenName(top) || focusedScreenName, root.minimized.filter(r => !r.intoApp).length, true, toplevel, intoApp);
        root.minimized = Minimized.add(root.minimized, {toplevel: toplevel, address: address, appId: appIdOf(toplevel), title: toplevel.title, screen: windowScreenName(top), intoApp: intoApp});
        if (Capabilities.has("minimize"))
            dispatchRequest(pluginWindowCall("minimize", address, tile));
        else
            dispatchRequest(moveRequest(address, minimizedWorkspace));
        // Checked once the request had time to land: a refused or dropped one leaves no stale tile (unconfirmedDrops).
        root.unconfirmed[address] = true;
        minimizeConfirm.restart();
        return true;
    }

    // The minimizes asked and not seen landing yet (address -> true; audit SC-16). Any move of the window clears its entry.
    property var unconfirmed: ({})
    // The records dropped because their minimize never landed (tests, diagnostics).
    property int minimizesDropped: 0

    // After `minimizeConfirmMs` the window data is read again, then the records of windows that are not on special:minimized go.
    readonly property int minimizeConfirmMs: 1000
    Timer {
        id: minimizeConfirm
        interval: root.minimizeConfirmMs
        onTriggered: {
            if (Object.keys(root.unconfirmed).length === 0)
                return;
            Hyprland.refreshToplevels();
            minimizeVerify.restart();
        }
    }

    Timer {
        id: minimizeVerify
        interval: 200
        onTriggered: root.verifyMinimizes()
    }

    function verifyMinimizes(): void {
        const asked = Object.keys(root.unconfirmed);
        root.unconfirmed = ({});
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        const placeOf = address => {
            const top = all.find(t => Minimized.normalizeAddress(t.address) === address);
            return top && top.workspace ? top.workspace.name : "";
        };
        const drops = Minimized.unconfirmedDrops(asked, root.lastWorkspace, placeOf, minimizedWorkspace);
        if (drops.length === 0)
            return;
        console.warn("grassfield: minimize did not land for " + drops.length + " window(s) (refused or dropped by the compositor): the Dock forgets them");
        root.minimizesDropped += drops.length;
        root.minimized = root.minimized.filter(r => drops.indexOf(r.address) < 0);
    }

    // Restore a minimized window and focus it: back on the display it was minimized from, on the Desktop that display shows
    // now (owner decision D-1), never on the display of the Dock that was clicked. The plugin moves, focuses and
    // animates it itself (and gives its frame back); activating it here too would race the plugin (a focus request for a
    // window still on special:minimized opens that workspace).
    // The windows joined to it that are in the Dock come back with it (TL44), it the last: the one in use and in front at the end, without
    // an activation that could overtake its own return.
    function unminimize(toplevel: var): void {
        joinSteps.finish();
        const all = root.joinedWith(toplevel, t => isMinimized(t)).concat([toplevel]);
        root.restoreOne(all[0]);
        if (all.length === 1)
            return;
        joinReturn.restart();
        joinSteps.add(all.slice(1).map(t => () => {
                root.restoreOne(t);
                joinReturn.restart();
            }));
    }

    function restoreOne(toplevel: var): void {
        const rec = root.minimized.find(r => r.toplevel === toplevel);
        if (!rec)
            return;
        // Restoring a window (Dock tile, Overview) is an activation: Show Desktop ends first, as in activate().
        root.endShowDesktop();
        const tile = dockRect(focusedScreenName, tileSlot(rec), false, toplevel, rec.intoApp === true);
        root.minimized = Minimized.remove(root.minimized, toplevel);
        if (Capabilities.has("minimize")) {
            dispatchRequest(pluginWindowCall("restore", rec.address, tile));
            return;
        }
        const monitors = (Hyprland.monitors ? Hyprland.monitors.values : []).map(m => ({name: m.name, workspace: m.activeWorkspace ? m.activeWorkspace.id : 0}));
        const workspace = Minimized.restoreWorkspace(rec.screen || "", monitors, root.focusedWorkspace ? root.focusedWorkspace.id : 0);
        if (workspace !== "")
            dispatchRequest(moveRequest(rec.address, workspace));
        toplevel.activate();
    }

    // ---- Plugin settings (gfc/1 `config`, allowlisted keys in Minimized.js) ----

    // Settings the titlebars honor; pushed after the capabilities handshake (and again on each
    // capabilities event, e.g. a reloaded plugin) and whenever they change. Fill (TL32) needs the plugin's arrangements
    // (feature "tiling-arrange"): without them the double-click zooms, the default (ADR-0036 D36).
    readonly property string titlebarDoubleClick: Minimized.doubleClickAction(Settings.titlebarDoubleClick, Capabilities.has("tiling-arrange"))
    // The minimize animation (Settings windows.dockEffect); Reduce Motion replaces it with a quick fade in place, as
    // CLAUDE.md §4 asks (a fade of at most 100 ms). Without the plugin the fallback minimize has no animation at all.
    // The drop needs a plugin that draws it (feature "drop", ADR-0126): the fold with an older one.
    readonly property string minimizeEffect: Minimized.windowEffect(Settings.dockEffect, Settings.reduceMotion, Capabilities.has("drop"))
    readonly property bool dropNeck: !Battery.lowPower
    readonly property bool dropPlain: Settings.reduceTransparency
    // Window tiling (Desktop & Dock > Windows, docs/specs/tiling.md TL32; Settings windows.tiling*): the plugin tiles
    // titlebar drags at the edges, corners and menu bar, with Alt anywhere, with or without margins; it posts the green
    // button's hover and keeps the suggestion after an arrangement only while the switch is on (Minimized.tilingSwitches).
    // Every switch's value: a change pushes them again (the capabilities events push on their own). "Bring tile groups
    // forward together" is the shell's alone (groupForward): the plugin raises a group only when asked (ADR-0036 D38).
    readonly property var tilingConfig: Minimized.tilingConfigPairs(Settings, () => true)
    // "Suggest windows to fill the rest of a layout" (TL32): TilingLink drops a suggestion shown when it turns off.
    readonly property bool suggestionsOn: Settings.windowsTilingSuggestions

    // The appearance the shell shows: the compositor-drawn titlebars follow it (feature "appearance", audit UX-06).
    readonly property string chromeAppearance: Appearance.dark ? "dark" : "light"
    // The capsule of the plugin's titlebars (cahier des charges R-4.1.3, R-4.1.5, R-4.1.8; feature "capsule"): its side and the
    // accent colours of the appearance shown (the hover tint, the minimize and zoom discs and their symbol, the horizon line).
    readonly property string controlsSide: Settings.controlsSide
    readonly property string accentColors: Minimized.accentColors(Appearance.colors)
    // Stages (Settings windows.stages, ADR-0013, owner decision D-4): the plugin's flag follows the setting while the plugin
    // offers Stages (feature "stages-available"; "stages" is then advertised while the flag is on, and the strip sends its
    // operations with stages() below). Off by default; the flag alone changes nothing on screen until the strip sends op:on.
    // Pushed when the setting changes and when stages-available appears (a plugin load starts with the flag off), not on
    // every capabilities event: the plugin re-posts its capabilities when the flag changes, and a push there would undo a
    // flag set by the nested Stages tests (tests/compositor/stages.sh, soak.sh, minimize.sh stages).
    readonly property string stagesFlag: Settings.windowsStages ? "true" : "false"
    readonly property bool stagesAvailable: Capabilities.has("stages-available")

    function pushStagesFlag(): void {
        if (root.stagesAvailable && dispatchRequest(Minimized.configCall("stagesEnabled", root.stagesFlag)))
            console.info("grassfield: compositor setting stagesEnabled =", root.stagesFlag);
    }

    // Reduce Motion also shortens what Hyprland animates itself: a window's sprout and its closing become fades in place, the
    // Spaces slide a crossfade, all within motion.reducedMax (cahier des charges R-7.3; Minimized.motionCall). Applied whenever it changes, at every shell start (the compositor keeps what the previous shell
    // set), and after a config reload while it is on (the reload restores the config's own animations, which is already
    // right when it is off).
    readonly property bool reduceMotion: Settings.reduceMotion
    onReduceMotionChanged: pushMotion()

    function pushMotion(): void {
        console.info("grassfield-shell: push motion (reduced: " + root.reduceMotion + ")");
        dispatchRequest(Minimized.motionCall(root.reduceMotion));
    }

    // Blur follows the transparency (GF-125): the compositor holds one blur size and pass count for all surfaces, so the
    // shell sends the pair of the current transparency (Appearance.compositorBlur*). Sent at start, on every change
    // (debounced: a slider drag is one request per settle) and after a config reload, which restores the config's own
    // 18 / 2 (right at the default transparency and effects). 0 passes: the Reduced effects, no blur.
    readonly property int blurSize: Appearance.compositorBlurSize
    readonly property int blurPasses: Appearance.compositorBlurPasses
    readonly property bool blurOff: Settings.materialLowered && Appearance.effectiveTransparency === 0
    onBlurOffChanged: {
        root.blurRejected = false;
        blurDebounce.restart();
    }
    // A change of the value is a new request: it is tried again even after an error answer (once per change, never in a loop;
    // a config reload does not retry a refused request).
    onBlurSizeChanged: {
        root.blurRejected = false;
        blurDebounce.restart();
    }
    onBlurPassesChanged: {
        root.blurRejected = false;
        blurDebounce.restart();
    }

    // Hyprland answered a push with an error (a Hyprland that does not know the keys): nothing more is sent. The answer comes
    // on the request socket, one connection per push (Hyprland.dispatch does not return it).
    property bool blurRejected: false
    property int blurPushes: 0

    // The window edge follows the appearance (ADR-0039 step 6, C-4; ADR-0024 note 2026-11-03): the contact edge is a dark
    // device pixel in both appearances, fainter in the light one (the dark appearance's light inner rim is left to the plugin).
    // Hyprland holds one border colour pair for every window, so the shell sends the pair of the current appearance as it
    // sends the blur: at start, on a change of appearance and after a config reload, which restores the config's own (the
    // dark appearance's, config/hypr/grassfield/looknfeel.lua).
    readonly property string edgeCall: Appearance.dark
        ? Minimized.edgeCall(Tokens.windowEdgeDark, Tokens.windowEdgeActiveOpacityDark, Tokens.windowEdgeInactiveOpacityDark)
        : Minimized.edgeCall(Tokens.windowEdgeLight, Tokens.windowEdgeActiveOpacityLight, Tokens.windowEdgeInactiveOpacityLight)
    onEdgeCallChanged: {
        root.edgeRejected = false;
        edgeDebounce.restart();
    }
    property bool edgeRejected: false
    property int edgePushes: 0

    // The window shadow follows the appearance too (docs/design-system.md section 7; UI audit of 2026-12-12, O1): Hyprland holds
    // one shadow colour pair for every window, so the shell sends the pair of the current appearance with the edge (same debounce,
    // at start, on a change and after a config reload, which restores looknfeel.lua's light pair). A refusal stops these pushes
    // only, until the next change.
    readonly property string shadowCall: Appearance.dark
        ? Minimized.shadowCall(Tokens.colorDark.shadow, Tokens.windowShadowActiveOpacityDark, Tokens.windowShadowInactiveOpacityDark)
        : Minimized.shadowCall(Tokens.colorLight.shadow, Tokens.windowShadowActiveOpacity, Tokens.windowShadowInactiveOpacity)
    onShadowCallChanged: {
        root.shadowRejected = false;
        edgeDebounce.restart();
    }
    property bool shadowRejected: false
    property int shadowPushes: 0

    function pushShadow(): void {
        const path = Hyprland.requestSocketPath || "";
        if (root.shadowRejected || root.shadowCall === "" || path === "")
            return;
        root.shadowPushes++;
        console.info("grassfield-shell: push window shadow (" + (Appearance.dark ? "dark" : "light") + ")");
        requestSocket.createObject(root, {"path": path, "line": "dispatch " + root.shadowCall, "what": "shadow"});
    }

    function pushEdge(): void {
        const path = Hyprland.requestSocketPath || "";
        if (root.edgeRejected || root.edgeCall === "" || path === "")
            return;
        root.edgePushes++;
        console.info("grassfield-shell: push window edge (" + (Appearance.dark ? "dark" : "light") + ")");
        requestSocket.createObject(root, {"path": path, "line": "dispatch " + root.edgeCall, "what": "edge"});
    }

    function pushBlur(): void {
        const call = Minimized.blurCall(root.blurSize, root.blurPasses, root.blurOff);
        const path = Hyprland.requestSocketPath || "";
        if (root.blurRejected || call === "" || path === "")
            return;
        root.blurPushes++;
        console.info("grassfield-shell: push blur size " + root.blurSize + " passes " + root.blurPasses + (root.blurOff ? " off" : ""));
        requestSocket.createObject(root, {"path": path, "line": "dispatch " + call, "what": "blur"});
    }

    // The session's ground (ADR-0040 ID-2, P-1): the compositor's background colour is the shown wallpaper's ground (the first
    // screen's; Hyprland holds one), sent the same way as the blur: at start, on each change (debounced) and after a config
    // reload (which restores looknfeel.lua's static default, session.ground). An error answer (a Hyprland that cannot set it at
    // run time) stops the pushes until the next change: the static default stays, as ID-2's fallback says.
    // Nothing is pushed before the first screen reported its ground (Ground.known): at a shell restart the compositor keeps
    // the previous run's ground until then, instead of flashing the static default. The colour Hyprland answers "ok" to is
    // recorded (Ground.accepted): the exit cover fades to it.
    readonly property string ground: Ground.current
    readonly property bool groundKnown: Ground.known
    property bool groundRejected: false
    onGroundChanged: {
        root.groundRejected = false;
        if (root.groundKnown)
            groundDebounce.restart();
    }
    onGroundKnownChanged: {
        if (root.groundKnown)
            groundDebounce.restart();
    }
    // The desktops the person named (their workspace ids; Desktops.qml): Hyprland keeps them while they are empty, so a name never
    // goes with the last window (cahier des charges § 6.4: named and persistent; audit of 2026-12-24, U6). Pushed at start, when a
    // name comes or goes, and after a reload, which drops the rules.
    property var keptDesktops: []
    readonly property string keptDesktopsCall: Minimized.keptDesktopsCall(keptDesktops)
    property bool keptRejected: false
    onKeptDesktopsCallChanged: pushKeptDesktops()

    function pushKeptDesktops(): void {
        const path = Hyprland.requestSocketPath || "";
        if (root.keptRejected || root.keptDesktopsCall === "" || path === "")
            return;
        requestSocket.createObject(root, {"path": path, "line": "dispatch " + root.keptDesktopsCall, "what": "desktops"});
    }

    function pushGround(): void {
        const call = Minimized.groundCall(root.ground);
        const path = Hyprland.requestSocketPath || "";
        if (!root.groundKnown || root.groundRejected || call === "" || path === "")
            return;
        console.info("grassfield-shell: push ground " + root.ground);
        requestSocket.createObject(root, {"path": path, "line": "dispatch " + call, "what": "ground", "value": root.ground});
    }
    Timer {
        id: groundDebounce
        interval: Tokens.motionFast
        onTriggered: root.pushGround()
    }

    // One connection per push: it sends the dispatch and collects the whole answer (it may arrive in pieces) until Hyprland
    // closes the connection; then it is judged once and the socket is destroyed (later: a Socket cannot be destroyed from its
    // own error signal, that signal can fire inside createObject).
    Component {
        id: requestSocket

        Socket {
            id: sock
            property string line: ""
            // What the request sets ("blur", "edge", "shadow", "ground", "desktops"), and the ground it sent: a refusal stops the pushes of that one only.
            property string what: "blur"
            property string value: ""
            property string reply: ""
            property bool judged: false
            property int tries: 0

            function finish(): void {
                if (sock.judged)
                    return;
                sock.judged = true;
                sock.answerTimeout.stop();
                // Nobody answered: asked again with more patience, unless a newer push of the same thing went out since.
                const patience = root.lastPushed[sock.what] === sock ? Minimized.pushAgain(sock.reply, sock.tries, Tokens.materialBlurAnswerMs) : 0;
                if (patience > 0) {
                    sock.tries++;
                    sock.answerTimeout.interval = patience;
                    sock.connected = false;
                    Qt.callLater(() => {
                        sock.judged = false;
                        sock.connected = true;
                    });
                    return;
                }
                const answer = Minimized.blurAnswer(sock.reply);
                if (sock.what === "ground" && answer === "ok") {
                    Ground.accepted = sock.value;
                    WallpaperState.setGround(sock.value);
                }
                if (answer === "rejected") {
                    if (sock.what === "edge" && !root.edgeRejected) {
                        root.edgeRejected = true;
                        console.info("grassfield-shell: Hyprland rejected the window edge request (" + sock.reply.trim() + "); the edge stays as configured until the next change");
                    } else if (sock.what === "shadow" && !root.shadowRejected) {
                        root.shadowRejected = true;
                        console.info("grassfield-shell: Hyprland rejected the window shadow request (" + sock.reply.trim() + "); the shadow stays as configured until the next change");
                    } else if (sock.what === "ground" && !root.groundRejected) {
                        root.groundRejected = true;
                        console.info("grassfield-shell: Hyprland rejected the ground request (" + sock.reply.trim() + "); the background stays as configured until the next change");
                    } else if (sock.what === "desktops" && !root.keptRejected) {
                        root.keptRejected = true;
                        console.info("grassfield-shell: Hyprland rejected the named desktops request (" + sock.reply.trim() + "); an empty named desktop goes, its name comes back with it");
                    } else if (sock.what === "blur" && !root.blurRejected) {
                        root.blurRejected = true;
                        console.info("grassfield-shell: Hyprland rejected the blur request (" + sock.reply.trim() + "); the blur stays as configured until the next change");
                    }
                }
                sock.connected = false;
                Qt.callLater(() => sock.destroy());
            }

            parser: SplitParser {
                // No separator: Hyprland's answer has no newline, take what arrives and add it up.
                splitMarker: ""
                onRead: data => sock.reply += data
            }
            onConnectedChanged: {
                if (connected) {
                    write(sock.line);
                    flush();
                    sock.answerTimeout.start();
                } else {
                    sock.finish();
                }
            }

            // A request nobody answers is judged (as unanswered) after this long.
            readonly property Timer answerTimeout: Timer {
                interval: Tokens.materialBlurAnswerMs
                onTriggered: sock.finish()
            }

            // The error is judged after Quickshell's own error handler has returned: closing the socket from inside the
            // signal let Quickshell 0.3.2 null its socket, then call deleteLater on the null pointer (SIGSEGV at every shell
            // start, the shell restarting in a loop).
            Component.onCompleted: {
                sock.error.connect(() => Qt.callLater(sock.finish));
                root.lastPushed[sock.what] = sock;
                sock.connected = true;
            }
            Component.onDestruction: if (root.lastPushed[sock.what] === sock)
                delete root.lastPushed[sock.what]
        }
    }
    // The last request of each kind (not for bindings).
    readonly property var lastPushed: ({})

    Timer {
        id: blurDebounce
        interval: Tokens.motionFast
        onTriggered: root.pushBlur()
    }

    Timer {
        id: edgeDebounce
        interval: Tokens.motionFast
        onTriggered: {
            root.pushEdge();
            root.pushShadow();
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name !== "configreloaded")
                return;
            if (root.reduceMotion)
                root.pushMotion();
            // A reload restores the config's blur and window edge. Neither push emits an event (captured on Hyprland 0.56.2 for
            // the blur), so a reload is always a real one: no echo, no loop (tests/compositor/blur_events.sh).
            root.pushBlur();
            // And the ground (ADR-0040 ID-2): the reload put back the config's static default.
            Ground.accepted = Tokens.sessionGround;
            root.pushGround();
            root.pushEdge();
            root.pushShadow();
            root.pushKeptDesktops();
            root.configReloaded();
        }
    }

    // Once, when everything that depends on a change is settled: each request has a socket of its own, and two values sent one after the
    // other may reach a busy compositor the other way round. (A plugin that came got "fold", then "drop", and kept the fold.)
    onTitlebarDoubleClickChanged: Qt.callLater(root.pushPluginConfig)
    onMinimizeEffectChanged: Qt.callLater(root.pushPluginConfig)
    onDropNeckChanged: Qt.callLater(root.pushPluginConfig)
    onDropPlainChanged: Qt.callLater(root.pushPluginConfig)
    onTilingConfigChanged: Qt.callLater(root.pushPluginConfig)
    onChromeAppearanceChanged: Qt.callLater(root.pushPluginConfig)
    onControlsSideChanged: Qt.callLater(root.pushPluginConfig)
    onAccentColorsChanged: Qt.callLater(root.pushPluginConfig)
    onOwnLayoutsChanged: pushLayouts()
    onStagesFlagChanged: pushStagesFlag()
    onStagesAvailableChanged: pushStagesFlag()

    // A Stages operation (docs/specs/stages.md "Shell contract"; Minimized.stagesCall) while the plugin advertises "stages"
    // (the flag is on). False when not sent.
    function stages(request: var): bool {
        if (!Capabilities.has("stages"))
            return false;
        return dispatchRequest(Minimized.stagesCall(request));
    }

    // What the last push sent of the tiling switches, and how many pushes so far: the tiling-switches harness checks that a
    // Settings change reaches the plugin.
    property var tilingSent: []
    property int tilingSendCount: 0

    // The tiling switches the plugin is sent now: those whose feature it advertises (the tiling-switches harness reads it).
    function tilingPushes(): var {
        return Minimized.tilingConfigPairs(Settings, feature => Capabilities.has(feature));
    }

    function pushPluginConfig(): void {
        if (Capabilities.has("config") && dispatchRequest(Minimized.configCall("titlebarDoubleClick", root.titlebarDoubleClick)))
            console.info("grassfield: compositor setting titlebarDoubleClick =", root.titlebarDoubleClick);
        if (Capabilities.has("minimize-effect") && dispatchRequest(Minimized.configCall("minimizeEffect", root.minimizeEffect)))
            console.info("grassfield: compositor setting minimizeEffect =", root.minimizeEffect);
        if (Capabilities.has("drop")) {
            dispatchRequest(Minimized.configCall("dropNeck", String(root.dropNeck)));
            dispatchRequest(Minimized.configCall("dropPlain", String(root.dropPlain)));
        }
        if (Capabilities.has("appearance") && dispatchRequest(Minimized.configCall("appearance", root.chromeAppearance)))
            console.info("grassfield: compositor setting appearance =", root.chromeAppearance);
        if (Capabilities.has("capsule")) {
            if (dispatchRequest(Minimized.configCall("controlsSide", root.controlsSide)))
                console.info("grassfield: compositor setting controlsSide =", root.controlsSide);
            if (dispatchRequest(Minimized.configCall("accentColors", root.accentColors)))
                console.info("grassfield: compositor setting accentColors =", root.accentColors);
        }
        const sent = [];
        for (const [key, value] of root.tilingPushes()) {
            if (dispatchRequest(Minimized.configCall(key, value)))
                sent.push([key, value]);
        }
        root.tilingSent = sent;
        root.tilingSendCount++;
        root.pushLayouts();
        // Which windows are kept on top: a shell that starts, or a plugin that says its capabilities again, tells it anew.
        if (root.canKeepOnTop)
            dispatchRequest(Minimized.keepCall("", "state"));
    }

    // Filled and tiled windows follow the place the person gives the Dock and the menu bar (docs/specs/tiling.md TL42). Every setting
    // that changes what the two reserve, for all displays and for each; the first values, read at the start, move nothing.
    readonly property string reservedPlace: JSON.stringify([Settings.dockAutohide, Settings.dockPosition, Settings.dockSize, Settings.dockForm, Settings.dockAllDisplays, Settings.dockOutputs, Settings.menubarAutoHide, Settings.menubarOutputs])
    property string reservedPlaceKnown: ""
    property int reservedPlaceSends: 0 // the tiling-switches harness reads it

    function followReservedPlace(): void {
        if (!Settings.loaded || root.reservedPlace === root.reservedPlaceKnown)
            return;
        const first = root.reservedPlaceKnown === "";
        root.reservedPlaceKnown = root.reservedPlace;
        if (first || !Capabilities.has("tiling-follow"))
            return;
        root.reservedPlaceSends++;
        dispatchRequest(Minimized.tilesFollowCall());
    }

    onReservedPlaceChanged: Qt.callLater(root.followReservedPlace) // several settings in one write: once

    Connections {
        target: Settings

        function onLoadedChanged(): void {
            root.followReservedPlace();
        }
    }

    // The person's own layouts (docs/specs/tiling.md TL36): the plugin takes the whole set, ids and zones only, after each of its
    // capabilities events and after each change; the same set again changes nothing there. An older plugin (without the feature)
    // gets none, and the shell then shows the built-in layouts only (services/Layouts).
    readonly property bool canCustomLayouts: Capabilities.has("tiling-custom-layouts")
    readonly property string ownLayouts: WindowLayouts.payload(Settings.windowLayouts)

    // Only from a settings file that was read and says something: before the first read, and while the file is missing, empty or
    // malformed, the set is empty, which would free every window tiled in a layout of the person's own. A turn after the file is
    // good again: the store says so before it takes the values.
    readonly property bool layoutsKnown: Settings.validRead && !Settings.emptyFile
    onLayoutsKnownChanged: Qt.callLater(root.pushLayouts)
    // The last set sent (tests/shell/layout_strip_service.d reads it).
    property string layoutsSent: ""

    function pushLayouts(): void {
        if (!root.canCustomLayouts || !root.layoutsKnown || !dispatchRequest(Minimized.layoutsCall(root.ownLayouts)))
            return;
        root.layoutsSent = root.ownLayouts;
        console.info("grassfield: compositor layouts:", Settings.windowLayouts.length);
    }

    // The layouts during a drag (docs/specs/tiling.md TL39, TL40): the plugin takes the active layout of the desktop each display
    // shows (services/Layouts keeps it: after each push of the switches, tilingSendCount, and after each change), asks for the
    // Layout Strip with its event, and takes the boxes of the one the shell drew.
    readonly property bool canDragLayouts: Capabilities.has("tiling-drag-layouts")
    signal layoutStrip(var strip)

    function sendActiveLayouts(json: string): bool {
        return root.canDragLayouts && dispatchRequest(Minimized.activeLayoutsCall(json));
    }

    function publishLayoutStrip(json: string): bool {
        return root.canDragLayouts && dispatchRequest(Minimized.layoutStripCall(json));
    }

    // Window > Move & Resize and the tiling keys: the plugin places the window (FR49). Refused while locked (the
    // plugin refuses it too); false without the capability or for a window Hyprland does not know.
    readonly property bool canTile: Capabilities.has("window-tiling")

    function tile(toplevel: var, place: string): bool {
        if (SessionState.refuses("windows tile"))
            return false;
        if (!root.canTile)
            return false;
        return dispatchRequest(Minimized.tileCall(addressOf(toplevel), place));
    }

    // Window > Move & Resize > Arrange and its keys (TL6, TL25, TL26): the window into the first zone of a layout, the next
    // windows of its output in the others. False without the capability.
    readonly property bool canArrange: Capabilities.has("tiling-arrange")

    function arrange(toplevel: var, layout: string): bool {
        if (!root.canArrange)
            return false;
        const address = addressOf(toplevel);
        const sent = dispatchRequest(Minimized.arrangeCall(address, layout));
        if (sent)
            root.askSuggestion(address);
        return sent;
    }

    // The Layouts section and the suggestions (TL27, TL28): a window alone into a zone of a layout, a pick of the suggestions,
    // the plugin's `tiling` notice. False without the capability.
    readonly property bool canLayouts: Capabilities.has("tiling-layouts")

    // The class of an output for its Layouts section (WindowTiling.outputClass from its logical size), "" for no such output.
    function outputClassOf(screenName: string): string {
        const s = Screens.list.find(o => o.name === screenName);
        return s ? WindowTiling.outputClass(s.width, s.height) : "";
    }

    // The plugin's `tiling` change notice (WindowTiling.parseNotice): {gen, reason}.
    signal tilingNotice(var notice)

    // The window whose arrangement the shell asked last, while its suggestion may still come (TL28: only after a layout or an
    // arrangement chosen from the popover, the Window menu or the keys): {address, until} (ms since the epoch), or null.
    property var suggestionAsked: null

    function askSuggestion(address: string): void {
        const on = root.canLayouts && root.suggestionsOn && address !== "";
        root.suggestionAsked = on ? {address: address, until: Date.now() + WindowTiling.suggestionWaitMs} : null;
    }

    // A zone of the Layouts section (TL27): the window alone into zone `zone` of `layout`.
    function placeInZone(toplevel: var, layout: string, zone: int): bool {
        if (!root.canLayouts)
            return false;
        const address = addressOf(toplevel);
        const sent = dispatchRequest(Minimized.zoneCall(address, layout, zone));
        if (sent)
            root.askSuggestion(address);
        return sent;
    }

    // A window of a set opened again (services/WindowSets) into zone `zone` of `layout`, beside `withAddress` ("" for the first of
    // that layout): one tile group, as the picks of the suggestions, and no suggestion follows.
    function putInZone(toplevel: var, layout: string, zone: int, withAddress: string): bool {
        return root.canLayouts && dispatchRequest(Minimized.zoneCall(addressOf(toplevel), layout, zone, withAddress));
    }

    // Gives a floating window the frame `box` ({x, y, w, h}, whole px, layout coordinates).
    function setFrame(toplevel: var, box: var): bool {
        const top = hyprlandToplevel(toplevel);
        const data = top ? top.lastIpcObject : null;
        const requests = data && data.floating === true ? Minimized.frameRequests(top.address, box) : [];
        return requests.length > 0 && requests.every(r => dispatchRequest(r));
    }

    // A pick of the suggestions (TL28): the window `address` into zone `zone` of the layout of the window `withAddress`.
    function pickSuggestion(address: string, layout: string, zone: int, withAddress: string): bool {
        if (!root.canLayouts)
            return false;
        const sent = dispatchRequest(Minimized.zoneCall(address, layout, zone, withAddress));
        if (sent)
            root.askSuggestion(Minimized.normalizeAddress(withAddress));
        return sent;
    }

    // ---- Keep on Top (docs/specs/window-tools.md § 1) ----

    // The windows the plugin keeps above the others, as it last said (the event `kept`): their addresses, normalized. The plugin
    // holds the set; a window leaves it when it closes.
    readonly property bool canKeepOnTop: Capabilities.has("keep-on-top")
    property var keptAddresses: []
    onCanKeepOnTopChanged: {
        if (!root.canKeepOnTop)
            root.keptAddresses = [];
    }

    function isKept(toplevel: var): bool {
        return root.keptAddresses.length > 0 && root.keptAddresses.indexOf(Minimized.normalizeAddress(addressOf(toplevel))) >= 0;
    }

    function keepOnTop(toplevel: var, on: bool): bool {
        if (SessionState.refuses("windows keep"))
            return false;
        return root.canKeepOnTop && dispatchRequest(Minimized.keepCall(addressOf(toplevel), on ? "on" : "off"));
    }

    // ---- the Full Screen tile (docs/specs/tiling.md TL33; ADR-0036 D40-D47) ----

    // Full Screen › Left or Right of Screen and Exit Full Screen of a window of a Split View Desktop: the plugin's split and
    // unsplit. Nothing without the capability, nothing while locked.
    readonly property bool canSplit: Capabilities.has("tiling-split")
    // Step 6d (ADR-0036 D71): unsplit's Make Window Full Screen and Replace Tiled Window (a plugin before 6d would ignore them).
    readonly property bool canSplitRows: Capabilities.has("tiling-split-rows")
    // Step 6e (ADR-0036 D73): a Split View window's titlebar is away and no strip is kept above it (the Overview's band).
    readonly property bool splitTitlesAway: Capabilities.has("tiling-split-titles")
    // ADR-0036 D47: while Stages shows its strip the plugin refuses Left and Right of Screen; the rows are greyed.
    readonly property bool splitBlocked: root.stagesAvailable && Settings.windowsStages

    // The Split View Desktop `workspaceId` is (TilingLink.splits, from the plugin's reply), or null.
    function splitOf(workspaceId: int): var {
        return WindowTiling.splitOfWorkspace(TilingLink.splits, workspaceId);
    }

    // The window is a member of a Split View Desktop (one of its two windows, whatever its state; another window there is none,
    // ADR-0036 D52).
    function inSplit(toplevel: var): bool {
        const address = addressOf(toplevel);
        return address !== "" && WindowTiling.splitOfWindow(TilingLink.splits, address) !== null;
    }

    // The window fits half of its output (ADR-0036 D57; from the plugin's last reply: not known yet counts as fitting, the plugin
    // still refuses it).
    function fitsHalf(toplevel: var): bool {
        return WindowTiling.fitsHalf(TilingLink.unfit, addressOf(toplevel));
    }

    // The window is of fixed size (ADR-0040 step 1b; from the plugin's last reply: not known yet counts as not, the plugin still
    // opens nothing from its zoom light).
    function fixedSize(toplevel: var): bool {
        return WindowTiling.isFixed(TilingLink.fixed, addressOf(toplevel));
    }

    // The window is filled by Zoom or Fill (ADR-0036 D78; from the plugin's last reply: not known yet counts as not).
    function isFilled(toplevel: var): bool {
        return WindowTiling.isFilled(TilingLink.filled, addressOf(toplevel));
    }

    // The zones and the places the window does not fit, {zones, places} (ADR-0036 D69; from the plugin's last reply: not known
    // yet, nothing is greyed and the plugin still refuses what does not fit).
    function fitOf(toplevel: var): var {
        return WindowTiling.fitOf(TilingLink.unfitZones, addressOf(toplevel));
    }

    // The output shows a Split View Desktop: its menu bar and its Dock hide there and show at their edge, as in full screen.
    function splitShown(screenName: string): bool {
        const mon = monitorByName(screenName);
        return mon && mon.activeWorkspace ? root.splitOf(mon.activeWorkspace.id) !== null : false;
    }

    // Left or Right of Screen (D41-D43): the window in that half of a new Split View Desktop, then the suggestions of the other
    // half (always: the Split View asks for its second window; "Suggest windows to fill the rest of a layout" governs the
    // layouts only). Refused while locked; false without the capability or for an invalid window or side.
    function split(toplevel: var, side: string): bool {
        if (SessionState.refuses("windows split"))
            return false;
        if (!root.canSplit)
            return false;
        const address = addressOf(toplevel);
        const call = Minimized.splitCall(address, side);
        if (call === "")
            return false;
        root.suggestionAsked = root.canLayouts ? {address: address, until: Date.now() + WindowTiling.suggestionWaitMs} : null;
        const sent = dispatchRequest(call);
        if (!sent)
            root.suggestionAsked = null;
        return sent;
    }

    // A window of a Split View Desktop leaves it. Exit Full Screen and Move Window to Desktop (D44, `how` "desktop" or none):
    // back to its Desktop and box, the other window fills alone; Make Window Full Screen ("fullscreen") then full screen there;
    // Replace Tiled Window ("replace": its half waits for the window picked, D71). Refused while locked; false without the
    // capability (the rows' without tiling-split-rows), or for an invalid window or `how`.
    function unsplit(toplevel: var, how: var): bool {
        if (SessionState.refuses("windows unsplit"))
            return false;
        if (!root.canSplit || !WindowTiling.unsplitAllowed(how, root.canSplitRows))
            return false;
        return dispatchRequest(Minimized.unsplitCall(addressOf(toplevel), how));
    }

    // The window's Split View Desktop holds two windows: Replace Tiled Window has a window to keep (D71).
    function splitPair(toplevel: var): bool {
        return WindowTiling.splitPair(TilingLink.splits, addressOf(toplevel));
    }

    // D43: the picker of a Split View Desktop ended without a second window (services/TilingSuggest): the window `address`
    // fills it alone. Refused while locked (the picker's end is acted on again at the unlock); false for a window that is no
    // member of a Split View Desktop.
    function fillAlone(address: string): bool {
        if (SessionState.refuses("windows fill alone"))
            return false;
        const toplevel = toplevelByAddress(address);
        if (!toplevel || !root.inSplit(toplevel))
            return false;
        return root.tile(toplevel, "fill");
    }

    // Joined windows (TL43, TL44; owner decision Q-190): they go to the Dock and come back together, one after the other, and their group
    // is moved, set out and made again by the plugin.
    readonly property bool canJoin: Capabilities.has("tiling-join")

    // The joined group of `toplevel` (WindowTiling.parseJoined), or null.
    function joinedGroup(toplevel: var): var {
        const own = root.canJoin && toplevel ? addressOf(toplevel) : "";
        return own !== "" ? WindowTiling.joinedOf(TilingLink.joined, own) : null;
    }

    // Its other windows, those `wanted(toplevel)` says yes to.
    function joinedWith(toplevel: var, wanted: var): var {
        const own = addressOf(toplevel), group = root.joinedGroup(toplevel);
        return group ? group.members.filter(m => m.address !== Minimized.normalizeAddress(own)).map(m => toplevelByAddress(m.address)).filter(t => t && wanted(t)) : [];
    }

    // What is still to do for the others, a step each motion.joinStagger.
    StepQueue {
        id: joinSteps
        gap: Appearance.reduceMotion ? 0 : Tokens.motionJoinStagger
    }
    // They are on their way back from the Dock: their tab waits for them.
    readonly property bool joinReturning: joinReturn.running
    Timer {
        id: joinReturn
        interval: Appearance.duration(Tokens.motionDropOut)
    }

    function groupMove(address: string): bool {
        return root.canJoin && !SessionState.refuses("joined group move") && dispatchRequest(Minimized.groupMoveCall(address));
    }

    function groupForm(address: string, form: string): bool {
        return root.canJoin && !SessionState.refuses("joined group layout") && dispatchRequest(Minimized.groupFormCall(address, form));
    }

    // `windows`: [{address, frame}] in layout coordinates.
    function groupJoin(windows: var): bool {
        return root.canJoin && !SessionState.refuses("joined group") && dispatchRequest(Minimized.groupJoinCall(windows));
    }

    // Tile groups (TL29): a window brought forward from the Dock, its menu, the menu bar's Window menu, the app switcher or
    // the Overview brings its tile group forward; the Dock menu's Show Tile Group; an Overview drop moves the group
    // (TilingLink.groups). Nothing without the capability, nothing while locked.
    readonly property bool canGroups: Capabilities.has("tiling-groups")

    // The tile group of the window `address` (with or without 0x) comes forward: its members on screen on its Desktop in
    // their stacking order, then the window when it is on screen (the plugin's group_front). Sent after the window's
    // activation or restore, through the dispatch channel; the plugin's result does not depend on which reaches it first
    // (a window on a special workspace is not raised, its restore raises it). Only for a window in a group of the last
    // reply (WindowTiling.membersOf); refused while locked (the plugin refuses too). What happened, for the tiling-switches
    // harness: "locked", "off" ("Bring tile groups forward together" is off, TL32: the window comes forward alone), or
    // groupFront's answer.
    function groupForward(address: string): string {
        if (SessionState.refuses("tile group forward"))
            return "locked";
        if (!Settings.windowsTilingGroups)
            return "off";
        return groupFront(address);
    }

    // group_front for a window in a group of the last reply, never while locked: the activation paths through groupForward
    // (the switch), Show Tile Group directly (the user asked for the group, whatever the switch; ADR-0036 D37). "locked",
    // "unavailable" (no tiling-groups), "no group", "sent" or "failed" (the dispatch refused the call).
    function groupFront(address: string): string {
        if (SessionState.refuses("tile group forward"))
            return "locked";
        if (!root.canGroups)
            return "unavailable";
        if (WindowTiling.membersOf(TilingLink.groups, address).length === 0)
            return "no group";
        return dispatchRequest(Minimized.groupFrontCall(address)) ? "sent" : "failed";
    }

    // The camera pointer of the capture toolbar's window pick on or off (capture-suite.md C2b; a no-op without the plugin).
    function capturePointer(on: bool): void {
        root.dispatchRequest(Minimized.capturePointerCall(on));
    }

    // Activate (activate) a window, its tile group coming forward with it.
    function activateWithGroup(toplevel: var): void {
        if (!toplevel)
            return;
        activate(toplevel);
        groupForward(addressOf(toplevel));
        activateAlone(panelOf(toplevel));
    }

    // Restore a minimized window (unminimize: a Dock tile, the Overview's strip), its tile group coming forward with it.
    function unminimizeWithGroup(toplevel: var): void {
        if (!toplevel)
            return;
        unminimize(toplevel);
        groupForward(addressOf(toplevel));
    }

    // The windows `addresses` (lower-case hex without 0x) as WindowTiling's group functions take them: {address, workspace
    // (Hyprland's id: a special workspace is negative), active (shown), minimized, parked (on no Desktop)}.
    function groupWindowFacts(addresses: var): var {
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        const minimized = minimizedAddresses().map(a => Minimized.normalizeAddress(a));
        return all.map(t => {
            const address = Minimized.normalizeAddress(t.address);
            const ws = t.workspace;
            const isMin = minimized.indexOf(address) >= 0;
            return {
                address: address,
                workspace: ws ? ws.id : 0,
                active: !!(ws && ws.active),
                minimized: isMin,
                parked: isMin || !ws || ws.id <= 0
            };
        }).filter(w => addresses.indexOf(w.address) >= 0);
    }

    // The Dock menu's Show Tile Group (TL29, D30): the steps of WindowTiling.tileGroupSteps for the app's window `toplevel`
    // and its group `members`, sent in that order through the dispatch channel (the group's Desktop, the restores, the
    // focus, the group).
    function showTileGroup(toplevel: var, members: var): void {
        const own = addressOf(toplevel);
        if (own === "")
            return;
        root.endShowDesktop();
        const group = members.map(a => Minimized.normalizeAddress(a)).concat([own]);
        for (const step of WindowTiling.tileGroupSteps(own, members, groupWindowFacts(group))) {
            switch (step.op) {
            case "space":
                focusSpace(step.id);
                break;
            case "restore":
                unminimize(toplevelByAddress(step.address));
                break;
            case "move":
                dispatchRequest(moveRequest(step.address, String(step.id))); // hidden with its app: back with the group
                break;
            case "activate":
                activate(toplevel);
                break;
            case "focus":
                dispatchRequest(Minimized.focusWindowRequest(step.address));
                break;
            case "groupFront":
                groupFront(step.address);
                break;
            }
        }
    }

    // The tiling popover of the zoom light (TL22-TL26): the plugin's hover event, its keyboard opening and Move to <display>.
    readonly property bool canTileHover: Capabilities.has("tile-hover")

    // The plugin's tile-hover event (WindowTiling.parseHover): {address, state: "enter" | "leave" | "open", light, tileable}.
    signal tileHover(var hover)

    // The other button on a window's titlebar (WindowTiling.parseTitlebarMenu): {address, x, y}. AppMenus opens the Window menu there.
    signal titlebarMenu(var menu)
    function pointOn(x: real, y: real): var {
        return WindowTiling.pointOn(x, y, root.screenList());
    }

    // The outputs where a full-screen window's titlebar is revealed at the top edge (the plugin's titlebar-reveal event,
    // WindowTiling.revealsAfter; ADR-0036 D65): the menu bar there comes and goes with it. Empty without the plugin.
    property var titlebarReveals: []

    function titlebarRevealedOn(screenName: string): bool {
        return root.titlebarReveals.indexOf(screenName) >= 0;
    }

    // The window Hyprland names `address` (lower-case hex without 0x), as a foreign-toplevel handle, or null.
    function toplevelByAddress(address: string): var {
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        for (let i = 0; i < all.length; i++) {
            if (Minimized.normalizeAddress(all[i].address) === address)
                return all[i].wayland;
        }
        return null;
    }

    // The screens as WindowTiling takes them ({name, model, x, y, width, height}, logical).
    function screenList(): var {
        return Screens.list.map(s => ({name: s.name, model: s.model, x: s.x, y: s.y, width: s.width, height: s.height}));
    }

    // Where the tiling popover opens for a zoom light (global layout coordinates): WindowTiling.popoverAnchor.
    function popoverAnchor(light: var): var {
        return WindowTiling.popoverAnchor(light, root.screenList());
    }

    // The outputs a window can move to (WindowTiling.otherOutputs: [{name, model, builtIn}]); none without the capability.
    function otherOutputs(toplevel: var): var {
        const top = hyprlandToplevel(toplevel);
        if (!root.canTileHover || !top)
            return [];
        return WindowTiling.otherOutputs(root.screenList(), windowScreenName(top));
    }

    // Super+Ctrl+L (TL26): the plugin answers with the tile-hover "open" event of that window. False when not sent.
    function openTilingPopover(toplevel: var): bool {
        if (!root.canTileHover)
            return false;
        return dispatchRequest(Minimized.tilePopoverCall(addressOf(toplevel)));
    }

    // Move to <display> (TL23): the window onto that output, in the same tile when it is tiled. False when not sent.
    function moveToOutput(toplevel: var, output: string): bool {
        if (!root.canTileHover)
            return false;
        return dispatchRequest(Minimized.moveToCall(addressOf(toplevel), output));
    }

    // Super+Ctrl+Alt+Left/Right (TL26): the window onto the next output that way (WindowTiling.nextOutput).
    function moveToNextOutput(toplevel: var, direction: string): bool {
        const top = hyprlandToplevel(toplevel);
        const next = top ? WindowTiling.nextOutput(root.screenList(), windowScreenName(top), direction) : "";
        return next !== "" && root.moveToOutput(toplevel, next);
    }

    Connections {
        target: Capabilities

        function onFeaturesChanged(): void {
            Qt.callLater(root.pushPluginConfig);
            root.sendHomesAgain();
        }

        function onPluginPresentChanged(): void {
            Qt.callLater(root.pushPluginConfig);
            root.sendHomesAgain();
            if (!Capabilities.pluginPresent)
                root.titlebarReveals = []; // a plugin gone (unloaded, Hyprland restarted) reveals nothing any more
        }
    }

    // The handshake may have completed before this singleton was first used.
    Component.onCompleted: {
        followReservedPlace();
        pushPluginConfig();
        pushStagesFlag();
        // Always, whatever the value: Hyprland outlives the shell, so a restarted shell (or one that finds the setting off
        // after a config reset) must not leave the compositor on the reduced animations of the previous run.
        pushMotion();
        // The same for the blur and the window edge: the compositor keeps the values of the previous run.
        pushBlur();
        // And the ground, once known (ADR-0040 ID-2; onGroundKnownChanged otherwise).
        pushGround();
        pushEdge();
        pushShadow();
    }

    function isMinimized(toplevel: var): bool {
        return Minimized.has(root.minimized, toplevel);
    }

    // Closed windows leave the minimized list.
    Connections {
        target: root.toplevels

        function onValuesChanged(): void {
            if (root.minimized.length > 0)
                root.minimized = Minimized.prune(root.minimized, root.toplevels.values);
        }
    }

    // Rebuilds the minimized list from windows sitting on special:minimized (the shell may have
    // restarted since they were minimized). Window data is re-read first, then merged. A window
    // whose latest move event took it elsewhere is skipped: re-read data can predate that move
    // (fast minimize/restore sequences re-added restored windows before this check).
    function syncMinimized(): void {
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        let list = root.minimized;
        for (let i = 0; i < all.length; i++) {
            const top = all[i];
            if (!top.wayland || !top.workspace || top.workspace.name !== minimizedWorkspace)
                continue;
            const address = Minimized.normalizeAddress(top.address);
            if (address === "" || (root.lastWorkspace.has(address) && root.lastWorkspace.get(address) !== minimizedWorkspace))
                continue;
            list = Minimized.add(list, {toplevel: top.wayland, address: address, appId: top.wayland.appId, title: top.wayland.title});
        }
        if (list !== root.minimized)
            root.minimized = list;
    }

    // Latest workspace name per window address, from movewindowv2 events: ordered and
    // authoritative, unlike re-read window data.
    property var lastWorkspace: new Map()

    // A window moved: onto special:minimized (by the plugin, the fallback or anything else) it is
    // recorded; off it (restored by any means) its record goes, so the Dock never shows a stale tile.
    function onWindowMoved(data: string): void {
        const move = Minimized.parseMoveWindowV2(data);
        if (!move)
            return;
        root.lastWorkspace.set(move.address, move.workspace);
        delete root.unconfirmed[move.address];
        let list = root.minimized;
        if (move.workspace === minimizedWorkspace) {
            const top = (Hyprland.toplevels ? Hyprland.toplevels.values : []).find(t => Minimized.normalizeAddress(t.address) === move.address);
            if (top && top.wayland)
                list = Minimized.add(list, {toplevel: top.wayland, address: move.address, appId: top.wayland.appId, title: top.wayland.title});
            else
                minimizedSyncTimer.restart(); // handle not matched yet: merge once window data arrived
        } else {
            list = list.filter(r => r.address !== move.address);
        }
        if (list.length !== root.minimized.length)
            root.minimized = list;
    }

    // Debounced: re-read window data, then rebuild the list once it has arrived.
    Timer {
        id: minimizedSyncTimer
        interval: 100
        onTriggered: {
            Hyprland.refreshToplevels();
            minimizedMergeTimer.restart();
        }
    }

    Timer {
        id: minimizedMergeTimer
        interval: 200
        onTriggered: root.syncMinimized()
    }

    // First rebuild shortly after the shell starts (Hyprland data has to arrive first).
    Timer {
        running: true
        interval: 600
        onTriggered: minimizedSyncTimer.restart()
    }

    // The titlebar button (plugin) posts a minimize-request event, and so does a tagged window's own minimize button
    // (GF-056 P8); the address is validated. Like the SUPER+M binding, nothing behind the lock moves (GF-116).
    function minimizeByAddress(address: string): void {
        if (SessionState.refuses("windows minimize request"))
            return;
        const wanted = Minimized.normalizeAddress(address);
        if (wanted === "")
            return;
        const top = (Hyprland.toplevels ? Hyprland.toplevels.values : []).find(t => Minimized.normalizeAddress(t.address) === wanted);
        if (top && top.wayland)
            root.minimize(top.wayland);
    }

    // Hide: the windows of the app that are on show. Its minimized ones stay in the Dock, as Hide Others leaves them (docs/specs/dock.md
    // requirement 11: a minimized window keeps its tile until it is opened), so they do not come back with the app.
    function hideApp(appId: string): void {
        toplevelsFor(appId).filter(t => !isMinimized(t)).forEach(t => hide(t));
    }

    // Windows parked on special:hidden by hide(): [{address, toplevel}].
    function hiddenWindows(revision: int): var {
        const out = [];
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        for (let i = 0; i < all.length; i++) {
            if (all[i].workspace && all[i].workspace.name === hiddenWorkspace)
                out.push({address: all[i].address, toplevel: all[i].wayland});
        }
        return out;
    }

    // "Show All": brings every hidden window back to the desktop it was hidden from (homeOf).
    function showAll(): void {
        hiddenWindows(0).forEach(w => dispatchRequest(moveRequest(Minimized.normalizeAddress(w.address), root.homeOf(w.address))));
    }

    // ---- Show Desktop (Super+F3, GF-106) ----
    //
    // Moves the windows of every display's Space aside (to special:desktop) and hands the keyboard to the desktop icons.
    // Switching Space, opening a window, activating a window (Dock, switcher, an app) or pressing it again ends it: every
    // window goes back to its Space in its tiling order and, for the second press, the window that had the focus gets it again.
    // The record is kept in the state dir, so a restarted shell (or one that crashed) puts the windows back at start.
    // Does nothing with Stages on (a stage cannot be rebuilt window by window, docs/specs/stages.md ST8/ST9), and minimized
    // or hidden windows are left alone.
    //
    // All the decisions are in ShowDesktopFlow.js (a pure reducer) run by ShowDesktopController.qml, which listens to the
    // Hyprland events itself (tests/unit/tst_showdesktopflow.qml, tst_showdesktopreplay.qml, tst_showdesktopglue.qml). This file
    // only tells it how to read the window list and the Spaces, where to send the requests and where the record file is.
    readonly property string desktopStateDir: Mode.stateDir
    readonly property string desktopStatePath: desktopStateDir + "/show-desktop.json"

    function toplevelData(): var {
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        return all.map(t => {
            const at = Minimized.listOf(t.lastIpcObject ? t.lastIpcObject.at : null, [0, 0]);
            return {
                address: t.address,
                workspace: t.workspace ? t.workspace.id : 0,
                parked: t.workspace ? t.workspace.name === ShowDesktop.PARKING : false,
                x: at[0],
                y: at[1],
                minimized: t.wayland ? isMinimized(t.wayland) : false,
                hidden: t.wayland ? isHidden(t.wayland) : false
            };
        });
    }

    // [{name, workspace}]: the Space each display shows now.
    function shownSpaces(): var {
        const all = Hyprland.monitors ? Hyprland.monitors.values : [];
        return all.filter(m => m.activeWorkspace).map(m => ({name: m.name, workspace: m.activeWorkspace.id}));
    }

    ShowDesktopController {
        id: showDesktopFlow

        eventSource: Hyprland
        readWindows: () => root.toplevelData()
        readShown: () => root.shownSpaces()
        readFocused: () => {
            const focused = root.focusedToplevel ? root.hyprlandToplevel(root.focusedToplevel) : null;
            return focused ? focused.address : "";
        }
        readCurrentWorkspace: () => Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace ? Hyprland.focusedMonitor.activeWorkspace.id : 0
        readLoaded: () => !!Hyprland.toplevels && Hyprland.toplevels.values.length > 0
        stages: Settings.windowsStages
        dispatch: request => root.dispatchRequest(request)
        refreshWindows: () => Hyprland.refreshToplevels()
        onPersistRequested: text => {
            if (desktopFile.path !== "")
                desktopFile.write(text);
        }
        onFocusDesktopRequested: DesktopState.focusRequested()
    }

    // Ends Show Desktop for an activation by the shell itself (activate(), unminimize()): true when it was on.
    function endShowDesktop(): bool {
        return showDesktopFlow.endForActivation();
    }

    // Super+F3. With Plateaus on the press moves nothing (a plateau cannot be rebuilt window by window): it is said, in the
    // on-screen card (Osd), since a key that is listed and stays silent looks broken (audit of 2026-12-25).
    signal showDesktopRefused
    function showDesktop(): void {
        if (Settings.windowsStages && showDesktopFlow.records.length === 0)
            root.showDesktopRefused();
        showDesktopFlow.press();
    }

    // A display plugged or unplugged: the Spaces the displays show are compared again (a removed display ends Show Desktop).
    Connections {
        target: Screens

        function onListChanged(): void {
            showDesktopFlow.screensChanged();
        }
    }

    Process {
        id: desktopPrepare
        // Bounded (stability audit ST-C07): what follows waits for its end. Cut, the file is read all the same (it fails: no records).
        command: ["timeout", "-k", "1", "10", "sh", "-c", "umask 077; mkdir -p -m 700 \"$1\"; chmod 700 \"$1\"; [ -e \"$2\" ] || install -m 600 /dev/null \"$2\"; chmod 600 \"$2\"", "sh", root.desktopStateDir, root.desktopStatePath]
        running: true
        onRunningChanged: {
            if (!running)
                desktopFile.path = root.desktopStatePath;
        }
    }

    // A StateFile (stability audit of 2026-12-30, ST-C08): a FileView's setText() waits, on the interface thread, for the write
    // before it, and two presses of Show Desktop on a busy disk stopped the shell for as long.
    StateFile {
        id: desktopFile
        onLoaded: showDesktopFlow.recordsLoaded(desktopFile.text())
    }

    // "Hide Others": hides every visible window of other apps.
    function hideOthers(appId: string): void {
        const keep = appId.toLowerCase();
        const all = root.toplevels ? root.toplevels.values : [];
        for (let i = 0; i < all.length; i++) {
            if (appIdOf(all[i]).toLowerCase() !== keep && !isMinimized(all[i]))
                hide(all[i]);
        }
    }

    // Number of visible (not minimized, not hidden) windows of other apps.
    function othersCount(appId: string, revision: int): int {
        const keep = appId.toLowerCase();
        const hidden = hiddenWindows(revision).map(w => w.toplevel);
        const all = root.toplevels ? root.toplevels.values : [];
        return all.filter(t => appIdOf(t).toLowerCase() !== keep && !isMinimized(t) && hidden.indexOf(t) < 0).length;
    }

    // Regular workspace id of a toplevel, 0 if unknown (special workspaces report <= 0).
    function spaceOf(toplevel: var): int {
        const top = hyprlandToplevel(toplevel);
        return top && top.workspace && top.workspace.id > 0 ? top.workspace.id : 0;
    }

    // Raise every visible window of an app, the most recent last so that it ends up focused.
    function bringAllToFront(appId: string): void {
        const list = toplevelsFor(appId).filter(t => !isMinimized(t));
        const top = mostRecent(list);
        list.filter(t => t !== top).forEach(t => activate(t));
        if (top)
            activate(top);
    }

    // Zoom is Fill (ADR-0036 D78): with the plugin's "zoom-fill" the plugin's zoom toggle (the window fills its work area as
    // a tile, with the margins, and a second Zoom brings back its box from before); without it the "maximized" fullscreen
    // mode, toggled by a dispatch (the foreign-toplevel `maximized` request is ignored: windows.lua suppresses maximize
    // events). Full screen = fullscreen (ADR-0002), through the foreign-toplevel protocol.
    function toggleZoom(toplevel: var): void {
        const top = hyprlandToplevel(toplevel);
        if (top && dispatchRequest(Minimized.zoomRequest(top.address, Capabilities.has("zoom-fill"))))
            requestWindowRefresh();
    }

    // Zoom state from Hyprland's window data (fullscreen mode 1), reactive on `revision`.
    function isZoomed(toplevel: var, revision: int): bool {
        const top = hyprlandToplevel(toplevel);
        return top ? Minimized.isZoomed(top.lastIpcObject) : false;
    }

    // Window data is only re-read on request. Events that change window state (fullscreen,
    // floating mode, title) request a re-read; requests inside one 50 ms window coalesce into a
    // single refresh (trailing edge, never starved by a burst), then bindings are notified once
    // the data has arrived.
    function requestWindowRefresh(): void {
        if (!windowRefreshTimer.running)
            windowRefreshTimer.start();
    }

    Timer {
        id: windowRefreshTimer
        interval: 50
        onTriggered: {
            Hyprland.refreshToplevels();
            windowNotifyTimer.restart();
            if (!windowNotifyWait.running)
                windowNotifyWait.start();
        }
    }

    Timer {
        id: windowNotifyTimer
        interval: 100
        onTriggered: {
            windowNotifyWait.stop();
            root.topologyRevision++;
        }
    }

    // The longest the notice above is put off (stability audit of 2026-12-30, ST-C11): each re-read starts its 100 ms again, so
    // a steady stream of window events (one every 50 to 100 ms) kept the lists on old data for as long as it lasted. The
    // notice after the last re-read still comes from the timer above.
    readonly property int refreshMaxWaitMs: 500
    Timer {
        id: windowNotifyWait
        interval: root.refreshMaxWaitMs
        onTriggered: root.topologyRevision++
    }

    // A window's title changed (its HyprlandToplevel already has it): the lists built from topologyRevision are rebuilt once
    // within titleNotifyTimer's interval, whatever the number of title events meanwhile (started, never restarted: a steady
    // stream of titles still updates them). tests/shell/title_events.sh.
    function titlesChanged(): void {
        if (!titleNotifyTimer.running)
            titleNotifyTimer.start();
    }

    Timer {
        id: titleNotifyTimer
        interval: 250
        onTriggered: root.topologyRevision++
    }

    function toggleFullscreen(toplevel: var): void {
        if (toplevel)
            toplevel.fullscreen = !toplevel.fullscreen;
    }

    // Hyprland-independent entry points for key bindings (SUPER+M, SUPER+H). None acts while the session is locked
    // (GF-116: windows behind the lock are neither moved nor focused).
    IpcHandler {
        target: "windows"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function minimize(): void {
            if (!SessionState.refuses("windows minimize"))
                root.minimize(root.focusedToplevel);
        }

        // Super+Ctrl+arrows / Super+Ctrl+R: the focused window to a half, or back to its size.
        function tile(place: string): void {
            if (!SessionState.refuses("windows tile"))
                root.tile(root.focusedToplevel, place);
        }

        // Super+Ctrl+Shift+arrows and Super+Ctrl+Alt+Shift+arrows (TL26): the focused window and the next ones into a layout.
        function arrange(layout: string): void {
            if (!SessionState.refuses("windows arrange"))
                root.arrange(root.focusedToplevel, layout);
        }

        // Super+Ctrl+L (TL26): the tiling popover of the focused window, with the keyboard.
        function tilePopover(): void {
            if (!SessionState.refuses("windows tilePopover"))
                root.openTilingPopover(root.focusedToplevel);
        }

        // Super+Ctrl+Alt+Left/Right (TL26): the focused window onto the next output ("left" or "right").
        function nextOutput(direction: string): void {
            if (!SessionState.refuses("windows nextOutput"))
                root.moveToNextOutput(root.focusedToplevel, direction);
        }

        function hide(): void {
            if (root.focusedAppId !== "" && !SessionState.refuses("windows hide"))
                root.hideApp(root.focusedAppId);
        }

        // Super+Q: every window of the application in front is asked to close, as the app menu's Quit does; several ask first.
        function quit(): void {
            if (root.focusedAppId !== "" && !SessionState.refuses("windows quit"))
                Power.quitApp(root.toplevelsFor(root.focusedAppId));
        }

        // SUPER+F3 (Super as ⌘, CLAUDE.md §2): Show Desktop.
        function showDesktop(): void {
            root.showDesktop();
        }

        // SUPER+`: next window of the focused app (Super as ⌘).
        function cycleApp(): void {
            if (SessionState.refuses("windows cycleApp"))
                return;
            const pool = root.toplevelsFor(root.focusedAppId).filter(t => !root.isMinimized(t));
            if (pool.length > 1)
                root.activate(root.nextAfter(pool, root.focusedToplevel));
        }
    }

    IpcHandler {
        target: "desktops"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        // Super+Ctrl+1..9 and Super+Alt+Left/Right: "1" to "9", "previous" or "next".
        function go(where: string): void {
            if (!SessionState.refuses("desktops go"))
                root.goToDesktop(where, false);
        }

        // The same with Shift: the window in front goes along.
        function send(where: string): void {
            if (!SessionState.refuses("desktops send"))
                root.goToDesktop(where, true);
        }
    }

    // Ask the client to close this window (xdg close request, not a kill).
    function close(toplevel: var): void {
        if (toplevel)
            toplevel.close();
    }

    // End the compositor session. In Lua mode Quickshell evaluates `hl.dispatch(<request>)`.
    function exitSession(): void {
        Hyprland.dispatch(Hyprland.usingLua ? "hl.dsp.exit()" : "exit");
    }

    // ---- Overview support (spec overview.md): Spaces (workspaces) and window geometry ----

    // Bumped on Hyprland events that change windows or workspaces, so that bindings calling
    // spacesOn()/windowsOn() with it as an argument re-evaluate.
    property int topologyRevision: 0
    // While true, window/workspace events trigger a debounced re-read of Hyprland's data (new
    // windows only carry geometry after a refresh). Overview sets it while open.
    property bool refreshOnEvents: false

    // A desktop (a workspace of id > 0) was made or removed by Hyprland (`createworkspacev2`, `destroyworkspacev2`): the active layout of
    // that id goes (services/Layouts.qml).
    signal desktopAdded(int id)
    signal desktopRemoved(int id)

    // Hyprland read its configuration again: what was asked of it while it runs is forgotten, and the pushes of this file are made.
    signal configReloaded

    Timer {
        id: refreshTimer
        interval: 60
        onTriggered: {
            refreshWait.stop();
            root.refreshSpaces();
        }
    }

    // The same bound for the re-read the Overview asks for (ST-C11): every window event starts refreshTimer again, and windows
    // that open, close or move more often than its interval left the open Overview without any re-read.
    Timer {
        id: refreshWait
        interval: root.refreshMaxWaitMs
        onTriggered: {
            refreshTimer.stop();
            root.refreshSpaces();
        }
    }

    // The event socket is watched (stability audit of 2026-12-30, ST-C01; EventEcho.js): Hyprland drops a subscriber whose queue
    // overflows, and Quickshell can neither see it nor connect again. An echo every 30 s; two in a row that Hyprland confirmed
    // and that never came: the shell of a session exits with EventEcho.EXIT_CODE, and systemd starts it again with a new
    // connection (Restart=always; the loop detector counts it as any failure). Outside a session (a dev shell nobody
    // restarts) it is only said; tests set `endWhenStreamLost`.
    property bool endWhenStreamLost: Mode.session
    readonly property EventStreamCheck eventStream: EventStreamCheck {
        id: eventCheck

        requestPath: Hyprland.requestSocketPath || ""
        usingLua: Hyprland.usingLua
        onLost: {
            console.error("grassfield-shell: the compositor's event stream is lost (" + EventEcho.LOST_AFTER + " echoes in a row that Hyprland confirmed never arrived): windows, desktops and keys no longer reach the shell" + (root.endWhenStreamLost ? "; exiting with status " + EventEcho.EXIT_CODE + " to be started again with a new connection" : "; restart the shell"));
            if (root.endWhenStreamLost)
                Qt.exit(EventEcho.EXIT_CODE);
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            eventCheck.heardEvent(event.name, event.data);
            if (event.name === "grassfield") {
                // One parser per event, chosen by the message's type (stability audit of 2026-12-30, ST-C10: every plugin event
                // ran all seven, each parsing the JSON again; a pointer crossing titlebars sends them by the dozen). Each parser
                // still checks its own message whole.
                switch (Minimized.eventType(event.data)) {
                case "minimize-request":
                    {
                        const address = Minimized.minimizeRequestAddress(event.data);
                        if (address !== "")
                            root.minimizeByAddress(address);
                        break;
                    }
                case "tile-hover":
                    {
                        const hover = WindowTiling.parseHover(event.data);
                        if (hover)
                            root.tileHover(hover);
                        break;
                    }
                case "titlebar-menu":
                    {
                        const menu = WindowTiling.parseTitlebarMenu(event.data);
                        if (menu)
                            root.titlebarMenu(menu);
                        break;
                    }
                case "layout-strip":
                    {
                        const strip = WindowTiling.parseLayoutStrip(event.data);
                        if (strip)
                            root.layoutStrip(strip);
                        break;
                    }
                case "kept":
                    {
                        const kept = WindowTiling.parseKept(event.data);
                        if (kept)
                            root.keptAddresses = kept;
                        break;
                    }
                case "tiling":
                    {
                        const notice = WindowTiling.parseNotice(event.data);
                        if (notice)
                            root.tilingNotice(notice);
                        break;
                    }
                case "titlebar-reveal":
                    {
                        const reveal = WindowTiling.parseTitlebarReveal(event.data);
                        if (reveal)
                            root.titlebarReveals = WindowTiling.revealsAfter(root.titlebarReveals, reveal);
                        break;
                    }
                }
                return;
            }
            if (event.name === "bell") {
                root.bell(Minimized.normalizeAddress(event.data));
                return;
            }
            if (event.name === "urgent") {
                const urgent = Minimized.normalizeAddress(event.data);
                if (urgent !== "")
                    root.attention(urgent);
                return;
            }
            if (root.interruptingEvents.indexOf(event.name) >= 0)
                root.interrupted(event.name);
            if (event.name === "openlayer" || event.name === "closelayer")
                root.openLayers = LayerWait.track(root.openLayers, event.name, event.data);
            if (event.name === "closelayer") {
                root.layerClosed(event.data);
                return;
            }
            if (event.name === "activespecialv2") {
                // "<id>,<name>,<monitor>": the minimized parking workspace must never show as
                // an overlay (a window minimized while it is focused would keep it open).
                if (event.data.split(",")[1] === root.minimizedWorkspace)
                    Hyprland.dispatch("hl.dsp.workspace.toggle_special(\"minimized\")");
                return;
            }
            // A title change carries the title (`windowtitlev2>>ADDRESS,TITLE`), and Quickshell has already set it on that
            // window's HyprlandToplevel (`title`, which every window list here reads) before this handler runs: nothing is
            // read again from Hyprland. Terminals and web apps change their titles all the time; re-reading `j/clients` for each
            // event cost 1.4 % of a core at 10 events a second with no window open (stability audit 2026-11-30, 4.4). The
            // window lists (Overview's labels, the capture toolbar's window mode) follow at most four times a second.
            if (event.name === "windowtitlev2") {
                root.titlesChanged();
                return;
            }
            if (event.name === "fullscreen" || event.name === "changefloatingmode" || root.fullscreenRefreshEvents.indexOf(event.name) >= 0)
                root.requestWindowRefresh();
            if (event.name === "movewindowv2")
                root.onWindowMoved(event.data);
            else if (event.name === "openwindow") {
                minimizedSyncTimer.restart(); // a window may map directly onto special:minimized
                const opened = Minimized.normalizeAddress(event.data.split(",")[0]);
                if (opened !== "")
                    root.windowOpened(opened);
            } else if (event.name === "closewindow") {
                const closed = Minimized.normalizeAddress(event.data);
                root.lastWorkspace.delete(closed);
                root.hiddenFrom.delete(closed);
                if (closed !== "")
                    root.windowClosed(closed);
            }
            if (event.name === "createworkspacev2" || event.name === "destroyworkspacev2") {
                const desktop = DesktopNames.eventId(event.data);
                if (desktop > 0) {
                    if (event.name === "createworkspacev2")
                        root.desktopAdded(desktop);
                    else
                        root.desktopRemoved(desktop);
                }
            }
            switch (event.name) {
            case "openwindow":
            case "closewindow":
            case "movewindowv2":
            case "workspacev2":
            case "createworkspacev2":
            case "destroyworkspacev2":
            case "moveworkspacev2":
            case "changefloatingmode":
            case "fullscreen":
                root.topologyRevision++;
                if (root.refreshOnEvents) {
                    refreshTimer.restart();
                    if (!refreshWait.running)
                        refreshWait.start();
                }
            }
        }
    }

    // Re-reads windows and workspaces from Hyprland (call when Overview opens).
    function refreshSpaces(): void {
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
    }

    // An output's real scale (Hyprland's monitor scale, 1.25 on the owner's panel); 1 when the output is not known. Quickshell's
    // ShellScreen.devicePixelRatio is the layer surface's integer ratio (2 at 1.25), not the pixels the output makes.
    function outputScale(screenName: string): real {
        const mon = monitorByName(screenName);
        return mon && mon.scale > 0 ? mon.scale : 1;
    }

    function monitorByName(screenName: string): var {
        const all = Hyprland.monitors ? Hyprland.monitors.values : [];
        for (let i = 0; i < all.length; i++) {
            if (all[i].name === screenName)
                return all[i];
        }
        return null;
    }

    // Regular workspaces (id > 0) of an output, ordered by id, each Split View Desktop right after the one it came from:
    // [{id, name, active, windowCount, appIds, windows, screenW, screenH}]. `windows` (bottom to top as Hyprland lists them) are the
    // windowsAcross entries of the Space, `screenW` x `screenH` the output size in logical pixels (SpaceGeometry.js): what a desktop miniature needs.
    function spacesOn(screenName: string, revision: int): var {
        const out = [];
        const mon = monitorByName(screenName);
        const all = Hyprland.workspaces ? Hyprland.workspaces.values : [];
        const wins = windowsAcross(screenName);
        // Window geometry is logical, so is the size it is scaled against (an output at scale 1.5 or 2 reports device pixels).
        const size = SpaceGeometry.logicalSize(Screens.list, screenName, mon);
        for (let i = 0; i < all.length; i++) {
            const ws = all[i];
            if (ws.id <= 0 || !ws.monitor || ws.monitor.name !== screenName)
                continue;
            const appIds = [];
            const inSpace = [];
            let count = 0;
            for (let j = 0; j < wins.length; j++) {
                if (wins[j].workspaceId !== ws.id)
                    continue;
                inSpace.push(wins[j]);
                count++;
                if (appIds.indexOf(wins[j].appId) === -1)
                    appIds.push(wins[j].appId);
            }
            out.push({
                id: ws.id,
                name: ws.name,
                active: mon && mon.activeWorkspace ? mon.activeWorkspace.id === ws.id : false,
                windowCount: count,
                appIds: appIds,
                windows: inSpace,
                screenW: size.w,
                screenH: size.h
            });
        }
        out.sort((a, b) => a.id - b.id);
        // A Split View Desktop after the one it came from (D41), unnumbered: the Desktops keep their numbers (#48 MINOR 7).
        return WindowTiling.numberDesktops(WindowTiling.desktopOrder(out, TilingLink.splits), TilingLink.splits);
    }

    // The desktops of an output as the menus and the menu bar name them, without window records (ADR-0070): the same order and
    // numbers as spacesOn ([{id, active, split, number, windows, appIds}]); `windows` counts them, `appIds` only for a Split View desktop
    // (named after its apps).
    // Reactive on `revision` (topologyRevision) and on TilingLink.splits.
    function desktopsOn(screenName: string, revision: int): var {
        const out = [];
        const mon = monitorByName(screenName);
        const all = Hyprland.workspaces ? Hyprland.workspaces.values : [];
        for (let i = 0; i < all.length; i++) {
            const ws = all[i];
            if (ws.id <= 0 || !ws.monitor || ws.monitor.name !== screenName)
                continue;
            out.push({
                id: ws.id,
                active: mon && mon.activeWorkspace ? mon.activeWorkspace.id === ws.id : false,
                workspace: ws
            });
        }
        out.sort((a, b) => a.id - b.id);
        return WindowTiling.numberDesktops(WindowTiling.desktopOrder(out, TilingLink.splits), TilingLink.splits).map(d => ({
                    id: d.id,
                    active: d.active,
                    split: d.split,
                    number: d.number,
                    windows: d.workspace.toplevels ? d.workspace.toplevels.values.length : 0,
                    appIds: d.split ? root.appIdsOf(d.workspace) : []
                }));
    }

    // The app ids of a workspace's windows, each once, in Hyprland's order.
    function appIdsOf(ws: var): var {
        const tops = ws && ws.toplevels ? ws.toplevels.values : [];
        const out = [];
        for (let i = 0; i < tops.length; i++) {
            const data = tops[i].lastIpcObject;
            const id = tops[i].wayland ? tops[i].wayland.appId : (data && data["class"] ? data["class"] : "");
            if (id !== "" && out.indexOf(id) < 0)
                out.push(id);
        }
        return out;
    }

    // The desktop the output shows ({id, active, split, number, appIds}), null when it shows none (no regular workspace).
    function shownDesktopOn(screenName: string, revision: int): var {
        return desktopsOn(screenName, revision).find(d => d.active) ?? null;
    }

    // Mapped windows of an output on any regular workspace, monitor-relative geometry:
    // [{address, toplevel, appId, title, x, y, w, h, workspaceId, fullscreen, focusHistory, tags}]. `toplevel` is the
    // foreign-toplevel handle (null until matched), usable as a capture source.
    function windowsAcross(screenName: string): var {
        const out = [];
        const mon = monitorByName(screenName);
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        if (!mon)
            return out;
        for (let i = 0; i < all.length; i++) {
            const top = all[i];
            const data = top.lastIpcObject;
            if (!data || !data.at || !data.size || !data.workspace || data.workspace.id <= 0 || data.mapped === false || data.hidden === true)
                continue;
            if (data.monitor !== mon.id)
                continue;
            out.push({
                address: top.address,
                toplevel: top.wayland,
                appId: top.wayland ? appIdOf(top.wayland) : (data["class"] ? data["class"] : ""),
                title: top.title,
                x: data.at[0] - mon.x,
                y: data.at[1] - mon.y,
                w: data.size[0],
                h: data.size[1],
                workspaceId: data.workspace.id,
                fullscreen: data.fullscreen === 2,
                // 0 for the focused window, counting up into the past; -1 when unknown.
                focusHistory: typeof data.focusHistoryID === "number" ? data.focusHistoryID : -1,
                // Hyprland's window tags (rule-set ones print with a trailing "*"): Overview reads grassfield-client-chrome.
                tags: Minimized.listOf(data.tags, [])
            });
        }
        return out;
    }

    // Events after which which window is full screen where may have changed (a window opened, closed or moved, another
    // workspace shown): the window data is re-read (coalesced, event-driven) so fullscreenOn stays right.
    readonly property var fullscreenRefreshEvents: ["workspacev2", "openwindow", "closewindow", "movewindowv2"]

    // True when a window of the output's shown workspace is full screen (Hyprland fullscreen mode 2, not Zoom), or the output
    // shows a Split View Desktop (TL33). The menu bar sits above it on the overlay layer and auto-hides. Reactive on `revision`
    // (topologyRevision) and on TilingLink.splits.
    // Only the shown workspace's windows are looked at, and no window record is built (audit fluidity note: every menu bar
    // and Dock evaluates it on every window event; it built the records of every window of the output each time).
    function fullscreenOn(screenName: string, revision: int): bool {
        const mon = monitorByName(screenName);
        const ws = mon ? mon.activeWorkspace : null;
        if (ws && ws.id > 0) {
            const tops = ws.toplevels ? ws.toplevels.values : [];
            for (let i = 0; i < tops.length; i++) {
                const data = tops[i].lastIpcObject;
                if (data && data.fullscreen === 2 && data.at && data.size && data.workspace && data.workspace.id === ws.id && data.mapped !== false
                    && data.hidden !== true && data.monitor === mon.id)
                    return true;
            }
        }
        return root.splitShown(screenName);
    }

    // True when a window of the desktop the output shows lies over `strip` (output px): what is known of the windows' places is what
    // Hyprland last said (refreshToplevels), and a window it has said nothing of yet does not count. Reactive on that data.
    function windowOver(screenName: string, strip: rect): bool {
        const mon = monitorByName(screenName);
        const ws = mon ? mon.activeWorkspace : null;
        const tops = ws && ws.toplevels ? ws.toplevels.values : [];
        return SpaceGeometry.covered(tops.map(t => t.lastIpcObject), mon, strip);
    }

    // Whether the window is hidden from captures (the window rule no_screen_share: capture_privacy.lua, protected classes), asked of
    // Hyprland: `then(hidden)` runs once, false when Hyprland did not say. A live miniature is refused for such a window.
    function askHiddenFromCaptures(toplevel: var, then: var): void {
        const address = Minimized.normalizeAddress(addressOf(toplevel));
        const query = address !== "" ? hyprQuery.createObject(root, {line: "getprop address:0x" + address + " no_screen_share", path: Hyprland.requestSocketPath || ""}) : null;
        if (query)
            query.answered.connect(reply => then(HyprReplies.isYes(reply)));
    }
    Component {
        id: hyprQuery
        HyprQuery {}
    }

    // Windows on the output's currently shown workspace.
    function windowsOn(screenName: string, revision: int): var {
        const mon = monitorByName(screenName);
        const activeId = mon && mon.activeWorkspace ? mon.activeWorkspace.id : -1;
        return windowsAcross(screenName).filter(w => w.workspaceId === activeId);
    }

    // hl.plugin.grassfield.overview (feature "overview"): request {on, durationMs, curve?, windows?} in layout
    // coordinates, validated and quoted by Minimized.overviewCall. False when the request is invalid.
    function overview(request: var): bool {
        return dispatchRequest(Minimized.overviewCall(request));
    }

    // Id for a new Space: one past the highest workspace id in use.
    function nextSpaceId(): int {
        let max = 0;
        const all = Hyprland.workspaces ? Hyprland.workspaces.values : [];
        for (let i = 0; i < all.length; i++)
            max = Math.max(max, all[i].id);
        // Never the place of a named desktop, there or not: a new desktop has no name yet.
        return Math.max(max, ...root.keptDesktops) + 1;
    }

    function focusSpace(id: int): void {
        if (id > 0)
            dispatchRequest(Minimized.focusRequest(Math.floor(id)));
    }

    // The keys of the Desktops on the display in use (WindowTiling.desktopTarget): `where` is "previous", "next" or "1" to "9"; with
    // `withWindow` the window in front goes along and the view follows it.
    function goToDesktop(where: string, withWindow: bool): void {
        const target = WindowTiling.desktopTarget(desktopsOn(focusedScreenName, topologyRevision), where, withWindow);
        if (!target || (withWindow && !focusedToplevel))
            return;
        const id = target.id > 0 ? target.id : nextSpaceId();
        dispatchRequest(withWindow ? Minimized.sendRequest(id) : Minimized.focusRequest(id));
    }

    // The window with the keyboard now, as {address, workspaceId} (null when none, or when Hyprland's data has no
    // workspace for it yet). Remembered by Overview when it opens.
    function activeWindow(): var {
        const top = hyprlandToplevel(focusedToplevel);
        if (!top || !top.workspace || top.workspace.id <= 0)
            return null;
        return {
            address: top.address,
            workspaceId: top.workspace.id
        };
    }

    // Where a window is now, for FocusReturn: {workspaceId, parked} (parked: minimized, hidden or unmapped), or null when it
    // does not exist.
    function placementOf(address: string): var {
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        const hex = Minimized.normalizeAddress(address);
        const top = hex !== "" ? all.find(t => Minimized.normalizeAddress(t.address) === hex) : undefined;
        if (!top)
            return null;
        const data = top.lastIpcObject;
        const name = top.workspace ? top.workspace.name : "";
        return {
            workspaceId: top.workspace ? top.workspace.id : 0,
            parked: name === hiddenWorkspace || name === minimizedWorkspace || minimizedAddresses().some(a => Minimized.normalizeAddress(a) === hex) || !!(data && (data.mapped === false || data.hidden === true))
        };
    }

    // Addresses of the windows that exist now.
    function windowAddresses(): var {
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        return all.map(t => t.address);
    }

    // Focuses a window by address, with its Space when that is not the one shown: the Space of the window as it is now.
    // False when the window does not exist (or has no protocol handle yet): nothing changes.
    function focusWindow(address: string): bool {
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        // Either form of the address (with or without 0x, any case), as everywhere else here.
        const hex = Minimized.normalizeAddress(address);
        const top = hex !== "" ? all.find(t => Minimized.normalizeAddress(t.address) === hex) : undefined;
        if (!top || !top.wayland)
            return false;
        if (top.workspace && top.workspace.id > 0 && !top.workspace.active)
            focusSpace(top.workspace.id);
        // The Lua focus, not the protocol `activate`: the latter does nothing for a window Hyprland still counts as
        // focused, which is exactly the one a layer surface just took the keyboard from (measured: 11 of 12 lost).
        return dispatchRequest(Minimized.focusWindowRequest(address));
    }

    // hl.plugin.grassfield.overview_focus (feature "overview-focus"): the compositor focuses the target once the last
    // Exclusive layer is gone. False when the request is invalid (nothing is dispatched).
    function overviewFocus(target: var): bool {
        return dispatchRequest(Minimized.overviewFocusCall(target));
    }

    // Addresses of the windows the shell minimized (never given the focus).
    function minimizedAddresses(): var {
        return root.minimized.map(r => r.address);
    }

    // The window of a Desktop focused last, else its first window ("" for an empty Desktop): minimized and unmapped windows
    // never count.
    function frontWindowOn(id: int): string {
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        const parked = minimizedAddresses().map(a => Minimized.normalizeAddress(a));
        let best = "";
        let bestStamp = -1;
        for (let i = 0; i < all.length; i++) {
            const top = all[i];
            const data = top.lastIpcObject;
            if (!top.workspace || top.workspace.id !== id || !top.wayland || parked.indexOf(Minimized.normalizeAddress(top.address)) >= 0 || (data && (data.mapped === false || data.hidden === true)))
                continue;
            const stamp = recency.has(top.wayland) ? recency.get(top.wayland) : 0;
            if (stamp > bestStamp) {
                best = top.address;
                bestStamp = stamp;
            }
        }
        return best;
    }

    // Move a window to a Space without following it (the address is validated by moveRequest).
    function moveToSpace(address: string, id: int): bool {
        if (!(id > 0))
            return false;
        return dispatchRequest(moveRequest(address, String(Math.floor(id))));
    }

    // An Overview drop (TL29, D31): the window `address` to Space `id` without following it, with the members of its tile
    // group on its Space (WindowTiling.groupMovers: a minimized or hidden member is on none and stays). False when nothing
    // moved.
    function moveGroupToSpace(address: string, id: int): bool {
        const own = Minimized.normalizeAddress(address);
        const members = root.canGroups ? WindowTiling.membersOf(TilingLink.groups, own) : [];
        const movers = WindowTiling.groupMovers(own, members, groupWindowFacts(members)); // read before the move changes them
        if (!moveToSpace(address, id))
            return false;
        movers.forEach(a => moveToSpace(a, id));
        return true;
    }

    // Takes the window in front to desktop `id`, there or new, and shows it there.
    function takeToSpace(id: int): bool {
        return id > 0 && dispatchRequest(Minimized.sendRequest(id));
    }

    // Move a window (foreign-toplevel handle) to a Space without following it.
    function moveToplevelToSpace(toplevel: var, id: int): bool {
        const top = hyprlandToplevel(toplevel);
        return top ? moveToSpace(top.address, id) : false;
    }

    // Focus recency (most recently activated wins), kept per toplevel handle.
    property var recency: new Map()

    onFocusedToplevelChanged: {
        if (focusedToplevel) {
            recency.set(focusedToplevel, Date.now());
            // The windows that closed are forgotten once they outnumber the ones there are (their handles would be kept
            // for the whole session).
            const live = root.toplevels ? root.toplevels.values : [];
            if (recency.size > 2 * live.length + 8) {
                for (const handle of Array.from(recency.keys())) {
                    if (live.indexOf(handle) < 0)
                        recency.delete(handle);
                }
            }
        }
        noteRegularFocus();
    }

    // The window in front before a quick look (see frontToplevel). Focus passes through "no window" between two windows, so that
    // is not remembered; a window's app id can arrive after it takes the focus, so one without an id yet is not remembered
    // either (it could be the quick look itself) and the id's arrival is looked at too. The quick look test reads the id
    // directly: the quickLookFocused binding may not have caught up yet when this runs.
    function noteRegularFocus(): void {
        if (focusedToplevel && focusedToplevel.appId !== "" && !QuickLook.isQuickLook(focusedToplevel.appId)) {
            regularToplevel = focusedToplevel;
            front = QuickLook.frontAfter(front, {type: "regularFocused"});
        }
    }

    Connections {
        target: DesktopState

        function onHoldsKeyboardChanged(): void {
            if (DesktopState.holdsKeyboard)
                root.front = QuickLook.frontAfter(root.front, {type: "desktopHeld"});
            else
                frontSettle.restart();
        }
    }

    // The desktop let go of the keyboard: once the focus has landed, a regular window with it means the user is back in that window.
    Timer {
        id: frontSettle
        interval: 250
        onTriggered: {
            const t = root.focusedToplevel;
            root.front = QuickLook.frontAfter(root.front, {type: "settled", focusedRegular: !!t && t.appId !== "" && !QuickLook.isQuickLook(t.appId)});
        }
    }

    onFocusedAppIdChanged: noteRegularFocus()

    // Window to raise when an app is clicked: the most recently focused one.
    function mostRecent(list: var): var {
        let best = null;
        let bestStamp = -1;
        for (let i = 0; i < list.length; i++) {
            const stamp = recency.has(list[i]) ? recency.get(list[i]) : 0;
            if (stamp > bestStamp) {
                best = list[i];
                bestStamp = stamp;
            }
        }
        return best;
    }

    // What the Dock needs to plan a click on a running app (dock/Launch.js activationPlan): minimized, on the focused
    // Desktop (a window parked by hide() counts as here: activate() brings it back), and its focus recency.
    function windowInfo(toplevel: var): var {
        const top = hyprlandToplevel(toplevel);
        const parked = top && top.workspace && (top.workspace.name === hiddenWorkspace || top.workspace.name === minimizedWorkspace);
        const here = !top || !top.workspace || !root.focusedWorkspace || parked || top.workspace.id === root.focusedWorkspace.id;
        return {
            "ref": toplevel,
            "minimized": isMinimized(toplevel),
            "here": here,
            "focused": toplevel === root.focusedToplevel,
            "fullscreen": !!toplevel.fullscreen,
            "split": root.inSplit(toplevel),
            // A panel, or the window that waits for one: never put away by a click on the Dock (Launch.clickPlan).
            "panel": root.isPanel(toplevel) || root.panelOf(toplevel) !== null,
            "stamp": recency.has(toplevel) ? recency.get(toplevel) : 0
        };
    }

    // Window after `current` in list order (wraps); the first one if current is not in the list.
    function nextAfter(list: var, current: var): var {
        if (list.length === 0)
            return null;
        const at = list.indexOf(current);
        return list[(at + 1) % list.length];
    }

    // What app energy (services/AppEnergy.qml, ADR-0048) needs to know of the windows, as plain data for AppEnergyLogic.js:
    // {windows: [{address, pid, workspaceId, workspaceName, mapped, hidden, minimized, floating, pinned, fullscreen, x, y, w,
    // h}], focused: [addresses], shown: [workspace ids the displays show], parked: [workspace names that park windows]}.
    // Addresses are lower-case hex without 0x; the pid is 0 and the geometry NaN until Hyprland's data was read for the
    // window (requestWindowRefresh). `focused` holds the focused window and the one in front of a quick look.
    function energySnapshot(): var {
        const all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        const parkedList = minimizedAddresses().map(a => Minimized.normalizeAddress(a));
        const windows = all.map(t => {
            const d = t.lastIpcObject || {};
            const at = Minimized.listOf(d.at, [NaN, NaN]);
            const size = Minimized.listOf(d.size, [NaN, NaN]);
            const address = Minimized.normalizeAddress(t.address);
            return {
                address: address,
                pid: d.pid > 0 ? d.pid : 0,
                workspaceId: t.workspace ? t.workspace.id : (d.workspace ? d.workspace.id : 0),
                workspaceName: t.workspace ? t.workspace.name : (d.workspace ? d.workspace.name : ""),
                mapped: d.mapped !== false,
                hidden: d.hidden === true,
                minimized: parkedList.indexOf(address) >= 0,
                floating: d.floating === true,
                pinned: d.pinned === true,
                fullscreen: typeof d.fullscreen === "number" ? d.fullscreen : 0,
                x: at[0],
                y: at[1],
                w: size[0],
                h: size[1]
            };
        });
        const focused = [];
        [root.focusedToplevel, root.frontToplevel].forEach(top => {
            const address = top ? addressOf(top) : "";
            if (address !== "" && focused.indexOf(address) < 0)
                focused.push(address);
        });
        const monitors = Hyprland.monitors ? Hyprland.monitors.values : [];
        return {
            windows: windows,
            focused: focused,
            shown: monitors.filter(m => m.activeWorkspace).map(m => m.activeWorkspace.id),
            parked: [minimizedWorkspace, hiddenWorkspace, ShowDesktop.PARKING]
        };
    }

    // Running toplevels belonging to an app id (case-insensitive, as desktop entry ids and
    // Wayland app ids differ in case for some toolkits), the panels and dialogs its windows opened included (appIdOf).
    function toplevelsFor(appId: string): var {
        const wanted = appId.toLowerCase();
        const out = [];
        const all = root.toplevels ? root.toplevels.values : [];
        for (let i = 0; i < all.length; i++) {
            if (appIdOf(all[i]).toLowerCase() === wanted)
                out.push(all[i]);
        }
        return out;
    }
}
