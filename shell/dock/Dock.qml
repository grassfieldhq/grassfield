pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.lib.drag
import qs.notifications
import qs.platform.shortcuts
import qs.services
import QtQuick
import QtQml
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Grassfield.Ui
import "DockModel.js" as DockModel
import "Launch.js" as Launch
import "AutoHide.js" as AutoHide
import "Attention.js" as Attention
import "Indicators.js" as Indicators
import "Geometry.js" as Geometry
import "Stacks.js" as Stacks
import "TileGraph.js" as TileGraph

// Bottom dock, one per screen: pinned apps (Settings) and running apps (foreign-toplevel app ids
// mapped to desktop entries), a separator and the Trash. Click launches, focuses the most recent
// window or cycles windows; right click opens the item menu. Its form follows Settings (dock.form: the horizon line or the
// Mist shelf, cahier des charges R-4.2.6), as do autohide (dock.autohide) and Reduce Motion. Line indicators, never a dot
// (Indicators.js); no magnification, no bounce, no puff (R-4.2.1 to R-4.2.3).
Scope {
    id: root

    // [{kind, key, name, icon, entry, windows, pinned}], rebuilt when apps/toplevels/pins change.
    property var items: []

    // The first tile is "Apps" (the Apps panel, docs/specs/dock.md requirement 19). The shell root opens the panel.
    signal appsRequested
    // Tiles are a keyed list model updated by diffing (DockModel.diffKeys) so a delegate survives a rebuild and its animations
    // (glide and the launching line) keep running. A delegate reads its item from itemByKey by its key.
    property var itemByKey: ({})
    property var tileKeys: []
    ListModel {
        id: tileModel
    }

    function applyOps(ops: var): void {
        for (const o of ops) {
            if (o.op === "remove") {
                tileModel.remove(o.at);
                tileKeys.splice(o.at, 1);
            } else if (o.op === "insert") {
                tileModel.insert(o.at, {tileId: o.key});
                tileKeys.splice(o.at, 0, o.key);
            } else {
                tileModel.move(o.from, o.to, 1);
                tileKeys.splice(o.to, 0, tileKeys.splice(o.from, 1)[0]);
            }
        }
    }

    // Replaces the items: rows that went away are removed first (no delegate looks up a missing key), then the items are
    // published, then rows are inserted and moved.
    function setItems(next: var): void {
        const ops = DockModel.diffKeys(tileKeys, next.map(DockModel.tileKey));
        applyOps(ops.filter(o => o.op === "remove"));
        // No prototype: a tile key is an app id, a client's string ("constructor").
        const map = Object.create(null);
        next.forEach(it => {
            map[DockModel.tileKey(it)] = it;
        });
        itemByKey = map;
        items = next;
        applyOps(ops.filter(o => o.op !== "remove"));
    }
    // Resize by dragging the separator (requirement 25): the size while the drag runs (-1 when none). The Dock follows it live; the setting is
    // written once, when the button is released.
    property real liveSize: -1
    // The screen whose Dock is being resized (liveSize is that Dock's, not every Dock's, once displays have their own size).
    property string liveScreen: ""

    // One Dock across displays (R-4.2.7: it follows the active display, and the pointer that reaches its edge elsewhere). Every
    // output keeps its Dock window, but only the one of `dockScreen` is shown and takes the exclusive zone; the others are, in
    // effect, an auto-hidden Dock that never shows on its own: the 2 px strip at the Dock's edge is their only input, and the
    // pointer resting on it for Tokens.dockRevealDwell makes that output the Dock's (`moveDockTo`). It starts on the focused output.
    property string chosenScreen: ""
    // The Dock starts on the main display (Displays > Use as > Main display holds the Dock, ADR-0044), and
    // moves there when the main display changes (a choice in Settings, the main display unplugged or plugged back); from then on
    // it follows the active display (`follow`), and the pointer reaching another output's Dock edge moves it.
    readonly property string startHint: MainDisplay.screenName

    Connections {
        target: MainDisplay

        function onScreenNameChanged(): void {
            const r = Geometry.afterMainChange(root.settled, root.chosenScreen, MainDisplay.screenName);
            root.chosenScreen = r.chosen;
            if (r.move !== "")
                root.moveDockTo(r.move);
        }
    }
    readonly property var screenNames: Screens.names
    readonly property string dockScreen: Geometry.dockScreen(chosenScreen, screenNames, Compositor.focusedScreenName, startHint)

    function moveDockTo(name: string): void {
        if (name === "" || name === dockScreen)
            return;
        if (VisualFixtures.active)
            console.info("dock-screen: move", dockScreen, "->", name, Date.now());
        chosenScreen = name;
    }

    // The one Dock follows the active display (R-4.2.7, Q-21; Q-22: the display of the active window, else the pointer's), once it is
    // free. The pointer reaching the Dock's edge on another display still brings it there, until the active display changes again.
    property string followTo: ""
    readonly property string activeScreen: Compositor.activeScreenName
    onActiveScreenChanged: {
        followTo = activeScreen;
        follow();
    }
    readonly property bool inUse: keyboardMode || windows.instances.some(w => w.isDockScreen && w.inUse)
    onInUseChanged: follow()
    function follow(): void {
        const to = Geometry.followScreen(Settings.dockAllDisplays, settled, inUse, followTo, dockScreen, screenNames);
        if (!inUse)
            followTo = "";
        moveDockTo(to);
    }

    // The output the Dock is on is also the one the minimize animation, Overview and the others look at.
    Binding {
        target: Compositor
        property: "dockScreenName"
        // "" = no single Dock output: every display has its own Dock, so the minimize target, Overview and the notification
        // center look at the display they are on (Settings > Desktop & Dock > "Show the Dock on").
        value: Settings.dockAllDisplays ? "" : root.dockScreen
    }

    // Test hooks (IPC): a pointer position along the Dock (x at the bottom, y on a side edge, in the Dock window) holding the hover, and a forced reveal.
    property real testPointerX: -1
    property bool testReveal: false
    // Keyboard navigation mode: the dock takes exclusive keyboard focus until Esc, an
    // activation, or pointer use; then the layer releases focus and the compositor restores the app.
    property bool keyboardMode: false
    // Output whose Dock has the keyboard (the Dock's output when the mode was entered).
    property string keyboardScreen: ""
    // Keyboard mode also ends by itself: after this long without a key, at a press anywhere but on the Dock (the window's
    // KeyboardGrab) and when another surface takes the keyboard (FocusReturn.surfaceOpened). It held the keyboard of the whole
    // session with Esc as the only way out for someone who was not looking at the Dock (the stability audit of 2026-12-30, ST-V05).
    readonly property int keyboardIdleMs: 60000

    // A key was used in keyboard mode (the focus moved to a tile, or a key that no tile takes): the time without a key starts again.
    function keyboardUsed(): void {
        if (keyboardMode)
            keyboardIdle.restart();
    }

    Timer {
        id: keyboardIdle
        interval: root.keyboardIdleMs
        onTriggered: root.keyboardMode = false
    }

    // The output a keyboard action (keyboard mode, the auto-hide shortcut) is for: with a Dock on every display the focused one
    // (Compositor.activeScreenName: the display holding the active window, the pointer's when none), else the Dock's output.
    readonly property string actionScreen: Settings.dockAllDisplays ? Compositor.activeScreenName : dockScreen

    // Enter keyboard mode and focus the first tile.
    function enterKeyboardMode(): void {
        // The Dock never takes the keyboard over the lock screen (GF-116).
        if (SessionState.refuses("dock keyboard") || SessionState.refusesUnderSheet("dock keyboard"))
            return;
        // Not on a Dock that is not revealed yet (invisible: it would take the keyboard for nothing).
        if (!windows.instances.some(w => w.screenName === root.actionScreen && w.reveal))
            return;
        keyboardScreen = actionScreen;
        keyboardMode = true;
        Qt.callLater(() => {
            const all = windows.instances;
            let bar = null;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screenName === root.keyboardScreen)
                    bar = all[i];
            }
            // No Dock there any more, or no tile to take the focus: the mode ends at once rather than hold the keyboard (audit A-15).
            if (!bar || !bar.focusFirstTile())
                root.keyboardMode = false;
        });
    }

    // Tiles launched from the Dock that have no window yet (their line pulses, R-4.2.2): key -> start time (ms).
    property var launching: ({})

    // Time of the last launch click (ms; tests/visual/dock-launch.sh reads it through the launch logs).
    property real launchClickedAt: 0

    // Attention (R-4.2.8: the veil pulses Tokens.dockAttentionPulses times, then stays as a plate; Attention.js, pure): window addresses
    // that sent Hyprland's `urgent` event and have not been satisfied, the tiles they belong to, and the moment an auto-hidden
    // Dock comes out (a token duration after a new request).
    property var attention: ({})
    property real attentionAt: 0
    property bool attentionReveal: false
    readonly property var attentionKeys: Attention.tileKeys(attention, attentionGroups())
    // The apps' own launcher state (MenuBridge) with the count the shell sets itself: Software Update's releases on
    // Grassfield Settings (ADR-0033 U18; ADR-0018: an app's own count wins over its notifications').
    readonly property string settingsId: "org.grassfield.settings"
    readonly property var launcherState: DockModel.withCount(MenuBridge.launcher, settingsId, SoftwareUpdate.count)

    // One entry per app tile: its key and the addresses of its windows.
    function attentionGroups(): var {
        return items.filter(it => it.kind === "app" || it.kind === "files").map(it => ({key: it.key, addresses: it.windows.map(t => Compositor.addressOf(t))}));
    }

    function liveAddresses(): var {
        const tops = Compositor.toplevels ? Compositor.toplevels.values : [];
        return tops.map(t => Compositor.addressOf(t));
    }

    // An app is activated or a window went away: its attention ends.
    function settleAttention(): void {
        if (Object.keys(attention).length === 0)
            return;
        const focusedAddress = Compositor.focusedToplevel ? Compositor.addressOf(Compositor.focusedToplevel) : "";
        const live = liveAddresses();
        const next = Attention.settle(attention, attentionGroups(), focusedAddress, live);
        if (next !== attention) {
            attention = next;
            // Nothing asks for attention any more: an auto-hidden Dock that was out for it goes back at once.
            if (Object.keys(next).length === 0) {
                attentionReveal = false;
                attentionRevealTimer.stop();
            }
            if (VisualFixtures.active)
                console.info("dock-attention: settled", Object.keys(next).length, Date.now());
        }
    }

    // The focused window and the one it is a panel of: opening the panel's app brings both, and only the panel gets the keyboard.
    function focusedAddresses(): var {
        const front = Compositor.focusedToplevel;
        return front ? [Compositor.addressOf(front), Compositor.addressOf(Compositor.ownerOf(front))] : [];
    }

    function requestAttention(address: string): void {
        const next = Attention.request(attention, address, root.focusedAddresses());
        if (VisualFixtures.active)
            console.info("dock-attention: urgent", address, next !== attention ? "attention" : "ignored", Date.now());
        if (next === attention)
            return;
        attention = next;
        attentionAt = Date.now();
        attentionReveal = true;
        attentionRevealTimer.restart();
    }

    // An application set (or cleared) the urgent hint itself (LauncherEntry, ADR-0018): the same attention state, for the windows of its tile.
    function setAppAttention(app: string, urgent: bool): void {
        const next = urgent ? Attention.requestApp(attention, attentionGroups(), app, root.focusedAddresses()) : Attention.clearApp(attention, attentionGroups(), app);
        if (VisualFixtures.active)
            console.info("dock-attention: launcher", app, urgent ? (next !== attention ? "attention" : "ignored") : "clear", Date.now());
        if (next === attention)
            return;
        attention = next;
        if (urgent) {
            attentionAt = Date.now();
            attentionReveal = true;
            attentionRevealTimer.restart();
        } else if (Object.keys(next).length === 0) {
            attentionReveal = false;
            attentionRevealTimer.stop();
        }
    }

    Connections {
        target: MenuBridge

        function onLauncherUpdate(msg: var): void {
            // urgent true/false sets/clears it; a line with nothing in it (the app's process left the bus) clears it.
            if (msg.urgent === true)
                root.setAppAttention(msg.app, true);
            else if (msg.urgent === false || (msg.count === null && msg.progress === null))
                root.setAppAttention(msg.app, false);
        }
    }

    Timer {
        id: attentionRevealTimer
        interval: Tokens.dockAttentionReveal
        onTriggered: root.attentionReveal = false
    }

    // The listed apps that had a window at the previous rebuild, with their windows: [{key, windows: [addresses]}] (null: no rebuild yet).
    property var previousRunning: null

    // The copies into the folders of the Dock, and how far they are.
    FolderCopies {
        id: folderCopies
    }

    // Persists the recent apps list only when it differs from the stored one.
    function writeRecents(list: var): void {
        const current = Settings.dockRecent;
        if (list.length !== current.length || list.some((k, i) => k !== current[i]))
            Settings.setDockRecent(list);
    }

    // A tile is being dragged on some screen: the tiles are not rebuilt until the release (a rebuild destroys the dragged
    // delegate and its drag handler, and the drop would never be finished). The latest state is applied right after.
    property bool rebuildPending: false

    function dragInProgress(): bool {
        // A window being destroyed (its output went) still lists itself here: its drag is over.
        return windows.instances.some(w => w.dragFrom >= 0 && w.screenName !== "" && Screens.list.some(s => s.name === w.screenName));
    }

    function rebuild(): void {
        if (dragInProgress()) {
            rebuildPending = true;
            return;
        }
        rebuildPending = false;
        const running = [];
        const tops = Compositor.toplevels ? Compositor.toplevels.values : [];
        // A panel or a dialog counts for the app that opened it (Compositor.appIdOf); a window that has just opened waits the few
        // milliseconds it takes to know that, so no icon comes for a moment and goes. The question of a passkey has none.
        for (let i = 0; i < tops.length; i++) {
            if (!Compositor.arriving(tops[i]) && !Compositor.isQuestion(tops[i]))
                running.push({appId: Compositor.appIdOf(tops[i]), ref: tops[i]});
        }
        // Files is the fixed first tile: out of the pinned list and the recents, its windows ride on the fixed tile.
        const split = DockModel.splitFiles(DockModel.merge(DockModel.withoutFiles(Settings.dockPinned), running, Apps.lookup), Apps.lookup);
        const apps = split.rest;
        // Apps that were running and quit while not kept in the Dock become "recent" (DockModel.recentsAfter: a pure
        // function of the previous and current running sets, written only when the list really changes).
        const runningApps = apps.filter(a => a.windows.length > 0 && a.entry && Apps.isListed(a.entry));
        const runningKeys = runningApps.map(a => a.key);
        // Not before the desktop entries and the hidden-entry list are loaded (DockModel.recentsStep).
        const ready = Apps.hiddenReady && DesktopEntries.applications.values.length > 0;
        const pinnedKeys = apps.filter(a => a.pinned).map(a => a.key);
        const step = DockModel.recentsStep(ready, Settings.dockRecent, DockModel.goneKeys(previousRunning, liveAddresses()), runningKeys, pinnedKeys, Tokens.dockRecentMax);
        previousRunning = step.previous === null ? null : runningApps.map(a => ({key: a.key, windows: a.windows.map(t => Compositor.addressOf(t))}));
        if (ready && Settings.dockShowRecents)
            writeRecents(step.recent);
        const shown = ready && Settings.dockShowRecents ? DockModel.withRecents(apps, Settings.dockRecent, Apps.lookup, Tokens.dockRecentMax, e => Apps.isListed(e) && !DockModel.isFilesId(e.id)) : apps;
        const tail = Settings.dockMinimizeIntoApp ? [] : DockModel.minimizedItems(Compositor.minimized.filter(r => !r.intoApp), Apps.lookup);
        const words = {"Desktop": qsTr("Desktop"), "Documents": qsTr("Documents"), "Downloads": qsTr("Downloads"), "Music": qsTr("Music"), "Pictures": qsTr("Pictures"), "Videos": qsTr("Videos")};
        const home = Quickshell.env("HOME");
        const folders = DockModel.folderItems(Stacks.folderList(Settings.dockFolders, home, Tokens.dockStackMax), path => Stacks.ownFolderName(path, home, words));
        const next = DockModel.withFixed(split.files, DockModel.withTail(shown, tail, folders));
        const all = windows.instances;
        // The same tiles again: nothing is measured, laid out or drawn. A tile just dropped (holdLayout) always goes back to its place.
        if (!settled || all.some(w => w.holdLayout) || !DockModel.sameItems(items, next)) {
            all.forEach(w => w.captureLayout());
            setItems(next);
            all.forEach(w => w.playLayout());
        }
        pruneLaunching();
        settleAttention();
    }

    function pruneLaunching(): void {
        const keys = Object.keys(launching);
        if (keys.length === 0)
            return;
        const kept = DockModel.launchingKeys(launching, items, Date.now(), Tokens.dockLaunchTimeout);
        if (Object.keys(kept).length !== keys.length)
            launching = kept;
    }

    // Starts an app tile: its line pulses until a window appears (or the timeout), and an app that is not kept
    // in the Dock is remembered as a recent application.
    function launchItem(item: var): void {
        if (!item.entry) {
            // Files without its desktop entry (not installed): its home folder through the open policy.
            if (item.kind === "files")
                Apps.openDetached(["gio", "open", Quickshell.env("HOME")]);
            return;
        }
        // A second click while the tile is launching does nothing (no double launch).
        const click = Launch.click(launching, item.key, Date.now(), Tokens.dockLaunchTimeout);
        if (!click.start)
            return;
        launchClickedAt = Date.now();
        Compositor.announceLaunch(item.key, item.entry);
        Apps.launch(item.entry);
        launching = click.launching;
        launchTimer.restart();
        if (!item.pinned && Settings.dockShowRecents && Apps.isListed(item.entry))
            writeRecents(DockModel.pushRecent(Settings.dockRecent, item.key, Tokens.dockRecentMax));
    }

    // Removes a tile from the Dock (drag out): unpins it and forgets it as a recent app. A running app is removable too
    // too: it is no longer kept, its tile stays with its line until it quits. True when the Dock changed (the pin or the recent
    // entry went).
    function removeItem(item: var): bool {
        if (item.kind !== "app")
            return false;
        if (item.pinned)
            Settings.setDockPinned(DockModel.unpinKey(Settings.dockPinned, item.key, Apps.lookup));
        if (item.recent)
            Settings.setDockRecent(Settings.dockRecent.filter(r => !DockModel.sameApp(r, item.key, Apps.lookup)));
        return item.pinned === true || item.recent === true;
    }

    Timer {
        id: launchTimer
        interval: Tokens.dockLaunchTimeout
        onTriggered: root.pruneLaunching()
    }

    // `pointer`: a click (the only activation that minimizes, dock.clickMinimizes); keys and accessibility presses bring forward.
    function activateItem(item: var, pointer: var): void {
        keyboardMode = false;
        // Fixtures only (dock noactivate): a click is logged ("dock-launch: tapped") but nothing starts, opens or comes forward.
        if (VisualFixtures.active && root.testNoActivate)
            return;
        if (item.kind === "apps") {
            root.appsRequested();
            return;
        }
        if (item.kind === "trash") {
            Trash.open();
            Trash.refresh();
            return;
        }
        // The app's CPU and I/O limits (ADR-0048) are lifted before its windows come forward.
        if (item.kind === "minimized")
            AppEnergy.wakeToplevels([item.toplevel]);
        else if (item.kind !== "folder" && Array.isArray(item.windows) && item.windows.length > 0)
            AppEnergy.wakeToplevels(item.windows);
        if (item.kind === "minimized") {
            Compositor.unminimizeWithGroup(item.toplevel); // its tile group comes forward with it (TL29)
            return;
        }
        if (item.kind === "folder") {
            root.openStackOf(item);
            return;
        }
        if (item.windows.length === 0) {
            root.launchItem(item);
            return;
        }
        root.clickRunning(item.windows, pointer === true);
    }

    // A click on a running app's tile. With dock.clickMinimizes the frontmost app's visible windows minimize (each into its own
    // tile or the app icon, Compositor.minimize) and an all-minimized app comes back whole; otherwise bringForward.
    function clickRunning(windows: var, pointer: bool): void {
        const plan = Launch.clickPlan(windows.map(t => Compositor.windowInfo(t)), pointer && Settings.dockClickMinimizes);
        if (plan.action === "minimize") {
            let done = 0;
            for (const top of plan.refs) {
                if (Compositor.minimizeIntoAppIcon(top))
                    done++;
            }
            if (done === 0)
                root.bringForward(windows); // every minimize was refused: a click never does nothing
        } else if (plan.action === "restore") {
            for (const top of plan.refs)
                Compositor.activate(top);
            Compositor.groupForward(Compositor.addressOf(plan.refs[plan.refs.length - 1]));
        } else {
            root.bringForward(windows);
        }
    }

    // Every window of the app comes forward, the most recent one ends focused; with everything minimized, the most
    // recent one is restored (Launch.activationPlan). A click on the focused app does not cycle its windows. The tile group
    // of the window that ends focused comes forward with it (TL29).
    function bringForward(windows: var): void {
        const plan = Launch.activationPlan(windows.map(t => Compositor.windowInfo(t)));
        for (const top of plan)
            Compositor.activate(top);
        if (plan.length > 0) {
            const last = plan[plan.length - 1];
            Compositor.groupForward(Compositor.addressOf(last));
            // The panel it waits for stays over its whole group.
            Compositor.activateAlone(Compositor.panelOf(last));
        }
    }

    // Opens the stack of a folder tile on the Dock's output (a click on Downloads).
    function openStackOf(item: var): void {
        const all = windows.instances;
        const index = items.indexOf(item);
        let target = null;
        for (let i = 0; i < all.length; i++) {
            if (all[i].screen && all[i].screen.name === dockScreen)
                target = all[i];
        }
        if (!target && all.length > 0)
            target = all[0];
        if (target && index >= 0)
            target.openStack(index);
    }

    Component.onCompleted: {
        // The entrance waits for the Dock's first layout (ADR-0040 step 6).
        Entrance.expect("dock");
        rebuild();
        latchStartScreen();
        if (inputsFinal)
            settle();
    }

    // Startup (Geometry.settledOn): the Dock windows stay unmapped until the settings, the apps model and the Dock's output
    // are final, so the Dock is drawn once, at its place, and no layout animation plays for the first fill. Latched: it never
    // goes back (a later change of position or size is the user's and animates as before).
    property bool settled: false
    readonly property bool inputsFinal: Geometry.settledOn({
        settings: Settings.loaded && MainDisplay.ready,
        apps: Apps.hiddenReady,
        screens: screenNames,
        start: Geometry.startScreen(screenNames, Compositor.focusedScreenName, startHint),
        waited: waited
    })
    // The fallback timer ran out: the Dock no longer waits for the apps model or the focused output (the settings file it always does).
    property bool waited: false
    onInputsFinalChanged: {
        if (inputsFinal)
            settle();
    }

    function settle(): void {
        if (settled)
            return;
        settleTimer.stop();
        try {
            // The fallback (no focused output ever reported): the Dock stays on the output it is on, whatever focus does later.
            chosenScreen = Geometry.settleScreen(chosenScreen, screenNames, Compositor.focusedScreenName, startHint);
            rebuild();
        } catch (e) {
            console.warn("grassfield-shell: Dock first layout failed:", e);
        } finally {
            // Whatever happened, the Dock appears. Every window starts from the state it will rest in (hidden when it hides,
            // shown otherwise): a machine that began shown would slide out in front of the user.
            windows.instances.forEach(w => w.resetHide());
            settled = true;
            // No window shows the Dock (no output has it): nothing to wait for.
            if (!windows.instances.some(w => w.isDockScreen))
                Entrance.ready("dock");
        }
    }

    // Nothing waited for ever: a compositor without focus events, an account without desktop entries.
    Timer {
        id: settleTimer
        interval: Tokens.dockSettleTimeout
        running: !root.settled
        onTriggered: root.waited = true
    }

    // The Dock starts on the focused output and stays where it is until the pointer moves it (focus changes do not).
    function latchStartScreen(): void {
        chosenScreen = Geometry.latchScreenWhen(Settings.loaded && MainDisplay.ready, chosenScreen, screenNames, Compositor.focusedScreenName, startHint);
    }

    // Drag-out removal follows "cancel on interruption": anything that can take the pointer or the focus during a tile drag marks the
    // drag interrupted (win.dragInterrupted), and an interrupted drag never removes its tile (it glides back). Events only. The
    // Dock's own drag feedback (Remove label, puff, tooltip) is inside its window and reports none of these.
    // Counts every interruption event, drag or not: a press records it when the button goes down, and a drag that would start later in the
    // same press is refused (drag-refused) when the count changed since.
    property int dragInterruptions: 0

    function interruptDrag(): void {
        dragInterruptions++;
        const all = windows.instances;
        for (let i = 0; i < all.length; i++) {
            if (all[i].dragFrom >= 0)
                all[i].dragInterrupted = true;
        }
    }

    // CLICK CANCELLATION, its own short list (not the drag-out list above: that one over-cancels on purpose, owner batch 7, and a window
    // retitling every few milliseconds must not eat Dock clicks). A press on a tile is taken away from the Dock, and its release never
    // clicks, only when:
    //   1. a shell surface opens over the Dock (Search, Overview, Apps, the switcher, a Dock or menu-bar menu, Notification Center,
    //      Control Center): FocusReturn.surfaceOpened, and Popups.kind switching to a popup;
    //   2. the session locks (FocusReturn.lockedChanged);
    //   3. Qt cancels the grab or the pointer leaves the tile's handler (TapHandler.canceled / a cancelled grab, in the delegate).
    // Window titles, focus changes and windows closing are NOT in the list (a window OPENING ends a held press in Qt, see lastWindowEvent).
    // A tile records clickCancels when its button goes down and refuses its tap when the value changed.
    property int clickCancels: 0

    // Time (ms) of the last window OPENING (an insertion into the window list; a closing never ends a press). Qt ends a held press with a synthesized release, and a
    // tap, when a window opens (nested probe: pressed, toplevels-changed, 35 ms later tap + release with grab state 8, no hover or cancel
    // event, nothing that tells it from a real release). A press that began before such an event and whose tap comes within
    // Tokens.dockClickWindowGuard of it is refused: it was not finished by the user. A real click that coincides with a window opening
    // within that time is lost and costs one repeated click.
    property real lastWindowEvent: 0

    // Fixtures only (IPC dock forcehold): every press on an app tile counts as having opened the hold menu at once (no popup), so a test
    // gets "menu first, then the drag of the same press" deterministically instead of racing a hook against the 550 ms timer.
    property bool forceHoldMenu: false

    // Fixtures only (IPC dock forceinterrupt): every press on an app tile is interrupted (one interruption event, no popup, no menu) the
    // moment it goes down, so a test reaches "interrupted before the drag starts" without racing a real surface against the drag.
    property bool forceInterrupt: false
    // Fixtures only: activateItem does nothing (the nested click test must not start apps or open stacks).
    property bool testNoActivate: false

    function cancelClicks(): void {
        clickCancels++;
        if (VisualFixtures.active)
            console.info("dock-launch: click-cancel", Date.now());
    }

    onKeyboardModeChanged: {
        interruptDrag();
        if (keyboardMode)
            keyboardIdle.restart();
        else
            keyboardIdle.stop();
    }

    // A shell full-attention surface opened (Search, Apps, switcher, popup host, Notification Center, widget menu, Overview).
    Connections {
        target: FocusReturn

        function onSurfaceOpened(name: string): void {
            root.interruptDrag();
            root.cancelClicks();
            // The keyboard is that surface's now.
            root.keyboardMode = false;
        }

        function onSurfaceClosed(name: string): void {
            root.interruptDrag();
        }

        // The session lock.
        function onLockedChanged(): void {
            root.interruptDrag();
            root.cancelClicks();
        }
    }

    // The session locks: keyboard mode ends (GF-116).
    Connections {
        target: SessionState

        function onLockedChanged(): void {
            if (SessionState.locked)
                root.keyboardMode = false;
        }

        // A security sheet that may hold the keyboard comes: the Dock gives it back.
        function onSecurityKeyboardChanged(): void {
            if (SessionState.securityKeyboard)
                root.keyboardMode = false;
        }
    }

    // Any shell popup (Dock menu, menu-bar menus, Control Center, ...) opening, switching or closing.
    Connections {
        target: Popups

        function onKindChanged(): void {
            root.interruptDrag();
            if (Popups.kind !== "")
                root.cancelClicks();
        }
    }

    // Windows, workspaces, monitors and layers of the session (Hyprland events, relayed by the platform layer).
    Connections {
        target: Compositor

        function onInterrupted(event: string): void {
            root.interruptDrag();
        }

        function onFocusedToplevelChanged(): void {
            root.interruptDrag();
            root.settleAttention();
        }

        function onAttention(address: string): void {
            root.requestAttention(address);
        }

        function onFocusedScreenNameChanged(): void {
            root.interruptDrag();
            root.latchStartScreen();
        }
    }

    Connections {
        target: Screens

        function onListChanged(): void {
            root.interruptDrag();
            // The output whose Dock had the keyboard is gone: the mode ends with it (else it would hold the auto-hide of the
            // Dock's next output).
            if (root.keyboardMode && !Screens.list.some(s => s.name === root.keyboardScreen))
                root.keyboardMode = false;
        }
    }

    Connections {
        target: Compositor.toplevels

        function onValuesChanged(): void {
            root.interruptDrag();
            root.rebuild();
        }

        // Only a window OPENING makes Qt end a held press (nested probe); a window closing never did (3 of 3 clicks tapped).
        function onObjectInsertedPost(object: var, index: int): void {
            root.lastWindowEvent = Date.now();
            if (VisualFixtures.active)
                console.info("dock-launch: toplevel-inserted", Date.now());
        }
    }

    Connections {
        target: Compositor

        function onMinimizedChanged(): void {
            root.rebuild();
        }
    }

    Connections {
        target: TilingLink

        // Who opened a window that has just come is known.
        function onArrivingChanged(): void {
            root.rebuild();
        }

        function onParentsChanged(): void {
            root.rebuild();
        }
    }

    Connections {
        target: Apps

        // The hidden-entry list has (re)loaded.
        function onListChanged(): void {
            root.rebuild();
        }
    }

    Connections {
        target: DesktopEntries

        function onApplicationsChanged(): void {
            root.rebuild();
        }
    }

    Connections {
        target: Settings

        function onDockPinnedChanged(): void {
            root.rebuild();
        }

        function onDockRecentChanged(): void {
            root.rebuild();
        }

        function onDockFoldersChanged(): void {
            root.rebuild();
        }

        function onDockShowRecentsChanged(): void {
            root.rebuild();
        }

        function onDockMinimizeIntoAppChanged(): void {
            root.rebuild();
        }
    }

    // Test hooks: qs ipc call dock <hover|unhover|reveal|autohide|form|click|keyboard|menu|pinned|tiles|centre|popup|holdmenu|forcehold|forceinterrupt>. autohide, form, click
    // and pinned (read-only) act only with the visual fixtures (dev, --visual-fixtures); elsewhere they are inert. `reopen`
    // is no test hook: apps call it.
    IpcHandler {
        target: "dock"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        // A running app launched again asks for its windows (launching a running app brings it forward, a minimized
        // window back): what a click on its tile does (bringForward). Called by the app itself, `qs ipc -p <shell> call dock
        // reopen <desktop id>` (apps/runmode.h shellIpcArgs), when its window is not on screen; xdg-activation alone
        // switches to another Desktop but leaves a window on special:minimized (ADR-0038 AD34; Activity Monitor). An app
        // the Dock has no window for is left alone; nothing while the session is locked.
        function reopen(appId: string): void {
            if (SessionState.refuses("dock reopen"))
                return;
            const windows = DockModel.windowsOf(root.items, appId);
            if (windows.length > 0)
                root.bringForward(windows);
        }

        // The kept apps (JSON list) from the live settings: the drag stress test asserts it never changes.
        function pinned(): string {
            if (!VisualFixtures.active)
                return "[]";
            return JSON.stringify(Settings.dockPinned);
        }

        function noactivate(on: bool): void {
            if (VisualFixtures.active)
                root.testNoActivate = on;
        }

        function forceinterrupt(on: bool): void {
            if (VisualFixtures.active)
                root.forceInterrupt = on;
        }

        // Fixtures only: while on, every press on an app tile is marked as having opened the hold menu at the moment it goes down.
        function forcehold(on: bool): void {
            if (VisualFixtures.active)
                root.forceHoldMenu = on;
        }

        // The press held on tile `index` becomes a hold menu without a popup (fixtures only): the press is marked as having opened the menu
        // and the interruption a popup opening causes is recorded, in this order, before any drag of the press starts. A real hold menu
        // takes the pointer and usually ends the press; only a stalled GUI thread lets the drag of the same press follow (reviewer: menu
        // +6569 ms, drag +27 ms later), and that order cannot be forced from outside, so the hook forces the state it leaves behind.
        function holdmenu(index: int, screen: string): void {
            if (!VisualFixtures.active)
                return;
            const all = windows.instances;
            let win = all.length > 0 ? all[0] : null;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen && all[i].screen.name === screen)
                    win = all[i];
            }
            if (win)
                win.markHoldMenu(index);
        }

        // The luminance the live Dock icons follow, per output (JSON; fixtures only, read-only): {output: {luma, dark, alpha, line, lineInk, separatorInk, source}}
        // (line: the luminance span under the lines, or null; lineInk and separatorInk: the grounds they took). source: "tint" (an opaque shelf: its own tint), "wallpaper" (Backdrop.wallpaperUnder),
        // "backdrop" (bare output), "appearance" (nothing known: the icons follow the system appearance). tests/visual/icon-modes-surfaces.sh asserts it against the wallpaper.
        function iconsurface(): string {
            if (!VisualFixtures.active)
                return "{}";
            const out = {};
            const all = windows.instances;
            for (let i = 0; i < all.length; i++) {
                const w = all[i];
                const r3 = v => Math.round(v * 1000) / 1000;
                out[w.screen.name] = {luma: r3(w.surfaceLuma), dark: w.iconDark, alpha: r3(w.tintAlpha), line: w.lineSpan ? [r3(w.lineSpan.lumMin), r3(w.lineSpan.lumMax)] : null, lineInk: String(w.lineInk), separatorInk: String(w.separatorGround), source: w.tintAlpha >= 1 ? "tint" : (w.wallpaperStrip && Appearance.surfaceLumaOver(w.wallpaperStrip, w.tintAlpha) >= 0 ? "wallpaper" : (w.surfaceLuma >= 0 ? "backdrop" : "appearance"))};
            }
            return JSON.stringify(out);
        }

        // Kind of the open shell popup ("" when none; fixtures only): tests close menus before a part.
        function popup(): string {
            return VisualFixtures.active ? Popups.kind : "";
        }

        // Keys of the tiles in order (JSON list), the index `click` takes (fixtures only).
        function tiles(): string {
            if (!VisualFixtures.active)
                return "[]";
            return JSON.stringify(root.items.map(i => i.key !== undefined ? i.key : i.kind));
        }

        // hover, unhover, reveal and menu: dev session only (VisualFixtures.dev, SEC-04).
        function hover(x: real): void {
            if (VisualFixtures.dev)
                root.testPointerX = x;
        }

        function unhover(): void {
            if (VisualFixtures.dev)
                root.testPointerX = -1;
        }

        // Auto-hide machine state and visible fraction "state visible" (fixtures only).
        function hidestate(screen: string): string {
            if (!VisualFixtures.active)
                return "";
            const all = windows.instances;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    return all[i].hideMachine.state + " " + all[i].hideMachine.visible.toFixed(3);
            }
            return "";
        }

        // The tile drag state of `screen` as JSON (fixtures only; no tile names): {dragging, from, slot, out, removable,
        // interrupted}. `out` is the drag past the removal distance (the "Remove" label shows when `out && removable`).
        // tests/visual/contrast.sh reads it instead of looking for the label's pixels (GF-061).
        function dragstate(screen: string): string {
            if (!VisualFixtures.active)
                return "";
            const all = windows.instances;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    return JSON.stringify({dragging: all[i].dragFrom >= 0, from: all[i].dragFrom, slot: all[i].dragSlot, out: all[i].dragOut,
                        removable: all[i].dragRemovable, interrupted: all[i].dragInterrupted});
            }
            return "";
        }

        function reveal(on: bool): void {
            if (VisualFixtures.dev)
                root.testReveal = on;
        }

        // Output that has the Dock (fixtures only).
        function screen(): string {
            return VisualFixtures.active ? root.dockScreen : "";
        }

        // Where the next minimized window of `screen` would go: the rectangle Compositor.dockRect hands the plugin (global layout
        // coordinates, JSON; fixtures only).
        function targetrect(screen: string): string {
            return VisualFixtures.active ? JSON.stringify(Compositor.dockRect(screen, Compositor.minimized.length, true, null)) : "";
        }

        // Super+Alt+D: turns Dock hiding on or off. The integrator binds a key to it (config/hypr); not fixtures-gated.
        function toggleAutohide(): void {
            // The Dock of the focused display; written where that display reads it from (its override, else All Displays).
            Settings.setDockOn(root.actionScreen, {autohide: !Settings.dockForScreen(root.actionScreen).autohide});
        }

        function autohide(on: bool): void {
            if (!VisualFixtures.active)
                return;
            Settings.setDockAutohide(on);
        }

        // Tile size and screen edge through the settings (fixtures only), like autohide and form.
        function size(px: int): void {
            if (VisualFixtures.active)
                Settings.setDockSize(px);
        }

        function position(edge: string): void {
            if (VisualFixtures.active)
                Settings.setDockPosition(edge);
        }

        // Tile size now, "liveSize" included (fixtures only).
        function sizenow(): string {
            if (!VisualFixtures.active)
                return "";
            const w = windows.instances.find(x => x.screenName === root.dockScreen);
            return w ? String(w.sizeNow) : "";
        }

        // The Dock's form, "horizon", "shelf" or "open" (R-4.2.6), through the settings (fixtures only), like autohide.
        function form(name: string): void {
            if (!VisualFixtures.active)
                return;
            Settings.setDockForm(name);
        }

        // Same code path as a click on item `index`.
        function click(index: int): void {
            if (VisualFixtures.active && root.items[index])
                root.activateItem(root.items[index], true);
        }

        // Centre "x y" of tile `index` on `screen` in output coordinates (fixtures only).
        function centre(index: int, screen: string): string {
            if (!VisualFixtures.active)
                return "";
            const all = windows.instances;
            let win = all.length > 0 ? all[0] : null;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    win = all[i];
            }
            return win ? win.tileCentre(index) : "";
        }

        // "x y w h" of the drawn icon of tile `index` on `screen`, output coordinates (fixtures only).
        function iconrect(index: int, screen: string): string {
            if (!VisualFixtures.active)
                return "";
            const all = windows.instances;
            let win = all.length > 0 ? all[0] : null;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    win = all[i];
            }
            return win ? win.tileIconRect(index) : "";
        }

        function keyboard(): void {
            root.enterKeyboardMode();
        }

        // Tile size on `screen` after shrink to fit (Geometry.fitSize), px; compare with `sizenow` (fixtures only).
        function fitsize(screen: string): string {
            if (!VisualFixtures.active)
                return "";
            const all = windows.instances;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    return String(all[i].iconSize);
            }
            return "";
        }

        // Adds `path` to the Dock's folders at slot `slot` as a drop would (fixtures only; real drags: tests/visual/dock-drops.sh style).
        function addfolder(path: string, slot: int): void {
            if (VisualFixtures.active)
                Settings.setDockFolders(Stacks.insertFolders(Settings.dockFolders, [path], slot, Quickshell.env("HOME"), Tokens.dockStackMax));
        }

        // Opens the stack of tile `index` (a folder) on `screen` (same code path as a click; fixtures only).
        function stack(index: int, screen: string): void {
            if (!VisualFixtures.active)
                return;
            const all = windows.instances;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    all[i].openStack(index);
            }
        }

        function menu(index: int, screen: string): void {
            if (!VisualFixtures.dev)
                return;
            const all = windows.instances;
            let win = all.length > 0 ? all[0] : null;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    win = all[i];
            }
            if (win)
                win.openMenu(index);
        }
    }

    Variants {
        id: windows

        model: Screens.list

        // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            id: win

            required property ShellScreen modelData

            // Gate P5: the first frame of this Dock counts toward "grassfield-shell: usable" (platform/Usable.qml).
            // Drawn again once the display has turned or changed its size: the last picture stayed, squeezed into the new place.
            RepaintOnResize {}

            UsableProbe {
                kind: "dock"
                screenName: win.modelData ? win.modelData.name : ""
                active: win.reveal
            }

            // The Dock settings of this display: the All Displays values with the display's own override over them
            // (Settings.dockFor, DisplayScope; Settings > Desktop & Dock). Everything below reads these, never Settings.dock* directly.
            readonly property var cfg: Settings.dockFor(Settings.displayOf(screenName))
            readonly property int sizeNow: root.liveSize >= 0 && root.liveScreen === screenName ? Math.round(root.liveSize) : cfg.size

            // Tile size (Settings > Size) shrunk to fit the screen along the Dock (Geometry.fitSize, requirement 26): everything below follows
            // it (Geometry.metrics). The setting itself is never changed. Whole device pixels, never larger than the fit (a size of 50 is
            // 62.5 device px at 1.25: the icon, its veil and its lines drew on half pixels; PixelGrid, ADR-0073; UI audit of
            // 2026-12-12, P9). Unchanged at 1x and 2x.
            readonly property real iconSize: {
                const shown = root.items.filter((it, i) => win.leftOut[i] !== true);
                const separators = shown.filter(it => it.kind === "separator").length;
                return PixelGrid.snapDown(Geometry.fitSize(win.sizeNow, shown.length - separators, separators, separatorWidth, win.dockSpacing, win.dockPadding, win.fitRoom, Tokens.dockFitMin), win.pixelRatio);
            }
            // The room along the Dock (Geometry.fitRoom): the display's, so the Dock has its size, and takes its place, in one step as
            // its edge changes. A display that has just gone has none: the window's then.
            readonly property real fitRoom: Geometry.fitRoom(win.edge, win.modelData ? win.modelData.width : win.width, win.modelData ? win.modelData.height : win.height, Tokens.dockFitMargin, Tokens.menubarHeight)
            // The tiles that do not fit even at the smallest size (Geometry.leftOut, A4-34): the recent apps first; Apps, Search and the
            // switcher still have them.
            readonly property var leftOut: Geometry.leftOut(root.items, win.fitRoom, Math.min(win.sizeNow, Tokens.dockFitMin), separatorWidth, win.dockSpacing, win.dockPadding)
            // The window is as deep as the largest Dock needs, whatever the size now: resizing never reconfigures the layer surface
            // (the pointer's coordinates in it stay put while the separator is dragged). It is transparent and takes input only where the mask says.
            readonly property var largest: Geometry.metrics(Tokens.dockSizeMax, {
                iconSize: Tokens.dockIconSize,
                padding: win.dockPadding,
                indicatorSize: Tokens.dockIndicatorSize,
                spacing: win.dockSpacing,
                bottomMargin: win.bottomMargin,
                separatorHeight: Tokens.dockSeparatorHeight,
                badgeSize: Tokens.dockBadgeSize,
                radiusIcon: Tokens.radiusDockIcon
            })
            // The separator is being dragged (resize).
            property bool resizing: false
            // The window's device pixels per logical pixel (PixelGrid, ADR-0073), and the Dock's lengths along it on that grid: the
            // spacing, the padding and the separator are whole device pixels and the shelf starts on one, so every tile has the same
            // phase on the device grid (UI audit of 2026-12-12, P1: with an even number of tiles the whole Dock sat on a half pixel at
            // 1x; at 1.25 the 55 px pitch was 68.75 device px, four phases, some icons softer than others).
            readonly property real pixelRatio: PixelGrid.ratio(win, Screen.devicePixelRatio)
            readonly property real dockSpacing: PixelGrid.snap(Tokens.dockSpacing, win.pixelRatio)
            readonly property real dockPadding: PixelGrid.snap(Tokens.dockPadding, win.pixelRatio)
            readonly property real separatorWidth: PixelGrid.snap(Tokens.dockSeparatorSpace, win.pixelRatio)
            // The gap between the shelf and the screen's edge, on the same grid (dock.bottomMargin 6 is 7.5 device px at 1.25).
            readonly property real bottomMargin: PixelGrid.snap(Tokens.dockBottomMargin, win.pixelRatio)
            // No magnification, not even as an option (cahier des charges R-4.2.1): every tile is drawn at iconSize, where the
            // layout puts it.
            readonly property real pitch: iconSize + win.dockSpacing
            readonly property var dockMetrics: Geometry.metrics(iconSize, {
                iconSize: Tokens.dockIconSize,
                padding: win.dockPadding,
                indicatorSize: Tokens.dockIndicatorSize,
                spacing: win.dockSpacing,
                bottomMargin: win.bottomMargin,
                separatorHeight: Tokens.dockSeparatorHeight,
                badgeSize: Tokens.dockBadgeSize,
                radiusIcon: Tokens.radiusDockIcon
            })
            readonly property int indicatorArea: Tokens.dockIndicatorArea
            readonly property real shelfHeight: PixelGrid.snapUp(DockModel.shelfHeight(dockMetrics), win.pixelRatio)
            readonly property int tooltipArea: Tokens.dockTooltipArea
            // Position on screen (Settings > Position on screen): the window is anchored to this edge. "main" is the direction along
            // the Dock, "cross" the one away from the screen edge (Geometry.js: one formula for the three edges).
            readonly property string edge: cfg.position
            // The Dock's form (Settings > Desktop and Dock > Dock form, live; R-4.2.6): "horizon" (no shelf, the icons on a line),
            // "shelf" (a Mist shelf) or "open" (open air, Q-58: nothing under the icons but their own lines).
            readonly property string form: Indicators.form(Settings.dockForm)
            readonly property bool vertical: Geometry.isVertical(edge)
            readonly property var outDir: Geometry.outward(edge)
            // Extent of the window along the Dock (the screen's width or height) and of a tile across it.
            readonly property real mainTotal: Geometry.mainSize(edge, width, height)
            readonly property real tileCross: iconSize + indicatorArea
            // Room kept beside the shelf for a label (above a bottom Dock, beside a side one) and for a dragged icon.
            readonly property real tipRoom: vertical ? Tokens.dockTooltipSideArea : tooltipArea
            readonly property real roomPx: Geometry.room(edge, tooltipArea, Tokens.dockTooltipSideArea, Tokens.dockDragArea)
            // Top-left of this window in screen coordinates (the input of the pointer tracker and of the test hooks).
            readonly property var origin: Geometry.windowOrigin(edge, screen.width, screen.height, width, height)
            // Drag to reorder or remove: the dragged tile (index in items, -1 none), its offset from the press, the slot
            // it would take, and whether releasing it now removes it from the Dock.
            property int dragFrom: -1
            property real dragDx: 0
            property real dragDy: 0
            onDragFromChanged: if (dragFrom < 0 && root.rebuildPending)
                root.rebuild()
            // Item indices of the app tiles; the drag slots and the reorder work on positions in this list (the recent
            // applications divider sits between app tiles).
            readonly property var appItems: DockModel.appIndices(root.items)
            readonly property int dragFromApp: dragFrom < 0 ? -1 : appItems.indexOf(dragFrom)
            readonly property int dragSlot: dragFrom < 0 ? -1 : DockModel.dropSlot(baseCenters, appItems, baseCenters[dragFrom] + Geometry.dragMain(edge, dragDx, dragDy))
            // How far away from the screen edge (above a bottom Dock) its press point a tile must be to leave the Dock (outside the
            // drop zone: the shelf and the room around it).
            readonly property real dragOutReach: win.dockPadding + iconSize / 2 + Tokens.dockDragOutDistance
            readonly property bool dragOut: dragFrom >= 0 && Geometry.dragOutward(edge, dragDx, dragDy) > dragOutReach
            // Set ONLY by the drag handler when the pointer button is really released (exclusive grab ended by a release event)
            // away from the drop zone. Every other end of a drag (cancelled or stolen grab) leaves it false.
            property bool releasedOutside: false
            // Set by root.interruptDrag() and by a cancelled or stolen grab, cleared when a drag ends: something took the pointer or the
            // focus during the drag (a shell surface, a popup, the lock, a window, workspace or monitor event, Esc in keyboard mode). Qt
            // then ends the drag with a synthesized release that looks real, so an interrupted drag changes no pins (no removal, no
            // reorder): the tile glides back. A press that was already interrupted when the drag would start does not start it at all.
            property bool dragInterrupted: false
            readonly property bool dragRemovable: dragFrom >= 0 && DockModel.removable(root.items[dragFrom])

            // A tile is removed only when ALL hold: releasedOutside was set by a positive release event outside the Dock's drop zone,
            // the live drag offset agrees, the item can be removed and the drag was not interrupted. A release inside the shelf never
            // removes.
            function finishDrag(tileItem: Item): void {
                const from = dragFrom;
                const all = root.items;
                const item = all[from];
                // Where the icon is drawn now (the drag's offset and the gap's shift included): a removal dissolves it there.
                const iconAt = Geometry.iconOrigin(win.edge, win.indicatorArea);
                const letGo = tileItem.mapToItem(dissolveLayer, iconAt.x, iconAt.y);
                const out = releasedOutside && !dragInterrupted && dragOut && dragRemovable;
                const dragOutNotReleased = !out && dragOut && dragRemovable;
                const interrupted = dragInterrupted;
                const slot = dragSlot;
                const fromApp = dragFromApp;
                releasedOutside = false;
                dragInterrupted = false;
                const dx = dragDx;
                const dy = dragDy;
                // The tiles keep their dragged / displaced places until the rebuild: it animates from there.
                layoutBefore = tileXs();
                dragSnap = true;
                collapseAnim.stop();
                dragCollapse = 0;
                dragFrom = -1;
                dragDx = 0;
                dragDy = 0;
                if (!item)
                    return;
                if (out) {
                    // The rebuild that follows the unpin keeps the layout of the release (as for a tile that goes away).
                    holdLayout = true;
                    holdTimer.restart();
                    const removed = root.removeItem(item);
                    if (removed && item.windows.length === 0) {
                        // Gone: the icon dissolves into Mist where it was let go, with the removal sound (DockDissolve.qml,
                        // docs/design-system.md section 8; no puff, R-4.2.3), and its neighbours close the gap.
                        win.dissolve(item, tileItem.label, letGo);
                    } else {
                        // A running app: the icon slides back into the Dock, now not kept. The rebuild already glides it along the
                        // Dock; only the cross-axis offset of the drop is added.
                        tileItem.glideFrom(win.vertical ? dx : tileItem.glide, win.vertical ? tileItem.glideY : dy);
                    }
                    return;
                }
                if (dragOutNotReleased || interrupted) {
                    // Dragged out but not released out there, or interrupted by anything: no pin changes (no removal, no reorder), the
                    // tile glides back to its slot.
                    tileItem.glideFrom(dx, dy);
                    return;
                }
                const r = DockModel.reorder(all, fromApp, slot, Settings.dockPinned, Apps.lookup);
                if (r.changed) {
                    holdLayout = true;
                    holdTimer.restart();
                    Settings.setDockPinned(r.pinned);
                } else {
                    tileItem.glideFrom(dx, dy);
                }
            }

            // Remove from Dock: the icon dissolves at `at` (dissolveLayer's coordinates), its sound with it.
            function dissolve(item: var, label: string, at: point): Item {
                const ghost = dissolveComponent.createObject(dissolveLayer, {
                    x: at.x,
                    y: at.y,
                    size: win.iconSize,
                    source: ThemeIcons.appIcon(item.icon, "application-x-executable"),
                    fallbackLabel: label,
                    darkAppearance: win.iconDark,
                    surfaceLuma: win.heldSurface
                });
                if (ghost === null) {
                    Sounds.play("dock-remove");
                    return null;
                }
                ghost.start();
                return ghost;
            }

            Component {
                id: dissolveComponent
                DockDissolve {}
            }

            Timer {
                id: holdTimer
                interval: Tokens.motionNormal
                onTriggered: win.holdLayout = false
            }

            // A tile dragged out of the Dock (it would be removed) closes its gap in the shelf, and reopens when dragged back.
            property real dragCollapse: 0
            property bool dragSnap: false
            readonly property bool dragCollapsing: dragFrom >= 0 && dragOut && dragRemovable
            onDragCollapsingChanged: {
                if (dragFrom < 0)
                    return;
                collapseAnim.stop();
                collapseAnim.to = dragCollapsing ? 1 : 0;
                // The neighbours make room at once under Reduce Motion.
                if (Appearance.reduceMotion)
                    dragCollapse = collapseAnim.to;
                else
                    collapseAnim.start();
            }

            // Sizes and places that change in place: the move curve (ADR-0039 step 25, the roles of step 20).
            NumberAnimation {
                id: collapseAnim
                target: win
                property: "dragCollapse"
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }

            // A folder dragged over the shelf (dropped in the right section it is kept in the Dock): the slot it would take
            // among the folder tiles (-1 none), and the gap that opens there (0..1, animated).
            property int folderDropIndex: -1
            property int folderDropLast: 0
            property real gapGrow: 0
            readonly property int separatorAt: root.items.findIndex(it => it.kind === "separator" && !it.divider)
            readonly property int folderCount: root.items.filter(it => it.kind === "folder").length
            onFolderDropIndexChanged: {
                if (folderDropIndex >= 0)
                    folderDropLast = folderDropIndex;
                gapAnim.stop();
                gapAnim.to = folderDropIndex >= 0 ? 1 : 0;
                if (Appearance.reduceMotion)
                    gapGrow = gapAnim.to;
                else
                    gapAnim.start();
            }

            NumberAnimation {
                id: gapAnim
                target: win
                property: "gapGrow"
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }

            // Layout transition (DockModel.layoutTransition): position along the Dock of every tile (window coordinates) before a rebuild.
            property var layoutBefore: ({})

            function tileXs(): var {
                const out = {};
                for (let i = 0; i < tileRepeater.count; i++) {
                    const t = tileRepeater.itemAt(i) as Item;
                    if (t) {
                        const at = t.mapToItem(area, 0, 0);
                        out[t.tileId] = win.vertical ? at.y : at.x;
                    }
                }
                return out;
            }

            // Set by finishDrag: the positions captured when the tile was released (with the drag and make-room offsets still
            // applied) are the ones the next rebuild animates from.
            property bool holdLayout: false

            function captureLayout(): void {
                if (!holdLayout)
                    layoutBefore = tileXs();
            }

            // After the tiles were rebuilt: tiles that moved glide from their old place (an app that quit moves into the
            // recents section instead of jumping), new tiles fade in. Skipped with Reduce Motion and while a tile is dragged.
            function playLayout(): void {
                holdLayout = false;
                // The first fill is not a change: nothing glides or fades in before the Dock is settled.
                if (!reveal || Appearance.reduceMotion || dragFrom >= 0)
                    return;
                tiles.forceLayout();
                const after = tileXs();
                const plan = DockModel.layoutTransition(layoutBefore, after, 1);
                for (let i = 0; i < tileRepeater.count; i++) {
                    const t = tileRepeater.itemAt(i) as Item;
                    if (!t)
                        continue;
                    const key = t.tileId;
                    if (plan.slide[key] !== undefined)
                        t.glideFrom(win.vertical ? 0 : plan.slide[key], win.vertical ? plan.slide[key] : 0);
                    else if (plan.enter.indexOf(key) >= 0)
                        t.fadeIn();
                }
            }

            // This output has the Dock (modelData is null while the window is destroyed: the name is kept in screenName).
            readonly property bool isDockScreen: screenName !== "" && screenName === root.dockScreen
            // A Dock that moved here comes out of its edge strip: until it has slid in, the machine runs even with auto-hide off.
            property bool revealPending: false
            // A full-screen window or a Split View Desktop is shown on this output (docs/specs/tiling.md TL33, ADR-0036 D66).
            readonly property bool fullscreen: Compositor.fullscreenOn(screenName, Compositor.topologyRevision)
            // Auto-hide as the machine sees it (DockModel.hides): the setting, any output that does not have the Dock (it stays
            // away), a Dock that just moved here, or full screen there (the Dock shows when the pointer reaches its edge).
            // This output shows a Dock: the one of `dockScreen`, or every output with dock.allDisplays (Geometry.hasDock).
            readonly property bool hasDock: Geometry.hasDock(Settings.dockAllDisplays, isDockScreen, screenName)
            readonly property bool autohide: DockModel.hides(cfg.autohide, hasDock, revealPending, fullscreen)
            // The layout along the Dock: tile and separator lengths, their total and their centres (the shelf centred).
            readonly property var widths: root.items.map(it => it.kind === "separator" ? separatorWidth : iconSize)
            readonly property real baseTotal: Geometry.totalWidth(widths.filter((w, i) => leftOut[i] !== true), win.dockSpacing)
            readonly property var baseCenters: Geometry.centersShown(widths, leftOut, win.dockSpacing, PixelGrid.snapDown((mainTotal - baseTotal) / 2, win.pixelRatio))

            // A file held over the Dock is the pointer on it: during a drag the compositor sends the surface no pointer, only the drag.
            readonly property bool pointerActive: areaHover.hovered || drags.over || (isDockScreen && root.testPointerX >= 0)
            // The files dragged over this Dock, whatever part of it they are over.
            readonly property DragReader drags: DragReader {
                portal: PortalFiles.ask
            }
            // A drop on the Dock named no file it could take: said, never silence.
            function dropFailed(elsewhere: bool): void {
                Failures.report(elsewhere ? "dropElsewhere" : "dropUnread", "", elsewhere ? "a drop on the Dock named no file of this computer" : "a drop on the Dock named no file");
            }
            // What the icons stand on (R7-REQ-13, ADR-0014): with the horizon line and in open air nothing is drawn under them and the Mist shelf is translucent, so their tone is the
            // wallpaper's under the Dock (through the Mist with the shelf), not the system appearance's.
            // The shelf's RESTING strip on the output (output px, centred along the edge: no drag or gap, so a hover frame does not re-measure it), the effective
            // luminance of the surface over the wallpaper there with the alpha the Dock really draws (win.tintAlpha: none with the horizon line, the Mist density with the shelf; opaque under Reduce Transparency, raised under
            // Increase Contrast), and the held decision with a hysteresis band (IconModes.surfaceIsDark): over black the light-appearance Dock is dark, over white the
            // dark-appearance Dock is light, and the icons are drawn for that.
            readonly property real restWidth: baseTotal + 2 * win.dockPadding
            readonly property rect shelfStrip: {
                const t = shelfHeight + win.bottomMargin;
                const w = win.screen ? win.screen.width : 0, h = win.screen ? win.screen.height : 0;
                switch (edge) {
                case "left":
                    return Qt.rect(0, (h - restWidth) / 2, t, restWidth);
                case "right":
                    return Qt.rect(w - t, (h - restWidth) / 2, t, restWidth);
                case "top":
                    return Qt.rect((w - restWidth) / 2, 0, restWidth, t);
                default:
                    return Qt.rect((w - restWidth) / 2, h - t, restWidth, t);
                }
            }
            // The wallpaper luminance the menu bar's tone reads (Backdrop.wallpaperUnder, ungated by bare outputs) is the shelf's backdrop only while no window can be under the shelf:
            // with auto-hide (no reserved zone, DockModel.reservedHeight; the shelf slides over windows) and in full screen a window may be, and the wallpaper says nothing about it.
            // Then the only known backdrop is the bare-output one (Appearance.backdrops: no window on the workspace), else -1 and the icons follow the system appearance. With the
            // reserved zone a floating window can still overlap the shelf for a moment: its tone is not read (the Mist blurs it), a documented limit (ui.md).
            // What lies under the icons: the wallpaper alone with the horizon line and in open air (nothing is drawn), the Mist at its dock density with the shelf.
            readonly property real tintAlpha: form === "shelf" ? Appearance.mistAlpha("dock", Appearance.effectiveTransparency, win.screen ? win.screen.name : "", win.shelfStrip) : 0
            readonly property bool wallpaperOnly: !autohide && !fullscreen
            readonly property var wallpaperStrip: win.screen && win.wallpaperOnly ? Backdrop.wallpaperUnder(win.screen.name, win.shelfStrip) : null
            readonly property real surfaceLuma: {
                const over = Appearance.surfaceLumaOver(win.wallpaperStrip, win.tintAlpha);
                return over >= 0 ? over : Appearance.surfaceLuma(win.screen ? win.screen.name : "", win.shelfStrip, win.tintAlpha);
            }
            // The luminance the icons are drawn for: the same with a hysteresis around the plate and tone edge (IconModes.heldSurface).
            property real heldSurface: win.surfaceLuma
            property bool iconDark: IconModes.surfaceIsDark(Appearance.dark, win.surfaceLuma, Appearance.dark, Tokens)
            // The strip the horizon line and the indicators are drawn on (R-4.2.4, R-4.2.6): from the icons' edge to the screen's edge, along the
            // resting shelf (output px). The lines are judged on it, not on the whole shelf: on the default artwork a dark band lies under the
            // icons while lighter hills fill the shelf's top, and the shelf's middle luminance picked the deep ground there (1.05:1, 2026-12-09 audit).
            readonly property rect lineStrip: {
                const t = win.dockPadding + win.bottomMargin;
                const s = win.shelfStrip;
                switch (edge) {
                case "left":
                    return Qt.rect(s.x, s.y, t, s.height);
                case "right":
                    return Qt.rect(s.x + s.width - t, s.y, t, s.height);
                case "top":
                    return Qt.rect(s.x, s.y, s.width, t);
                default:
                    return Qt.rect(s.x, s.y + s.height - t, s.width, t);
                }
            }
            // The luminance span of what lies under a strip as the Dock draws it: the wallpaper's span there (Backdrop.wallpaperUnder: the grid cells
            // under it) with the horizon line and in open air, each end seen through the Mist (win.tintAlpha) with the shelf; null when the wallpaper is not what lies
            // there (auto-hide, full screen) or is not measured (a video, a picture without statistics).
            function spanUnder(strip: rect): var {
                const r = win.screen && win.wallpaperOnly ? Backdrop.wallpaperUnder(win.screen.name, strip) : null;
                if (!r)
                    return null;
                const lo = Appearance.surfaceLumaOver({lumMin: r.lumMin, lumMax: r.lumMin}, win.tintAlpha);
                const hi = Appearance.surfaceLumaOver({lumMin: r.lumMax, lumMax: r.lumMax}, win.tintAlpha);
                return lo >= 0 && hi >= 0 ? {lumMin: Math.min(lo, hi), lumMax: Math.max(lo, hi)} : null;
            }
            readonly property var lineSpan: win.spanUnder(win.lineStrip)
            readonly property var shelfSpan: win.spanUnder(win.shelfStrip)
            // The lines' ground colour (R-4.2.4, R-4.2.6, R-8.4; Indicators.inkOver): of the light and the deep ground, the one with the better worst
            // case over the strip under the lines; without a measured span, the one that stands out most from the surface the icons are read on
            // (Indicators.ink). The horizon line takes it at dock.lineOpacity, the indicators whole.
            readonly property color lineGround: win.lineSpan ? Indicators.inkOver(win.lineSpan.lumMin, win.lineSpan.lumMax, Appearance.dark, Tokens.colorBrand.surface, Tokens.colorBrand.forest)
                : Indicators.ink(win.surfaceLuma, Appearance.dark, Tokens.colorBrand.surface, Tokens.colorBrand.forest)
            // The separator stands across the whole shelf: the same ground, judged over the shelf's span (R-4.2.6).
            readonly property color separatorGround: win.shelfSpan ? Indicators.inkOver(win.shelfSpan.lumMin, win.shelfSpan.lumMax, Appearance.dark, Tokens.colorBrand.surface, Tokens.colorBrand.forest)
                : win.lineGround
            readonly property color lineInk: win.lineGround
            readonly property color horizonInk: Appearance.withAlpha(win.lineGround, Tokens.dockLineOpacity)
            // From an icon's edge to the middle of the lines: the thin horizon line and the thick indicator share a middle.
            readonly property real lineMiddle: Indicators.across(Tokens.dockIndicatorGap, Tokens.dockIndicatorThickness)
            // The veil showing now (the hovered tile's), for the blur region; null when none shows.
            property Item veilItem: null
            function refreshIconDark(): void {
                const d = IconModes.surfaceIsDark(win.iconDark, win.surfaceLuma, Appearance.dark, Tokens);
                if (d !== win.iconDark)
                    win.iconDark = d;
            }
            onSurfaceLumaChanged: {
                win.refreshIconDark();
                const held = IconModes.heldSurface(win.heldSurface, win.surfaceLuma, Tokens);
                if (held !== win.heldSurface)
                    win.heldSurface = held;
            }
            Connections {
                target: Appearance
                function onDarkChanged(): void {
                    win.refreshIconDark();
                }
            }
            // The shelf's length: the tiles at rest, less a dragged tile's closing gap, plus a folder's opening one.
            readonly property real shelfWidth: restWidth - dragCollapse * pitch + gapGrow * pitch
            // The shelf's length is changing (a dragged tile closing its gap, a folder opening one).
            readonly property bool shelfMoving: collapseAnim.running || gapAnim.running
            // While the pointer is on the Dock or a tile is dragged, the input region keeps the resting length (with a folder's gap):
            // one region for the whole hover or drag, not one per frame; at rest it is the shelf.
            readonly property bool hitWide: pointerActive || dragFrom >= 0 || resizing
            readonly property real hitLength: hitWide ? restWidth + gapGrow * pitch : shelfWidth
            // The blur region follows the shelf by whole steps while its length moves, and exactly at rest (one region update per
            // step, not one per frame).
            readonly property real blurLength: shelfMoving ? Geometry.quantiseUp(shelfWidth, Geometry.regionStep(pitch)) : shelfWidth

            // Autohide state machine (AutoHide.js, table in docs/specs/dock.md): inhibitors keep the shelf shown.
            // The tile whose press holds the shelf out (AutoHide.pressHolder): the tile itself, not its index, so a rebuild that moves
            // or removes it during the press (Remove from Dock, an app that opens or quits) cannot leave the hold on. A destroyed
            // tile makes it null.
            property Item pressedTile: null
            property var hideMachine: AutoHide.create()
            onHideMachineChanged: {
                if (revealPending && hideMachine.state === "shown")
                    revealPending = false;
            }
            // Only the pointer on the edge strip can bring the Dock to another output: the other inhibitors belong to an output that has
            // a Dock, and with one on every display to the one where they happen: its own drag and press, the display its menu is open
            // on, the one that has the keyboard (Ctrl+F3 brought out the Dock hovered last, on another display, S1-04).
            readonly property var hideInhibitors: ({
                    pointer: pointerActive,
                    drag: hasDock && dragFrom >= 0,
                    popup: hasDock && (Popups.kind === "dock" || Popups.kind === "dockstack") && Popups.screenName === screenName,
                    hold: hasDock && (pressedTile !== null || resizing),
                    keyboard: root.keyboardMode && screenName !== "" && screenName === root.keyboardScreen,
                    forced: isDockScreen && root.testReveal,
                    attention: isDockScreen && root.attentionReveal
                })
            // Someone is using this Dock: it does not leave for another display.
            readonly property bool inUse: hideInhibitors.pointer || hideInhibitors.drag || hideInhibitors.popup || hideInhibitors.hold || hideInhibitors.keyboard
            readonly property var hideTiming: ({
                    hideGrace: Tokens.dockHideGrace,
                    hideDuration: Appearance.duration(Tokens.dockHideDuration),
                    revealDwell: Tokens.dockRevealDwell,
                    revealDuration: Appearance.duration(Tokens.dockRevealDuration)
                })
            // The input area is the shelf unless the machine is fully hidden (then only the edge strip takes input).
            readonly property bool revealed: !autohide || hideMachine.state !== "hidden" || AutoHide.forcing(hideInhibitors)
            // Tooltips: after one was shown, the next icon labels at once for a while.
            property bool tipsWarm: false

            // True when a tile took the focus.
            function focusFirstTile(): bool {
                for (let i = 0; i < tileRepeater.count; i++) {
                    const t = tileRepeater.itemAt(i) as Item;
                    if (t && t.activeFocusOnTab) {
                        t.forceActiveFocus();
                        return true;
                    }
                }
                return false;
            }

            // After a tile went (its app quit, a recent left): when it was the focused one nothing is left to take Esc, so
            // keyboard mode ends rather than keep the exclusive keyboard.
            function checkKeyboardFocus(): void {
                if (!root.keyboardMode || win.screenName !== root.keyboardScreen)
                    return;
                for (let i = 0; i < tileRepeater.count; i++) {
                    const t = tileRepeater.itemAt(i) as Item;
                    if (t && t.focus)
                        return;
                }
                root.keyboardMode = false;
            }

            // Test hook (IPC dock holdmenu): the pressed tile `index` counts as having opened the hold menu.
            function markHoldMenu(index: int): void {
                const t = tileRepeater.itemAt(index);
                if (!t)
                    return;
                t.menuByHold = true;
                root.interruptDrag();
                console.info("dock-launch: menu-by-hold (forced)", Date.now());
            }

            // The tile that owns a press at `scenePos`: of the tiles whose hit box holds it, the one drawn on top (Geometry.hitOwner:
            // z, then the later one). -1 when none does. Tiles overlap only while one is dragged or making room.
            function tileOwningPress(scenePos: point): int {
                const boxes = [];
                for (let i = 0; i < tileRepeater.count; i++) {
                    const t = tileRepeater.itemAt(i) as Item;
                    const h = t && !t.isSeparator && t.visible ? t.pressBox : null;
                    if (!h) {
                        boxes.push(null);
                        continue;
                    }
                    const o = h.mapToItem(null, 0, 0);
                    boxes.push({x: o.x, y: o.y, w: h.width, h: h.height, z: t.z});
                }
                return Geometry.hitOwner(boxes, scenePos.x, scenePos.y);
            }

            // "x y" of the icon centre of tile `index`, in output coordinates (test hook).
            function tileCentre(index: int): string {
                const t = tileRepeater.itemAt(index);
                if (!t)
                    return "";
                // The separator is narrower than an icon: its middle along the Dock, the icons' middle across it.
                const along = t.isSeparator;
                const at = t.iconPos();
                const p = t.mapToItem(null, along && !win.vertical ? t.width / 2 : at.x + win.iconSize / 2, along && win.vertical ? t.height / 2 : at.y + win.iconSize / 2);
                return Math.round(origin.x + p.x) + " " + Math.round(origin.y + p.y);
            }

            // "x y w h" of the icon of tile `index` as drawn (hover rise and drag included), in output coordinates (test hook).
            function tileIconRect(index: int): string {
                const t = tileRepeater.itemAt(index);
                if (!t || t.isSeparator)
                    return "";
                const at = t.iconPos();
                const p = t.mapToItem(null, at.x, at.y);
                return Math.round(origin.x + p.x) + " " + Math.round(origin.y + p.y) + " " + Math.round(win.iconSize) + " " + Math.round(win.iconSize);
            }

            // Where a popup of tile `index` opens (the Dock menu's anchor).
            function popupAnchor(index: int): var {
                const t = tileRepeater.itemAt(index);
                const c = t.mapToItem(null, t.width / 2, t.height / 2);
                const centre = win.vertical ? win.origin.y + c.y : win.origin.x + c.x;
                return Geometry.menuAnchor(win.edge, win.screen.width, win.screen.height, centre, shelfHeight, win.bottomMargin, Tokens.dockMenuTailGap, Tokens.dockMenuTailHeight);
            }

            // The tile a Dock menu or a folder's panel sprouts from (owner decision Q-54): its rectangle in its output's coordinates
            // (Popups' payload `source`, read by the Overlay's SproutScale).
            function tileSource(index: int): var {
                const t = tileRepeater.itemAt(index);
                if (!t)
                    return null;
                const p = t.mapToItem(null, 0, 0);
                return {x: win.origin.x + p.x, y: win.origin.y + p.y, w: t.width, h: t.height};
            }

            // The stack of a folder tile (Grid or List in a Mist panel: Stacks.js, R-4.2.3); toggles when it is already open; it
            // sprouts from its tile.
            function openStack(index: int): void {
                root.keyboardMode = false;
                const item = root.items[index];
                if (!item || item.kind !== "folder")
                    return;
                const at = popupAnchor(index);
                const o = Stacks.optionsFor(Settings.dockStackOptions, item.path);
                Popups.toggle("dockstack", win.screen.name, at.x, at.y, at.align, {path: item.path, name: item.name, sort: o.sort, view: o.view, source: win.tileSource(index)});
            }

            function openMenu(index: int): void {
                root.keyboardMode = false;
                const item = root.items[index];
                if (!item || (item.kind !== "app" && item.kind !== "files" && item.kind !== "trash" && item.kind !== "folder" && item.kind !== "separator"))
                    return;
                const t = tileRepeater.itemAt(index);
                // Centre of the tile along the Dock in screen coordinates; the menu opens above a bottom Dock and beside a side one.
                const c = t.mapToItem(null, t.width / 2, t.height / 2);
                const centre = win.vertical ? win.origin.y + c.y : win.origin.x + c.x;
                const at = Geometry.menuAnchor(win.edge, win.screen.width, win.screen.height, centre, shelfHeight, win.bottomMargin, Tokens.dockMenuTailGap, Tokens.dockMenuTailHeight);
                if (item.kind === "folder") {
                    // The folder menu: Sort by, View content as, Remove from Dock, Open in Files.
                    const o = Stacks.optionsFor(Settings.dockStackOptions, item.path);
                    Popups.open("dock", win.screen.name, at.x, at.y, at.align, {kind: "folder", key: item.key, path: item.path, name: item.name, sort: o.sort, view: o.view, windows: [], running: false, source: win.tileSource(index)});
                    return;
                }
                if (item.kind === "separator") {
                    // The Dock's own menu (item 30): hiding, Position on Screen, Dock Settings…, for this display's Dock.
                    Popups.open("dock", win.screen.name, at.x, at.y, at.align, {kind: "dock", screen: win.screenName, windows: [], running: false, source: win.tileSource(index)});
                    return;
                }
                if (item.kind === "trash") {
                    // The Trash menu: Open, Empty Trash…
                    Trash.refresh();
                    Popups.open("dock", win.screen.name, at.x, at.y, at.align, {kind: "trash", key: "trash", windows: [], running: false, source: win.tileSource(index)});
                    return;
                }
                Popups.open("dock", win.screen.name, at.x, at.y, at.align, {
                    source: win.tileSource(index),
                    key: item.key,
                    entry: item.entry,
                    pinned: item.pinned,
                    recent: item.recent === true,
                    running: item.windows.length > 0,
                    fixed: item.fixed === true,
                    windows: item.windows
                });
            }

            screen: modelData
            // Mapped at once, invisible: its first scene-graph pass and surface mapping run beside the settings read. Until
            // `reveal` nothing of it is drawn (content at opacity 0, no blur), takes input (empty mask) or reserves room
            // (exclusive zone 0); at `reveal` all of that switches in one frame.
            // Revealed once the first layout is final (root.settled) and the surface has the size of the settled edge (`placed`:
            // the compositor answers an anchor change with a new size a frame or two later); the timer lets go of `placed`.
            readonly property bool placed: screen !== null && Geometry.placed(edge, width, height, depth)
            property bool placedGivenUp: false
            // And the session's entrance (ADR-0040 step 6, ID-20): with the menu bar and the desktop icons, in their one fade.
            readonly property bool revealWanted: root.settled && (placed || placedGivenUp) && Entrance.revealed
            // Latched: a later change of the Dock's edge (Settings) re-places the surface but never hides the Dock.
            property bool reveal: false
            onRevealWantedChanged: {
                if (revealWanted)
                    reveal = true;
            }
            Timer {
                interval: Tokens.dockSettleTimeout
                running: root.settled && !win.reveal && !win.placedGivenUp
                onTriggered: win.placedGivenUp = true
            }
            // The Dock's own window says the Dock is ready once it is settled AND placed (review of 3a5e1b80), so the entrance
            // never fades the menu bar and the icons in before it.
            readonly property bool entranceReady: root.settled && (placed || placedGivenUp)
            onEntranceReadyChanged: {
                if (entranceReady && isDockScreen)
                    Entrance.ready("dock");
            }
            onIsDockScreenChanged: {
                if (entranceReady && isDockScreen)
                    Entrance.ready("dock");
            }
            anchors {
                bottom: true
                left: win.edge !== "right"
                right: win.edge !== "left"
                top: win.vertical
            }
            // Across the Dock: shelf, margin and the room for a label or a dragged icon.
            readonly property real depth: Geometry.depth(DockModel.shelfHeight(largest), win.bottomMargin, roomPx)
            implicitWidth: vertical ? depth : 0
            implicitHeight: vertical ? 0 : depth
            // Only the Dock's output reserves room, and not while auto-hide is on.
            exclusiveZone: reveal && hasDock ? DockModel.reservedHeight(dockMetrics, cfg.autohide) : 0
            color: "transparent"
            focusable: true
            WlrLayershell.layer: DockModel.overlayLayer(win.fullscreen) ? WlrLayer.Overlay : WlrLayer.Top
            // OnDemand with the focus grab below, not Exclusive: Hyprland drops every grab as a layer turns Exclusive, so the two
            // together ended keyboard mode as it began (seen on the bench of 2026-12-30).
            WlrLayershell.keyboardFocus: root.keyboardMode && win.screen && win.screen.name === root.keyboardScreen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            WlrLayershell.namespace: "grassfield-dock"
            // Only the dock itself (or the reveal strip while hidden) takes input.
            // qmllint disable missing-type
            mask: win.reveal ? hitMask : emptyMask
            // Blur under the Mist: the shelf, or with the horizon line and in open air the veil behind a hovered icon while it shows. Each from the middle
            // of its fade on, in and out (owner decision Q-47; UI audit of 2026-12-12, C3): the Dock's entrance fade (area), the veil's
            // own (its opacity is dock.veilOpacity when whole).
            BackgroundEffect.blurRegion: !win.reveal || !Appearance.blurShown(area.opacity) ? null : (shelf.blurActive ? blurRegion
                : (Indicators.hasVeil(win.form) && win.veilItem && win.veilItem.blurActive && Appearance.blurShown(win.veilItem.opacity / Tokens.dockVeilOpacity) ? veilRegion : null))
            // qmllint enable missing-type

            Region {
                id: hitMask
                item: hitItem
            }

            // Nothing takes input before the reveal (an empty region).
            Region {
                id: emptyMask
            }

            // While this Dock has the keyboard, a press anywhere else ends keyboard mode and goes where it was aimed (the
            // compositor's focus grab; the Dock's own surface is all it lists, so the pointer on the Dock is the Dock's as before).
            KeyboardGrab {
                windows: [win]
                active: root.keyboardMode && win.screenName !== "" && win.screenName === root.keyboardScreen
                onCleared: root.keyboardMode = false
            }

            Region {
                id: blurRegion
                item: blurItem
                radius: shelf.radius
            }

            Region {
                id: veilRegion
                item: win.veilItem
                radius: Tokens.dockVeilRadius
            }

            // The tiles' centres along the Dock at rest, the ones left out standing where the next one does: from the output's size, not
            // the window's, which may not have its size yet when the compositor asks.
            function restingCentres(): var {
                return Geometry.centersShown(widths, leftOut, win.dockSpacing, PixelGrid.snapDown((Geometry.mainSize(edge, screen.width, screen.height) - baseTotal) / 2, win.pixelRatio));
            }

            // Rectangle (global layout coordinates) of the minimized tile `index` (0 = first right of the
            // separator): where that window lands (minimize, `adding`: the tile does not exist yet and is
            // appended before the Trash) or leaves from (restore). Called by Compositor for this screen.
            function tileRect(index: int, adding: bool, toplevel: var, intoApp: bool): var {
                const sep = root.items.findIndex(it => it.kind === "separator" && !it.divider);
                const mon = Compositor.monitorByName(win.screen.name);
                const centres = win.restingCentres();
                if ((Settings.dockMinimizeIntoApp || intoApp) && toplevel && mon) {
                    // Minimize into the application icon: the window goes to (and comes from) its app's tile.
                    const at = root.items.findIndex(it => (it.kind === "app" || it.kind === "files") && it.windows.indexOf(toplevel) >= 0);
                    if (at >= 0)
                        return globalTileRect(mon, Geometry.centreOf(centres, at));
                }
                // Some tiles are left out: the window goes to its own when it is shown, else to the end of the Dock.
                if (win.leftOut.length > 0 && mon) {
                    const slots = [];
                    root.items.forEach((it, i) => {
                        if (it.kind === "minimized")
                            slots.push(i);
                    });
                    return globalTileRect(mon, Geometry.centreOf(centres, slots[index] ?? -1));
                }
                if (sep < 0 || !mon || index < 0) {
                    console.warn("grassfield-shell: Dock tileRect refused on", win.screen.name, "(divider at", sep, ", monitor", mon ? mon.name : "unknown to Hyprland", ", slot", index + ")");
                    return null;
                }
                // Pure (Geometry.minimizedSlotRect, tests/unit/tst_dockgeometry.qml): from the output's size, not the window's, which
                // may not have its size yet when the compositor asks; wholly inside this output, which the plugin requires.
                const r = Geometry.minimizedSlotRect(root.items, {
                    index: index,
                    adding: adding,
                    iconSize: iconSize,
                    spacing: win.dockSpacing,
                    separatorWidth: separatorWidth,
                    edge: edge,
                    screenW: screen.width,
                    screenH: screen.height,
                    depth: depth,
                    margin: win.bottomMargin,
                    padding: win.dockPadding,
                    indicatorArea: indicatorArea
                });
                return r ? {x: mon.x + r.x, y: mon.y + r.y, w: r.w, h: r.h} : null;
            }

            // The icon of the app tile `key`, global layout coordinates; null when this Dock has no such tile or no monitor (the
            // app's window then fades in). Called by Compositor.announceLaunch for this screen.
            function appTileRect(key: string): var {
                const mon = Compositor.monitorByName(win.screen.name);
                const at = root.items.findIndex(it => (it.kind === "app" || it.kind === "files") && it.key === key);
                if (!mon || at < 0 || win.leftOut[at] === true)
                    return null;
                return globalTileRect(mon, Geometry.centreOf(win.restingCentres(), at));
            }

            // Where each window goes when it closes (ADR-0126, DockModel.homeWindows): the icon of its app here, or with a Dock on every
            // display, in the one of its own. Nothing while the Dock's size is being dragged.
            readonly property var homes: {
                const mon = Compositor.wantsHomes && hasDock && !resizing && screenName !== "" ? Compositor.monitorByName(screenName) : null;
                const list = [];
                if (!mon)
                    return list;
                const centres = win.restingCentres();
                for (const home of DockModel.homeWindows(root.items, win.leftOut)) {
                    const top = Compositor.hyprlandToplevel(home.window);
                    if (top && (!Settings.dockAllDisplays || Compositor.windowScreenName(top) === screenName))
                        list.push({address: top.address, rect: globalTileRect(mon, Geometry.centreOf(centres, home.index))});
                }
                return list;
            }
            onHomesChanged: Compositor.setHomes(screenName, homes)

            // The icon of the tile whose centre is `mainCenter` along the Dock, in global layout coordinates (the monitor `mon`).
            function globalTileRect(mon: var, mainCenter: real): var {
                const sw = screen.width;
                const sh = screen.height;
                const winW = vertical ? depth : sw;
                const winH = vertical ? sh : depth;
                const r = Geometry.tileRect(edge, winW, winH, mainCenter, iconSize, win.bottomMargin, win.dockPadding, indicatorArea);
                const o = Geometry.windowOrigin(edge, sw, sh, winW, winH);
                const c = Geometry.clampInto({x: o.x + r.x, y: o.y + r.y, w: r.w, h: r.h}, {x: 0, y: 0, w: sw, h: sh});
                return {x: mon.x + c.x, y: mon.y + c.y, w: c.w, h: c.h};
            }

            // modelData is already null when a removed screen destroys this window: keep the name.
            property string screenName: ""
            Component.onCompleted: {
                screenName = win.modelData.name;
                if (revealWanted)
                    reveal = true;
                Compositor.registerDock(screenName, win);
                // An output that does not have the Dock starts with it slid out of sight.
                if (!hasDock)
                    hideMachine = AutoHide.initial(true);
            }

            // At the first settled layout: the machine starts where it will rest (AutoHide.initial).
            function resetHide(): void {
                hideMachine = AutoHide.initial(autohide);
            }
            Component.onDestruction: {
                Compositor.setHomes(win.screenName, []);
                // A separator resize that ends with this window (its output went): the live size is shared by every Dock
                // window and would hide the stored size until the next resize.
                if (win.resizing)
                    root.liveSize = -1;
                // A tile dragged in this window held the rebuilds back (rebuildPending): its release will never come, so the rebuild
                // runs once this window is gone (audit A-22), else the Dock kept its old tiles until the next change.
                if (win.dragFrom >= 0 && root.rebuildPending)
                    Qt.callLater(root.rebuild);
                Compositor.unregisterDock(screenName, win);
                if (win.reveal && win.isDockScreen)
                    Journal.hidden("dock", screenName);
            }
            onRevealChanged: {
                if (reveal && isDockScreen)
                    Journal.shown("dock", screenName);
            }

            onPointerActiveChanged: {
                if (pointerActive)
                    Trash.refresh();
            }

            // Frame clock of the auto-hide machine: stops while nothing can change (hidden and idle, or shown and held).
            FrameAnimation {
                running: AutoHide.active(win.hideMachine, win.hideInhibitors, win.autohide)
                onTriggered: {
                    const next = AutoHide.step(win.hideMachine, win.hideInhibitors, win.autohide, win.hideTiming, Math.min(frameTime * 1000, 100));
                    // The pointer stayed on the edge strip of an output without the Dock for the dwell: the Dock comes here.
                    if (Geometry.movesDock(win.hasDock, win.hideMachine.state, next.state)) {
                        win.revealPending = true;
                        root.moveDockTo(win.screenName);
                    }
                    win.hideMachine = next;
                }
            }

            Timer {
                id: tipsWarmTimer
                interval: Tokens.dockTooltipWarm
                onTriggered: win.tipsWarm = false
            }

            // A focus scope (audit A-15): when the focused tile goes (its app quit, a recent left) the scope keeps the keyboard focus,
            // so Esc still ends keyboard mode and gives the exclusive keyboard back, whichever tile had it.
            FocusScope {
                id: area
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: root.keyboardMode = false
                // A key no tile takes still says that someone is at the keyboard.
                Keys.onPressed: root.keyboardUsed()
                // Nothing is drawn before the reveal; at it the Dock appears whole, in the entrance's one fade (session.revealMs,
                // ADR-0040 ID-20; Reduce Motion caps it), with the menu bar and the desktop icons.
                opacity: win.reveal ? 1 : 0
                Behavior on opacity {
                    NumberAnimation {
                        duration: Appearance.duration(Tokens.sessionRevealMs)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.curve
                    }
                }

                HoverHandler {
                    id: areaHover
                    // With a Dock on every display, the one the pointer is on is the one menus, stacks, the keyboard and the drag
                    // state belong to (the Dock output of the single-Dock model).
                    onHoveredChanged: {
                        if (hovered && Settings.dockAllDisplays)
                            root.moveDockTo(win.screenName);
                    }
                    // Using the pointer on the Dock leaves keyboard mode (focus returns to the app). Under the focus grab the compositor
                    // sends the Dock the pointer wherever it is, and once as the grab starts: only a pointer that moved, on the Dock's
                    // own area, counts (`hovered` alone ended the mode as it began).
                    property var restedAt: null
                    onPointChanged: {
                        if (hovered)
                            PointerTracker.report(win.screen.name, win.origin.x + point.position.x, win.origin.y + point.position.y);
                        const from = restedAt;
                        restedAt = hovered && root.keyboardMode ? point.position : null;
                        if (from !== null && restedAt !== null && from !== restedAt && hitItem.contains(Qt.point(restedAt.x - hitItem.x, restedAt.y - hitItem.y)))
                            root.keyboardMode = false;
                    }
                }

                // A file held at the edge brings a hidden Dock out, and keeps it out while it is over any part of it: the drag says where it is
                // only to drop areas. It takes nothing itself.
                // drop-ring-exempt: takes no drop
                DropArea {
                    id: edgeDrop
                    objectName: "dockEdgeDrop"
                    anchors.fill: parent
                    keys: ["text/uri-list"]
                    onEntered: drag => {
                        win.drags.enter(edgeDrop, drag);
                        drag.accept(Qt.IgnoreAction);
                    }
                    onPositionChanged: drag => drag.accept(Qt.IgnoreAction)
                    onExited: win.drags.leave(edgeDrop)
                    onDropped: drop => {
                        win.drags.leave(edgeDrop);
                        drop.accepted = false;
                    }
                }

                // Input area: the shelf (plus the labels' room while hovered), or the
                // bottom strip while the dock is hidden.
                Item {
                    id: hitItem
                    readonly property var r: Geometry.hitRect(win.edge, win.width, win.height, {
                        revealed: win.revealed,
                        dragging: win.dragFrom >= 0 || win.resizing,
                        pointerActive: win.pointerActive,
                        shelfMain0: PixelGrid.snapDown((win.mainTotal - win.hitLength) / 2, win.pixelRatio),
                        shelfLength: win.hitLength,
                        thickness: win.shelfHeight,
                        margin: win.bottomMargin,
                        room: win.tipRoom,
                        zone: Tokens.dockRevealZone
                    })
                    x: r.x
                    y: r.y
                    width: r.w
                    height: r.h
                }

                // Where the blur goes: the shelf, its length by whole steps while it moves (win.blurLength).
                Item {
                    id: blurItem
                    readonly property var r: Geometry.shelfRect(win.edge, win.width, win.height, win.blurLength, win.shelfHeight, win.bottomMargin, shelf.hidden * (win.shelfHeight + win.bottomMargin + shelf.shadowMargin))
                    visible: false
                    x: PixelGrid.snap(r.x, win.pixelRatio)
                    y: PixelGrid.snap(r.y, win.pixelRatio)
                    width: r.w
                    height: r.h
                }

                Material {
                    id: shelf
                    objectName: "dockShelf"
                    // Centred along the Dock, a margin off the screen edge, slid toward the edge while the Dock hides (any edge).
                    // Under Reduce Motion the Dock fades where it stands instead of sliding (ADR-0039 D2, step 25): in place while
                    // any of it shows, out of the window once hidden (its blur region and input with it).
                    readonly property real hidden: Appearance.reduceMotion ? (win.hideMachine.visible > 0 ? 0 : 1) : 1 - AutoHide.ease(win.hideMachine.visible)
                    readonly property var r: Geometry.shelfRect(win.edge, win.width, win.height, win.shelfWidth, win.shelfHeight, win.bottomMargin, shelf.hidden * (win.shelfHeight + win.bottomMargin + shadowMargin))
                    // On the device grid (PixelGrid): the shelf, and the tiles it lays out, start on a whole device pixel.
                    x: PixelGrid.snap(r.x, win.pixelRatio)
                    y: PixelGrid.snap(r.y, win.pixelRatio)
                    width: r.w
                    height: r.h
                    opacity: Appearance.reduceMotion ? AutoHide.ease(win.hideMachine.visible) : 1
                    radius: Tokens.radiusDock
                    // The Mist shelf (R-4.2.6): Highland Mist at the dock class, its grain, dew rim and matt edge. With the horizon line and
                    // in open air the shelf is not drawn at all: it only lays the tiles out (Material.surfaceVisible); the line below carries
                    // the horizon-line Dock, and in open air the icons and their own lines stand on the wallpaper alone.
                    mistClass: "dock"
                    surfaceVisible: win.form === "shelf"

                    // Folders dragged from Files, the desktop or anywhere that offers text/uri-list: dropped in the right section
                    // (after the divider) they are kept in the Dock as stacks, at the slot where the gap opened. Under the tiles:
                    // apps and the Trash take their own drops first.
                    DropArea {
                        id: folderDrop
                        anchors.fill: parent
                        keys: ["text/uri-list"]
                        readonly property var paths: containsDrag ? win.drags.paths : []
                        // "unknown" until the source says what it carries: taken then, and looked at once it is dropped.
                        readonly property string verdict: paths.length > 0 ? Stacks.folderVerdict(paths, Apps.hoverTypes) : containsDrag && win.drags.elsewhere ? "no" : "unknown"
                        // The slot under the drag, -1 for none. The gap opens there for folders alone, once they are known to be.
                        property int slot: -1
                        readonly property int gapAt: containsDrag && verdict === "yes" ? slot : -1
                        onGapAtChanged: win.folderDropIndex = gapAt
                        onPathsChanged: {
                            if (paths.length > 0)
                                Apps.hoverFolders(paths);
                        }
                        function slotAt(drag: var): int {
                            const main = win.vertical ? shelf.y + drag.y : shelf.x + drag.x;
                            return Stacks.folderSlot(main, win.baseCenters, win.separatorAt, win.folderCount);
                        }
                        function track(drag: var): void {
                            slot = slotAt(drag);
                            // Refused, the area keeps the drag with no action, as a tile does.
                            if (slot >= 0 && verdict !== "no")
                                drag.accepted = true;
                            else
                                drag.accept(Qt.IgnoreAction);
                        }
                        onEntered: drag => {
                            win.drags.enter(folderDrop, drag);
                            track(drag);
                        }
                        onPositionChanged: drag => track(drag)
                        onExited: {
                            win.drags.leave(folderDrop);
                            Apps.hoverLeave();
                        }
                        onDropped: drop => {
                            const at = slotAt(drop);
                            if (at < 0 || verdict === "no") {
                                win.drags.leave(folderDrop);
                                drop.accepted = false;
                                return;
                            }
                            drop.accept(Qt.LinkAction);
                            win.drags.drop(drop, (found, elsewhere) => {
                                if (found.length === 0) {
                                    win.dropFailed(elsewhere);
                                    return;
                                }
                                // The real types decide (a folder may carry an extension, a file may not): only folders are added.
                                Apps.dirsOf(found, resolved => {
                                    const dirs = found.filter(p => resolved[p] === "inode/directory");
                                    if (dirs.length > 0)
                                        Settings.setDockFolders(Stacks.insertFolders(Settings.dockFolders, dirs, at, Quickshell.env("HOME"), Tokens.dockStackMax));
                                });
                            });
                        }
                    }

                    // The horizon line (the default form, R-4.2.6): no shelf; the icons rest on a dock.lineThickness line along the whole
                    // Dock, in the ground colour at dock.lineOpacity. The indicators thicken it under open apps (in each tile, above it).
                    Rectangle {
                        id: horizonLine
                        objectName: "dockHorizon"
                        // Whole device pixels (PixelGrid, ADR-0073; UI audit of 2026-12-12, P9): 2 px at 1x, 3 at 1.25 (not 2.5), 4 at 2x.
                        readonly property var r: Indicators.horizonRect(win.edge, shelf.width, shelf.height, win.dockPadding, win.iconSize, win.lineMiddle, PixelGrid.stroke(Tokens.dockLineThickness, win.pixelRatio))
                        visible: Indicators.hasHorizonLine(win.form)
                        x: PixelGrid.snap(r.x, win.pixelRatio)
                        y: PixelGrid.snap(r.y, win.pixelRatio)
                        width: PixelGrid.snap(r.w, win.pixelRatio)
                        height: PixelGrid.snap(r.h, win.pixelRatio)
                        radius: Math.min(width, height) / 2
                        color: win.horizonInk
                    }

                    // Over the tiles: the icon of a tile removed from the Dock dissolves here (win.dissolve).
                    Item {
                        id: dissolveLayer
                        objectName: "dockDissolveLayer"
                        anchors.fill: parent
                        z: 1
                    }

                    // A row of tiles, or a column (first tile on top) on a side edge.
                    Grid {
                        id: tiles
                        x: win.dockPadding
                        y: win.dockPadding
                        spacing: win.dockSpacing
                        columns: win.vertical ? 1 : Math.max(1, tileRepeater.count)

                        Repeater {
                            id: tileRepeater
                            model: tileModel
                            onItemRemoved: Qt.callLater(() => win.checkKeyboardFocus())

                            delegate: Item {
                                id: tile

                                required property string tileId
                                required property int index
                                readonly property var modelData: root.itemByKey[tileId] !== undefined ? root.itemByKey[tileId] : ({kind: "", windows: []})

                                readonly property bool isFiles: modelData.kind === "files"
                                readonly property bool isApp: modelData.kind === "app" || isFiles
                                readonly property bool isTrash: modelData.kind === "trash"
                                readonly property bool isAppsTile: modelData.kind === "apps"
                                readonly property bool isSeparator: modelData.kind === "separator"
                                readonly property bool isMinimized: modelData.kind === "minimized"
                                readonly property bool isFolder: modelData.kind === "folder"
                                readonly property bool running: isApp && modelData.windows.length > 0
                                // An app's name in the shell's language (Apps.displayName), whatever DockModel copied.
                                readonly property string label: isTrash ? qsTr("Trash") : isAppsTile ? qsTr("Apps") : isApp && modelData.entry ? DisplayName.text(Apps.displayName(modelData.entry)) : (isApp || isMinimized || isFolder ? DisplayName.text(modelData.name) : "")
                                // What an app that is not open is for (its GenericName: "Sanaga · Web Browser"), "" when its name says it (A13-17).
                                readonly property string trade: isApp && !running && !!modelData.entry ? Indicators.trade(label, DisplayName.text(Apps.displayGenericName(modelData.entry))) : ""
                                // The icon's top-left in the tile (a function: only the drag's release and the test hooks read it).
                                function iconPos(): point {
                                    const o = Geometry.iconOrigin(win.edge, win.indicatorArea);
                                    return Qt.point(o.x, o.y);
                                }
                                readonly property bool dragging: win.dragFrom === index
                                readonly property Item pressBox: hit
                                // The button is held on an app tile: the icon darkens slightly (dock.pressDim).
                                readonly property bool pressedDown: isApp && leftTap.pressed && ownsPress && !dragging
                                property bool tipSuppressed: false
                                // The hovered state outlives the pointer by Tokens.dockHoverHold, so the label does not flicker
                                // when the pointer crosses the gap between two icons.
                                property bool hoverHeld: false
                                // With the Mist shelf a hovered icon rises by dock.shelfLift away from the screen edge (R-4.2.1); its line stays.
                                // None with the horizon line (the veil shows instead) and none under Reduce Motion.
                                property real hoverLift: Indicators.hoverLift(win.form, tile.hoverHeld && !tile.dragging && !tile.isSeparator, Appearance.reduceMotion, Tokens.dockShelfLift)
                                Behavior on hoverLift {
                                    enabled: !Appearance.reduceMotion
                                    NumberAnimation {
                                        duration: Appearance.duration(Tokens.motionFast)
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Tokens.motionCurveStandard
                                    }
                                }
                                // The Dock menu was opened by holding the button: the release is not a click.
                                property bool menuByHold: false
                                // root.clickCancels when the button went down, and whether Qt cancelled the press (the tap is refused then).
                                property int pressMark: 0
                                property bool pressCancelled: false
                                property real pressTime: 0
                                // This tile owns the press that is down (win.tileOwningPress): where two hit boxes share a point only the tile drawn on top acts.
                                property bool ownsPress: true
                                // root.dragInterruptions when the button went down (a drag of this press is refused when it changed).
                                property int dragMark: 0
                                // The line under an app (R-4.2.4, Indicators.js): its windows (minimized ones included), how many are minimized,
                                // and whether a launch from the Dock waits for its first window. With dock.currentDesktopOnly (R-4.2.5) only the
                                // windows of the desktop the focused display shows count (and the minimized ones, which come back there): an app
                                // with none there has no line; its tile stays, its menu lists every window by desktop.
                                readonly property var counted: !isApp ? ({windows: 0, minimized: 0}) : Indicators.counted(Settings.dockCurrentDesktopOnly
                                    ? modelData.windows.map(w => Compositor.windowInfo(w)) : modelData.windows.map(w => ({minimized: Compositor.isMinimized(w), here: true})), Settings.dockCurrentDesktopOnly)
                                readonly property int windowCount: counted.windows
                                readonly property int minimizedCount: counted.minimized
                                readonly property bool launchingNow: isApp && !running && typeof root.launching[modelData.key] === "number"
                                readonly property string lineState: isApp ? Indicators.state(windowCount, minimizedCount, launchingNow) : "none"
                                // An app asking for attention: the veil behind its icon pulses Tokens.dockAttentionPulses times, then stays as a
                                // still plate until the app is activated (R-4.2.8; the icon never moves). With Reduce Motion the plate shows at
                                // once. A finite pulse: a request left for hours does not keep redrawing the Dock (stability audit 2026-11-30, 4.4).
                                readonly property bool attentive: isApp && running && root.attentionKeys.indexOf(modelData.key) >= 0
                                // The pulses of this request are done (reset when the request is settled, so a new one pulses again).
                                property bool attentionPulsed: false
                                onAttentiveChanged: {
                                    if (!attentive)
                                        attentionPulsed = false;
                                }
                                readonly property bool attentionPulses: attentive && !Appearance.reduceMotion && !attentionPulsed
                                // The count the app set itself (LauncherEntry) wins over the notifications' while it is known; 0 hides it.
                                readonly property int badge: isApp ? DockModel.tileBadge(Notifications.history, modelData, root.launcherState) : 0
                                // Settings' badge counts Software Update's releases, not notifications (its accessible name says so).
                                readonly property bool updatesBadge: isApp && SoftwareUpdate.count > 0 && DockModel.isApp(modelData, root.settingsId)
                                // Progress the app set on its tile: 0..1, -1 for no bar.
                                readonly property real progress: isApp ? DockModel.tileProgress(root.launcherState, modelData) : isFolder && folderCopies.progress[modelData.path] !== undefined ? folderCopies.progress[modelData.path] : -1
                                // The progress in words beside the horizon line (Q-53: never the line alone): "42 % done".
                                readonly property string progressText: progress >= 0 ? qsTr("%1% done", "a Dock item's progress; %1 is a whole percentage").arg(Math.round(progress * 100)) : ""
                                // Neighbours of a dragged tile make room along the Dock (or close the gap while it is dragged out).
                                readonly property real shiftMain: {
                                    // A folder is dragged over the shelf: the tiles from the slot on make room for it.
                                    if (win.dragFrom < 0 && (win.folderDropIndex >= 0 || win.gapGrow > 0))
                                        return index >= win.separatorAt + 1 + win.folderDropLast ? win.gapGrow * win.pitch : 0;
                                    if (win.dragFrom < 0 || index === win.dragFrom)
                                        return 0;
                                    if (win.dragCollapsing)
                                        return index > win.dragFrom ? -win.pitch : 0;
                                    const from = win.dragFromApp;
                                    const at = win.appItems.indexOf(index);
                                    if (from < 0 || at === from || !isApp || isFiles)
                                        return 0;
                                    const slot = win.dragSlot;
                                    if (from < slot && at > from && at <= slot)
                                        return -win.pitch;
                                    if (slot < from && at >= slot && at < from)
                                        return win.pitch;
                                    return 0;
                                }

                                // Layout transition: offset (screen x, y) gliding to 0, and the fade-in of a new tile.
                                property real glide: 0
                                property real glideY: 0
                                // The make-room offset animates while a tile is dragged; it snaps at the release, together
                                // with the layout change.
                                property real shiftAnim: shiftMain
                                Behavior on shiftAnim {
                                    enabled: win.reveal && !tile.dragging && !win.dragSnap && !Appearance.reduceMotion
                                    NumberAnimation {
                                        duration: Appearance.duration(Tokens.motionFast)
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Appearance.curve
                                    }
                                }
                                // Under Reduce Motion nothing travels: the tile is in its place at once and fades in there (R-7.3).
                                function glideFrom(dx: real, dy: real): void {
                                    if (Appearance.reduceMotion) {
                                        if (dx !== 0 || dy !== 0)
                                            fadeIn();
                                        return;
                                    }
                                    glide = dx;
                                    glideY = dy;
                                    glideAnim.restart();
                                    glideYAnim.restart();
                                }
                                function fadeIn(): void {
                                    opacity = 0;
                                    fadeAnim.restart();
                                }

                                NumberAnimation {
                                    id: glideAnim
                                    target: tile
                                    property: "glide"
                                    to: 0
                                    duration: Appearance.duration(Tokens.motionNormal)
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Appearance.curve
                                }

                                NumberAnimation {
                                    id: glideYAnim
                                    target: tile
                                    property: "glideY"
                                    to: 0
                                    duration: Appearance.duration(Tokens.motionNormal)
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Appearance.curve
                                }

                                NumberAnimation {
                                    id: fadeAnim
                                    target: tile
                                    property: "opacity"
                                    to: 1
                                    duration: Appearance.duration(Tokens.motionNormal)
                                    // Arriving: the enter curve (ADR-0039 step 25).
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Appearance.curveEnter
                                }

                                width: win.vertical ? win.tileCross : (isSeparator ? win.separatorWidth : win.iconSize)
                                height: win.vertical ? (isSeparator ? win.separatorWidth : win.iconSize) : win.tileCross
                                z: dragging ? 100 : 0
                                // The shelf closes a gap around its centre: the dragged tile compensates to stay under the pointer. (A hovered
                                // icon's rise, hoverLift, moves the icon box only: the tile and its hit box stay, so the hover does not leave
                                // from under a pointer resting at the icon's edge.)
                                readonly property real collapseShift: -win.dragCollapse * win.pitch / 2
                                transform: Translate {
                                    x: tile.dragging ? win.dragDx + (win.vertical ? 0 : tile.collapseShift) : tile.glide + (win.vertical ? 0 : tile.shiftAnim)
                                    y: tile.dragging ? win.dragDy + (win.vertical ? tile.collapseShift : 0) : tile.glideY + (win.vertical ? tile.shiftAnim : 0)
                                }
                                // Left out: the row is too long even at the smallest size (win.leftOut).
                                visible: win.leftOut[index] !== true
                                activeFocusOnTab: !isSeparator && visible
                                onActiveFocusChanged: {
                                    if (activeFocus)
                                        root.keyboardUsed();
                                }
                                Accessible.role: isSeparator ? Accessible.Separator : Accessible.Button  // button-ok: a Dock tile
                                // Whole sentences (R-0.6, UI audit 2026-12-09 § 10.2): the name with its state, then each detail (the
                                // counter, the attention), joined by a translated "%1, %2" (Indicators.spoken); counts are %n plurals.
                                Accessible.name: {
                                    if (isAppsTile)
                                        return qsTr("Apps");
                                    if (isFolder)
                                        return Indicators.spoken(qsTr("%1, folder").arg(label), [tile.progressText], qsTr("%1, %2", "a Dock item's name and state, then one more thing it says"));
                                    if (isTrash)
                                        return Trash.empty ? qsTr("Trash, empty") : qsTr("Trash, contains items");
                                    if (isMinimized)
                                        return qsTr("%1, minimized").arg(label);
                                    const base = lineState === "minimized" ? qsTr("%1, minimized windows only").arg(label) : running ? qsTr("%1, running").arg(label) : lineState === "launching" ? qsTr("%1, opening").arg(label) : label;
                                    const counter = badge <= 0 ? "" : updatesBadge ? (badge === 1 ? qsTr("1 update") : qsTr("%n updates", "", badge)) : (badge === 1 ? qsTr("1 notification") : qsTr("%n notifications", "", badge));
                                    return Indicators.spoken(base, [counter, tile.progressText, attentive ? qsTr("needs attention") : ""], qsTr("%1, %2", "a Dock item's name and state, then one more thing it says"));
                                }
                                Accessible.description: trade
                                Accessible.focusable: !isSeparator
                                Accessible.ignored: isSeparator
                                Accessible.onPressAction: root.activateItem(modelData)
                                Keys.onReturnPressed: root.activateItem(modelData)
                                Keys.onEnterPressed: root.activateItem(modelData)
                                Keys.onSpacePressed: root.activateItem(modelData)
                                Keys.onEscapePressed: root.keyboardMode = false
                                Keys.onLeftPressed: (tile.nextItemInFocusChain(false) as Item).forceActiveFocus()
                                Keys.onRightPressed: (tile.nextItemInFocusChain(true) as Item).forceActiveFocus()
                                Keys.onUpPressed: (tile.nextItemInFocusChain(false) as Item).forceActiveFocus()
                                Keys.onDownPressed: (tile.nextItemInFocusChain(true) as Item).forceActiveFocus()
                                Keys.onMenuPressed: win.openMenu(index)
                                // Shift+F10 opens the same menu (keyboards without a Menu key; the desktop does the same).
                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) {
                                        win.openMenu(index);
                                        event.accepted = true;
                                    }
                                }

                                // What a pointer can press, hover, drag, drop on and open the menu from: the tile's whole box (the icon and its
                                // line; nothing is drawn beyond it, R-4.2.1). Along the Dock the box is the tile's own extent, so neighbours share
                                // no point at rest; the tile drawn on top (win.tileOwningPress) owns one they share (a tile being dragged).
                                Item {
                                    id: hit
                                    visible: !tile.isSeparator
                                    width: tile.width
                                    height: tile.height

                                    // Files dropped on the tile: the Trash moves them to the trash, an app opens them (one drop area, for the kinds that take one).
                                    Loader {
                                        id: dropLoader
                                        anchors.fill: parent
                                        active: tile.isTrash || tile.isFolder || tile.isMinimized || (tile.isApp && (!!tile.modelData.entry || tile.modelData.windows.length > 0))
                                        sourceComponent: tile.isTrash ? trashDropComponent : tile.isFolder ? folderDropComponent : appDropComponent
                                    }
                                }
                                // The drop area of the tile (null for the kinds that take none); its `highlight` lights the icon.
                                readonly property var drop: dropLoader.item

                                // The separator: a hairline, and the handle that resizes the Dock.
                                Loader {
                                    anchors.fill: parent
                                    active: tile.isSeparator
                                    sourceComponent: separatorComponent
                                }

                                Component {
                                    id: separatorComponent

                                    Item {
                                        // Separator hairline.
                                        Rectangle {
                                            // Across a bottom Dock the hairline is vertical, along a side Dock horizontal; centred on the icons.
                                            width: win.vertical ? win.dockMetrics.separatorHeight : Tokens.dockSeparatorWidth
                                            height: win.vertical ? Tokens.dockSeparatorWidth : win.dockMetrics.separatorHeight
                                            x: win.vertical ? (win.edge === "left" ? win.indicatorArea : 0) + (win.iconSize - width) / 2 : (parent.width - width) / 2
                                            y: win.vertical ? (parent.height - height) / 2 : (win.iconSize - height) / 2
                                            // In the lines' ground, judged over the shelf (win.separatorGround), not the system appearance's black or white.
                                            color: Appearance.withAlpha(win.separatorGround, Tokens.dockSeparatorOpacity)
                                        }

                                        // Resize (requirement 25): the separator is a handle. The pointer shows the resize cursor over it (across the Dock, along
                                        // the direction it moves) and dragging away from the screen edge makes the Dock larger, live; the setting is
                                        // written on release. The shelf grows by the change of the tile, so its middle (the separator) follows the
                                        // pointer when the size changes by twice the pointer's distance.
                                        HoverHandler {
                                            cursorShape: win.vertical ? Qt.SizeHorCursor : Qt.SizeVerCursor
                                        }

                                        DragHandler {
                                            id: resizeDrag
                                            target: null
                                            cursorShape: win.vertical ? Qt.SizeHorCursor : Qt.SizeVerCursor
                                            property real startSize: 0
                                            onActiveChanged: {
                                                if (VisualFixtures.active)
                                                    console.info("dock-resize: active", active, win.iconSize, Date.now());
                                                if (active) {
                                                    startSize = win.iconSize;
                                                    win.resizing = true;
                                                    root.liveScreen = win.screenName;
                                                    root.liveSize = win.iconSize;
                                                } else if (win.resizing) {
                                                    win.resizing = false;
                                                    if (root.liveSize >= 0)
                                                        Settings.setDockOn(win.screenName, {size: root.liveSize});
                                                    root.liveSize = -1;
                                                }
                                            }
                                            onTranslationChanged: {
                                                if (active)
                                                    root.liveSize = Geometry.resizeSize(startSize, win.edge, translation.x, translation.y, Tokens.dockSizeMin, Tokens.dockSizeMax);
                                            }
                                        }

                                        // A secondary click on the separator opens the Dock's own menu (item 30), on the press like a tile's.
                                        TapHandler {
                                            acceptedButtons: Qt.RightButton
                                            onPressedChanged: if (pressed)
                                                Popups.withPointer(true, () => win.openMenu(tile.index))
                                        }
                                    }
                                }

                                // The veil (the horizon line form, R-4.2.1): Highland Mist rising behind the hovered icon, the icon inset
                                // dock.veilInset / 2 in it, dock.veilRadius round, at dock.veilOpacity; it fades in and out on motion.fast
                                // (Reduce Motion: at most motion.reducedMax). Created only while it shows; the Dock blurs under it (win.veilItem).
                                readonly property bool veilWanted: Indicators.hasVeil(win.form) && hoverHeld && !dragging && !isSeparator && !Popups.active && win.dragFrom < 0
                                onVeilWantedChanged: {
                                    if (veilWanted && veilLoader.item)
                                        win.veilItem = veilLoader.item;
                                }
                                property real veilAmount: veilWanted ? 1 : 0
                                // At once under the pointer, a fade out when it goes (owner decision Q-46).
                                Behavior on veilAmount {
                                    id: veilFade
                                    NumberAnimation {
                                        duration: veilFade.targetValue > 0 ? 0 : Appearance.duration(Tokens.motionFast)
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Appearance.curve
                                    }
                                }

                                Loader {
                                    id: veilLoader
                                    readonly property var r: Indicators.veilRect(iconBox.x, iconBox.y, win.iconSize, Tokens.dockVeilInset)
                                    active: tile.veilAmount > 0
                                    z: -1
                                    // On the device grid (PixelGrid; P9): the veil's edge and its blur region on whole device pixels.
                                    x: PixelGrid.snap(r.x, win.pixelRatio)
                                    y: PixelGrid.snap(r.y, win.pixelRatio)
                                    width: PixelGrid.snap(r.x + r.w, win.pixelRatio) - x
                                    height: PixelGrid.snap(r.y + r.h, win.pixelRatio) - y
                                    // The veil the Dock blurs under is the hovered tile's: set when it loads while hovered, and again when the
                                    // pointer comes back to a tile whose veil was still fading (no reload then).
                                    onLoaded: {
                                        if (tile.veilWanted)
                                            win.veilItem = item;
                                    }
                                    sourceComponent: Material {
                                        objectName: "dockVeil"
                                        mistClass: "dock"
                                        radius: Tokens.dockVeilRadius
                                        shadowEnabled: false
                                        opacity: tile.veilAmount * Tokens.dockVeilOpacity
                                    }
                                }

                                // The icon, drawn at iconSize where the layout puts it. What it shows depends on the kind of tile (one Loader per
                                // tile, so a tile carries only its own kind's items and bindings).
                                Item {
                                    id: iconBox
                                    objectName: "dockIconBox"
                                    readonly property var at: Geometry.iconOrigin(win.edge, win.indicatorArea)
                                    visible: !tile.isSeparator
                                    x: at.x
                                    y: at.y
                                    width: win.iconSize
                                    height: win.iconSize
                                    // The Mist shelf's hover rise (R-4.2.1): the icon and what it carries, never the tile's hit box.
                                    transform: Translate {
                                        x: win.outDir.x * tile.hoverLift
                                        y: win.outDir.y * tile.hoverLift
                                    }

                                    Loader {
                                        anchors.fill: parent
                                        sourceComponent: tile.isApp ? appComponent : tile.isMinimized ? minimizedComponent : tile.isFolder ? folderComponent : tile.isTrash ? trashComponent : tile.isAppsTile ? appsComponent : null
                                    }

                                    // A drag of files over the tile: the one drop target (DropRing, design-system 12.19) outside the icon, the
                                    // horizon line's colour where the drop lands, the refusal mark where the app cannot open what is dragged.
                                    DropRing {
                                        shapeRadius: win.dockMetrics.iconRadius
                                        active: !!tile.drop && tile.drop.highlight
                                        refused: !!tile.drop && tile.drop.refused
                                    }

                                    // Keyboard focus ring: outside the icon, keyboard mode only.
                                    FocusRing {
                                        visible: tile.activeFocus && root.keyboardMode && !tile.isSeparator
                                        shapeRadius: win.dockMetrics.iconRadius
                                    }
                                }

                                Component {
                                    id: appComponent

                                    Item {
                                        // Attention (R-4.2.8): the veil's shape behind the icon in the accent, pulsing Tokens.dockAttentionPulses
                                        // times (one every Tokens.dockAttentionPeriod), then still until the app is activated; still at once with
                                        // Reduce Motion. The icon does not move.
                                        Rectangle {
                                            id: attentionPlate
                                            objectName: "dockAttention"
                                            readonly property var r: Indicators.veilRect(0, 0, win.iconSize, Tokens.dockVeilInset)
                                            visible: tile.attentive
                                            x: PixelGrid.snap(r.x, win.pixelRatio)
                                            y: PixelGrid.snap(r.y, win.pixelRatio)
                                            width: PixelGrid.snap(r.x + r.w, win.pixelRatio) - x
                                            height: PixelGrid.snap(r.y + r.h, win.pixelRatio) - y
                                            radius: Tokens.dockVeilRadius
                                            color: Appearance.withAlpha(Appearance.colors.accent, Tokens.dockAttentionHighlightOpacity)
                                            opacity: tile.attentionPulses ? 0 : 1
                                            // Fixtures only: the veil's pulse against the request (tests/visual/dock-attention.sh).
                                            onOpacityChanged: if (VisualFixtures.active && root.attentionAt > 0 && tile.attentive)
                                                console.info("dock-attention: veil", Date.now() - root.attentionAt, Math.round(opacity * 100) / 100)

                                            SequentialAnimation {
                                                running: tile.attentionPulses
                                                loops: Tokens.dockAttentionPulses
                                                onFinished: tile.attentionPulsed = true

                                                NumberAnimation {
                                                    target: attentionPlate
                                                    property: "opacity"
                                                    from: 0
                                                    to: 1
                                                    duration: Tokens.dockAttentionPeriod / 2
                                                    easing.type: Easing.BezierSpline
                                                    easing.bezierCurve: Tokens.motionCurveStandard
                                                }
                                                NumberAnimation {
                                                    target: attentionPlate
                                                    property: "opacity"
                                                    from: 1
                                                    to: 0
                                                    duration: Tokens.dockAttentionPeriod / 2
                                                    easing.type: Easing.BezierSpline
                                                    easing.bezierCurve: Tokens.motionCurveStandard
                                                }
                                            }
                                        }

                                        // Application icon, growing upward from the shelf.
                                        TintedIcon {
                                            id: appIcon
                                            darkAppearance: win.iconDark
                                            surfaceLuma: win.heldSurface
                                            size: win.iconSize
                                            anchors.fill: parent
                                            source: tile.isApp ? ThemeIcons.appIcon(tile.modelData.icon, "application-x-executable") : ""
                                            fallback: tile.isApp ? "app" : ""
                                            fallbackLabel: tile.label
                                            asynchronous: true

                                            // Held button: darker by Tokens.dockPressDim (an offscreen layer only while pressed).
                                            layer.enabled: tile.pressedDown
                                            layer.effect: MultiEffect {
                                                brightness: -Tokens.dockPressDim
                                            }
                                        }

                                        ProgressLine {
                                            anchors.left: appIcon.left
                                            anchors.right: appIcon.right
                                            anchors.bottom: appIcon.bottom
                                            value: tile.progress
                                        }

                                        // Notification badge (counts from the notification history). Not a child of the icon: the press-dim layer
                                        // would clip the part that overhangs the icon. It rises with the icon on the Mist shelf (the tile moves).
                                        // On a tile too small for its number (A4-34) it is a plain spot: the number is in the tile's name.
                                        Rectangle {
                                            readonly property bool compact: Geometry.badgeCompact(win.iconSize, win.dockMetrics.badgeSize)
                                            visible: tile.badge > 0
                                            height: compact ? Math.round(win.iconSize / 2) : win.dockMetrics.badgeSize
                                            width: compact ? height : Math.max(height, badgeLabel.implicitWidth + Tokens.spacingSm)
                                            radius: height / 2
                                            color: Appearance.colors.destructive
                                            anchors.right: appIcon.right
                                            anchors.top: appIcon.top
                                            anchors.rightMargin: compact ? -height / 4 : -Tokens.dockBadgeOverhang
                                            anchors.topMargin: anchors.rightMargin

                                            Text {
                                                id: badgeLabel
                                                visible: !parent.compact
                                                textFormat: Text.PlainText
                                                anchors.centerIn: parent
                                                text: DockModel.badgeText(tile.badge)
                                                // Tabular figures: a changing number keeps its width and does not move what stands beside it (UI audit of 2026-12-12, T4).
                                                font.features: {"tnum": 1}
                                                color: Appearance.colors.destructiveText
                                                font.family: Appearance.fontFamily
                                                font.pixelSize: Tokens.typographyCaptionSize * win.dockMetrics.badgeScale
                                                font.weight: Tokens.typographyTitleWeight
                                            }
                                        }

                                        // Activity's live graph over its tile (ADR-0038 AM62).
                                        TileGraphView {
                                            graph: tile.isApp && tile.running && String(tile.modelData.key).toLowerCase() === "org.grassfield.activity" ? TileGraph.parse(ActivityLink.tileText, ActivityLink.tilePids) : null
                                            anchors.fill: parent
                                            radius: win.dockMetrics.iconRadius
                                        }
                                    }
                                }

                                // Minimized window: a thumbnail with the app icon badge in the `full` material profile, the app icon alone otherwise. A
                                // minimized window does not change: ONE frame is captured (audit A-08, as Overview's strip), and only by the Dock that is shown
                                // (the Dock's output, revealed), again each time it comes into view; a live capture per frame of every parked window, in every
                                // output's Dock, was the cost.
                                Component {
                                    id: minimizedComponent

                                    Item {
                                        id: minimizedTile
                                        readonly property bool live: Settings.materialProfile === "full"
                                        readonly property string iconSource: ThemeIcons.appIcon(tile.modelData.icon, "application-x-executable")

                                        Rectangle {
                                            visible: minimizedTile.live
                                            anchors.fill: parent
                                            radius: win.dockMetrics.iconRadius
                                            color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
                                            clip: true

                                            ScreencopyView {
                                                id: thumb
                                                // Fit inside the tile keeping the aspect ratio.
                                                readonly property real ratio: implicitWidth > 0 && implicitHeight > 0 ? implicitWidth / implicitHeight : 1
                                                width: ratio >= 1 ? parent.width : parent.height * ratio
                                                height: ratio >= 1 ? parent.width / ratio : parent.height
                                                anchors.centerIn: parent
                                                // The size it is drawn at: the tile.
                                                constraintSize: Qt.size(Math.ceil(parent.width), Math.ceil(parent.height))
                                                captureSource: minimizedTile.live && win.hasDock && win.reveal ? tile.modelData.toplevel : null
                                                live: false
                                                paintCursor: false
                                                // A frame can be asked for once the capture knows the buffer size; and while the Dock is in view.
                                                readonly property bool ready: captureSource !== null && sourceSize.width > 0 && sourceSize.height > 0
                                                readonly property bool inView: win.hideMachine.visible > 0
                                                onReadyChanged: if (ready && inView)
                                                    captureFrame()
                                                onInViewChanged: if (ready && inView)
                                                    captureFrame()
                                            }
                                        }

                                        TintedIcon {
                                            id: minimizedIcon
                                            darkAppearance: win.iconDark
                                            surfaceLuma: win.heldSurface
                                            // The drawn nominal size (the badge is a fraction of the tile when the thumbnail shows), so that
                                            // the minimum size of the icon modes applies to what is on screen.
                                            size: minimizedTile.live ? Math.round(win.iconSize * Tokens.dockMinimizedBadgeScale) : win.iconSize
                                            width: minimizedTile.live ? Math.round(parent.width * Tokens.dockMinimizedBadgeScale) : parent.width
                                            height: width
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            source: minimizedTile.iconSource
                                            fallback: "app"
                                            fallbackLabel: tile.label
                                            asynchronous: true
                                        }
                                    }
                                }

                                Component {
                                    id: folderComponent

                                    Item {
                                        // A folder kept in the Dock (right of the divider): the folder icon of the icon theme in the colour
                                        // chosen for folders, as on the desktop and in Files (A2b-02). It opens as a Mist panel (R-4.2.3: no
                                        // pile on the tile, no fan).
                                        FolderIcon {
                                            id: folderThemed
                                            darkAppearance: win.iconDark
                                            surfaceLuma: win.heldSurface
                                            size: win.iconSize
                                            anchors.fill: parent
                                            source: Quickshell.iconPath(Stacks.folderIconName(tile.modelData.path, Quickshell.env("HOME")), "folder")
                                            asynchronous: true
                                        }

                                        // A copy into it is under way (FolderCopies).
                                        ProgressLine {
                                            anchors.left: folderThemed.left
                                            anchors.right: folderThemed.right
                                            anchors.bottom: folderThemed.bottom
                                            value: tile.progress
                                        }
                                    }
                                }

                                Component {
                                    id: trashComponent

                                    Item {
                                        // Trash: the icon theme's user-trash / user-trash-full (never hand-drawn), in the user's icon
                                        // mode; a symbolic glyph on a rounded tile when the theme has neither.
                                        TintedIcon {
                                            id: trashThemed
                                            darkAppearance: win.iconDark
                                            surfaceLuma: win.heldSurface
                                            readonly property string themed: Quickshell.iconPath(Trash.empty ? "user-trash" : "user-trash-full", true)
                                            visible: themed !== ""
                                            size: win.iconSize
                                            anchors.fill: parent
                                            source: themed
                                            asynchronous: true
                                        }

                                        Rectangle {
                                            id: trashIcon
                                            visible: trashThemed.themed === ""
                                            anchors.fill: parent
                                            radius: win.dockMetrics.iconRadius
                                            color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)

                                            Icon {
                                                followsText: false
                                                anchors.centerIn: parent
                                                size: Math.round(win.iconSize * Tokens.dockTrashIconScale)
                                                name: Trash.empty ? "trash" : "trash-full"
                                            }
                                        }
                                    }
                                }

                                Component {
                                    id: appsComponent

                                    Item {
                                        // Apps: org.grassfield.Apps, Grassfield's own drawing (ADR-0040 IQ-B5 C; grassfield-desktop installs it
                                        // in hicolor, which every icon theme falls back to), in the user's icon mode; a rounded tile with our
                                        // own grid glyph when no theme has it (a dev session without the package).
                                        TintedIcon {
                                            id: appsThemed
                                            darkAppearance: win.iconDark
                                            surfaceLuma: win.heldSurface
                                            readonly property string themed: Quickshell.iconPath("org.grassfield.Apps", true)
                                            visible: themed !== ""
                                            size: win.iconSize
                                            anchors.fill: parent
                                            source: themed
                                            asynchronous: true
                                        }

                                        Rectangle {
                                            id: appsTileIcon
                                            visible: appsThemed.themed === ""
                                            anchors.fill: parent
                                            radius: win.dockMetrics.iconRadius
                                            color: Appearance.colors.selection

                                            Icon {
                                                followsText: false
                                                anchors.centerIn: parent
                                                size: Math.round(win.iconSize * Tokens.dockTrashIconScale)
                                                name: "apps"
                                                color: Appearance.colors.selectionText
                                            }
                                        }
                                    }
                                }

                                // The line indicator (R-4.2.4, Indicators.js): under an app, the line thickens to dock.indicatorThickness over
                                // a share of the icon's width that says how many windows it has (one, two, three or more); pale while it only
                                // has minimized windows; pale and pulsing while it launches. In the ground colour that stands out from what is
                                // under the icons (win.lineInk). It stays on the line while a hovered icon rises (the shelf form).
                                Rectangle {
                                    id: lineIndicator
                                    objectName: "dockLine"
                                    readonly property real share: Indicators.share(tile.lineState, tile.windowCount, {
                                        one: Tokens.dockIndicatorOne,
                                        two: Tokens.dockIndicatorTwo,
                                        many: Tokens.dockIndicatorMany
                                    })
                                    // Whole device pixels (PixelGrid, ADR-0073; P9), as the horizon line.
                                    readonly property var r: Indicators.lineRect(win.edge, win.iconSize, win.lineMiddle, win.iconSize * share, PixelGrid.stroke(Tokens.dockIndicatorThickness, win.pixelRatio))
                                    readonly property real restOpacity: Indicators.opacity(tile.lineState, {
                                        minimized: Tokens.dockMinimizedOpacity,
                                        launching: Tokens.dockLaunchingOpacity
                                    })
                                    readonly property bool pulsing: Indicators.pulses(tile.lineState, Appearance.reduceMotion, Settings.dockAnimateOpening)
                                    visible: tile.isApp && share > 0 && Settings.dockShowIndicators
                                    x: PixelGrid.snap(r.x, win.pixelRatio)
                                    y: PixelGrid.snap(r.y, win.pixelRatio)
                                    width: PixelGrid.snap(r.w, win.pixelRatio)
                                    height: PixelGrid.snap(r.h, win.pixelRatio)
                                    radius: Math.min(width, height) / 2
                                    color: win.lineInk
                                    opacity: restOpacity
                                    // The line settles (docs/design-system.md section 8, "Launch line settles"; UI audit of 2026-12-12, M7):
                                    // when the pulse ends it rises to its rest in motion.normal instead of jumping to full ink, and a change of
                                    // window count moves its length in motion.normal; under Reduce Motion the length changes at once and the
                                    // ink fades within motion.reducedMax. The pulse itself writes past these behaviours.
                                    Behavior on opacity {
                                        enabled: !lineIndicator.pulsing
                                        NumberAnimation {
                                            duration: Appearance.duration(Tokens.motionNormal)
                                            easing.type: Easing.BezierSpline
                                            easing.bezierCurve: Tokens.motionCurveStandard
                                        }
                                    }
                                    Behavior on x {
                                        enabled: !Appearance.reduceMotion
                                        NumberAnimation {
                                            duration: Tokens.motionNormal
                                            easing.type: Easing.BezierSpline
                                            easing.bezierCurve: Tokens.motionCurveStandard
                                        }
                                    }
                                    Behavior on width {
                                        enabled: !Appearance.reduceMotion
                                        NumberAnimation {
                                            duration: Tokens.motionNormal
                                            easing.type: Easing.BezierSpline
                                            easing.bezierCurve: Tokens.motionCurveStandard
                                        }
                                    }
                                    // Fixtures only: the launching line against the click (tests/visual/dock-launch.sh).
                                    onOpacityChanged: if (VisualFixtures.active && root.launchClickedAt > 0 && tile.lineState === "launching")
                                        console.info("dock-launch: line", Date.now() - root.launchClickedAt, Math.round(opacity * 100) / 100)

                                    SequentialAnimation on opacity {
                                        running: lineIndicator.pulsing && lineIndicator.visible
                                        loops: Animation.Infinite
                                        onStopped: lineIndicator.opacity = Qt.binding(() => lineIndicator.restOpacity)

                                        NumberAnimation {
                                            from: Tokens.dockLaunchingOpacity
                                            to: Tokens.dockLaunchingPulseLow
                                            duration: Tokens.dockLaunchingPulseMs / 2
                                            easing.type: Easing.BezierSpline
                                            easing.bezierCurve: Tokens.motionCurveStandard
                                        }
                                        NumberAnimation {
                                            from: Tokens.dockLaunchingPulseLow
                                            to: Tokens.dockLaunchingOpacity
                                            duration: Tokens.dockLaunchingPulseMs / 2
                                            easing.type: Easing.BezierSpline
                                            easing.bezierCurve: Tokens.motionCurveStandard
                                        }
                                    }
                                }

                                Tooltip {
                                    id: tooltip
                                    z: 10
                                    tail: true
                                    tailSide: Geometry.tooltipTailSide(win.edge)
                                    // The name and, for an app, how many windows it has (R-4.2.1), as one sentence (R-0.6). Never wider than
                                    // dock.tooltipMaxWidth: a longer label ends in an ellipsis, its accessible name keeps it whole (R-8.5).
                                    // A progress the app shows on its tile follows, in words (Q-53).
                                    readonly property string appLabel: tile.trade !== "" ? qsTr("%1 · %2", "an app's name, then what kind of app it is").arg(tile.label).arg(tile.trade) : tile.isApp ? Indicators.label(tile.label, tile.windowCount, qsTr("%1 · %2", "an app's name, then how many windows it has"), tile.windowCount === 1 ? qsTr("1 window") : qsTr("%n windows", "", tile.windowCount)) : tile.label
                                    text: tile.dragging ? qsTr("Remove") : tile.progressText !== "" ? qsTr("%1 · %2", "a Dock item's label, then its progress").arg(tooltip.appLabel).arg(tile.progressText) : tooltip.appLabel
                                    maxWidth: Tokens.dockTooltipMaxWidth
                                    delay: (tile.dragging || (tile.activeFocus && root.keyboardMode) || win.tipsWarm) ? 0 : Tokens.dockTooltipDelay
                                    // One turn of the event loop later: `delay` reads tipsWarm and visibleNow reads delay, so setting it from this
                                    // handler is a binding loop (Qt warned each time a label showed).
                                    onVisibleNowChanged: Qt.callLater(() => {
                                        if (tooltip.visibleNow) {
                                            win.tipsWarm = true;
                                            tipsWarmTimer.stop();
                                        } else {
                                            tipsWarmTimer.restart();
                                        }
                                    })
                                    shown: tile.dragging ? (win.dragOut && win.dragRemovable) : (tile.label !== "" && (tile.hoverHeld || (tile.activeFocus && root.keyboardMode)) && !tile.tipSuppressed && !Popups.active && win.dragFrom < 0)
                                    readonly property var at: Geometry.tooltipOrigin(win.edge, tile.width, tile.height, win.iconSize, win.indicatorArea, Tokens.dockTooltipGap, width, height, win.dockPadding)
                                    x: at.x
                                    y: at.y
                                }

                                HoverHandler {
                                    id: tileHover
                                    parent: hit
                                    onHoveredChanged: {
                                        if (VisualFixtures.active && leftTap.pressed)
                                            console.info("dock-launch: hover-while-pressed", hovered, Date.now());
                                        if (hovered) {
                                            hoverHoldTimer.stop();
                                            tile.hoverHeld = true;
                                        } else {
                                            hoverHoldTimer.restart();
                                            tile.tipSuppressed = false;
                                        }
                                    }
                                    enabled: !tile.isSeparator
                                    cursorShape: Qt.ArrowCursor
                                }

                                Timer {
                                    id: hoverHoldTimer
                                    interval: Tokens.dockHoverHold
                                    onTriggered: tile.hoverHeld = false
                                }

                                Component {
                                    id: trashDropComponent

                                    // Files dropped on the Trash tile (from the desktop icons or any
                                    // application offering text/uri-list) are moved to the trash.
                                    DropArea {
                                        id: trashDrop
                                        keys: ["text/uri-list"]
                                        // The Trash takes every file dragged over it, and nothing that is none (a web address).
                                        readonly property bool refused: containsDrag && win.drags.elsewhere
                                        readonly property bool highlight: containsDrag && !refused
                                        function answer(drag: var): void {
                                            drag.accept(win.drags.elsewhere ? Qt.IgnoreAction : Qt.MoveAction);
                                        }
                                        onEntered: drag => {
                                            win.drags.enter(trashDrop, drag);
                                            answer(drag);
                                        }
                                        onPositionChanged: drag => answer(drag)
                                        onExited: win.drags.leave(trashDrop)
                                        Component.onDestruction: win.drags.leave(trashDrop)
                                        onDropped: drop => {
                                            if (refused) {
                                                win.drags.leave(trashDrop);
                                                drop.accepted = false;
                                                return;
                                            }
                                            drop.accept(Qt.MoveAction);
                                            // The desktop's own files: the desktop moves them, so that its Undo takes them back; their
                                            // paths from memory, not from the drag's data (IconsView.cargoOf).
                                            if (drop.formats.indexOf("application/x-grassfield-desktop-icons") >= 0 && DesktopState.cargo !== null) {
                                                win.drags.leave(trashDrop);
                                                DesktopState.trashRequested(DesktopState.cargo.paths);
                                                return;
                                            }
                                            // KIO's trash in a session (ADR-0022, as the desktop's Move to Trash: KIO keeps its
                                            // record and tells the open Trash windows); gio trash on the isolated homes in dev.
                                            win.drags.drop(drop, (paths, elsewhere) => {
                                                if (paths.length > 0)
                                                    Apps.runHelper((Apps.devSession ? ["gio", "trash", "--"] : ["grassfield-files", "--trash", "--"]).concat(paths));
                                                else
                                                    win.dropFailed(elsewhere);
                                            });
                                        }
                                    }
                                }

                                Component {
                                    id: folderDropComponent

                                    // Files dropped on a folder tile are copied into the folder (docs/specs/dock.md requirement 27; UI
                                    // audit 2026-12-09 10.6), never over another one (FolderCopies):
                                    // the drop ring while it takes them, the refusal mark when none can go there (the folder itself, or
                                    // in a development session a folder outside the isolated home: Stacks.dropFolder). A drag that rests
                                    // on the tile for drop.springDelay opens its stack, as a folder opens under a resting drag in Files.
                                    DropArea {
                                        id: tileFolderDrop
                                        keys: ["text/uri-list"]
                                        readonly property var paths: containsDrag ? win.drags.paths : []
                                        readonly property string target: Stacks.dropFolder(tile.modelData.path, Settings.dockFolders, Quickshell.env("HOME"), Stacks.dropHome(Apps.devSession, Apps.appsHome, Quickshell.env("HOME")))
                                        // Unknown until the source hands its list over: taken (a source may give it only at the drop).
                                        readonly property bool takes: target !== "" && !(containsDrag && win.drags.elsewhere) && (paths.length === 0 || Stacks.copySources(target, paths).length > 0)
                                        readonly property bool highlight: containsDrag && takes
                                        readonly property bool refused: containsDrag && !takes
                                        function answer(drag: var): void {
                                            drag.accept(takes ? Qt.CopyAction : Qt.IgnoreAction);
                                            spring.move(drag.x, drag.y);
                                        }
                                        onEntered: drag => {
                                            win.drags.enter(tileFolderDrop, drag);
                                            answer(drag);
                                        }
                                        onPositionChanged: drag => answer(drag)
                                        onExited: {
                                            win.drags.leave(tileFolderDrop);
                                            spring.leave();
                                        }
                                        Component.onDestruction: win.drags.leave(tileFolderDrop)
                                        onDropped: drop => {
                                            spring.leave();
                                            if (!takes) {
                                                win.drags.leave(tileFolderDrop);
                                                drop.accepted = false;
                                                return;
                                            }
                                            drop.accept(Qt.CopyAction);
                                            // The tile may have gone when the portal answers.
                                            const into = target;
                                            win.drags.drop(drop, (dropped, elsewhere) => {
                                                if (dropped.length === 0)
                                                    win.dropFailed(elsewhere);
                                                else if (folderCopies.copy(into, dropped) === 0)
                                                    Failures.report("dockCopy", "", "nothing of the drop can go into that folder");
                                            });
                                        }

                                        // The resting drag opens the stack, once.
                                        RestSpring {
                                            id: spring
                                            onTriggered: {
                                                // Nothing in a folder takes a web address: its stack stays closed.
                                                if (tileFolderDrop.containsDrag && !win.drags.elsewhere && !(Popups.kind === "dockstack" && Popups.data && Popups.data.path === tile.modelData.path))
                                                    win.openStack(tile.index);
                                            }
                                        }
                                    }
                                }

                                Component {
                                    id: appDropComponent

                                    // Files dropped on an app tile are opened with that app. A drag that rests on a running app's tile
                                    // for drop.springDelay brings its windows forward, so the file can be dropped into one of them (owner
                                    // report 2026-12-12: a file could not go from one app to another through the Dock). A minimized window's
                                    // tile opens nothing itself: the drag that rests on it brings that window back.
                                    DropArea {
                                        id: appDrop
                                        keys: ["text/uri-list"]
                                        // The tile highlights and accepts only a document its app can open (file field code
                                        // in Exec and a matching MimeType). The real type of every path (a folder may carry an extension)
                                        // is looked up while hovering (Apps.hoverEnter, cached for the drag): until it is known the tile
                                        // accepts without highlighting, once known a refused file is refused at the DnD level too: the area keeps
                                        // the drag (so the refusal mark shows) with no action, and the source gets a cancel. A source that hands
                                        // its URI list over only at the drop leaves the verdict unknown.
                                        readonly property var entry: tile.isMinimized ? null : tile.modelData.entry ?? null
                                        // The windows a resting drag brings forward. Not `windows`: in this file that name is the Dock's own windows (an id wins).
                                        readonly property var tileWindows: tile.isMinimized ? [tile.modelData.toplevel] : tile.modelData.windows ?? []
                                        readonly property var paths: containsDrag ? win.drags.paths : []
                                        readonly property string verdict: entry === null || (containsDrag && win.drags.elsewhere) ? "no" : paths.length > 0 ? Apps.hoverVerdict(entry, paths) : win.drags.waiting ? "pending" : "unknown"
                                        // It rested here: the windows came forward.
                                        property bool sprung: false
                                        // An app shows the ring only for files it can open, once that is known, and the refusal mark for files it cannot. Not
                                        // at once where a rest brings windows forward: the mark would send away a file that has its place in one of them.
                                        readonly property bool highlight: containsDrag && (verdict === "yes" || verdict === "unknown")
                                        readonly property bool refused: containsDrag && verdict === "no" && (tileWindows.length === 0 || sprung)
                                        onPathsChanged: {
                                            if (paths.length > 0 && entry !== null)
                                                Apps.hoverEnter(entry, paths);
                                        }
                                        function answer(drag: var): void {
                                            if (verdict === "no")
                                                drag.accept(Qt.IgnoreAction);
                                            else
                                                drag.accepted = true;
                                            appSpring.move(drag.x, drag.y);
                                        }
                                        onEntered: drag => {
                                            sprung = false;
                                            win.drags.enter(appDrop, drag);
                                            answer(drag);
                                        }
                                        onPositionChanged: drag => answer(drag)
                                        onExited: {
                                            win.drags.leave(appDrop);
                                            appSpring.leave();
                                            Apps.hoverLeave();
                                        }
                                        Component.onDestruction: win.drags.leave(appDrop)
                                        onDropped: drop => {
                                            appSpring.leave();
                                            if (verdict === "no") {
                                                win.drags.leave(appDrop);
                                                Apps.hoverLeave();
                                                drop.accepted = false;
                                                return;
                                            }
                                            drop.accept(Qt.CopyAction);
                                            const opener = entry;
                                            win.drags.drop(drop, (found, elsewhere) => {
                                                if (found.length === 0)
                                                    win.dropFailed(elsewhere);
                                                else if (!Apps.dropOnApp(opener, found))
                                                    Apps.dropRefused(opener);
                                            });
                                        }

                                        // The app's windows come forward as a click brings them (bringForward; a minimized app's most recent
                                        // window is restored), whether or not the app can open the file itself; an app that is not running
                                        // does not start (the drop opens the file with it). Once per rest.
                                        RestSpring {
                                            id: appSpring
                                            onTriggered: {
                                                // Fixtures only (dock noactivate): nothing comes forward, as for a click.
                                                if (VisualFixtures.active && root.testNoActivate)
                                                    return;
                                                const forward = appDrop.tileWindows;
                                                if (!appDrop.containsDrag || forward.length === 0)
                                                    return;
                                                appDrop.sprung = true;
                                                AppEnergy.wakeToplevels(forward);
                                                if (tile.isMinimized)
                                                    Compositor.unminimizeWithGroup(forward[0]); // its tile group comes forward with it (TL29)
                                                else
                                                    root.bringForward(forward);
                                            }
                                        }
                                    }
                                }

                                // Drag to reorder; dragged far above the shelf it leaves the Dock.
                                DragHandler {
                                    id: dragHandler
                                    parent: hit
                                    enabled: tile.isApp && !tile.isFiles
                                    target: null
                                    cursorShape: Qt.ClosedHandCursor
                                    // The one positive release signal: the exclusive grab ends with a Released event point (state 8,
                                    // QEventPoint::Released). A cancelled or stolen grab, or an `active` change alone, is not a release
                                    // and marks the drag interrupted. When something takes the pointer during the drag Qt ends it with
                                    // a synthesized release that looks real: only win.dragInterrupted (events) tells it apart.
                                    onGrabChanged: (transition, point) => {
                                        if (win.dragFrom !== tile.index)
                                            return;
                                        if (transition === PointerDevice.UngrabExclusive && point.state === 8)
                                            win.releasedOutside = Geometry.dragOutward(win.edge, point.scenePosition.x - point.scenePressPosition.x, point.scenePosition.y - point.scenePressPosition.y) > win.dragOutReach;
                                        else if (transition === PointerDevice.CancelGrabExclusive || transition === PointerDevice.UngrabExclusive)
                                            win.dragInterrupted = true;
                                    }
                                    onActiveChanged: {
                                        if (active) {
                                            // A press that is already interrupted (it opened the hold menu, or a surface, popup, window or focus
                                            // event came since the button went down) does not become a drag: nothing moves, no gap opens, the
                                            // tooltip stays, the release changes no pin. The decision is taken here, from per-press state
                                            // (tile.menuByHold, root.dragInterruptions against the mark taken at the press), not from an enabled
                                            // flag or from leftTap.pressed: the tap handler cancels at the drag threshold, which would
                                            // re-enable a handler guarded by it within the same event. win.dragFrom stays -1.
                                            if (!tile.ownsPress) {
                                                if (VisualFixtures.active)
                                                    console.info("dock-launch: drag-refused", "not-owner", Date.now());
                                                return;
                                            }
                                            if (tile.menuByHold || root.dragInterruptions !== tile.dragMark) {
                                                if (VisualFixtures.active)
                                                    console.info("dock-launch: drag-refused", tile.menuByHold ? "hold-menu" : "interrupted", Date.now());
                                                return;
                                            }
                                            win.releasedOutside = false;
                                            win.dragInterrupted = false;
                                            if (VisualFixtures.active)
                                                console.info("dock-launch: drag-start", Date.now());
                                            win.dragSnap = false;
                                            win.dragFrom = tile.index;
                                            win.dragDx = 0;
                                            win.dragDy = 0;
                                        } else if (win.dragFrom === tile.index) {
                                            // One turn of the event loop later: the grab transition can be reported after the deactivation.
                                            const idx = tile.index;
                                            Qt.callLater(() => {
                                                if (win.dragFrom === idx)
                                                    win.finishDrag(tile);
                                            });
                                        }
                                    }
                                    onTranslationChanged: {
                                        if (active && win.dragFrom === tile.index) {
                                            // Never beyond the point where the "Remove" label would leave the window (away from the screen edge).
                                            const room = Geometry.crossSize(win.edge, win.width, win.height) - win.bottomMargin - win.dockPadding - win.indicatorArea - (win.iconSize + win.dockPadding) - Tokens.dockTooltipGap - (win.vertical ? tooltip.width : tooltip.height);
                                            const drag = Geometry.dragVector(win.edge, Geometry.dragMain(win.edge, translation.x, translation.y), Math.min(Geometry.dragOutward(win.edge, translation.x, translation.y), room));
                                            win.dragDx = drag.x;
                                            win.dragDy = drag.y;
                                        }
                                    }
                                }

                                TapHandler {
                                    id: leftTap
                                    parent: hit
                                    enabled: !tile.isSeparator
                                    acceptedButtons: Qt.LeftButton
                                    // A press held past Tokens.dockMenuHold opens the Dock menu and its release launches nothing; a
                                    // shorter press is a click; a press that turns into a drag is a drag (the drag cancels this handler).
                                    // Only a tile with a Dock menu (apps and Files, the same as a right click) takes the hold; the others
                                    // (Apps, Trash, minimized windows) keep the click on release however long the button is held, as before.
                                    // HoldPress decides it, not Qt's longPressed: a busy shell made the menu of a plain click.
                                    longPressThreshold: Tokens.dockClickHoldLimit
                                    // The label goes away on the press and stays away until the pointer leaves the tile.
                                    onPressedChanged: {
                                        if (VisualFixtures.active)
                                            console.info("dock-launch: pressed", pressed, Date.now());
                                        // Auto-hide inhibitor: a press (and hold) in progress on this tile.
                                        win.pressedTile = AutoHide.pressHolder(win.pressedTile, tile, pressed);
                                        if (pressed) {
                                            tile.ownsPress = win.tileOwningPress(leftTap.point.scenePosition) === tile.index;
                                            tile.tipSuppressed = true;
                                            tile.menuByHold = false;
                                            tile.pressMark = root.clickCancels;
                                            tile.pressCancelled = false;
                                            tile.pressTime = Date.now();
                                            tile.dragMark = root.dragInterruptions;
                                            if (root.forceHoldMenu && tile.isApp)
                                                win.markHoldMenu(tile.index);
                                            if (root.forceInterrupt && tile.isApp)
                                                root.interruptDrag();
                                        }
                                    }
                                    onCanceled: {
                                        if (VisualFixtures.active)
                                            console.info("dock-launch: canceled", Date.now());
                                        tile.pressCancelled = true;
                                    }
                                    onGrabChanged: (transition, point) => {
                                        if (VisualFixtures.active)
                                            console.info("dock-launch: grab", transition, point.state, Date.now());
                                        if (transition === PointerDevice.CancelGrabExclusive || transition === PointerDevice.CancelGrabPassive)
                                            tile.pressCancelled = true;
                                    }
                                    onTapped: eventPoint => {
                                        if (!tile.ownsPress)
                                            return;
                                        if (tileHold.tookBack(eventPoint.timeHeld)) {
                                            // The release was late, not the finger: the menu it left goes, and the click counts.
                                            if (VisualFixtures.active)
                                                console.info("dock-launch: hold-taken-back", Date.now());
                                            // Once that menu's surface is gone: Hyprland gives no window the focus while it exists, and its close
                                            // would hand the focus back to the window it opened over.
                                            tile.menuByHold = false;
                                            const clicked = tile.modelData;
                                            FocusReturn.skip();
                                            Popups.close();
                                            Compositor.runAfterLayer("grassfield-overlay", () => Popups.withPointer(true, () => root.activateItem(clicked, true)), true);
                                            return;
                                        }
                                        if (tile.menuByHold)
                                            return;
                                        if (tileHold.wasHeld(eventPoint.timeHeld) && tile.isApp && root.clickCancels === tile.pressMark && !tile.pressCancelled) {
                                            tileHold.held(); // both ends of a real hold came at once, after a stall
                                            return;
                                        }
                                        if (VisualFixtures.active)
                                            console.info("dock-launch: tapped", tile.modelData.key !== undefined ? tile.modelData.key : tile.modelData.kind, Date.now());
                                        // Press taken away from the Dock (a shell surface or popup opened, the lock, or Qt cancelled it; see root.clickCancels): nothing happens.
                                        if (root.clickCancels !== tile.pressMark || tile.pressCancelled) {
                                            if (VisualFixtures.active)
                                                console.info("dock-launch: tap-refused-interrupted", Date.now());
                                            return;
                                        }
                                        // A window OPENED during the press and the release follows it at once: Qt ended the press.
                                        if (root.lastWindowEvent >= tile.pressTime && Date.now() - root.lastWindowEvent < Tokens.dockClickWindowGuard) {
                                            if (VisualFixtures.active)
                                                console.info("dock-launch: tap-refused-window-event", Date.now());
                                            return;
                                        }
                                        if (VisualFixtures.active)
                                            console.info("dock-launch: tap", Date.now(), "tile", tile.tileId);
                                        // A click: a stack or menu it opens shows its ring only after a key (ADR-0039 steps 8 and 25).
                                        Popups.withPointer(true, () => root.activateItem(tile.modelData, true));
                                    }
                                }

                                HoldPress {
                                    id: tileHold
                                    down: tile.isApp && leftTap.pressed
                                    duration: Tokens.dockMenuHold
                                    onHeld: if (tile.ownsPress) {
                                        tile.menuByHold = true;
                                        if (VisualFixtures.active)
                                            console.info("dock-launch: menu-by-hold", Date.now());
                                        Popups.withPointer(true, () => win.openMenu(tile.index));
                                    }
                                }

                                TapHandler {
                                    parent: hit
                                    enabled: tile.isApp || tile.isTrash || tile.isFolder
                                    acceptedButtons: Qt.RightButton
                                    // A secondary click opens the Dock menu on the press, however long the button is held.
                                    onPressedChanged: if (pressed && win.tileOwningPress(point.scenePosition) === tile.index) {
                                        if (VisualFixtures.active)
                                            console.info("dock-launch: menu-by-right-press", Date.now());
                                        Popups.withPointer(true, () => win.openMenu(tile.index));
                                    }
                                }
                            }

                        }
                    }
                }
            }
        }
    }
}
