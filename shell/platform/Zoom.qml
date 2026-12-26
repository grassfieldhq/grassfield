pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Grassfield.Ui
import qs.lib
import qs.platform.shortcuts
import qs.services // layering-exception: GF-087
import "Minimized.js" as Minimized
import "Zoom.js" as ZoomLogic

// Screen magnification (Settings > Accessibility > Zoom, GF-064). The stored state (accessibility.zoom, zoomLevel) is
// sent to Hyprland as `cursor:zoom_factor` whenever it changes and once when the settings are read; the keyboard
// (Super+Alt+8 toggle, Super+Alt+= / Super+Alt+- level, config/hypr/grassfield/bindings.lua) goes through the `zoom` IPC
// target and changes the stored state, so the Settings page follows. The zoom stays on at the lock screen (whoever
// needs it must be able to read the password field). The compositor magnifies around the pointer only, so the shell brings the
// pointer to what the keyboard acts on (audit of 2026-12-25: with the pointer at the top left the password field never came into the
// picture): the field of the lock screen as it locks; the focus and the text cursor of the shell's own surfaces (ZoomFollow.qml) and
// of the apps (zoom-focus.py, from the accessibility bus, only while the zoom is on). Reduce Motion turns the compositor's zoom animation off
// (Minimized.js motionLeaves) and a config reload sends the factor again. Degrades quietly: outside Hyprland (no IPC) nothing is
// sent; a Hyprland that rejects the call leaves the screen unmagnified (the Lua call is under pcall). Event-driven.
Singleton {
    id: root

    // Set by shell.qml once the settings are read (a default state is never sent before that).
    property bool ready: false
    readonly property real factor: ZoomLogic.factor(Settings.zoomOn, Settings.zoomLevel)

    // What the keyboard acts on is shown this long after it changed, ms.
    readonly property int settleMs: 60
    // Where the pointer was last put or seen, in the pixels of its screen: {screen, x, y}, null when not known.
    property var at: null

    // Brings `box` ({x, y, w, h}, the pixels of `screen`) into the picture: the pointer goes to its far end, unless it is near enough
    // already. `pointer`: where the pointer is on that screen when the caller sees it, null otherwise.
    function show(screen: ShellScreen, box: var, pointer: var): void {
        if (!root.ready || root.factor <= 1 || !screen)
            return;
        const known = pointer ?? (root.at !== null && root.at.screen === screen.name ? root.at : null);
        const c = ZoomLogic.placeFor(root.factor, known, box, {w: screen.width, h: screen.height});
        if (c === null)
            return;
        const x = Math.max(0, Math.min(screen.width - 1, c.x));
        const y = Math.max(0, Math.min(screen.height - 1, c.y));
        const request = ZoomLogic.moveRequest(screen.x + x, screen.y + y);
        if (request === "")
            return;
        root.at = {screen: screen.name, x: x, y: y};
        Hyprland.dispatch(request);
    }

    // The person moved the pointer over the desktop meanwhile: where the picture is now.
    Connections {
        target: PointerTracker
        enabled: root.factor > 1

        function onMoved(screen: string, x: real, y: real): void {
            root.at = {screen: screen, x: x, y: y};
        }
    }

    // The lock: its password field, in the middle above the foot of the screen (LockView: lock.bottomMargin, lock.fieldHeight). The
    // surface is another process's; it is there a moment after the state says locked, and it is shown again then.
    Connections {
        target: SessionState
        enabled: root.factor > 1

        function onLockedChanged(): void {
            if (SessionState.locked)
                lockField.restart();
        }
    }
    Timer {
        id: lockField
        interval: Tokens.lockFadeInMs
        onTriggered: {
            const screen = Screens.list.find(s => s.name === Compositor.activeScreenName) ?? null;
            root.at = null;
            // The pointer may be anywhere: it goes under the field (the middle of three times its height), so that the whole field shows.
            if (screen !== null)
                root.show(screen, {x: (screen.width - Tokens.lockFieldWidth) / 2, y: screen.height - Tokens.lockBottomMargin - 2 * Tokens.lockFieldHeight, w: Tokens.lockFieldWidth, h: 3 * Tokens.lockFieldHeight}, null);
        }
    }

    // The apps: "x y w h" in the pixels of the window that has the keyboard.
    Process {
        id: focusReader
        running: root.ready && root.factor > 1 && !Mode.dev
        stdinEnabled: true
        command: ["python3", "-I", Quickshell.shellPath("platform/zoom-focus.py")]
        stdout: SplitParser {
            onRead: line => root.showInWindow(line)
        }
        onExited: code => {
            if (code === 3)
                console.warn("grassfield: the zoom cannot follow the keyboard in the apps (no accessibility bus or no python-gobject)");
        }
    }

    function showInWindow(line: string): void {
        const m = /^(-?\d+) (-?\d+) (\d+) (\d+)$/.exec(line);
        const top = Compositor.focusedToplevel ? Compositor.hyprlandToplevel(Compositor.focusedToplevel) : null;
        const data = top ? top.lastIpcObject : null;
        const at = Minimized.listOf(data ? data.at : null, []);
        if (!m || at.length !== 2)
            return;
        const screen = Screens.list.find(s => s.name === Compositor.activeScreenName) ?? null;
        if (screen !== null)
            root.show(screen, {x: at[0] - screen.x + Number(m[1]), y: at[1] - screen.y + Number(m[2]), w: Number(m[3]), h: Number(m[4])}, null);
        // A window moved since it was last read (Hyprland says nothing of a floating move): right for the next key.
        Compositor.requestWindowRefresh();
    }

    function apply(): void {
        if (!root.ready)
            return;
        const request = ZoomLogic.request(root.factor);
        if (request !== "")
            Hyprland.dispatch(request);
    }

    // A config reload resets the compositor's options: the zoom is sent again (as Pointer does for its theme).
    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "configreloaded")
                root.apply();
        }
    }

    onFactorChanged: root.apply()
    onReadyChanged: root.apply()

    IpcHandler {
        target: "zoom"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function toggle(): void {
            Settings.setZoom(!Settings.zoomOn);
        }

        // Zooming in while off turns zoom on at the stored level.
        function zoomIn(): void {
            if (!Settings.zoomOn)
                Settings.setZoom(true);
            else
                Settings.setZoomLevel(ZoomLogic.step(Settings.zoomLevel, 1));
        }

        function zoomOut(): void {
            if (Settings.zoomOn)
                Settings.setZoomLevel(ZoomLogic.step(Settings.zoomLevel, -1));
        }
    }
}
