pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import qs.lib
import qs.platform
import qs.platform.shortcuts
import qs.services
import "../overview/ClientChrome.js" as ClientChrome
import "../platform/ScreenChoice.js" as ScreenChoice
import "../platform/WindowTiling.js" as WindowTiling
import "CaptureModel.js" as Model

// The capture toolbar (Shift-Super-5; ADR-0045 OC-1, spec docs/specs/system-dialogs.md "Capture toolbar"): owns its state (open,
// the display, the mode), the Options as the settings keep them (capture.*), the IPC target `capture`, and the run of
// grassfield-capture once the toolbar is gone. CaptureToolbar draws it on its display; CaptureCountdown shows the helper's
// countdown (CaptureState). Mirrors Search: one exclusive-keyboard surface, closed by the other full-attention surfaces
// (ExclusiveSurfaces in shell.qml), never opened while the session is locked and closed when it locks.
Scope {
    id: root

    property bool open: false
    // Key focus returns to the window that was active when this opened (FocusReturn): a window capture then
    // shows it as the key window.
    onOpenChanged: {
        if (open)
            FocusReturn.opened("capture");
        else
            FocusReturn.closed("capture", true);
    }
    // True while the session lock (or its transition) owns the screen: the toolbar neither opens nor stays (shell.qml binds it).
    property bool locked: false
    // True while Overview, Apps, Search or the app switcher is open (shell.qml binds it): the floating thumbnail steps aside.
    property bool attention: false
    onLockedChanged: {
        if (locked)
            hide();
    }
    property string screenName: ""
    // The mode shown (capture.mode once chosen), and whether a recording can start now.
    property string mode: "selection"
    readonly property bool recorder: CaptureState.recorderAvailable
    readonly property bool canRecord: recorder && CaptureState.phase === "idle"
    // The Options as stored (capture.*): what the menu checks and what the helper is given.
    readonly property var options: ({
            location: Settings.captureLocation,
            timer: Settings.captureTimer,
            microphone: Settings.captureMicrophone,
            showPointer: Settings.captureShowPointer,
            freeze: Settings.captureFreeze,
            showThumbnail: Settings.captureShowThumbnail,
            rememberSelection: Settings.captureRememberSelection,
            hideDesktopIcons: Settings.captureHideDesktopIcons,
            recordCalm: Settings.captureRecordCalm,
            showClicks: Settings.captureShowClicks,
            canShowClicks: PointerMarks.canShowClicks,
            clicksAlways: Settings.showClicks
        })
    // The Entire Screen modes take a click on any display, Capture Selected Window a click on a window of any display: every
    // display's surface takes input then (the bar and the keyboard stay on the toolbar's display). The Selected Portion modes
    // draw their frame on the toolbar's display.
    readonly property bool coversAll: open && !freezes && (mode === "screen" || mode === "recordScreen" || mode === "window")
    // Options > Freeze Screen (ADR-0066 D-1, slice A5): the area or the window is chosen on the frozen screen (CaptureFrozen), once
    // Capture was pressed, so the toolbar draws no frame and takes no window for it.
    readonly property bool freezes: Model.freezes(mode, options)
    // The tool the frozen screen was last asked for ("color", "ruler"; CaptureFrozen.js TOOLS): the frozen screen of a tool shows for it.
    // "draw" while Draw on Screen waits for pictures: they are its own.
    property string tool: ""
    // The helper's arguments waiting for the toolbar's surface to be gone (run by `launch`).
    property var pending: null

    // The display the toolbar is on went away (unplugged): the toolbar closes.
    Connections {
        target: Screens

        function onListChanged(): void {
            if (root.open && ScreenChoice.gone(root.screenName, Screens.list.map(s => s.name)))
                root.hide();
        }
    }

    // A recording that started meanwhile (Ctrl-Super-Esc is the only other way in): the toolbar leaves a recording mode.
    onCanRecordChanged: {
        if (!canRecord && Model.isRecord(mode))
            mode = "selection";
    }

    // The display the next show() opens on: the menu bar's Screen Capture item names its bar's display (openOn); "" is the
    // active one. show() stays the one place that opens the toolbar, refusing first while locked (tests/security/lock_surfaces.sh).
    property string requestedScreen: ""

    function show(): void {
        // Nothing opens over the lock screen (GF-116): Shift-Super-5, the menu bar item and IPC alike.
        if (SessionState.refuses("capture"))
            return;
        if (Popups.active)
            Popups.close();
        launch.stop();
        pending = null;
        CaptureState.probeRecorder();
        screenName = ScreenChoice.pick(requestedScreen, Compositor.activeScreenName, Screens.names);
        mode = Model.startMode(Settings.captureMode, canRecord);
        Compositor.refreshToplevels();
        open = true;
    }

    function hide(): void {
        open = false;
    }

    function toggle(): void {
        if (open)
            hide();
        else
            show();
    }

    // The menu bar's Screen Capture item: the toolbar on that bar's display. It only opens: once open, the toolbar covers the
    // display and takes every click there (an Entire Screen mode captures the display clicked), so the bar never gets a second
    // click; Esc or the toolbar's Close button dismisses it.
    function openOn(screen: string): void {
        if (open)
            return;
        requestedScreen = screen;
        show();
        requestedScreen = "";
    }

    // A click on a mode, or the arrows: the mode chosen is kept for the next time (capture.mode).
    function choose(id: string): void {
        if (!Model.available(id, canRecord))
            return;
        mode = id;
        Settings.setCaptureOption("mode", id);
    }

    function step(delta: int): void {
        choose(Model.step(mode, delta, canRecord));
    }

    // A row of the Options menu (CaptureModel.menuModel ids): the setting it changes, or Capture Previous Area.
    function setOption(id: string): void {
        const change = Model.choice(id, options);
        if (!change)
            return;
        if (change.action === "previous")
            capturePrevious();
        else
            Settings.setCaptureOption(change.key, change.value);
    }

    // Capture Previous Area (Options, Capture Selected Portion): the toolbar goes and the helper captures the last frame of the
    // display in focus (`selection --previous`), or shows its crosshair when none is stored.
    function capturePrevious(): void {
        if (!open || mode !== "selection" || !Settings.captureRememberSelection)
            return;
        pending = Model.previousArgs(options);
        hide();
        launch.restart();
    }

    // Capture or Record (the button, Return, a click on a display or a window): the toolbar goes first, then the helper runs,
    // so that neither the bar, its frame nor its keyboard is in the picture and the window it captures is key again. `output`:
    // the display to capture or record ("" for every display, the toolbar's for Record Entire Screen); `geometry`: the frame or
    // the window clicked, "X,Y WxH" in the compositor's coordinates ("" lets the helper's crosshair choose: the fallback).
    function trigger(output: string, geometry: string): void {
        if (!open || (Model.isRecord(mode) && !canRecord))
            return;
        pending = freezes ? Model.freezeArgs(mode, options) : Model.helperArgs(mode, options, mode === "recordScreen" && output === "" ? screenName : output, geometry);
        hide();
        launch.restart();
    }

    // Pick Color and Ruler (the toolbar's buttons, Search): the screen is frozen for them once what asked is gone, and CaptureFrozen
    // shows it. Nothing while the helper is busy: a recording or a countdown owns its state. Draw on Screen draws over the live
    // screen, a recording's too: it needs no helper.
    function startTool(name: string): void {
        if (SessionState.refuses("screen tool"))
            return;
        if (name === "draw") {
            drawLoader.active = true;
            if (drawing !== null)
                drawing.begin();
            hide();
            return;
        }
        if (CaptureState.phase !== "idle")
            return;
        if (Popups.active)
            Popups.close();
        frozen.answer("");
        if (drawing !== null && drawing.freezing)
            drawing.thaw(); // these pictures are the tool's
        tool = name;
        pending = ["freeze"];
        hide();
        launch.restart();
    }

    // The windows of a display as they look, in its own coordinates, for CaptureModel.windowAt: the platform's window list of the
    // shown Desktop and the order the windows were activated in.
    function windowsOn(name: string): var {
        return Compositor.windowsOn(name, Compositor.topologyRevision).map(w => {
            // The window as it looks: the plugin's titlebar strip lies above the window's own box (none on a window that
            // draws its own chrome, none without the plugin): the window is tinted and captured with its title bar.
            const away = WindowTiling.splitTitleAway(TilingLink.splits, w.address, Compositor.splitTitlesAway);
            const band = Capabilities.pluginPresent && !w.fullscreen ? ClientChrome.band(w, Capabilities.has(ClientChrome.FEATURE), Tokens.windowTitlebarHeight, away) : 0;
            return {
                x: w.x,
                y: w.y - band,
                w: w.w,
                h: w.h + band,
                fullscreen: w.fullscreen,
                stamp: w.toplevel && Compositor.recency.has(w.toplevel) ? Compositor.recency.get(w.toplevel) : 0
            };
        });
    }

    // The frame a display opens with in the Selected Portion modes (its last one, else centred), and the one to keep for it.
    // Remember Last Selection off: the centred frame, and nothing is kept.
    function frameFor(name: string, bounds: var): var {
        return Model.selectionFor(Settings.captureRememberSelection ? Settings.captureLastSelection : "", name, bounds, Tokens.captureFrameMinSize);
    }

    function rememberFrame(name: string, frame: var): void {
        if (Settings.captureRememberSelection)
            Settings.setCaptureOption("lastSelection", Model.withSelection(Settings.captureLastSelection, name, frame));
    }

    // Hide Desktop Icons: the toolbar is open, or its helper was started a moment ago and has not written its state yet.
    readonly property bool armed: open || launch.running || settle.running
    Binding {
        target: CaptureState
        property: "armed"
        value: root.armed
    }

    // Calm while recording (Options > Calm While Recording) writes nothing: Notifications silences its banners while the helper
    // records and the option is on (CaptureFile.recordingCalm), while the screen is being filmed. The person's own Calm is never
    // read back or changed here.

    // The window list of Capture Selected Window comes from Hyprland's window data, read again when the mode shows (a window
    // moved since the shell last read it).
    onModeChanged: {
        if (open && mode === "window")
            Compositor.refreshToplevels();
    }

    // The surface stays mapped focusReturn.releaseHoldMs after it gives the keyboard back (KeyboardRelease); a moment more lets
    // the window's focus come back (FocusReturn) before the helper's picture or crosshair.
    Timer {
        id: launch
        interval: Tokens.focusReturnReleaseHoldMs + 300
        onTriggered: {
            const args = root.pending;
            root.pending = null;
            if (args && !SessionState.locked) {
                settle.restart();
                CaptureState.run(args);
            }
        }
    }

    // Draw on Screen (CaptureDraw.qml): built on its first use by its file, not by its type, so that the shell loads the compiled drawing
    // module (Grassfield.Drawing) only then, and runs without it.
    readonly property var drawing: drawLoader.item
    LazyLoader {
        id: drawLoader
        source: Qt.resolvedUrl("CaptureDraw.qml")
    }

    // The drawing freezes the screen under it: the tools' own request, through the one run (`launch`). Pictures it no longer waits for
    // are nobody's, so CaptureFrozen cancels them.
    Connections {
        target: root.drawing

        function onFreezeWanted(): void {
            root.tool = "draw";
            root.pending = ["freeze"];
            launch.restart();
        }

        function onFreezingChanged(): void {
            if (root.drawing.freezing || root.tool !== "draw")
                return;
            root.tool = "";
            if (root.pending !== null && root.pending[0] === "freeze")
                root.pending = null;
        }
    }

    // Search asks for a tool (CaptureState.toolWanted), as the toolbar's button does.
    Connections {
        target: CaptureState

        function onToolWanted(name: string): void {
            root.startTool(name);
        }
    }

    // The helper's state is not written yet when it has just started: the desktop icons stay hidden for this long (a phase that is
    // not idle keeps them hidden after it).
    Timer {
        id: settle
        interval: Tokens.captureIconsSettleMs
    }

    IpcHandler {
        target: "capture"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        // Shift-Super-5 (bindings.lua): opens the toolbar, or closes it.
        function toggle(): void {
            root.toggle();
        }

        // A tool (nested checks): "color", "ruler" or "draw".
        function tool(name: string): void {
            if (VisualFixtures.dev)
                root.startTool(name);
        }

        function open(): void {
            if (VisualFixtures.dev)
                root.show();
        }

        function close(): void {
            if (VisualFixtures.dev)
                root.hide();
        }

        // JSON of the toolbar's state and of the helper's as the shell reads it (nested checks).
        function status(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return JSON.stringify({
                open: root.open,
                screen: root.screenName,
                mode: root.mode,
                recorder: root.recorder,
                options: root.options,
                phase: CaptureState.phase,
                frozen: root.frozen.open ? (root.frozen.tooling ? root.frozen.tool : root.frozen.session.mode) : "",
                drawing: root.drawing !== null && root.drawing.open ? (root.drawing.frozen ? "frozen" : "live") : "",
                secondsLeft: CaptureState.secondsLeft,
                elapsed: CaptureState.recording ? CaptureState.elapsedText : ""
            });
        }
    }

    CaptureToolbar {
        controller: root
    }

    CaptureCountdown {}

    // The frozen screen and its loupe (slices A5 and A6): shown whenever the helper holds frozen frames, the toolbar's or the
    // screenshot key's. Another full-attention surface closes it (ExclusiveSurfaces in shell.qml).
    readonly property alias frozen: frozenScreen
    CaptureFrozen {
        id: frozenScreen
        controller: root
        locked: root.locked
    }

    // The floating thumbnail (A2, A3): it steps aside for the toolbar and for the other full-attention surfaces (`attention`).
    CaptureThumbnails {
        held: root.open || root.attention
    }
}
