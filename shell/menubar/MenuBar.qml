pragma ComponentBehavior: Bound
import qs.platform
import qs.jose
import qs.lib
import qs.notifications
import qs.osd
import qs.platform.shortcuts
import qs.services
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower
import Grassfield.Ui
import "BarHide.js" as BarHide
import "../desktop/IconsLogic.js" as Icons
import "../dock/AutoHide.js" as AutoHide
import "StatusLogic.js" as Logic
import "ClockFormat.js" as ClockFormat
import "../platform/Ongoing.js" as OngoingLogic

// Top bar, one per screen. Left: Grassfield menu (the Grassfield mark), the focused app name with its
// application menu, then the app's own menus when it exports them (T1/T2 through MenuBridge) or the
// T0 File menu, then Window. Right (real backends only): the named desktop the display shows (cahier des charges § 6.4,
// docs/design-system.md section 12.5), network, volume, battery (when present), Control Center, clock. Popups are rendered
// by qs.overlay through Popups.
Scope {
    id: root

    // The Search status item asks the shell to toggle Search (shell.qml owns it); `searchActive` lights the item while open,
    // on the display Search is on (VQ-053).
    property bool searchActive: false
    property string searchScreenName: ""
    signal searchRequested
    // The Screen Capture item (menubar.showScreenCapture) asks the shell to open the capture toolbar on its display (shell.qml owns
    // it, as Shift-Super-5; Esc or the toolbar's Close button dismisses it); `captureActive` lights the item while it is open.
    property bool captureActive: false
    signal captureRequested(string screen)

    // Test and keyboard hook: qs ipc call menubar open <system|app|volume|network|battery|controlcenter|status|focus> <output|"">
    // ("focus": the bar's keyboard focus ring on the Grassfield mark, no menu open).
    IpcHandler {
        target: "menubar"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        // screen: output name, empty for the first one.
        function open(kind: string, screen: string): void {
            const all = bars.instances;
            let bar = all.length > 0 ? all[0] : null;
            // The active display (Q-22: the active window's, else the pointer's), as every surface.
            const wanted = screen !== "" ? screen : Compositor.activeScreenName;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === wanted)
                    bar = all[i];
            }
            if (bar)
                bar.popup(kind);
        }

        // Centered panels without a bar anchor: forcequit, shortcuts (Popups refuses a kind its Overlay does not draw). The key of Keyboard
        // Shortcuts closes it too.
        function panel(kind: string, screen: string): void {
            if (kind === "shortcuts" && Popups.kind === kind)
                Popups.close();
            else
                Popups.open(kind, screen, 0, 0, "center", {});
        }

        // Test hook: refused outside a dev session (VisualFixtures.dev), like every read-only hook below (SEC-04).
        function close(): void {
            if (VisualFixtures.dev)
                Popups.close();
        }

        // Test hook (tests/visual/menubar-macos.sh): the open popup's kind and output, "" when none. Read-only.
        function openKind(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return Popups.active ? Popups.kind + "@" + Popups.screenName : "";
        }

        // Test hook (tests/visual/menubar-macos.sh): "held" while the overlay waits for the end of a press on the bar before it
        // takes the keyboard (a press whose release the bar never saw would leave it so: keys then reach the window below).
        function keyboardWait(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return Popups.active && Popups.pointerHeld ? "held" : "";
        }

        // Test hook (tests/visual/menubar-macos.sh): who holds the keyboard while a popup is open: "overlay" (the compositor made
        // the popup's window active), "other" (a popup is open and a client window, or nothing, has the keys), "" (no popup).
        function keyboardHolder(): string {
            if (!VisualFixtures.dev)
                return "refused";
            if (!Popups.active)
                return "";
            return Popups.overlayHasKeyboard ? "overlay" : "other";
        }

        // Test hook (tests/visual/flow-capture-defects.sh): the app the bar of `screen` names and how many app menus it carries, as
        // JSON {appId, appName, bridgeMenus}. Read-only, dev session only.
        function shown(screen: string): string {
            if (!VisualFixtures.dev)
                return "refused";
            const all = bars.instances;
            let bar = all.length > 0 ? all[0] : null;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    bar = all[i];
            }
            return bar ? JSON.stringify({appId: bar.shownAppId, appName: bar.appName, bridgeMenus: bar.bridgeMenus.length}) : "{}";
        }

        // Test hook (tests/visual/menubar-status.sh): JSON {menusRight, status: [{name, x, w}]} of the bar of `screen`.
        function statusState(screen: string): string {
            if (!VisualFixtures.dev)
                return "refused";
            const all = bars.instances;
            let bar = all.length > 0 ? all[0] : null;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    bar = all[i];
            }
            return bar ? JSON.stringify({menusRight: bar.menusRight(), status: bar.statusRects()}) : "{}";
        }

        // Test hook (tests/visual/menubar-macos.sh): the auto-hide state of an output's bar as JSON. Read-only.
        function autohide(screen: string): string {
            if (!VisualFixtures.dev)
                return "refused";
            const all = bars.instances;
            let bar = all.length > 0 ? all[0] : null;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    bar = all[i];
            }
            if (!bar)
                return "{}";
            return JSON.stringify({
                mode: bar.hideMode,
                fullscreen: bar.fullscreen,
                hides: bar.autoHides,
                state: bar.hideMachine.state,
                visible: bar.hideMachine.visible,
                away: bar.away,
                overlay: BarHide.overlayLayer(bar.fullscreen),
                zone: bar.exclusiveZone,
                titlebarRevealed: bar.titlebarRevealed
            });
        }

        // Test hook: the band of an output's bar as JSON {showBackground, blurred, measured (a strip the tone was measured on),
        // strip (the wallpaper under the bar, or null), alpha (the tint alpha the band's material takes)}. Read-only.
        function band(screen: string): string {
            if (!VisualFixtures.dev)
                return "refused";
            const all = bars.instances;
            let bar = null;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    bar = all[i];
            }
            if (!bar)
                return "{}";
            const t = Appearance.effectiveTransparency;
            const alpha = bar.bandAlpha >= 0 ? Appearance.mistRaised(bar.bandAlpha, t) : Appearance.mistAlpha("bar", t, screen, Qt.rect(0, 0, bar.width, Tokens.menubarHeight));
            return JSON.stringify({showBackground: bar.showBackground, blurred: bar.bandBlurred, measured: bar.band !== null, strip: bar.wallpaperStrip, alpha: alpha});
        }

        // Test hook (tests/visual/scenarios/ongoing-capsule.sh, the D1b capture of docs/testing/d1-protocol.md): a test activity of
        // the dev session, as if Files had published it (ADR-0074): `kind` transfer, install, progress, timer or call; `value` its
        // progress 0..1 (negative: none told) or, for a timer, the seconds to its end. It goes through the bridge's own path
        // (MenuBridge.receiveOngoing), so its moments are the real ones. Refused outside a dev session (SEC-04).
        function ongoingTest(kind: string, title: string, value: real): string {
            if (!VisualFixtures.dev)
                return "refused";
            const now = Date.now();
            const item = OngoingLogic.parse({
                id: root.testOngoingId,
                app: "org.grassfield.Files",
                kind: kind,
                title: title,
                subtitle: "",
                progress: kind === "timer" || kind === "call" || value < 0 ? null : value,
                started: kind === "timer" || kind === "call" ? now : null,
                ends: kind === "timer" ? now + Math.max(1, Math.round(value)) * 1000 : null,
                actions: [],
                redacted: false
            });
            if (!item)
                return "invalid";
            MenuBridge.receiveOngoing(item);
            return "ok";
        }

        // Test hook: ends the test activity (its moment, if it makes one, comes forward). Dev session only.
        function ongoingTestEnd(): string {
            if (!VisualFixtures.dev)
                return "refused";
            MenuBridge.receiveOngoingEnd(root.testOngoingId);
            return "ok";
        }

        // Test hook (tests/visual/scenarios/ongoing-capsule.sh): the In Progress capsule of the bar of `screen` as JSON {moment
        // (the shown moment's id and outcome, or null), waiting, wanted, visible, folding, drawn, grow, fade, spoken, title,
        // trailing, line, x, y, w, h (the capsule in output coordinates), itemX, itemW (its item)}. Read-only, dev session only.
        function capsuleState(screen: string): string {
            if (!VisualFixtures.dev)
                return "refused";
            const all = bars.instances;
            let bar = all.length > 0 ? all[0] : null;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    bar = all[i];
            }
            return bar ? JSON.stringify(bar.capsuleState()) : "{}";
        }

        // Test hook (tests/integration/global_menus.sh): JSON with the shown window, the bridge state, the bar's
        // left titles and, when a bridge menu is open, its rows (submenus included), in output coordinates.
        function bridgeState(screen: string): string {
            if (!VisualFixtures.dev)
                return "refused";
            const all = bars.instances;
            let bar = all.length > 0 ? all[0] : null;
            for (let i = 0; i < all.length; i++) {
                if (all[i].screen.name === screen)
                    bar = all[i];
            }
            return JSON.stringify({
                window: MenuBridge.window,
                windowAppId: MenuBridge.windowAppId,
                connected: MenuBridge.connected,
                registrar: MenuBridge.registrar,
                menus: MenuBridge.menus.map(m => m.title),
                bar: bar ? bar.titleRects() : [],
                popup: Popups.kind === "appbridge" && MenuBridge.popup ? root.rowRects(MenuBridge.popup) : []
            });
        }
    }

    // Rows of an open bridge menu and of its open submenus: [{text, dbusId, enabled, submenu, x, y, w, h}].
    function rowRects(menu: Item): var {
        const out = [];
        const walk = item => {
            const kids = item.children;
            for (let i = 0; i < kids.length; i++) {
                const k = kids[i];
                // PopupMenu rows are delegates with a `modelData` item (generic Item access: no static type).
                const data = k["modelData"];
                if (data && typeof data === "object" && data.dbusId !== undefined && k.visible) {
                    const p = k.mapToItem(null, 0, 0);
                    out.push({text: data.text, dbusId: data.dbusId, enabled: data.enabled !== false, submenu: data.submenu !== undefined, x: Math.round(p.x), y: Math.round(p.y), w: Math.round(k.width), h: Math.round(k.height)});
                }
                walk(k);
            }
        };
        walk(menu);
        return out;
    }

    // Test hook: set Control Center values the way the UI does (persisted too). Refused outside a dev session
    // (VisualFixtures.dev, SEC-04): another process must not change the user's settings behind their back.
    IpcHandler {
        target: "controlcenter"

        function transparency(value: real): void {
            if (VisualFixtures.dev)
                Settings.setTransparency(value);
        }

        function appearance(name: string): void {
            if (VisualFixtures.dev)
                Settings.setAppearance(name);
        }

        function reduceTransparency(on: bool): void {
            if (VisualFixtures.dev)
                Settings.setReduceTransparency(on);
        }

        function reduceMotion(on: bool): void {
            if (VisualFixtures.dev)
                Settings.setReduceMotion(on);
        }

        // The Sound and Display sliders by IPC (REQ-QS-CC5/CC6 acceptance: set the slider, then `wpctl get-volume
        // @DEFAULT_AUDIO_SINK@` or `brightnessctl` agrees). Test hooks, so refused outside a dev session (SEC-04: another
        // process must not drive the shell's controls); in the dev session the sliders' own dev guard then answers
        // "refused: dev guard" and changes nothing (tests/shell/cc_sliders_ipc.sh). `value` is 0..1.
        function volume(value: real): string {
            if (!VisualFixtures.dev)
                return "refused";
            return Audio.deviceReady ? (Audio.setVolume(value) ? "ok" : "refused: dev guard") : "unavailable: no output";
        }

        function brightness(value: real): string {
            if (!VisualFixtures.dev)
                return "refused";
            if (!Brightness.deviceAvailable)
                return "unavailable: no backlight";
            return Brightness.setLevel(value) ? "ok" : "refused: dev guard";
        }

        // Read-only: the level the sliders show, 0..1 with two decimals ("none" without the device). Dev session only.
        function volumeLevel(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return Audio.deviceReady ? Audio.deviceVolume.toFixed(2) : "none";
        }

        function brightnessLevel(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return Brightness.deviceAvailable ? Brightness.deviceLevel.toFixed(2) : "none";
        }

        // Read-only: what the shell applies of the Quick Settings values, as JSON (tests/visual/flow-quicksettings.sh,
        // flow-settings.sh). `nightShift` is "hidden" when the helper or hyprsunset is missing (the switch is not
        // shown), else "off" or "on". Dev session only.
        function state(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return JSON.stringify({
                appearance: Settings.appearance,
                dark: Settings.dark,
                transparency: Math.round(Settings.transparency * 100) / 100,
                reduceTransparency: Settings.reduceTransparency,
                reduceMotion: Settings.reduceMotion,
                calm: Notifications.calm,
                nightShift: NightShift.available ? (NightShift.on ? "on" : "off") : "hidden",
                stayAwake: StayAwake.choice
            });
        }
    }

    // ---- what a key or a cable just changed, in the capsule (ADR-0074 amendment 3, docs/specs/osd.md) ----
    // The bar of the display it is about says whether its capsule can hold it: Osd's card shows it otherwise.
    // Files dragged over a bar are told that they can stay there (HeldFiles).
    property var dropBar: null
    readonly property var messageBar: root.dropBar ?? bars.instances.find(b => b.outputName === Osd.screenName) ?? null
    readonly property var message: root.dropBar !== null ? OngoingLogic.messageItem({kind: "drop", symbol: "download", title: qsTr("Drop Here to Keep"), level: -1, text: ""})
        : Osd.capsuleShown ? OngoingLogic.messageItem({kind: Osd.kind, symbol: Osd.iconName, title: Osd.title, level: Osd.share, text: Osd.valueText}) : null
    Binding {
        target: Osd
        property: "barTakes"
        value: root.dropBar === null && root.messageBar !== null && root.messageBar.takesMessage
    }
    Binding {
        target: Osd
        property: "quiet"
        value: Notifications.calm
    }

    Binding {
        target: Popups
        property: "capsuleHang"
        value: bars.instances.find(b => b.capsuleHang !== null)?.capsuleHang ?? null
    }

    // ---- the In Progress capsule's moments (ADR-0074, owner decision Q-51) ----
    // One queue for the session (Ongoing.js: {shown, queue}): a moment of an activity (MenuBridge.ongoingMoment: done, stopped, a
    // timer's end, an incoming call) comes forward on the active display's bar (Q-22) for ongoing.momentMs, one at a time, at
    // most ongoing.momentQueueMax waiting; never while the session is locked, over a full-screen window or while a menu of that
    // bar is open; during Calm only an incoming call from an app Calm lets through (Q-51.2).
    property var moments: OngoingLogic.noMoments()
    // The dev session's test activity (IPC ongoingTest): a key the bridge never gives (it hashes its own).
    readonly property string testOngoingId: "ffffffffffff0001"
    readonly property string capsuleScreen: Compositor.activeScreenName
    readonly property var capsuleBar: {
        const all = bars.instances;
        for (let i = 0; i < all.length; i++) {
            if (all[i].outputName === root.capsuleScreen)
                return all[i];
        }
        return null;
    }
    // Calm lets the app through: one of its allowed apps, by name or by its desktop id (docs/specs/notifications.md, Calm).
    function calmLetsThrough(app: string): bool {
        if (app === "")
            return false;
        const list = Notifications.calmApps;
        return NotificationPrefs.allowedIn(list, Apps.nameFor(app)) || NotificationPrefs.allowedIn(list, app);
    }
    function momentContext(m: var): var {
        const bar = root.capsuleBar;
        return {
            locked: SessionState.locked,
            // No bar on the active display: nowhere to show it.
            fullscreen: bar ? bar.fullscreen : true,
            menuOpen: bar ? bar.menuOpen : false,
            calm: Notifications.calm,
            calmAllows: m && m.item ? root.calmLetsThrough(m.item.app) : false
        };
    }
    Connections {
        target: MenuBridge

        function onOngoingMoment(moment: var): void {
            root.offerMoment(moment);
        }
        // Answered, declined or given up: its capsule goes with it.
        function onOngoingChanged(): void {
            root.moments = OngoingLogic.settle(root.moments, MenuBridge.ongoing, Date.now());
        }
    }
    function offerMoment(moment: var): void {
        root.moments = OngoingLogic.offer(root.moments, moment, OngoingLogic.admits(moment, root.momentContext(moment)), Tokens.ongoingMomentQueueMax, Date.now());
    }
    // The lock, a full-screen window or an open menu folds the shown capsule at once and drops the waiting moments: nothing stale
    // comes back after it, but a phone's call that still rings does.
    readonly property bool momentsBlocked: OngoingLogic.blocks({
        locked: SessionState.locked,
        fullscreen: root.capsuleBar ? root.capsuleBar.fullscreen : false,
        menuOpen: root.capsuleBar ? root.capsuleBar.menuOpen : false
    })
    onMomentsBlockedChanged: {
        if (root.momentsBlocked) {
            root.moments = OngoingLogic.noMoments();
            return;
        }
        for (const moment of OngoingLogic.ringing(MenuBridge.ongoing, Date.now()))
            root.offerMoment(moment);
    }
    // Its time: ongoing.momentMs from when it came forward; held while the pointer rests on the capsule or its item, folded as the
    // pointer leaves.
    property bool momentDue: false
    readonly property real momentAt: root.moments.shown ? root.moments.shown.at : 0
    onMomentAtChanged: {
        root.momentDue = false;
        if (root.momentAt > 0)
            momentTimer.restart();
        else
            momentTimer.stop();
    }
    readonly property bool momentHeld: root.capsuleBar ? root.capsuleBar.capsuleHolds : false
    onMomentHeldChanged: root.foldDue()
    Timer {
        id: momentTimer
        interval: Tokens.ongoingMomentMs
        onTriggered: {
            root.momentDue = true;
            root.foldDue();
        }
    }
    function foldDue(): void {
        // A phone's call stays while it rings.
        if (root.momentDue && !root.momentHeld && !OngoingLogic.rings(root.moments.shown ? root.moments.shown.item : null)) {
            root.momentDue = false;
            root.moments = OngoingLogic.next(root.moments, Date.now());
        }
    }
    // Esc on the bar (its keyboard mode) folds the shown moment; the next waiting one comes. False when none is shown.
    function dismissMoment(): bool {
        if (root.moments.shown === null)
            return false;
        root.moments = OngoingLogic.next(root.moments, Date.now());
        return true;
    }
    // The shown moment's item is not in the bar (crowded out): it has no place to grow from, the next one comes.
    function skipMoment(id: string): void {
        if (root.moments.shown !== null && root.moments.shown.id === id)
            root.moments = OngoingLogic.next(root.moments, Date.now());
    }
    // What the bars draw while moments are out (and while a moment's capsule folds back): an ended activity keeps its item. A
    // capsule shown by hover keeps none (it was no moment).
    function lingering(folding: var): var {
        return {shown: root.moments.shown, queue: folding && folding.outcome ? root.moments.queue.concat([folding]) : root.moments.queue};
    }

    // One rule for every display (owner decision Q-45, 2026-12-12): the band the bar shows by itself (a wallpaper strip over
    // which neither tone reaches 4.5:1, BarTone.assistOf; a full-screen window under the bar) shows on every display's bar as
    // soon as one display needs it, so the bars never differ, one transparent and the next banded. The explicit
    // `menubar.showBackground` of a display (Settings > Menu Bar, per display) stays that display's choice.
    readonly property bool bandEverywhere: {
        const revision = Compositor.topologyRevision;
        for (const s of Screens.list) {
            if (s && (BarTone.assistOf(s.name) || Compositor.fullscreenOn(s.name, revision)))
                return true;
        }
        return false;
    }

    Variants {
        id: bars

        model: Screens.list

        // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            id: win

            required property ShellScreen modelData
            // This bar's output; "" while a removed output takes the window down (its screen is null then: the bindings below
            // read this, never `win.screen.name`, audit 2026-11-30 2.4).
            readonly property string outputName: win.screen ? win.screen.name : ""

            // Gate P5: the first frame of this bar counts toward "grassfield-shell: usable" (platform/Usable.qml).
            // Drawn again once the display has turned or changed its size (as the Dock).
            RepaintOnResize {}

            UsableProbe {
                kind: "bar"
                screenName: win.modelData ? win.modelData.name : ""
                // P5 counts the entrance (ADR-0040 step 6): the bar's first frame once it is shown.
                armed: win.entered
            }

            // Last non-empty app: layer-shell focus (a popup is open) clears the active toplevel.
            // It only counts while that app still has a window: a killed last window must not leave
            // its name in the bar.
            property string lastAppId: ""
            readonly property bool lastAppAlive: {
                if (lastAppId === "")
                    return false;
                const list = Compositor.toplevels.values;
                for (let i = 0; i < list.length; i++) {
                    if (list[i].appId === lastAppId)
                        return true;
                }
                return false;
            }
            // The desktop holds the keyboard: Hyprland still reports the last window as active, the bar shows the desktop (Finder).
            // With Stages on and no active window (an Exclusive layer holds the keyboard after a swap) the front app of the
            // Stages state is named (display only, AppMenus.context disables the window commands).
            readonly property string shownAppId: DesktopState.holdsKeyboard || Compositor.quickLookFromDesktop ? "" : Compositor.frontAppId !== "" ? Compositor.frontAppId : (Popups.active && lastAppId !== "" && lastAppAlive ? lastAppId : Compositor.stagesFrontAppId)
            readonly property string appName: {
                if (shownAppId === "")
                    return qsTr("Desktop");
                return Apps.nameFor(shownAppId);
            }
            readonly property bool hasApp: shownAppId !== ""
            // The app's own menus (T1/T2, MenuBridge) for the shown app: [{dbusId, title, enabled}], [] when it
            // exports none (GTK4, Electron, no plugin or bridge): the T0 menus then stay. MenuBridge is read first
            // so that the singleton (bridge connection, appmenu registrations) exists from the start.
            readonly property var bridgeMenus: MenuBridge.menus.length > 0 && hasApp && MenuBridge.windowAppId.toLowerCase() === shownAppId.toLowerCase() ? MenuBridge.menus : []
            // T0 File (desktop entry actions) gives way to the app's own menus; the actions stay in the Dock menu.
            readonly property bool hasFileMenu: hasApp && bridgeMenus.length === 0 && AppMenus.hasFileMenu(shownAppId)
            // The app's own Window menu, when it exports one (LibreOffice, KDE's apps), by its place among its menus (-1: none):
            // Grassfield's commands stand at its end (BridgeMenu) and the bar has no second title of that name.
            readonly property int ownWindowAt: Logic.windowMenuAt(bridgeMenus.map(m => m.title), qsTr("Window"))
            readonly property int ownWindowId: ownWindowAt >= 0 ? bridgeMenus[ownWindowAt].dbusId : -1
            readonly property bool showWindowTitle: hasApp && ownWindowAt < 0
            // The app's Help, when it ends its menus, stands after Grassfield's Window title: Help is the last title of a bar (VQ-090).
            readonly property bool helpApart: showWindowTitle && Logic.helpIsLast(bridgeMenus.map(m => m.title), qsTranslate("SystemMenu", "Help"))
            // Transparent by default (cahier des charges § 6.1, owner decision Q-19 of 2026-12-09); `menubar.showBackground` shows the
            // Mist band, and so does a wallpaper strip over which neither tone reaches 4.5:1 (BarTone.assistOf, ADR-0016: until the
            // wallpaper changes). Over a full-screen window the bar is drawn on that window's content, not on the wallpaper the tone
            // was measured on: the band then. Both apply to every display's bar at once (root.bandEverywhere, owner decision Q-45). Reduce Transparency and Increase Contrast show the band too (A2,
            // ADR-0039 step 25): the opaque band under the first, the Mist one under the second.
            readonly property bool showBackground: Settings.menubarForScreen(win.outputName).showBackground || root.bandEverywhere
                || Appearance.reduceTransparency || Appearance.increaseContrast
            // Without a background the bar sits on the wallpaper and its foreground adapts to the wallpaper strip under this
            // output's bar (BarTone, ADR-0016): white text over a dark wallpaper, black over a light one, with a faint
            // shadow of the opposite colour (gate A2). On the material it is the appearance's text colour.
            // The Mist band judged over the strip under the bar (a picture or a video), only while that strip is what lies behind it
            // (BarHide.bandOnWallpaper); else the appearance's own Mist at the worst case (Appearance.barBand).
            readonly property var bandRange: BarHide.bandOnWallpaper(win.hideMode, win.fullscreen) ? BarTone.rangeOf(win.outputName) : null
            readonly property var band: Appearance.barBand(bandRange, BarTone.bandDarkOf(win.outputName), win.outputName, Screens.list.length > 1)
            // Without a measured strip (the artwork, a colour, a picture the bar's tone was not measured on) the band is the
            // appearance's bar Mist over the wallpaper under the bar (Backdrop.wallpaperUnder): while the bar keeps its strip
            // nothing else lies behind it, windows open below it or not. It took Appearance's backdrop of the output before, which is
            // known only while the output shows no window, so a display with a window open drew the band at the worst case,
            // nearly opaque, and a bare one translucent (owner 2026-11-07, "not translucent on every display"). Unknown wallpaper,
            // a bar over windows or a full-screen window: null, the worst case.
            readonly property var wallpaperStrip: BarHide.bandOnWallpaper(win.hideMode, win.fullscreen) ? Backdrop.wallpaperUnder(win.outputName, Qt.rect(0, 0, win.width, Tokens.menubarHeight)) : null
            readonly property real bandAlpha: win.band ? win.band.alpha : (win.wallpaperStrip ? Appearance.mistTint("bar", Appearance.effectiveTransparency, win.wallpaperStrip, Appearance.mistTintOn(win.outputName, Appearance.dark)) : -1)
            readonly property bool darkTone: BarTone.toneOf(win.outputName) === "dark"
            readonly property var barPalette: darkTone ? Appearance.lightColors : Appearance.darkColors
            readonly property var foreground: Appearance.barForeground(showBackground, band, darkTone)
            readonly property color barText: foreground.text
            readonly property color barTextDisabled: Appearance.withAlpha(barText, Tokens.materialDisabledOpacity)
            readonly property color barTint: foreground.hover
            readonly property color barShadow: darkTone ? barPalette.materialHighlight : barPalette.shadow
            readonly property var battery: UPower.displayDevice
            // Now Playing ("Show When Active"): while a player has a session (playing, or paused with a track).
            // World Clock: a globe whose popover gives the time of your cities (WorldClock, docs/specs/menubar.md item 6).
            readonly property bool showWorldClock: Settings.menubarShowWorldClock
            // System Stats: the processor's recent load in the bar (StatsSampler, docs/specs/menubar.md item 6).
            readonly property bool showSystemStats: Settings.menubarShowSystemStats
            readonly property bool showNowPlaying: Logic.nowPlayingShown(Settings.menubarShowNowPlaying, Media.available, Media.playing, Media.title)
            // Agent Usage: the subscriptions Omarchy's agent-usage collectors found; hidden with no records to show.
            readonly property bool showAgentUsage: Settings.menubarShowAgentUsage && AgentUsage.hasData
            // Screen sharing (ADR-0035 D-6, step 7b): while an app shares the screen through the portal (xdph's streams). Never
            // optional: a privacy indicator does not give way when the status area is crowded.
            readonly property bool showScreenShare: SharePicker.sharing
            // A program listens to the microphone or looks through the camera (InputUse): the same rule, the same place.
            readonly property bool showInputUse: InputUse.active
            // A screen recording runs (ADR-0045 OC-1, grassfield-capture's state through CaptureState): its stop item with the
            // elapsed time. Never optional either: the screen being recorded, and how to stop it, always show.
            readonly property bool showRecording: CaptureState.recording
            // Applications' ongoing activities (ADR-0052 D6): one item each, the Tokens.ongoingBarMax most recently started, right
            // of the third-party items. Redacted again here while locked (the bridge already sends them so, and the bar is
            // under the lock surface then). Optional: they give way when the bar is crowded, as Now Playing.
            // An activity that ended keeps its item while its moment is out and while its capsule folds back into it (ADR-0074).
            readonly property var ongoingItems: OngoingLogic.barItems(OngoingLogic.withLingering(MenuBridge.ongoing, root.lingering(capsule.foldingMoment)), Tokens.ongoingBarMax).map(it => OngoingLogic.view(it, SessionState.locked))
            // A timer's time moves once a second while one is shown: the clock is MenuBridge's, shared with the popover.
            readonly property real ongoingNow: MenuBridge.ongoingNow
            // The text of an item: a time, a percent, or "" (indeterminate).
            function ongoingText(item: var): string {
                if (item.ended === true)
                    return "";
                const shown = OngoingLogic.barText(item, win.ongoingNow);
                return shown.kind === "minutes" ? Countdowns.minutesText(shown.value) : shown.kind === "time" ? shown.text : (shown.kind === "percent" ? qsTr("%1%").arg(shown.value) : "");
            }
            // "<App>: <title>" ("In Progress" when redacted), for assistive technologies.
            function ongoingName(item: var): string {
                if (item.redacted || item.title === "")
                    return qsTr("In Progress");
                const app = item.app !== "" ? Apps.nameFor(item.app) : "";
                const name = app !== "" ? qsTr("%1: %2").arg(app).arg(item.title) : item.own === true ? qsTr("%1, %2").arg(item.title).arg(item.subtitle) : item.title;
                // An ended activity's item, while its moment is out: what became of it, in words.
                if (item.ended === true && item.outcome === "done")
                    return qsTr("%1, done").arg(name);
                if (item.ended === true && item.outcome === "stopped")
                    return qsTr("%1, stopped").arg(name);
                return name;
            }
            // What the capsule can show here (ADR-0074 amendment 3): the activities, the track that plays, and what a key or a cable just
            // changed (Osd).
            readonly property var capsuleMusic: win.showNowPlaying && Media.title !== "" ? OngoingLogic.musicItem({title: Media.title, artist: Media.artist, app: "", position: Media.position, length: Media.length}) : null
            readonly property var capsuleItems: (win.capsuleMusic ? [win.capsuleMusic] : []).concat(win.ongoingItems, root.message ? [root.message] : [])
            function capsuleItem(id: string): var {
                return win.capsuleItems.find(i => i.id === id) ?? null;
            }
            // The bar item an entry of the capsule falls from (null when it is not in the bar).
            function ongoingButton(id: string): Item {
                if (id === OngoingLogic.MUSIC)
                    return nowPlayingButton.visible && win.capsuleMusic ? nowPlayingButton : null; // a player that names nothing has no capsule
                if (OngoingLogic.isMessage(id))
                    return win.messageButton();
                const kids = rightRow.children;
                for (let i = 0; i < kids.length; i++) {
                    if (kids[i].objectName === "menubar-ongoing" && kids[i]["ongoingId"] === id)
                        return kids[i];
                }
                return null;
            }

            // ---- the In Progress capsule (ADR-0074) ----
            // A menu or popover of this bar is open (the keyboard's ring alone is not one).
            readonly property bool menuOpen: Popups.active && Popups.screenName === win.outputName && Popups.kind !== "barnav"
            readonly property bool capsuleHere: win.outputName === root.capsuleScreen
            // Never over the lock (ADR-0052 D4), over a full-screen window, with a menu of the bar open, before the entrance or with
            // the bar away (auto-hide): it hangs from the bar's item.
            readonly property bool capsuleSuppressed: SessionState.locked || win.fullscreen || win.menuOpen || !win.entered || win.away
            // The ongoing item under the pointer, and the one it has rested on for control.tooltipDelay (owner decisions Q-51.4,
            // Q-56); the one the keyboard's ring is on shows its capsule at once (the ring's equivalent of resting on it).
            property string hoveredOngoingId: ""
            property string restingOngoingId: ""
            readonly property string ringOngoingId: win.navButton !== null && win.navButton.objectName === "menubar-ongoing" ? String(win.navButton["ongoingId"]) : ""
            // The one a click opened (ADR-0074 amendment 3): it stays until a second click, Esc, or the pointer gone for
            // ongoing.momentMs; it goes with its activity.
            property string openOngoingId: ""
            readonly property bool openAlive: win.openOngoingId === "" || win.capsuleItems.some(i => i.id === win.openOngoingId && i.ended !== true)
            onOpenAliveChanged: {
                if (!win.openAlive)
                    Qt.callLater(win.closeCapsule);
            }
            readonly property var capsuleWanted: win.capsuleSuppressed ? null
                : OngoingLogic.capsuleOf(win.capsuleHere ? root.moments.shown : null, win.ringOngoingId !== "" ? win.ringOngoingId : win.restingOngoingId, win.openOngoingId, root.message !== null && root.messageBar === win ? root.message.id : "")
            onCapsuleSuppressedChanged: {
                if (win.capsuleSuppressed)
                    win.closeCapsule();
            }
            // Where the capsule hangs, from its first picture to its last: the banners make room for it (Popups.capsuleHang).
            readonly property var capsuleHang: capsule.visible ? {screen: win.outputName, left: capsule.capsuleX, right: capsule.capsuleX + capsule.capsuleWidth, foot: capsule.capsuleTop + capsule.capsuleHeight} : null
            // A key's message comes here, unless a large capsule or a phone that rings has the place.
            readonly property bool takesMessage: !win.capsuleSuppressed && win.openOngoingId === "" && !(win.capsuleHere && root.moments.shown !== null && OngoingLogic.rings(root.moments.shown.item))
            // Files dragged over the bar or its capsule, then dropped there. Not those dragged out of it.
            readonly property bool dropping: !win.capsuleSuppressed && !HeldFiles.dragging && (barDrop.containsDrag || capsule.dragOver)
            onDroppingChanged: {
                if (win.dropping) {
                    dropLeft.stop();
                    win.closeCapsule();
                    root.dropBar = win;
                } else {
                    dropLeft.restart();
                }
            }
            function holdFiles(drop: var): void {
                const paths = Icons.draggedPaths(drop);
                const refusal = HeldFiles.dragging ? "" : HeldFiles.refusal(paths);
                const taken = !HeldFiles.dragging && HeldFiles.hold(paths); // put back where they were: held as before
                drop.accept(taken ? Qt.CopyAction : Qt.IgnoreAction);
                if (taken) {
                    Qt.callLater(win.showHeld);
                } else if (refusal !== "") {
                    root.dropBar = null;
                    Osd.showNotice(refusal, "download");
                }
            }
            function showHeld(): void {
                if (HeldFiles.entry !== "" && win.openOngoingId !== HeldFiles.entry)
                    win.toggleCapsule(HeldFiles.entry);
            }
            // It falls from the item of what it is about, else from Quick Settings'.
            function messageButton(): Item {
                if (root.dropBar === win)
                    return (HeldFiles.entry !== "" ? win.ongoingButton(HeldFiles.entry) : null) ?? ccButton;
                const own = Osd.kind === "volume" || Osd.kind === "microphone" ? volumeButton : Osd.kind === "charge" ? batteryButton : null;
                return own && own.visible ? own : ccButton;
            }
            // A click of the pointer on an item, on its capsule or on the drop beside it.
            function toggleCapsule(id: string): void {
                capsuleRest.stop();
                win.restingOngoingId = "";
                win.openOngoingId = win.openOngoingId === id ? "" : id;
                capsuleLeft.restart();
            }
            function closeCapsule(): void {
                win.openOngoingId = "";
                win.restingOngoingId = "";
                capsuleLeft.stop();
            }
            // The shown moment is held while the pointer rests on the capsule or on the moment's own item.
            readonly property bool capsuleHolds: capsule.hovered || (root.moments.shown !== null && win.hoveredOngoingId === root.moments.shown.id)
            function ongoingHovered(id: string, on: bool): void {
                if (on) {
                    win.hoveredOngoingId = id;
                    // Already resting on another item's capsule: the next one shows at once, as a sweep of tooltips.
                    if (win.restingOngoingId !== "")
                        win.restingOngoingId = id;
                    else
                        capsuleRest.restart();
                } else if (win.hoveredOngoingId === id) {
                    win.hoveredOngoingId = "";
                    Qt.callLater(win.leaveCapsule);
                }
            }
            // The pointer left the item and the capsule (it may cross from one to the other): the hover capsule folds.
            function leaveCapsule(): void {
                if (win.hoveredOngoingId === "" && !capsule.hovered) {
                    capsuleRest.stop();
                    win.restingOngoingId = "";
                    if (win.openOngoingId !== "")
                        capsuleLeft.restart();
                }
            }
            // Esc in the bar's keyboard mode (shell/overlay/BarNav.qml): folds a moment shown here; false when there is none.
            function foldCapsule(): bool {
                if (win.openOngoingId !== "") {
                    win.closeCapsule();
                    return true;
                }
                return win.capsuleHere && root.dismissMoment();
            }
            // Test hook data (MenuBar's IPC capsuleState).
            function capsuleState(): var {
                const b = capsule.drawn ? win.ongoingButton(capsule.drawn.id) : null;
                return {
                    moment: root.moments.shown ? {id: root.moments.shown.id, outcome: root.moments.shown.outcome} : null,
                    waiting: root.moments.queue.length,
                    wanted: win.capsuleWanted,
                    visible: capsule.visible,
                    popupHeight: capsule.implicitHeight,
                    folding: capsule.folding,
                    drawn: capsule.drawn ? {id: capsule.drawn.id, outcome: capsule.drawn.outcome, large: capsule.large} : null,
                    beside: capsule.otherDrawn ? capsule.otherDrawn.id : "",
                    place: capsule.place,
                    flow: capsule.flow,
                    aside: capsule.aside,
                    fade: capsule.fade,
                    spoken: capsule.spoken,
                    title: capsule.title,
                    trailing: capsule.trailing,
                    line: capsule.line,
                    x: capsule.capsuleX,
                    y: capsule.capsuleTop,
                    w: capsule.capsuleWidth,
                    h: capsule.capsuleHeight,
                    itemX: b ? Math.round(b.mapToItem(null, 0, 0).x) : -1,
                    itemW: b ? Math.round(b.width) : -1
                };
            }
            // Width of an item for the crowding decision: the glyph, and its text at the widest digits of its form.
            function ongoingWidth(item: var): real {
                const text = win.ongoingText(item);
                const name = OngoingLogic.barName(item);
                return statusIconWidth + (name !== "" ? Tokens.spacingXs + Math.min(Math.ceil(ongoingNames.advanceWidth(name)), Tokens.ongoingCallNameMaxWidth) : 0)
                    + (text !== "" ? Tokens.spacingXs + ongoingDigits.advanceWidth * text.length : 0);
            }
            // "Microphone in use: Firefox", as the tooltip and assistive technologies say it.
            readonly property string inputUseText: {
                const said = [];
                if (InputUse.microphone.length > 0)
                    said.push(qsTr("Microphone in use: %1").arg(InputUse.microphone.join(", ")));
                if (InputUse.camera.length > 0)
                    said.push(qsTr("Camera in use: %1").arg(InputUse.camera.join(", ")));
                return said.join(". ");
            }
            // The desktop this display shows, by its name (cahier des charges § 6.4; docs/design-system.md section 12.5): its own
            // name, "Desktop N" by its position, or a full-screen pair's apps (Desktops.labelOf); "" when the display shows none.
            // It follows the display's desktop as it changes (Hyprland's active workspace of the output).
            readonly property string desktopLabel: Desktops.shownLabelOn(win.outputName, Compositor.topologyRevision)
            // The Input menu (shown as soon as there are two input sources, Settings > Keyboard > Input Sources can hide
            // it): the source in use, FR or US.
            readonly property bool showInput: InputSource.available && Settings.keyboardShowInputMenu
            // Crowding (status items that would collide with the menus are hidden): the status area gets the width
            // between the application menus and the right inset; optional items (third-party, Now Playing, Search) give way
            // leftmost first, never the system items, Quick Settings or the clock (StatusLogic.hiddenItems). Implicit widths
            // only: a hidden item never changes the decision.
            readonly property real statusIconWidth: glyphSize + 2 * Tokens.menubarStatusItemPadding
            // The bar's glyphs follow Text Size with the words beside them (docs/specs/ui.md 6), as far as the item's plate has room:
            // the bar keeps its height.
            readonly property real glyphSize: Math.min(Appearance.symbolSize(Tokens.menubarIconSize), Tokens.menubarHeight - Tokens.menubarHoverInsetTop - Tokens.menubarHoverInsetBottom)
            // The clock's text: date part by its form (ClockFormat.forms, dateKind), time part by the hour format, seconds and AM/PM
            // options; `off` is the dark beat of the flashing separators.
            function clockString(kind: string, off: bool): string {
                const parts = clockParts(kind);
                return ClockFormat.join(parts.date, ClockFormat.flash(parts.time, off), Tokens.menubarClockGap);
            }
            // The clock's date part ("" for none) and time part, as clockString joins them.
            function clockParts(kind: string): var {
                const d = FixedTime.date(clock.date);
                let dateText = "";
                // Day and month in the region's order ("Mon Oct 26" in the US, "Mon 26 Oct" in the UK).
                const monthFirst = ClockFormat.monthFirst(Qt.locale().dateFormat(Locale.LongFormat));
                if (kind === "both")
                    dateText = Qt.locale().toString(d, ClockFormat.orderDate(qsTr("ddd MMM d"), monthFirst));
                else if (kind === "day")
                    dateText = Qt.locale().toString(d, qsTr("ddd"));
                else if (kind === "date")
                    dateText = Qt.locale().toString(d, ClockFormat.orderDate(qsTr("MMM d"), monthFirst));
                const pattern = ClockFormat.timePattern(Qt.locale().timeFormat(Locale.ShortFormat), Settings.menubarClockHours, Settings.menubarClockShowSeconds, Settings.menubarClockShowAmPm);
                const t = ClockHours.timeText(d, pattern);
                return {date: dateText, time: t};
            }
            readonly property var clockShownParts: clockParts(clockForm)
            // The whole date in the region's words, for the tooltip and assistive technologies: the bar may not have the room for it.
            readonly property string clockLong: Qt.locale().toString(FixedTime.date(clock.date), Qt.locale().dateFormat(Locale.LongFormat))
            readonly property bool clockFlashOff: Settings.menubarClockFlashSeparators && clock.date.getSeconds() % 2 === 1
            // The forms the clock may take, the widest first, and the width of each (never of what is drawn now, so the choice cannot
            // feed back).
            readonly property var clockForms: ClockFormat.forms(Settings.menubarClockDate, Settings.menubarClockShowDayOfWeek)
            readonly property var clockWidths: [clockMetrics0.width, clockMetrics1.width, clockMetrics2.width].slice(0, win.clockForms.length)
            readonly property real clockShortWidth: win.clockWidths[win.clockWidths.length - 1]
            // The button's own padding, not its implicit width minus the text's: that read the text, which follows clockForm
            // (a binding loop).
            readonly property real clockPadding: 2 * clockButton.padding
            // The bell before the clock (the control that opens the Feed): notifications came and went unseen since the Feed was
            // last open (audit of 2026-12-24, U5: nothing on screen said so).
            readonly property bool showMissed: Notifications.missedCount > 0
            readonly property real missedWidth: showMissed ? glyphSize + Tokens.spacingXs : 0
            // "When Space Allows" (ClockFormat.dateFits): the day of the week gives way first, then the status items (to the overflow item),
            // then the date; the last form, the time alone, always fits.
            readonly property int clockFormAt: {
                for (let i = 0; i < clockForms.length - 1; i++) {
                    const items = statusList(clockWidths[i]);
                    const hidden = Logic.hiddenItems(statusAvailable, items, 0, statusIconWidth);
                    let rest = Object.keys(hidden).length > 0 ? statusIconWidth : 0;
                    for (const it of items)
                        rest += hidden[it.key] === true ? 0 : it.width;
                    if (ClockFormat.dateFits(Settings.menubarClockDate, clockForms[i], hidden, rest, statusAvailable))
                        return i;
                }
                return clockForms.length - 1;
            }
            readonly property string clockForm: clockForms[clockFormAt]
            readonly property var statusItems: statusList(clockWidths[clockFormAt])
            function statusList(clockWidth: real): var {
                const list = [];
                // "Answer ready" goes before anything else (docs/specs/jose.md): José's symbol and its line say it too.
                if (showJose && joseButton.ready)
                    list.push({key: "joseready", width: joseReady.implicitWidth + Tokens.spacingXs, optional: true});
                // The named desktop, leftmost: it gives way first when the bar is crowded (the app's menus keep their room).
                if (win.desktopLabel !== "" && Settings.menubarShowDesktop)
                    list.push({key: "desktop", width: desktopButton.implicitWidth, optional: true});
                const trays = Settings.menubarShowTrayItems ? TrayHost.items : [];
                for (let i = 0; i < trays.length; i++)
                    list.push({key: "tray" + i, width: statusIconWidth, optional: true});
                const holding = OngoingLogic.holding(ongoingItems);
                for (let i = 0; i < ongoingItems.length; i++)
                    list.push({key: "ongoing" + ongoingItems[i].id, width: ongoingWidth(ongoingItems[i]), optional: !holding.includes(ongoingItems[i])});
                if (Settings.menubarShowScreenCapture)
                    list.push({key: "capture", width: statusIconWidth, optional: true});
                if (showNowPlaying)
                    list.push({key: "nowplaying", width: statusIconWidth, optional: true});
                if (showAgentUsage)
                    list.push({key: "agentusage", width: statusIconWidth, optional: true});
                if (showSystemStats)
                    list.push({key: "systemstats", width: systemStatsButton.implicitWidth, optional: true});
                if (showWorldClock)
                    list.push({key: "worldclock", width: statusIconWidth, optional: true});
                if (showRecording)
                    list.push({key: "recording", width: recordingButton.implicitWidth, optional: false});
                if (showScreenShare)
                    list.push({key: "screenshare", width: statusIconWidth, optional: false});
                if (showInputUse)
                    list.push({key: "inputuse", width: inputUseButton.implicitWidth, optional: false});
                if (showStayAwake)
                    list.push({key: "stayawake", width: statusIconWidth, optional: false});
                if (showSecurityDown)
                    list.push({key: "security", width: securityButton.implicitWidth, optional: false});
                list.push({key: "system", width: (showCalm ? calmButton.implicitWidth : 0) + (StickyKeys.holding ? heldKeysButton.implicitWidth : 0) + (showInput ? inputButton.implicitWidth : 0) + (Settings.menubarShowWifi ? networkButton.implicitWidth : 0) + (Settings.menubarShowSound ? volumeButton.implicitWidth : 0) + (showBattery ? batteryButton.implicitWidth : 0), optional: false});

                if (showJose)
                    list.push({key: "jose", width: statusIconWidth, optional: false});
                if (Settings.menubarShowSearch)
                    list.push({key: "search", width: statusIconWidth, optional: true});
                list.push({key: "core", width: ccButton.implicitWidth + clockPadding + missedWidth + clockWidth, optional: false});
                return list;
            }
            // Width of the status items that never give way (system items, Quick Settings, clock without its date: the
            // narrowest, so the application name's room never depends on the date decision).
            readonly property real statusMandatoryShortWidth: {
                const items = statusList(clockShortWidth);
                let sum = 0;
                for (let i = 0; i < items.length; i++) {
                    if (!items[i].optional)
                        sum += items[i].width;
                }
                return sum;
            }
            // Room for the application name and the app's own menus: the bar minus the insets, the fixed titles and the
            // mandatory status items.
            readonly property real titlesRoom: Math.max(0, win.width - (Tokens.menubarInsetLeft - Tokens.menubarItemPadding) - (Tokens.menubarInsetRight - Tokens.menubarItemPadding)
                - systemButton.implicitWidth - (hasFileMenu ? fileButton.implicitWidth : 0) - (showWindowTitle ? windowButton.implicitWidth : 0)
                - 2 * Tokens.menubarItemPadding - statusMandatoryShortWidth - 2 * Tokens.menubarItemPadding)
            // The widths of the app's own menu titles, in the app's order.
            readonly property var bridgeWidths: {
                const out = [];
                for (let i = 0; i < bridgeRepeater.count; i++) {
                    const b = bridgeRepeater.itemAt(i);
                    out.push(b ? b.implicitWidth : 0);
                }
                if (helpRepeater.count > 0) {
                    const help = helpRepeater.itemAt(0);
                    out.push(help ? help.implicitWidth : 0);
                }
                return out;
            }
            // Some of the app's menus do not fit beside the whole name: the overflow title then keeps its room.
            readonly property bool bridgeCrowded: bridgeWidths.reduce((sum, w) => sum + w, appTitle.implicitWidth) > titlesRoom
            // Room for the application name: the name keeps its own room first (it only elides when even the shell's menus and
            // the overflow title leave it none).
            readonly property real appTitleMax: Math.max(0, titlesRoom - (bridgeCrowded ? overflowButton.implicitWidth : 0))
            // The app's own menus that fit (UI audit 2026-11-05 U15, 2026-12-09 § 10.2): after the application name, in the
            // app's order, as long as they end before the status items that never give way; the trailing ones that would run
            // under them go into the overflow menu (the » title, StatusLogic.menusShown), which keeps them in the keyboard cycle.
            readonly property var bridgeLayout: Logic.menusShown(titlesRoom - appTitle.width, bridgeWidths, overflowButton.implicitWidth)
            readonly property int bridgeShown: bridgeLayout.shown
            // The titles the overflow menu holds: [{dbusId, title, enabled}].
            readonly property var bridgeHidden: bridgeLayout.overflow ? bridgeMenus.slice(bridgeShown) : []
            readonly property real statusAvailable: win.width - (Tokens.menubarInsetRight - Tokens.menubarItemPadding) - (leftRow.x + leftRow.width) - Tokens.menubarItemPadding
            readonly property var hiddenStatus: Logic.hiddenItems(statusAvailable, statusItems, 0, statusIconWidth)
            // The status items that have no room (A11-45: they vanished with no way back): the overflow item at the left of the status
            // area holds them, in the bar's order, each with its picture, its name and what a click on it does (StatusMoreMenu).
            readonly property var moreStatus: {
                const out = [];
                const hidden = hiddenStatus;
                if (hidden.desktop)
                    out.push({text: win.desktopLabel, iconName: "desktop", run: () => Shortcuts.deliver({target: "overview", fn: "toggle", args: []})});
                const trays = Settings.menubarShowTrayItems ? TrayHost.items : [];
                for (let i = 0; i < trays.length; i++) {
                    if (hidden["tray" + i])
                        out.push({text: Logic.accessibleName(trays[i]), tray: trays[i]});
                }
                for (const it of ongoingItems) {
                    if (hidden["ongoing" + it.id])
                        out.push({text: win.ongoingName(it), detail: win.ongoingText(it), iconName: OngoingLogic.symbolOf(it.kind), run: () => win.openOngoingAt(moreButton, it.id)});
                }
                if (hidden.capture)
                    out.push({text: qsTr("Screen Capture"), iconName: "capture-selection", run: () => root.captureRequested(win.outputName)});
                if (hidden.nowplaying)
                    out.push({text: Media.title !== "" ? qsTr("Now Playing: %1").arg(Media.title) : qsTr("Now Playing"), iconName: "now-playing", run: () => win.openFor("nowplaying", moreButton, "right", {})});
                if (hidden.agentusage)
                    out.push({text: qsTr("Agent Usage"), iconName: "gauge", run: () => win.openFor("agentusage", moreButton, "right", {})});
                if (hidden.systemstats)
                    out.push({text: qsTr("System Stats"), iconName: "chart-line", run: () => win.openFor("systemstats", moreButton, "right", {})});
                if (hidden.worldclock)
                    out.push({text: qsTr("World Clock"), iconName: "globe", run: () => win.openFor("worldclock", moreButton, "right", {})});
                if (hidden.search)
                    out.push({text: qsTranslate("MenuBar", "Search"), iconName: "search", run: () => root.searchRequested()});
                return out;
            }
            onMoreStatusChanged: {
                if (moreStatus.length === 0 && isOpen("statusmore"))
                    Qt.callLater(Popups.close);
            }
            // The overflow menu has something to open: one of the hidden titles is enabled.
            readonly property bool overflowEnabled: bridgeHidden.some(m => m.enabled)
            readonly property bool hasBattery: !VisualFixtures.active && battery !== null && battery.isPresent && battery.isLaptopBattery
            // Settings > Menu Bar: which system items the bar shows (Focus only while it is on, as before).
            readonly property bool showBattery: hasBattery && Settings.menubarShowBattery
            readonly property bool showCalm: Notifications.calm && Settings.menubarShowCalm
            readonly property bool showJose: Settings.menubarShowJose

            // SingleMainWindow of the app's desktop entry decides whether File has New Window.
            onShownAppIdChanged: {
                // The app is gone: its open app menu would act on nothing.
                if (shownAppId === "" && ["app", "appfile", "appwindow", "appbridge"].indexOf(Popups.kind) >= 0 && Popups.screenName === (win.screen ? win.screen.name : ""))
                    Qt.callLater(Popups.close);
                const entry = shownAppId !== "" ? Apps.lookup(shownAppId) : null;
                if (entry)
                    AppMenus.probe(entry.id);
            }

            Connections {
                target: Compositor

                function onFrontAppIdChanged(): void {
                    if (Compositor.frontAppId !== "")
                        win.lastAppId = Compositor.frontAppId;
                }
            }

            // Forget the remembered app once its last window is gone. Deferred: writing lastAppId from this
            // handler would re-enter the lastAppAlive binding (binding loop).
            onLastAppAliveChanged: {
                if (!lastAppAlive && lastAppId !== "")
                    Qt.callLater(() => {
                        if (!win.lastAppAlive)
                            win.lastAppId = "";
                    });
            }

            // The app's menus went away (window closed, app quit, bridge gone): an open one would act on nothing.
            onBridgeMenusChanged: {
                if (bridgeMenus.length === 0 && isOpen("appbridge"))
                    Qt.callLater(Popups.close);
            }

            // Auto-hide (setting "Automatically hide and show the menu bar", BarHide.js): the Dock's state machine (AutoHide.js) per
            // output. The bar window keeps its size; only the content slides, and only the edge strip takes input while it is
            // away. Over a full-screen window it sits on the overlay layer (Hyprland draws full-screen windows above the top layer).
            readonly property string hideMode: BarHide.normalize(Settings.menubarForScreen(win.outputName).autoHide)
            readonly property bool fullscreen: Compositor.fullscreenOn(win.outputName, Compositor.topologyRevision)
            readonly property bool autoHides: BarHide.hides(hideMode, fullscreen)
            property var hideMachine: AutoHide.create()
            // Over a full-screen window the bar comes and goes with that window's titlebar the plugin reveals at the top edge
            // (ADR-0036 D65): in view at once while it is revealed, and leaving with it without the grace.
            readonly property bool titlebarRevealed: fullscreen && Compositor.titlebarRevealedOn(win.outputName)
            onTitlebarRevealedChanged: {
                if (!titlebarRevealed)
                    Qt.callLater(win.leaveWithTitlebar);
            }
            function leaveWithTitlebar(): void {
                if (!win.titlebarRevealed)
                    win.hideMachine = AutoHide.leaveNow(win.hideMachine, win.hideInhibitors, win.autoHides);
            }
            // A menu of this bar open, or its keyboard focus ring (or Notification Center from the clock) keeps it in view; the
            // pointer on the bar or its edge strip too; a revealed full-screen titlebar below it too.
            readonly property var hideInhibitors: ({
                    pointer: winHover.hovered,
                    popup: win.barPopup || navButton !== null || (Notifications.centerOpen && Notifications.centerScreen === (win.screen ? win.screen.name : "")),
                    forced: titlebarRevealed
                })
            readonly property var hideTiming: ({
                    hideGrace: Tokens.menubarHideGrace,
                    hideDuration: Appearance.duration(Tokens.menubarHideDuration),
                    revealDwell: Tokens.menubarRevealDwell,
                    revealDuration: Appearance.duration(Tokens.menubarRevealDuration)
                })
            readonly property bool away: autoHides && hideMachine.state === "hidden" && !AutoHide.forcing(hideInhibitors)
            // Under Reduce Motion the bar does not slide: it fades within motion.reducedMax where it stands (cahier des charges
            // R-7.3; it was cut at once), as the Dock does.
            readonly property real slideY: Appearance.reduceMotion ? (hideMachine.visible > 0 ? 0 : -Tokens.menubarHeight) : BarHide.slideOffset(Tokens.menubarHeight, AutoHide.ease(hideMachine.visible))
            readonly property real hideFade: Appearance.reduceMotion ? AutoHide.ease(hideMachine.visible) : 1
            // The screen-sharing, microphone and camera indicators stay in view when the bar goes (ADR-0035 7-14): over a full-screen window, or on the
            // desktop with a bar that hides there, its own piece of the band at the bar's right end comes as the bar leaves and
            // goes as it comes back with its status item, so the privacy indicator stays in view over a full-screen app.
            readonly property real pinnedShareOpacity: BarHide.pinnedIndicatorOpacity(showScreenShare || showInputUse, AutoHide.ease(hideMachine.visible))

            // The Now Playing item went away (player closed, switched off in Settings): its open popover would act on nothing.
            onShowNowPlayingChanged: {
                if (!showNowPlaying && isOpen("nowplaying"))
                    Qt.callLater(Popups.close);
            }
            Timer {
                id: worldClockPlaced
                interval: Tokens.motionFast
                onTriggered: {
                    if (win.showWorldClock)
                        win.popup("worldclock");
                }
            }
            // World Clock switched off in Settings: its open popover goes with it.
            onShowWorldClockChanged: {
                if (!showWorldClock && isOpen("worldclock"))
                    Qt.callLater(Popups.close);
            }
            // System Stats switched off in Settings: its open popover goes with it.
            onShowSystemStatsChanged: {
                if (!showSystemStats && isOpen("systemstats"))
                    Qt.callLater(Popups.close);
            }

            // Agent Usage went away (its last record went, switched off in Settings): its open popover would list nothing.
            onShowAgentUsageChanged: {
                if (!showAgentUsage && isOpen("agentusage"))
                    Qt.callLater(Popups.close);
            }

            // The input sources went down to one (Settings, or the keyboard list changed): the open Input menu would list one.
            onShowInputChanged: {
                if (!showInput && isOpen("input"))
                    Qt.callLater(Popups.close);
            }

            onShowInputUseChanged: {
                if (!showInputUse && isOpen("inputuse"))
                    Qt.callLater(Popups.close);
            }

            // The last share ended: its open menu would list nothing.
            onShowScreenShareChanged: {
                if (!showScreenShare && isOpen("screenshare"))
                    Qt.callLater(Popups.close);
            }

            // The security process publishes no lock state (LockClient.downNoticed): the desktop reads locked meanwhile, and the
            // bar says why (stability audit of 2026-12-30, ST-L07). Only while the session does read locked: a harness without
            // the shell's wiring counts as unlocked (SessionState), and LockClient is then not even made.
            readonly property bool showSecurityDown: SessionState.locked && LockClient.downNoticed
            readonly property bool securityTryNow: showSecurityDown && LockClient.canTryNow
            // Stay Awake ended (its time, a lock, a low battery): its open menu would turn nothing off.
            readonly property bool showStayAwake: StayAwake.on
            onShowStayAwakeChanged: {
                if (!showStayAwake && isOpen("stayawake"))
                    Qt.callLater(Popups.close);
            }

            function isOpen(kind: string): bool {
                return Popups.kind === kind && Popups.screenName === (win.screen ? win.screen.name : "");
            }

            // Menu tracking: while one of this bar's menus is open, moving onto another title or status item opens
            // its menu without a click. The clock (the Feed) and Calm's indicator are not menus.
            readonly property var trackedKinds: ["system", "app", "appfile", "appwindow", "appbridge", "network", "volume", "battery", "controlcenter", "tray", "ongoing", "nowplaying", "agentusage", "systemstats", "worldclock", "jose", "screenshare", "inputuse", "stayawake", "statusmore", "input"]
            // A popup of this bar's kinds is open on this output. Menus follow the pointer across the bar (tracking);
            // panels stay open until a click outside, Esc or a click on another item (StatusLogic.hoverTracks).
            readonly property bool barPopup: Popups.active && Popups.screenName === win.outputName && trackedKinds.indexOf(Popups.kind) >= 0
            readonly property bool tracking: win.barPopup && Logic.hoverTracks(Popups.kind)


            function hoverSwitch(kind: string): void {
                if (win.tracking && Popups.kind !== kind)
                    win.popup(kind);
            }

            function hoverSwitchBridge(button: Item, menu: var): void {
                if (win.tracking && !(Popups.kind === "appbridge" && Popups.data.dbusId === menu.dbusId))
                    win.openBridge(button, menu);
            }

            function hoverSwitchOverflow(button: Item): void {
                if (win.tracking && !(Popups.kind === "appbridge" && Popups.data.overflow === true))
                    win.openOverflow(button);
            }

            function hoverSwitchOngoing(button: Item): void {
                if (win.tracking && !(Popups.kind === "ongoing" && Popups.data.id === button.ongoingId))
                    win.openOngoing(button);
            }

            // Opens (or closes, if it is open) an ongoing activity's popover, aligned to the right edge of its item (ADR-0052), a
            // tail's height under the bar: the popover's tail (Popover, docs/design-system.md section 12.10) rises from its top
            // edge to the bar's foot under the item's centre (`tipX`).
            function openOngoing(button: Item): void {
                if (isOpen("ongoing") && Popups.data.id === button.ongoingId)
                    Popups.close();
                else
                    win.openOngoingAt(button, button.ongoingId);
            }

            // The popover of activity `id` under `button`: its own item, or the status overflow that holds it.
            function openOngoingAt(button: Item, id: string): void {
                const x = button.mapToItem(null, button.width, 0).x;
                const tipX = button.mapToItem(null, button.width / 2, 0).x;
                Popups.open("ongoing", (win.screen ? win.screen.name : ""), x, Tokens.menubarHeight + Tokens.popoverTailHeight, "right", {id: id, tipX: tipX});
            }

            function hoverSwitchTray(button: Item, item: var): void {
                if (item && win.tracking && !(Popups.kind === "tray" && Popups.data.item === item))
                    win.openTray(button, item);
            }

            // Opens (or closes, if it is open) a status item's own menu, aligned to the right edge of its button.
            function openTray(button: Item, item: var): void {
                if (isOpen("tray") && Popups.data.item === item) {
                    Popups.close();
                    return;
                }
                const x = button.mapToItem(null, button.width, 0).x;
                Popups.open("tray", (win.screen ? win.screen.name : ""), x, Tokens.menubarHeight, "right", {item: item, source: win.sourceOf(button)});
            }

            // Left titles that open a menu, in bar order: [{kind, button, menu}] (menu: the bridge entry, else null). A title past
            // the bar's room is hidden and reached through the overflow title (StatusLogic.cycleTitles).
            function menuTitles(): var {
                const kids = leftRow.children;
                const titles = [];
                let bridge = 0;
                for (let i = 0; i < kids.length; i++) {
                    const name = kids[i].objectName;
                    const menu = name.indexOf("menubar-bridge:") === 0 ? win.bridgeMenus[bridge++] : null;
                    titles.push({name: name, visible: kids[i].visible, enabled: menu ? menu.enabled : name === "menubar-overflow" ? win.overflowEnabled : true});
                }
                return Logic.cycleTitles(titles).map(t => ({kind: t.kind, button: kids[t.at], menu: t.bridge >= 0 ? win.bridgeMenus[t.bridge] : null}));
            }

            // Every item the keyboard cycle reaches, in bar order (R-8.3, the UI audit of 2026-12-09, T6): the left titles, then
            // every status item in view, the named desktop, third-party tray items, Search, Calm and the clock included. An item
            // that opens no menu is kind "button": the cycle puts the focus ring on it and Return acts (focusEntry, activateFocused).
            function navEntries(): var {
                const out = win.menuTitles();
                const kids = rightRow.children;
                for (let i = 0; i < kids.length; i++) {
                    const k = kids[i] as BarButton;
                    if (!k || !k.visible)
                        continue;
                    if (!k.opensMenu)
                        out.push({kind: "button", button: k, menu: null});
                    else if (k.objectName === "menubar-tray")
                        out.push({kind: "tray", button: k, menu: null});
                    else if (k.objectName === "menubar-ongoing")
                        out.push({kind: "ongoing", button: k, menu: null});
                    else if (k.menuKind !== "")
                        out.push({kind: k.menuKind, button: k, menu: null});
                }
                return out;
            }

            // The bar item the keyboard's focus ring is on while no menu is open (popup kind "barnav", drawn by the overlay as a
            // key holder: shell/overlay/BarNav.qml), null otherwise.
            readonly property Item navButton: Popups.kind === "barnav" && Popups.screenName === win.barScreenName && Popups.data.button ? Popups.data.button : null

            // Puts the focus ring on an item of the cycle, with no menu open: the overlay holds the keyboard for the bar.
            function focusEntry(t: var): void {
                const x = t.button.mapToItem(null, 0, 0).x;
                Popups.open("barnav", win.barScreenName, x, Tokens.menubarHeight, "left", {button: t.button});
            }

            // Down, Return or Space on the item the ring is on: its menu opens; an item that opens none acts (the named desktop
            // opens the Overview, Search toggles Search, the clock opens the Feed) and the bar lets the keyboard go.
            function activateFocused(): void {
                const b = win.navButton;
                if (!b) {
                    Popups.close();
                    return;
                }
                const all = win.navEntries();
                for (let i = 0; i < all.length; i++) {
                    if (all[i].button === b && all[i].kind !== "button") {
                        win.openEntry(all[i]);
                        return;
                    }
                }
                Popups.close();
                (b as BarButton).activated();
            }

            // Ctrl+F2's bar mode without a menu (IPC `menubar open focus`): the ring on the first item, the Grassfield mark.
            function focusFirst(): void {
                const all = win.navEntries();
                if (all.length > 0)
                    win.focusEntry(all[0]);
            }

            readonly property var popupKindOf: ({system: "system", app: "app", bridge: "appbridge", overflow: "appbridge", file: "appfile", window: "appwindow"})

            function isEntryOpen(t: var): bool {
                const popupKind = win.popupKindOf[t.kind] !== undefined ? win.popupKindOf[t.kind] : t.kind;
                if (popupKind !== Popups.kind)
                    return false;
                if (t.kind === "overflow")
                    return Popups.data.overflow === true;
                if (t.menu)
                    return Popups.data.dbusId === t.menu.dbusId;
                if (t.kind === "tray")
                    return Popups.data.item === t.button.item;
                if (t.kind === "ongoing")
                    return Popups.data.id === t.button.ongoingId;
                return true;
            }

            function openEntry(t: var): void {
                if (t.kind === "overflow")
                    win.openOverflow(t.button);
                else if (t.menu)
                    win.openBridge(t.button, t.menu);
                else if (t.kind === "tray")
                    win.openTray(t.button, t.button.item);
                else if (t.kind === "ongoing")
                    win.openOngoing(t.button);
                else
                    win.popup(t.kind === "file" ? "appfile" : t.kind === "window" ? "appwindow" : t.kind);
            }

            // Left/Right: the previous or next item of the bar, wrapping around (StatusLogic.cycleStep). From an open menu, the next
            // item's menu opens, or the ring goes to an item that opens none; with the ring shown, the ring moves.
            function stepMenu(direction: int): void {
                const all = win.navEntries();
                const ring = win.navButton;
                let at = -1;
                for (let i = 0; i < all.length; i++) {
                    if (ring ? all[i].button === ring : win.isEntryOpen(all[i]))
                        at = i;
                }
                const step = Logic.cycleStep(all.map(t => t.kind !== "button"), at, direction, ring === null);
                if (!step)
                    return;
                if (step.action === "open")
                    win.openEntry(all[step.at]);
                else
                    win.focusEntry(all[step.at]);
            }

            // Ctrl+F8 ("move focus to the status menus"): the first status item's menu; no status menu: nothing.
            function openFirstStatus(): void {
                const all = win.navEntries();
                for (let i = 0; i < all.length; i++) {
                    if (["input", "network", "volume", "battery", "controlcenter", "nowplaying", "agentusage", "systemstats", "worldclock", "jose", "screenshare", "inputuse", "stayawake", "statusmore", "tray", "ongoing"].indexOf(all[i].kind) >= 0) {

                        win.openEntry(all[i]);
                        return;
                    }
                }
            }

            Connections {
                target: Popups

                function onMenuStepRequested(screen: string, direction: int): void {
                    if (screen === (win.screen ? win.screen.name : ""))
                        win.stepMenu(direction);
                }
            }

            // The bar button under x (output coordinates), null for none.
            function buttonAt(x: real): BarButton {
                const rows = [leftRow, rightRow];
                for (let r = 0; r < rows.length; r++) {
                    const kids = rows[r].children;
                    for (let i = 0; i < kids.length; i++) {
                        const k = kids[i] as BarButton;
                        if (!k || !k.visible)
                            continue;
                        const left = k.mapToItem(null, 0, 0).x;
                        if (x >= left && x < left + k.width)
                            return k;
                    }
                }
                return null;
            }

            // The overlay's share of the bar strip while a popup is open (Popups.bars): moving onto a menu item switches to
            // its menu; a press acts like a click on that item (the open one closes, another opens), and a press on the
            // clock, Calm's item or empty bar closes the open menu first.
            function trackAt(x: real): void {
                const b = win.buttonAt(x);
                if (b && b.opensMenu)
                    b.entered();
            }

            function pressAt(x: real, button: string): void {
                const b = win.buttonAt(x);
                if (!b || !b.opensMenu)
                    Popups.close();
                if (!b)
                    return;
                if (button === "right" || button === "middle")
                    b.auxPressed(button);
                else
                    b.activated();
            }

            // The entrance's key for this output, taken once (the screen is gone when a removed output destroys the window).
            property string entranceKey: ""
            // The output's name, taken once for the same reason.
            property string barScreenName: ""
            Component.onCompleted: {
                win.barScreenName = win.screen.name;
                Popups.registerBar(win.screen.name, win);
                win.entranceKey = "menubar:" + win.screen.name;
                Entrance.expect(win.entranceKey);
                if (win.barFinal)
                    win.settleBar();
                if (win.entered)
                    Journal.shown("menubar", win.screen.name);
            }
            Component.onDestruction: {
                Popups.unregisterBar(win.barScreenName, win);
                // A button of this bar still down (the output went mid-press): no release will come to clear the flag, and
                // the next popups would map without the keyboard.
                if (menuDrag.active)
                    Popups.pointerHeld = false;
                if (win.entered)
                    Journal.hidden("menubar", win.barScreenName);
                else
                    Entrance.forget(win.entranceKey);
            }

            // ---- the entrance (ADR-0040 step 6, ID-20, ID-5, ID-6) ----
            // The bar's content is final once the settings are read (or the wait for them is over: Entrance.settingsFinal); its
            // auto-hide then starts where it will rest (hidden when it hides, as the Dock's), instead of showing and sliding
            // away. It appears with the Dock and the desktop icons in one fade (Entrance.revealed, session.revealMs).
            readonly property bool barFinal: Entrance.settingsFinal
            onBarFinalChanged: {
                if (barFinal)
                    win.settleBar();
            }
            function settleBar(): void {
                win.hideMachine = AutoHide.initial(win.autoHides);
                Entrance.ready(win.entranceKey);
            }
            readonly property bool entered: Entrance.revealed
            onEnteredChanged: {
                if (!entered)
                    return;
                // What it rests in now: the settings or the full-screen state may have changed since settleBar (review of
                // 3a5e1b80: slow settings, a restart over a full-screen window).
                win.hideMachine = AutoHide.initial(win.autoHides);
                Journal.shown("menubar", win.screen.name);
            }
            onAutoHidesChanged: {
                if (!win.entered && win.barFinal)
                    win.hideMachine = AutoHide.initial(win.autoHides);
            }
            property real entrance: Entrance.revealed ? 1 : 0
            Behavior on entrance {
                NumberAnimation {
                    duration: Appearance.duration(Tokens.sessionRevealMs)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curve
                }
            }

            // The bar button a menu or a popover sprouts from (owner decision Q-54): its rectangle in the bar's coordinates, which
            // are its output's (Popups' payload `source`, read by the Overlay's SproutScale).
            function sourceOf(button: Item): var {
                const p = button.mapToItem(null, 0, 0);
                return {x: p.x, y: p.y, w: button.width, h: button.height};
            }

            // Opens a popup under (left) or aligned to the right edge of (right) a bar button; it sprouts from the button.
            function openFor(kind: string, button: Item, alignment: string, payload: var): void {
                const x = button.mapToItem(null, alignment === "right" ? button.width : 0, 0).x;
                Popups.toggle(kind, (win.screen ? win.screen.name : ""), x, Tokens.menubarHeight, alignment, Object.assign({}, payload, {source: win.sourceOf(button)}));
            }

            // Opens (or closes, if it is open) one of the app's own menus under its title.
            function openBridge(button: Item, menu: var): void {
                if (!menu.enabled)
                    return;
                if (isOpen("appbridge") && Popups.data.dbusId === menu.dbusId) {
                    Popups.close();
                    return;
                }
                const x = button.mapToItem(null, 0, 0).x;
                Popups.open("appbridge", (win.screen ? win.screen.name : ""), x, Tokens.menubarHeight, "left", {dbusId: menu.dbusId, window: MenuBridge.window, title: menu.title, source: win.sourceOf(button), windowMenuId: win.ownWindowId, appId: win.shownAppId});
                MenuBridge.aboutToShow(menu.dbusId);
            }

            // The app's own Window menu, under its title or among the overflow's.
            function openOwnWindowMenu(): void {
                const button = win.ownWindowAt >= 0 && win.ownWindowAt < win.bridgeShown ? bridgeRepeater.itemAt(win.ownWindowAt) as Item : null;
                if (button)
                    win.openBridge(button, win.bridgeMenus[win.ownWindowAt]);
                else if (win.ownWindowAt >= 0)
                    win.openOverflow(overflowButton);
            }

            // The overflow menu (UI audit 2026-12-09 § 10.2): opens (or closes, if it is open) under the » title, with the titles the
            // bar had no room for; each one's menu is a submenu there. The application hears about-to-show for each, as when its
            // title opens its menu.
            function openOverflow(button: Item): void {
                if (isOpen("appbridge") && Popups.data.overflow === true) {
                    Popups.close();
                    return;
                }
                const hidden = win.bridgeHidden.slice();
                if (hidden.length === 0)
                    return;
                const x = button.mapToItem(null, 0, 0).x;
                Popups.open("appbridge", (win.screen ? win.screen.name : ""), x, Tokens.menubarHeight, "left", {dbusId: -1, overflow: true, window: MenuBridge.window, title: "", menus: hidden, source: win.sourceOf(button), windowMenuId: win.ownWindowId, appId: win.shownAppId});
                for (let i = 0; i < hidden.length; i++) {
                    if (hidden[i].enabled)
                        MenuBridge.aboutToShow(hidden[i].dbusId);
                }
            }

            // Left titles in output coordinates (test hook): [{kind, title, x, y, w, h}], kind app|bridge|overflow|file|window.
            function titleRects(): var {
                const out = [];
                const kids = leftRow.children;
                for (let i = 0; i < kids.length; i++) {
                    const k = kids[i];
                    const name = k.objectName;
                    if (!k.visible || name.indexOf("menubar-") !== 0)
                        continue;
                    const p = k.mapToItem(null, 0, 0);
                    const sep = name.indexOf(":");
                    out.push({kind: sep < 0 ? name.slice(8) : name.slice(8, sep), title: sep < 0 ? "" : name.slice(sep + 1), x: Math.round(p.x), y: Math.round(p.y), w: Math.round(k.width), h: Math.round(k.height)});
                }
                return out;
            }

            // Visible status buttons in output coordinates (test hook): [{name, x, w}] left to right, and the right edge of the
            // application menus (`menusRight`), to check that the two never overlap.
            function statusRects(): var {
                const out = [];
                const kids = rightRow.children;
                for (let i = 0; i < kids.length; i++) {
                    const k = kids[i] as BarButton;
                    if (!k || !k.visible)
                        continue;
                    out.push({name: k.accessibleName, x: Math.round(k.mapToItem(null, 0, 0).x), w: Math.round(k.width)});
                }
                return out;
            }

            function menusRight(): real {
                return Math.round(leftRow.mapToItem(null, leftRow.width, 0).x);
            }

            function popup(kind: string): void {
                switch (kind) {
                case "status":
                    win.openFirstStatus();
                    break;
                case "focus":
                    win.focusFirst();
                    break;
                case "system":
                    openFor("system", systemButton, "left", {});
                    break;
                case "app":
                    openFor("app", appButton, "left", {appId: win.shownAppId});
                    break;
                case "appfile":
                    openFor("appfile", fileButton, "left", {appId: win.shownAppId});
                    break;
                case "appwindow":
                    if (win.showWindowTitle)
                        openFor("appwindow", windowButton, "left", {appId: win.shownAppId});
                    else
                        win.openOwnWindowMenu();
                    break;
                case "network":
                    if (Settings.menubarShowWifi)
                        openFor("network", networkButton, "right", {});
                    break;
                case "volume":
                    if (Settings.menubarShowSound)
                        openFor("volume", volumeButton, "right", {});
                    break;
                case "battery":
                    if (win.showBattery)
                        openFor("battery", batteryButton, "right", {});
                    break;
                case "controlcenter":
                    openFor("controlcenter", ccButton, "right", {});
                    break;
                case "nowplaying":
                    if (win.showNowPlaying)
                        openFor("nowplaying", nowPlayingButton, "right", {});
                    break;
                case "agentusage":
                    if (win.showAgentUsage)
                        openFor("agentusage", win.hiddenStatus.agentusage ? moreButton : agentUsageButton, "right", {});
                    break;
                case "worldclock":
                    // Asked by Search while the item is off: it comes to the bar, then opens once it has its place.
                    if (!win.showWorldClock) {
                        Settings.setMenubarShowWorldClock(true);
                        worldClockPlaced.restart();
                    } else {
                        openFor("worldclock", win.hiddenStatus.worldclock ? moreButton : worldClockButton, "right", {});
                    }
                    break;
                case "jose":
                    // At the same place with no name in the bar, or with the bar away.
                    if (win.showJose)
                        openFor("jose", joseButton, "right", {});
                    else
                        Popups.open("jose", win.barScreenName, win.width - Tokens.panelPopupMargin, Tokens.menubarHeight, "right", {});
                    break;
                case "systemstats":
                    if (win.showSystemStats)
                        openFor("systemstats", win.hiddenStatus.systemstats ? moreButton : systemStatsButton, "right", {});
                    break;
                case "screenshare":
                    if (win.showScreenShare)
                        openFor("screenshare", screenShareButton, "right", {});
                    break;
                case "statusmore":
                    if (win.moreStatus.length > 0)
                        openFor("statusmore", moreButton, "right", {items: win.moreStatus});
                    break;
                case "inputuse":
                    if (win.showInputUse)
                        openFor("inputuse", inputUseButton, "right", {});
                    break;
                case "stayawake":
                    if (win.showStayAwake)
                        openFor("stayawake", stayAwakeButton, "right", {});

                    break;
                case "input":
                    if (win.showInput)
                        openFor("input", inputButton, "right", {});
                    break;
                }
            }

            screen: modelData
            anchors {
                top: true
                left: true
                right: true
            }
            implicitHeight: Tokens.menubarHeight
            // Only a bar that is on the desktop in its mode reserves space, constantly: reveal and hide never reflow windows.
            exclusiveZone: BarHide.reservesSpace(hideMode) ? Tokens.menubarHeight : 0
            color: "transparent"
            // Never the keyboard: hovering or starting must never take it from the focused window, and while one of this
            // bar's menus is open its popup holds it (Exclusive, shell/overlay; CTRL+F2 opens the system menu that way).
            // An OnDemand bar took the keyboard as a menu closed with the pointer resting on the bar (Hyprland gives an
            // on-demand layer under the pointer the keyboard when it refocuses), so the window it still counted active lost
            // its keys (tests/compositor/click_focus.sh).
            focusable: false
            WlrLayershell.layer: BarHide.overlayLayer(win.fullscreen) ? WlrLayer.Overlay : WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "grassfield-menubar"
            // Quickshell qmltypes name this property's type PendingRegion/FileViewAdapter without exporting it (metadata quirk).
            // qmllint disable missing-type
            // The band while any of it is in view, the indicator's piece while it shows (ADR-0035 7-14), both during the slide; the
            // band not before the entrance (a blurred strip under an invisible band would show the bar in two steps, review of 3a5e1b80),
            // and from the entrance's middle on, when the band's tint carries it (owner decision Q-47; UI audit of 2026-12-12, C3).
            BackgroundEffect.blurRegion: win.entered && Appearance.blurShown(win.entrance) && win.bandBlurred ? (win.pinnedBlurred ? bandAndPinnedRegion : blurRegion) : (win.pinnedBlurred ? pinnedRegion : null)
            // The bar, or only the top edge strip while it is away.
            mask: Region {
                item: hitItem
            }
            // qmllint enable missing-type

            readonly property bool bandBlurred: win.showBackground && material.blurActive && win.hideMachine.visible > 0
            readonly property bool pinnedBlurred: pinnedShare.visible && pinnedShare.blurActive

            Region {
                id: blurRegion
                item: material
                radius: material.radius
            }

            Region {
                id: pinnedRegion
                item: pinnedShare
                radius: pinnedShare.radius
            }

            Region {
                id: bandAndPinnedRegion
                item: material
                radius: material.radius

                Region {
                    item: pinnedShare
                    radius: pinnedShare.radius
                }
            }

            Item {
                id: hitItem
                width: win.width
                // No input before the entrance: nothing of the bar is visible yet.
                height: win.entered ? BarHide.inputHeight(Tokens.menubarHeight, Tokens.menubarRevealZone, win.away) : 0
            }

            // The menu bar window is mapped for the whole session: it hosts the idle reads of the icon shapes (the first output's
            // bar only), so that the Apps panel opens with every icon's shape known (PERF-01).
            IconShapePrewarm {
                sources: Screens.list.length > 0 && win.screen && Screens.list[0].name === (win.screen ? win.screen.name : "") ? Apps.listedIconSources : []
            }

            // And the pictures of the first opening of the Switcher, Search and Apps, decoded ahead once the session is usable
            // (UI audit of 2026-12-12, M8; IconDecodePrewarm): the apps with a window, the recently opened apps, the Apps
            // panel's first screen. The first output's bar only.
            IconDecodePrewarm {
                readonly property bool host: Screens.list.length > 0 && win.screen !== null && Screens.list[0].name === win.screen.name
                ready: host && Usable.announced
                switcherSources: {
                    if (!host)
                        return [];
                    void Apps.revision;
                    const tops = Compositor.toplevels ? Compositor.toplevels.values : [];
                    const out = [];
                    for (let i = 0; i < tops.length; i++) {
                        const entry = Apps.lookup(tops[i].appId);
                        if (entry)
                            out.push(ThemeIcons.appIcon(entry.icon, "application-x-executable"));
                    }
                    return out;
                }
                searchSources: {
                    if (!host)
                        return [];
                    void Apps.revision;
                    return RecentItems.applications.map(a => Apps.lookup(a.id)).filter(e => !!e).map(e => ThemeIcons.appIcon(e.icon, "application-x-executable"));
                }
                appsSources: host ? Apps.listedIconSources : []
            }

            HoverHandler {
                id: winHover
                onPointChanged: if (hovered)
                    PointerTracker.report(win.screen.name, point.position.x, point.position.y)
            }

            // Press, drag, release: a title opens its menu on the press and the button is still down, so the pointer
            // stays with this window (implicit grab) as it moves down onto the menu. Relay it to the open menu (it highlights
            // the row under the pointer) and, on the release, let it run that row; a release on no row leaves the menu open.
            PointHandler {
                id: menuDrag
                property real lastX: 0
                property real lastY: 0
                acceptedButtons: Qt.LeftButton
                onPointChanged: {
                    lastX = point.scenePosition.x;
                    lastY = point.scenePosition.y;
                    if (active)
                        Popups.trackPointer(win.screen.name, lastX, lastY);
                }
                onActiveChanged: {
                    if (active) {
                        Popups.pointerHeld = true;
                    } else {
                        Popups.releasePointer(win.screen.name, lastX, lastY);
                        Popups.pointerHeld = false;
                    }
                }
            }

            // Frame clock of the auto-hide machine: stops while nothing can change (away and idle, or in view and held).
            FrameAnimation {
                running: AutoHide.active(win.hideMachine, win.hideInhibitors, win.autoHides)
                onTriggered: win.hideMachine = AutoHide.step(win.hideMachine, win.hideInhibitors, win.autoHides, win.hideTiming, Math.min(frameTime * 1000, 100))
            }

            WallClock {
                id: clock
                // One tick a second only while the bar is in view (hidden: the minute tick, right again on the reveal).
                seconds: (Settings.menubarClockShowSeconds || Settings.menubarClockFlashSeparators) && !win.away
            }

            // The clock's widths for the crowding, one for each of its forms, from its text with every digit a 0 (ClockFormat.layoutText,
            // tabular figures): the text, and so the widths and the whole status layout, stay the same from one tick to the next
            // (audit A-21).
            function clockMeasure(at: int): string {
                return at < win.clockForms.length ? ClockFormat.layoutText(win.clockString(win.clockForms[at], false)) : "";
            }

            TextMetrics {
                id: clockMetrics0
                font: clockText.font
                text: win.clockMeasure(0)
            }

            TextMetrics {
                id: clockMetrics1
                font: clockText.font
                text: win.clockMeasure(1)
            }

            TextMetrics {
                id: clockMetrics2
                font: clockText.font
                text: win.clockMeasure(2)
            }

            // With several displays the menu bar of the one that is not active is dimmed (band and content): the active one is the
            // active window's, else the pointer's (owner decision Q-22, Compositor.activeScreenName), never the one a pointer left
            // elsewhere makes Hyprland's focused output. A single output, no active output known, or a bar with one of its menus
            // open (the user is using it) is never dimmed.
            readonly property bool dimmed: Screens.list.length > 1 && Compositor.activeScreenName !== "" && Compositor.activeScreenName !== win.outputName
                && !(Popups.active && Popups.screenName === (win.screen ? win.screen.name : ""))
            property real dimOpacity: win.dimmed ? Tokens.menubarInactiveOpacity : 1

            Behavior on dimOpacity {
                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionFast)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curve
                }
            }

            Material {
                id: material
                y: win.slideY
                width: parent.width
                height: parent.height
                // Dimmed with the bar on a display that is not the active one, but never made see-through under Reduce
                // Transparency (ADR-0039 step 25): the opaque band stays opaque, its content dims. It comes in with the bar.
                opacity: (Appearance.reduceTransparency ? 1 : win.dimOpacity) * win.entrance * win.hideFade
                visible: win.showBackground
                // The band is Mist of the bar class (cahier des charges § 6.1, docs/design-system.md sections 4.3 and 12.5): its density,
                // raised to keep the text at 4.5:1 over the wallpaper strip; the strip under the bar is what lies behind it.
                mistClass: "bar"
                backdropRect: Qt.rect(0, 0, win.width, Tokens.menubarHeight)
                // The band is dark in the dark appearance and follows the strip under it in the light one (BarTone.bandDarkOf);
                // Reduce Transparency keeps the appearance's own Opaque Mist. Its alpha: the band's, else the bar class over the
                // wallpaper under the bar. No dew rim along the screen's top edge; the hairline along the bottom is its edge.
                tintAlphaOverride: win.bandAlpha
                tintColor: win.band ? win.band.tint : Appearance.mistTintOn(win.outputName, Appearance.dark)
                radius: Tokens.radiusMenuBar
                shadowEnabled: false
                highlightEnabled: false
                borderEnabled: false

                // The Mist's matt edge along the bottom only, instead of a full border.
                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                    // One device pixel at every scale (UI audit 2026-11-05 U37).
                    height: material.hairline
                    color: Appearance.withAlpha(material.mistEdgeColor, material.mistEdgeOpacity)
                }
            }

            // Content: drawn straight on the wallpaper unless the user turns the background on (Settings, Menu Bar).
            Item {
                id: barContent
                y: win.slideY
                width: parent.width
                height: parent.height
                opacity: win.dimOpacity * win.entrance * win.hideFade

                    // One of the app's own menus.
                    Component {
                        id: bridgeTitle

                        BarButton {
                            id: bridgeButton
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow

                            required property var modelData

                            // Hidden when it would run under the status items (win.bridgeShown): the overflow title holds
                            // it then (menuTitles skips hidden titles, the overflow menu reaches it).
                            readonly property int place: win.bridgeMenus.findIndex(m => m.dbusId === modelData.dbusId)
                            visible: place >= 0 && place < win.bridgeShown
                            objectName: "menubar-bridge:" + modelData.title
                            accessibleName: qsTr("%1 menu").arg(modelData.title)
                            active: win.isOpen("appbridge") && Popups.data.dbusId === modelData.dbusId
                            onActivated: win.openBridge(bridgeButton, bridgeButton.modelData)
                            opensMenu: true
                            onEntered: win.hoverSwitchBridge(bridgeButton, bridgeButton.modelData)

                            Text {
                                textFormat: Text.PlainText
                                text: bridgeButton.modelData.title
                                color: bridgeButton.modelData.enabled ? win.barText : win.barTextDisabled
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyMenuSize
                                font.weight: Tokens.typographyMenuWeight
                            }
                        }
                    }

                    Row {
                        id: leftRow
                        anchors {
                            left: parent.left
                            leftMargin: Tokens.menubarInsetLeft - Tokens.menubarItemPadding
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 0

                        BarButton {
                            id: systemButton
                            objectName: "menubar-system"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            accessibleName: qsTr("Grassfield menu")
                            active: win.isOpen("system")
                            onActivated: win.popup("system")
                            opensMenu: true
                            onEntered: win.hoverSwitch("system")

                            // The Grassfield mark in the bar's text colour (ADR-0040 IQ-B1 B), its horizon line on whole device
                            // pixels at every scale (GrassfieldMark), as wide as a status glyph.
                            GrassfieldMark {
                                size: win.glyphSize
                                color: win.barText
                            }
                        }

                        BarButton {
                            id: appButton
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            objectName: "menubar-app"
                            accessibleName: qsTr("App menu: %1").arg(win.appName)
                            active: win.isOpen("app")
                            onActivated: win.popup("app")
                            opensMenu: true
                            onEntered: win.hoverSwitch("app")

                            ElidedText {
                                id: appTitle
                                // The bar's own tooltip shows the whole name (a popup of the bar's surface: barTipWanted).
                                tipEnabled: false
                                textFormat: Text.PlainText
                                text: win.appName
                                color: win.barText
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyMenuSize
                                font.weight: Tokens.typographyMenuBoldWeight
                                // A name too long for the room the always-present status items leave is elided.
                                width: Math.min(implicitWidth, win.appTitleMax)
                            }
                        }

                        // The app's own menus (T1/T2), in the app's order; its Help alone after Grassfield's Window (win.helpApart).
                        Repeater {
                            id: bridgeRepeater
                            model: win.helpApart ? win.bridgeMenus.slice(0, -1) : win.bridgeMenus
                            delegate: bridgeTitle
                        }

                        // The overflow title (UI audit 2026-12-09 § 10.2, R-8.5): shown when some of the app's menus have no room;
                        // its menu holds them, each as a submenu, and it takes their place in the keyboard cycle.
                        BarButton {
                            id: overflowButton
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            objectName: "menubar-overflow"
                            visible: win.bridgeHidden.length > 0
                            accessibleName: qsTr("More menus")
                            active: win.isOpen("appbridge") && Popups.data.overflow === true
                            onActivated: win.openOverflow(overflowButton)
                            opensMenu: true
                            onEntered: win.hoverSwitchOverflow(overflowButton)

                            // The shared chevron in the bar's bold weight, not a "»" typed in the menu font (UI audit of 2026-12-12,
                            // T2: a text sign stood for a symbol that exists); the accessible name says what it opens.
                            Icon {
                                name: "chevron-right"
                                heavy: true
                                size: Tokens.menuIconSize
                                color: win.overflowEnabled ? win.barText : win.barTextDisabled
                            }
                        }

                        BarButton {
                            id: fileButton
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            objectName: "menubar-file"
                            visible: win.hasFileMenu
                            accessibleName: qsTr("File menu")
                            active: win.isOpen("appfile")
                            onActivated: win.popup("appfile")
                            opensMenu: true
                            onEntered: win.hoverSwitch("appfile")

                            Text {
                                textFormat: Text.PlainText
                                text: qsTr("File")
                                color: win.barText
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyMenuSize
                                font.weight: Tokens.typographyMenuWeight
                            }
                        }

                        BarButton {
                            id: windowButton
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            objectName: "menubar-window"
                            visible: win.showWindowTitle
                            accessibleName: qsTr("Window menu")
                            active: win.isOpen("appwindow")
                            onActivated: win.popup("appwindow")
                            opensMenu: true
                            onEntered: win.hoverSwitch("appwindow")

                            Text {
                                textFormat: Text.PlainText
                                text: qsTr("Window")
                                color: win.barText
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyMenuSize
                                font.weight: Tokens.typographyMenuWeight
                            }
                        }

                        Repeater {
                            id: helpRepeater
                            model: win.helpApart ? win.bridgeMenus.slice(-1) : []
                            delegate: bridgeTitle
                        }
                    }

                    Row {
                        id: rightRow
                        anchors {
                            right: parent.right
                            // On the device grid (PixelGrid, P2): the inset less the item padding.
                            rightMargin: PixelGrid.snap(Tokens.menubarInsetRight - Tokens.menubarItemPadding, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 0

                        // The status items that have no room: leftmost, where they were.
                        BarButton {
                            id: moreButton
                            menuKind: "statusmore"
                            objectName: "menubar-statusmore"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.moreStatus.length > 0
                            accessibleName: qsTr("More status items")
                            active: win.isOpen("statusmore")
                            onActivated: win.popup("statusmore")
                            opensMenu: true
                            onEntered: win.hoverSwitch("statusmore")

                            Icon {
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "more-circle"
                            }
                        }

                        // The named desktop this display shows (cahier des charges § 6.4; docs/design-system.md section 12.5): a small
                        // desktop glyph and the name at 13, elided past menubar.desktopMaxWidth with the full name in a tooltip
                        // (R-8.5). Not a menu: a click opens the Overview, where desktops are named and chosen.
                        BarButton {
                            id: desktopButton
                            objectName: "menubar-desktop"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            // menubar.showDesktop removes it (Settings > Menu Bar).
                            visible: win.desktopLabel !== "" && Settings.menubarShowDesktop && !win.hiddenStatus.desktop
                            accessibleName: qsTr("Desktop: %1. Open the Overview").arg(win.desktopLabel)
                            onActivated: Shortcuts.deliver({target: "overview", fn: "toggle", args: []})

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "desktop"
                            }

                            ElidedText {
                                anchors.verticalCenter: parent.verticalCenter
                                id: desktopText
                                // The bar's own tooltip shows the whole name (barTipWanted).
                                tipEnabled: false
                                textFormat: Text.PlainText
                                text: win.desktopLabel
                                width: Math.min(implicitWidth, Tokens.menubarDesktopMaxWidth)
                                color: win.barText
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyMenuSize
                                font.weight: Tokens.typographyMenuWeight
                            }
                        }

                        // Third-party status items (StatusNotifierItem), leftmost: the system's own items keep fixed places at the right.
                        Repeater {
                            model: Settings.menubarShowTrayItems ? TrayHost.items : []

                            delegate: TrayButton {
                                required property var modelData
                                required property int index

                                item: modelData
                                visible: !win.hiddenStatus["tray" + index]
                                bar: win
                                tint: win.barTint
                                shadowed: !win.showBackground
                                shadowColor: win.barShadow
                            }
                        }

                        // Ongoing activities (ADR-0052 D6): the kind's glyph and its time or percent; a click opens the
                        // activity's popover (OngoingPopover: the app, its text, its progress and buttons). Resting on it shows its
                        // In Progress capsule (ADR-0074). An activity that ended keeps its item while its moment is out: the check
                        // when done, its glyph when stopped, no text; a click folds the moment (there is nothing left to open).
                        Repeater {
                            model: win.ongoingItems

                            delegate: BarButton {
                                id: ongoingButton

                                required property var modelData
                                required property int index
                                readonly property string ongoingId: modelData.id
                                readonly property string compactText: win.ongoingText(modelData)

                                objectName: "menubar-ongoing"
                                tint: win.barTint
                                shadowed: !win.showBackground
                                shadowColor: win.barShadow
                                padding: Tokens.menubarStatusItemPadding
                                visible: !win.hiddenStatus["ongoing" + modelData.id]
                                accessibleName: win.ongoingName(modelData)
                                active: win.isOpen("ongoing") && Popups.data.id === modelData.id || win.openOngoingId === modelData.id
                                opensMenu: modelData.ended !== true
                                onActivated: {
                                    // With a menu open, its popover is the next menu; else its capsule, large. The keyboard opens the
                                    // popover (openEntry), which takes the focus.
                                    if (ongoingButton.modelData.ended === true)
                                        root.dismissMoment();
                                    else if (Popups.active)
                                        win.openOngoing(ongoingButton);
                                    else
                                        win.toggleCapsule(ongoingButton.ongoingId);
                                }
                                onEntered: {
                                    if (ongoingButton.modelData.ended !== true)
                                        win.hoverSwitchOngoing(ongoingButton);
                                }
                                onHoveredChanged: win.ongoingHovered(ongoingButton.ongoingId, ongoingButton.hovered)
                                // An item that goes under the pointer (its activity ended) is left: no hover is kept for it.
                                Component.onDestruction: {
                                    if (win.hoveredOngoingId === ongoingButton.ongoingId)
                                        win.ongoingHovered(ongoingButton.ongoingId, false);
                                }

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    size: win.glyphSize
                                    heavy: true
                                    color: win.barText
                                    name: ongoingButton.modelData.ended === true && ongoingButton.modelData.outcome === "done" ? "checkmark" : OngoingLogic.symbolOf(ongoingButton.modelData.kind)
                                }

                                // A phone's call: who it is with, for as long as it lasts.
                                ElidedText {
                                    objectName: "menubar-ongoing-name"
                                    anchors.verticalCenter: parent.verticalCenter
                                    // Its capsule shows the whole name (Q-51.4).
                                    tipEnabled: false
                                    visible: text !== ""
                                    textFormat: Text.PlainText
                                    text: OngoingLogic.barName(ongoingButton.modelData)
                                    width: Math.min(implicitWidth, Tokens.ongoingCallNameMaxWidth)
                                    color: win.barText
                                    font.family: Appearance.fontFamily
                                    font.pixelSize: Tokens.typographyMenuSize
                                    font.weight: Tokens.typographyMenuWeight
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: text !== ""
                                    textFormat: Text.PlainText
                                    text: ongoingButton.compactText
                                    color: win.barText
                                    font.family: Appearance.fontFamily
                                    font.pixelSize: Tokens.typographyMenuSize
                                    font.weight: Tokens.typographyMenuWeight
                                    // Tabular figures: the item keeps its width while the seconds change.
                                    font.features: {"tnum": 1}
                                }
                            }
                        }

                        // The names and the widest digit in the bar's font, for ongoingWidth.
                        FontMetrics {
                            id: ongoingNames
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyMenuSize
                            font.weight: Tokens.typographyMenuWeight
                        }
                        TextMetrics {
                            id: ongoingDigits
                            text: "0"
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyMenuSize
                            font.weight: Tokens.typographyMenuWeight
                        }

                        // Screen recording (ADR-0045 OC-1): while grassfield-capture records, the stop glyph and the elapsed
                        // time; a click stops the recording (the helper's stop, as Ctrl-Super-Esc). Not a menu.
                        BarButton {
                            id: recordingButton
                            objectName: "menubar-recording"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showRecording
                            accessibleName: qsTr("Stop Screen Recording, %1").arg(CaptureState.elapsedText)
                            onActivated: CaptureState.stop()

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "record-stop"
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: CaptureState.elapsedText
                                color: win.barText
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyMenuSize
                                font.weight: Tokens.typographyMenuWeight
                                // Tabular figures: the item keeps its width while the seconds change.
                                font.features: {"tnum": 1}
                            }
                        }

                        // Screen sharing: while an app shares the screen; its menu says what is shared.
                        BarButton {
                            id: screenShareButton
                            menuKind: "screenshare"
                            objectName: "menubar-screenshare"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showScreenShare
                            accessibleName: qsTr("Screen Sharing")
                            active: win.isOpen("screenshare")
                            onActivated: win.popup("screenshare")
                            opensMenu: true
                            onEntered: win.hoverSwitch("screenshare")

                            Icon {
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "screen-share"
                            }
                        }

                        // The microphone or the camera while a program uses it: its menu names the programs.
                        BarButton {
                            id: inputUseButton
                            menuKind: "inputuse"
                            objectName: "menubar-inputuse"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showInputUse
                            accessibleName: win.inputUseText
                            active: win.isOpen("inputuse")
                            onActivated: win.popup("inputuse")
                            opensMenu: true
                            onEntered: win.hoverSwitch("inputuse")

                            Icon {
                                visible: InputUse.microphone.length > 0
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "microphone"
                            }

                            Icon {
                                visible: InputUse.camera.length > 0
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "camera"
                            }
                        }

                        // Stay Awake (R-6.14.8, ADR-0079 section 3.4): while it is on; its menu says until when and turns it off.
                        // Never hidden by crowding: the session does not lock by itself meanwhile.
                        BarButton {
                            id: stayAwakeButton
                            menuKind: "stayawake"
                            objectName: "menubar-stayawake"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showStayAwake
                            accessibleName: qsTr("Stay Awake, %1").arg(StayAwake.stateText)
                            active: win.isOpen("stayawake")
                            onActivated: win.popup("stayawake")
                            opensMenu: true
                            onEntered: win.hoverSwitch("stayawake")

                            Icon {
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "cup"
                            }
                        }

                        // The security process (the lock, password prompts) publishes no state: it is stopped, restarting or
                        // hung, and until it is back the session reads locked, so Apps, the Dock's keyboard and the menus stay
                        // closed (fail closed, docs/specs/security.md "Lock state across processes"). One plain line where the
                        // person looks, and Try Now in a real session (stability audit of 2026-12-30, ST-L07): a press asks
                        // systemd for the unit at once (LockClient.tryNow). Not a menu: no menu opens while the session reads
                        // locked. Never hidden by crowding.
                        BarButton {
                            id: securityButton
                            objectName: "menubar-security"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showSecurityDown
                            accessibleName: win.securityTryNow ? qsTr("Security is restarting. Try Now") : qsTr("Security is restarting")
                            onActivated: {
                                if (win.securityTryNow)
                                    LockClient.tryNow();
                            }

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "lock"
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: qsTr("Security is restarting…")
                                color: win.barText
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyMenuSize
                                font.weight: Tokens.typographyMenuWeight
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: win.securityTryNow
                                textFormat: Text.PlainText
                                text: qsTr("Try Now")
                                color: win.barText
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyMenuSize
                                font.weight: Tokens.typographyMenuBoldWeight
                            }
                        }

                        // Screen Capture (Settings > Menu Bar, off by default): opens
                        // the capture toolbar on this display, as Shift-Super-5. The open toolbar covers the display and takes its clicks
                        // (an Entire Screen mode captures the display clicked), so this item gets no second click: Esc or the toolbar's
                        // Close button dismisses it. Not a menu: Return or Space from the keyboard. Optional: it gives way first
                        // when the bar is crowded.
                        BarButton {
                            id: captureButton
                            objectName: "menubar-capture"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: Settings.menubarShowScreenCapture && !win.hiddenStatus.capture
                            accessibleName: qsTr("Screen Capture")
                            active: root.captureActive
                            onActivated: root.captureRequested(win.screen ? win.screen.name : "")

                            Icon {
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "capture-selection"
                            }
                        }

                        // Now Playing: the active player's controls, while it has a session.
                        BarButton {
                            id: nowPlayingButton
                            menuKind: "nowplaying"
                            objectName: "menubar-nowplaying"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showNowPlaying && !win.hiddenStatus.nowplaying
                            accessibleName: Media.title !== "" ? qsTr("Now Playing: %1").arg(Media.title) : qsTr("Now Playing")
                            active: win.isOpen("nowplaying") || win.openOngoingId === OngoingLogic.MUSIC
                            // As an activity in progress: the pointer opens its capsule, the keyboard its popover (openEntry).
                            onActivated: {
                                if (Popups.active || win.capsuleMusic === null)
                                    win.popup("nowplaying");
                                else
                                    win.toggleCapsule(OngoingLogic.MUSIC);
                            }
                            onHoveredChanged: win.ongoingHovered(OngoingLogic.MUSIC, hovered)
                            opensMenu: true
                            onEntered: win.hoverSwitch("nowplaying")

                            Icon {
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "now-playing"
                            }
                        }

                        // Agent Usage: the AI coding subscriptions' limits and token summary, from Omarchy's records.
                        // Optional: it gives way when the bar is crowded.
                        BarButton {
                            id: agentUsageButton
                            menuKind: "agentusage"
                            objectName: "menubar-agentusage"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showAgentUsage && !win.hiddenStatus.agentusage
                            accessibleName: AgentUsage.alarming ? qsTr("Agent Usage, a limit is nearly reached") : qsTr("Agent Usage")
                            active: win.isOpen("agentusage")
                            onActivated: win.popup("agentusage")
                            opensMenu: true
                            onEntered: win.hoverSwitch("agentusage")
                            // Right click: the default agent (omarchy-agent --pick: Omarchy's chooser when none is set); middle click: check the numbers again (Omarchy's bar button).
                            onAuxPressed: button => {
                                if (button === "right")
                                    AgentUsage.launchPicker();
                                else
                                    AgentUsage.refresh(true);
                            }

                            Icon {
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                // An exclamation beside the gauge when a limit, balance or spend is nearly out (R-8.4: a
                                // shape, never a colour alone; AgentUsageLogic.alarming).
                                name: AgentUsage.alarming ? "gauge-alert" : "gauge"
                            }
                        }

                        // System Stats: the processor's load over the last stats.barGraphWidth samples as a small graph, and its
                        // figure. Optional: it gives way when the bar is crowded. While it shows, the sampler reads /proc.
                        BarButton {
                            id: systemStatsButton
                            menuKind: "systemstats"
                            objectName: "menubar-systemstats"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showSystemStats && !win.hiddenStatus.systemstats
                            accessibleName: systemStatsButton.sampling && StatsSampler.haveSample ? qsTr("System Stats, processor %1%, memory %2%").arg(Math.round(StatsSampler.cpu * 100)).arg(Math.round(StatsSampler.memoryShare * 100)) : qsTr("System Stats")
                            active: win.isOpen("systemstats")
                            onActivated: win.popup("systemstats")
                            opensMenu: true
                            onEntered: win.hoverSwitch("systemstats")

                            // The sampler runs while at least one bar shows the item, and never behind the lock.
                            property bool sampling: false
                            readonly property bool wantsSamples: visible && !SessionState.locked
                            onWantsSamplesChanged: systemStatsButton.setSampling(systemStatsButton.wantsSamples)
                            Component.onCompleted: systemStatsButton.setSampling(systemStatsButton.wantsSamples)
                            Component.onDestruction: systemStatsButton.setSampling(false)
                            function setSampling(on: bool): void {
                                if (on === systemStatsButton.sampling)
                                    return;
                                systemStatsButton.sampling = on;
                                StatsSampler.users += on ? 1 : -1;
                            }

                            HistoryGraph {
                                width: Tokens.statsBarGraphWidth
                                height: win.glyphSize
                                capacity: Tokens.statsBarGraphWidth
                                values: StatsSampler.cpuUserHistory.map((u, i) => u + (StatsSampler.cpuSystemHistory[i] || 0))
                                color: win.barText
                            }

                            Text {
                                // As wide as "100%": the item keeps its width while the figure changes.
                                width: Math.max(implicitWidth, statsWidest.advanceWidth)
                                horizontalAlignment: Text.AlignRight
                                textFormat: Text.PlainText
                                // Only its own samples: a hidden figure that follows a widget's would draw the whole bar again each time.
                                text: qsTr("%1%").arg(systemStatsButton.sampling && StatsSampler.haveSample ? Math.round(StatsSampler.cpu * 100) : 0)
                                color: win.barText
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyMenuSize
                                font.weight: Tokens.typographyMenuWeight
                                font.features: {"tnum": 1}
                            }

                            TextMetrics {
                                id: statsWidest
                                text: qsTr("%1%").arg(100)
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyMenuSize
                                font.weight: Tokens.typographyMenuWeight
                                font.features: {"tnum": 1}
                            }
                        }

                        // World Clock: a globe; its popover gives your cities' time, daylight and weather. Optional: it gives way
                        // when the bar is crowded. Nothing runs for it until its popover opens.
                        BarButton {
                            id: worldClockButton
                            menuKind: "worldclock"
                            objectName: "menubar-worldclock"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showWorldClock && !win.hiddenStatus.worldclock
                            accessibleName: qsTr("World Clock")
                            active: win.isOpen("worldclock")
                            onActivated: win.popup("worldclock")
                            opensMenu: true
                            onEntered: win.hoverSwitch("worldclock")

                            Icon {
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "globe"
                            }
                        }

                        // Calm's indicator (calm.on; cahier R-4.8.5 and Q-42); a click turns it off.
                        BarButton {
                            id: calmButton
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showCalm
                            accessibleName: qsTr("Calm is on")
                            onActivated: Notifications.setCalm(false)

                            Icon {
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "moon"
                            }
                        }

                        // Sticky Keys (ADR-0097): the modifier keys that hold for the next key, with a lock on those that hold until they
                        // are pressed again; a click opens the setting.
                        BarButton {
                            id: heldKeysButton
                            objectName: "menubar-held-keys"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: StickyKeys.holding
                            accessibleName: StickyKeys.spoken
                            onActivated: SettingsApp.openSection("accessibility-keyboard")

                            Repeater {
                                model: StickyKeys.items

                                Row {
                                    id: heldKey

                                    required property var modelData
                                    required property int index

                                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                                    leftPadding: heldKey.index > 0 ? Tokens.menubarStatusItemPadding : 0
                                    spacing: Tokens.spacingXs

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        textFormat: Text.PlainText
                                        text: heldKey.modelData.text
                                        color: win.barText
                                        font.family: Appearance.fontFamily
                                        font.pixelSize: Tokens.typographyMenuSize
                                        font.weight: Tokens.typographyMenuWeight
                                    }
                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: heldKey.modelData.locked
                                        size: Tokens.typographyMenuSize
                                        color: win.barText
                                        name: "lock-fill"
                                    }
                                }
                            }
                        }

                        // Input menu: the input source in use; its menu lists the sources and Open Keyboard Settings….
                        BarButton {
                            id: inputButton
                            menuKind: "input"
                            objectName: "menubar-input"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showInput
                            accessibleName: qsTr("Input source: %1").arg(InputSource.shortLabel)
                            active: win.isOpen("input")
                            onActivated: win.popup("input")
                            opensMenu: true
                            onEntered: win.hoverSwitch("input")

                            Text {
                                textFormat: Text.PlainText
                                text: InputSource.shortLabel
                                color: win.barText
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyMenuSize
                                font.weight: Tokens.typographyMenuWeight
                            }
                        }

                        BarButton {
                            id: networkButton
                            visible: Settings.menubarShowWifi
                            menuKind: "network"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            accessibleName: qsTr("Network: %1").arg(Connectivity.description)
                            active: win.isOpen("network")
                            onActivated: win.popup("network")
                            opensMenu: true
                            onEntered: win.hoverSwitch("network")

                            Icon {
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: Connectivity.iconName
                            }
                        }

                        BarButton {
                            id: volumeButton
                            visible: Settings.menubarShowSound
                            menuKind: "volume"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            accessibleName: qsTr("Volume: %1%").arg(Math.round(Audio.volume * 100))
                            active: win.isOpen("volume")
                            onActivated: win.popup("volume")
                            opensMenu: true
                            onEntered: win.hoverSwitch("volume")
                            onScrolled: delta => Audio.adjust(delta / Logic.NOTCH * 0.05)

                            Icon {
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: Audio.iconName
                            }
                        }

                        BarButton {
                            id: batteryButton
                            menuKind: "battery"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showBattery
                            // The charge, its low or critical level in words and the state, as the glyph and the menu show them.
                            accessibleName: Battery.spoken
                            active: win.isOpen("battery")
                            onActivated: win.popup("battery")
                            opensMenu: true
                            onEntered: win.hoverSwitch("battery")

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                // Filled to the level; an exclamation beside the body when low or critical; the charging shape
                                // while it charges (BatteryLogic.glyphName, R-8.4: a shape, never a colour alone).
                                name: Battery.glyphName
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                visible: Settings.menubarShowBatteryPercentage
                                text: Battery.percentText
                                // Tabular figures: a changing number keeps its width and does not move what stands beside it (UI audit of 2026-12-12, T4).
                                font.features: {"tnum": 1}
                                color: win.barText
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyMenuSize
                                font.weight: Tokens.typographyMenuWeight
                            }
                        }

                        // José, the system's AI, by her symbol (Q-181, Q-195, ADR-0128; docs/specs/jose.md): her silhouette, with the headscarf and the hoops. Folded, the horizon
                        // line under it goes on while an answer is awaited and is whole once it is there, with the words "Answer ready". Nothing moves at rest.
                        BarButton {
                            id: joseButton
                            readonly property bool ready: Jose.phase === "ready"
                            menuKind: "jose"
                            objectName: "menubar-jose"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: win.showJose
                            accessibleName: Jose.phase === "waiting" ? qsTr("José, waiting for an answer") : Jose.speaking ? qsTr("José, reading the answer aloud") : ready ? qsTr("José, answer ready") : qsTr("José", "the name of the system's AI")
                            active: win.isOpen("jose")
                            onActivated: win.popup("jose")
                            opensMenu: true
                            onEntered: win.hoverSwitch("jose")

                            // A file dropped on her is given to her; one that rests there opens her panel, to be dropped in it (ADR-0127 D-9).
                            JoseDrop {
                                id: joseDrop
                                parent: joseButton
                                anchors.fill: parent
                                shape: joseButton.ringShape
                                radius: joseButton.ringRadius
                                opens: !win.isOpen("jose")
                                onRested: {
                                    if (!win.isOpen("jose"))
                                        win.popup("jose");
                                }
                            }

                            Item {
                                anchors.verticalCenter: parent.verticalCenter
                                width: joseSymbol.width + (joseReady.visible ? Tokens.spacingXs + joseReady.implicitWidth : 0)
                                height: joseSymbol.height

                                Icon {
                                    id: joseSymbol
                                    size: win.glyphSize
                                    heavy: true
                                    color: win.barText
                                    name: "jose"
                                }

                                Text {
                                    id: joseReady
                                    x: joseSymbol.width + Tokens.spacingXs
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: joseButton.ready && !win.hiddenStatus.joseready
                                    textFormat: Text.PlainText
                                    text: qsTr("Answer ready", "in the menu bar, beside José's symbol")
                                    color: win.barText
                                    font.family: Appearance.fontFamily
                                    font.pixelSize: Tokens.typographyMenuSize
                                    font.weight: Tokens.typographyMenuWeight
                                }

                                HorizonProgress {
                                    anchors.top: joseSymbol.bottom
                                    width: joseSymbol.width
                                    visible: Jose.phase !== "" || joseDrop.resting
                                    waiting: joseDrop.resting
                                    indeterminate: Jose.phase === "waiting"
                                    value: joseButton.ready ? 1 : 0
                                    color: win.barText
                                    // The button says it.
                                    Accessible.ignored: true
                                }
                            }
                        }

                        // Search (shown by default: keyboard search is a habit kept, CLAUDE.md §2): toggles Search, not a menu.
                        BarButton {
                            id: searchButton
                            objectName: "menubar-search"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            visible: Settings.menubarShowSearch && !win.hiddenStatus.search
                            accessibleName: qsTr("Search")
                            active: root.searchActive && root.searchScreenName === win.outputName
                            onActivated: root.searchRequested()

                            Icon {
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "search"
                            }
                        }

                        BarButton {
                            id: ccButton
                            menuKind: "controlcenter"
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            padding: Tokens.menubarStatusItemPadding
                            accessibleName: qsTr("Quick Settings")
                            active: win.isOpen("controlcenter")
                            onActivated: win.popup("controlcenter")
                            opensMenu: true
                            onEntered: win.hoverSwitch("controlcenter")

                            Icon {
                                size: win.glyphSize
                                heavy: true
                                color: win.barText
                                name: "control-center"
                            }
                        }

                        BarButton {
                            id: clockButton
                            tint: win.barTint
                            shadowed: !win.showBackground
                            shadowColor: win.barShadow
                            leftPadding: Tokens.menubarStatusItemPadding
                            accessibleName: (win.showMissed ? qsTr("Date and time: %1. Notifications you have not seen. Open the Feed") : qsTr("Date and time: %1. Open the Feed")).arg(win.clockLong + ", " + win.clockParts("none").time)
                            active: Notifications.centerOpen && Notifications.centerScreen === (win.screen ? win.screen.name : "")
                            onActivated: Notifications.toggleCenter(win.screen.name)

                            // A steady width (LOW, UI audit 2026-11-05): tabular figures, so the time keeps its width from
                            // second to second, and on the dark beat of the flashing separators the colons turn
                            // invisible instead of becoming spaces, so they keep their advance. The time is drawn
                            // character by character as plain text (no rich text); clockText's font is the metrics' too.
                            Row {
                                Item {
                                    objectName: "menubar-missed"
                                    visible: win.showMissed
                                    width: win.missedWidth
                                    height: clockText.implicitHeight

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        size: win.glyphSize
                                        heavy: true
                                        color: win.barText
                                        name: "bell"
                                    }
                                }

                                Text {
                                    id: clockText
                                    textFormat: Text.PlainText
                                    text: win.clockShownParts.date !== "" ? win.clockShownParts.date + Tokens.menubarClockGap : ""
                                    visible: text !== ""
                                    color: win.barText
                                    font.family: Appearance.fontFamily
                                    font.pixelSize: Tokens.typographyMenuSize
                                    font.weight: Tokens.typographyMenuWeight
                                    font.features: {
                                        "tnum": 1
                                    }
                                }

                                // One Text per character place, bound by index: with the seconds shown the string changes every
                                // second, and a model made of its characters would rebuild every Text each time.
                                Repeater {
                                    id: clockChars
                                    readonly property string time: String(win.clockShownParts.time)
                                    model: time.length

                                    Text {
                                        required property int index
                                        readonly property string character: clockChars.time.charAt(index)
                                        textFormat: Text.PlainText
                                        text: character
                                        color: character === ":" && win.clockFlashOff ? "transparent" : win.barText
                                        font: clockText.font
                                    }
                                }
                            }
                        }
                    }
            }

            // The full text of a cut bar item, the named desktop, the app's name or the clock's date (and, for the microphone and the camera,
            // who uses them), under it while the pointer rests on it or the
            // keyboard's ring is on it (R-8.5): a popup of the bar's surface (the bar is one row high), without a grab, after the
            // tooltip's delay (at once for the keyboard); gone with the pointer or the ring. Not over an open menu.
            readonly property Item tipButton: {
                const on = b => b.visible && (b.hovered || b.navFocused);
                if (on(desktopButton) && desktopText.truncated)
                    return desktopButton;
                if (on(appButton) && appTitle.truncated)
                    return appButton;
                if (on(inputUseButton))
                    return inputUseButton;
                // The date as the clock shows it, or not, for want of room or by the settings.
                return on(clockButton) && win.clockForm !== "both" && !Notifications.centerOpen ? clockButton : null;
            }
            readonly property string tipText: win.tipButton === appButton ? win.appName : win.tipButton === clockButton ? win.clockLong
                : win.tipButton === inputUseButton ? win.inputUseText : win.desktopLabel
            readonly property bool barTipWanted: win.tipButton !== null && (!Popups.active || win.navButton !== null) && win.entered
            onBarTipWantedChanged: win.placeBarTip()
            onTipButtonChanged: win.placeBarTip()
            function placeBarTip(): void {
                desktopTip.visible = false;
                if (!win.barTipWanted) {
                    desktopTipDelay.stop();
                    return;
                }
                desktopTipDelay.interval = win.navButton !== null ? 0 : Tokens.controlTooltipDelay;
                desktopTipDelay.restart();
            }
            Timer {
                id: desktopTipDelay
                interval: Tokens.controlTooltipDelay
                onTriggered: {
                    const b = win.tipButton;
                    if (!b)
                        return;
                    const at = b.mapToItem(null, 0, 0);
                    desktopTip.anchorRect = Qt.rect(at.x, at.y, b.width, b.height);
                    desktopTip.visible = win.barTipWanted;
                }
            }
            // qmllint disable uncreatable-type
            PopupWindow {
                // qmllint enable uncreatable-type
                id: desktopTip
                property rect anchorRect: Qt.rect(0, 0, 1, 1)
                // qmllint disable missing-type incompatible-type
                anchor.window: win
                anchor.rect: desktopTip.anchorRect
                anchor.edges: Edges.Bottom
                anchor.gravity: Edges.Bottom
                anchor.adjustment: PopupAdjustment.All
                // qmllint enable missing-type incompatible-type
                implicitWidth: Math.max(1, desktopTipLabel.width)
                implicitHeight: Math.max(1, desktopTipLabel.height)
                color: "transparent"
                visible: false

                Tooltip {
                    id: desktopTipLabel
                    objectName: "menubar-desktop-tip"
                    text: win.tipText
                    shown: desktopTip.visible
                    delay: 0
                }
            }

            // The In Progress capsule (ADR-0074, owner decision Q-51): a popup of this bar's surface that grows from an ongoing item at
            // a moment (the session's queue, on the active display) or after the pointer rests on the item (control.tooltipDelay).
            OngoingCapsule {
                id: capsule
                bar: win
                wanted: win.capsuleWanted
                suppressed: win.capsuleSuppressed
                dropTarget: win.dropping
                onHoveredChanged: {
                    if (!capsule.hovered)
                        Qt.callLater(win.leaveCapsule);
                }
                onNoPlace: id => {
                    root.skipMoment(id);
                    if (win.restingOngoingId === id)
                        win.restingOngoingId = "";
                    if (win.openOngoingId === id)
                        win.closeCapsule();
                }
                onClicked: id => {
                    const item = win.capsuleItem(id);
                    if (OngoingLogic.isMessage(id))
                        Osd.hide();
                    else if (item && item.ended !== true)
                        win.toggleCapsule(id);
                    else
                        root.dismissMoment();
                }
                onFinished: win.closeCapsule()
                onFilesDropped: drop => win.holdFiles(drop)
                onActed: (id, action) => MenuBridge.ongoingAction(id, action)
            }
            Timer {
                id: capsuleRest
                interval: Tokens.controlTooltipDelay
                onTriggered: win.restingOngoingId = win.hoveredOngoingId
            }
            // Under what the bar holds: a file over José's symbol is hers (JoseDrop).
            // drop-ring-exempt: the bar; the capsule the files land in wears the ring (OngoingCapsule.dropTarget, DropRing)
            DropArea {
                id: barDrop
                z: -1
                anchors.fill: parent
                keys: ["text/uri-list"]
                onDropped: drop => win.holdFiles(drop)
            }
            // The drag may cross from the bar to the capsule, which is another surface.
            Timer {
                id: dropLeft
                interval: Tokens.motionNormal
                onTriggered: {
                    if (root.dropBar === win)
                        root.dropBar = null;
                }
            }
            // The pointer has gone from the large capsule: it folds after a moment's time, never under it.
            Timer {
                id: capsuleLeft
                interval: Tokens.ongoingMomentMs
                onTriggered: {
                    if (HeldFiles.dragging)
                        capsuleLeft.restart(); // the drag lives in it
                    else if (win.hoveredOngoingId === "" && !capsule.hovered)
                        win.closeCapsule();
                }
            }

            // The screen-sharing indicator while the bar is away (pinnedShareOpacity, ADR-0035 7-14): the status item's glyph on
            // a plate of the band's Mist (the bar class) shaped as the bar's highlight plate, where a status item sits, at the bar's right inset. Never dimmed with an
            // inactive display's bar; it takes no input (the edge strip still brings the bar, and its status item, back).
            Material {
                id: pinnedShare
                anchors.right: parent.right
                anchors.rightMargin: Tokens.menubarInsetRight - Tokens.menubarStatusItemPadding
                y: Tokens.menubarHoverInsetTop
                width: pinnedRow.implicitWidth + 2 * Tokens.menubarStatusItemPadding
                height: Tokens.menubarHeight - Tokens.menubarHoverInsetTop - Tokens.menubarHoverInsetBottom
                radius: Tokens.radiusHighlight
                opacity: win.pinnedShareOpacity
                visible: win.pinnedShareOpacity > 0
                mistClass: "bar"
                backdropRect: Qt.rect(x, y, width, height)
                tintAlphaOverride: win.band ? win.band.alpha : -1
                tintColor: win.band ? win.band.tint : Appearance.mistTintOn(win.outputName, Appearance.dark)
                shadowEnabled: false
                Accessible.role: Accessible.Indicator
                Accessible.name: [win.showScreenShare ? qsTr("Screen Sharing") : "", win.inputUseText].filter(t => t !== "").join(". ")
                Accessible.ignored: !visible

                Row {
                    id: pinnedRow
                    anchors.centerIn: parent
                    spacing: Tokens.spacingXs

                    Icon {
                        visible: win.showScreenShare
                        size: win.glyphSize
                        heavy: true
                        color: win.barText
                        name: "screen-share"
                    }

                    Icon {
                        visible: InputUse.microphone.length > 0
                        size: win.glyphSize
                        heavy: true
                        color: win.barText
                        name: "microphone"
                    }

                    Icon {
                        visible: InputUse.camera.length > 0
                        size: win.glyphSize
                        heavy: true
                        color: win.barText
                        name: "camera"
                    }
                }
            }
        }
    }
}
