pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.layouts
import qs.lib
import qs.platform
import qs.services

// The Layout Strip as the shell runs it (docs/specs/tiling.md TL40): shell/layouts staged by tests/shell/layout_strip_service.sh with a
// PanelWindow stand-in, offscreen, a dev session with scratch state. The plugin's events are given by the test
// (Compositor.layoutStrip). Steps:
//   0  the person's layouts reach the plugin once a settings file was read, not before nor without one (it would free their windows)
//   a  the active layout of each display, as the plugin takes it for a move with Shift
//   b  locked: none comes; for an unknown display: none either
//   c  open: built under the menu bar, in the middle, the person's layout first, its boxes published once
//   d  a zone under the pointer lights; the boxes stay where they are; the suggestions of a drop are already awaited (after a quick
//      release the notice of the placement comes before the strip's last event)
//   e  closed: it fades, then goes, and the suggestions of the drop are asked for
//   f  the lock takes it away at once
// Prints "layout-strip-service: PASS" or FAIL and the first failure.
ShellRoot {
    id: root

    property string failure: ""
    property int step: 0
    readonly property var over: ({open: true, address: "abc123", output: "OFF-1", layout: "", zone: -1, fit: {zones: [], places: []}})

    function check(cond: bool, what: string): void {
        console.info("layout-strip-service: " + (cond ? "ok " : "BAD ") + what);
        if (!cond && root.failure === "")
            root.failure = what;
    }

    function finish(): void {
        console.info("layout-strip-service: " + (root.failure === "" ? "PASS" : "FAIL " + root.failure));
        Qt.quit();
    }

    function wait(ms: int): void {
        root.step++;
        tick.interval = ms;
        tick.restart();
    }

    LayoutStripHost {
        id: host
    }

    property string published: ""
    readonly property var features: ["window-tiling", "tiling-arrange", "tiling-layouts", "tiling-custom-layouts", "tiling-drag-layouts"]

    // A plugin that answers before the settings are read, as after a restart of the shell.
    Component.onCompleted: {
        const early = !Settings.loaded;
        Capabilities.features = root.features;
        Capabilities.pluginPresent = true;
        root.check(early && Compositor.canCustomLayouts && Compositor.layoutsSent === "", "0: nothing sent before the settings are read (" + early + ", '" + Compositor.layoutsSent + "')");
    }

    Timer {
        id: tick
        interval: 600
        running: true
        onTriggered: {
            const win = host.window;
            switch (root.step) {
            case 0:
                if (!Settings.loaded || Screens.names.length === 0) {
                    tick.restart();
                    return;
                }
                root.check(!Settings.validRead && Compositor.layoutsSent === "", "0: nor without a settings file (" + Compositor.layoutsSent + ")");
                root.check(Layouts.activeSet === '{"outputs":[{"name":"OFF-1","layout":"left-right"}]}', "a: the display's first layout is active (" + Layouts.activeSet + ")");
                Settings.setWindowLayouts([{id: "user-1", name: "Work", zones: [[0, 0, 40, 120], [40, 0, 80, 120]]}]);
                break;
            case 1:
                SessionState.locked = true;
                Compositor.layoutStrip(root.over);
                root.check(!host.open && !host.built, "b: none comes over the lock");
                SessionState.locked = false;
                Compositor.layoutStrip(Object.assign({}, root.over, {output: "GONE-1"}));
                root.check(!host.open && !host.built, "b: none for a display that is not there");
                Compositor.layoutStrip(root.over);
                break;
            case 2:
                root.check(host.open && win !== null && win.progress === 1, "c: it came down");
                root.check(Compositor.layoutsSent === Compositor.ownLayouts && Compositor.layoutsSent.includes("user-1"), "0: sent once it says something (" + Compositor.layoutsSent + ")");
                if (win === null) {
                    root.finish();
                    return;
                }
                root.check(win.strip.shown[0].id === "user-1" && win.strip.shown.length > 1, "c: the person's layout is first");
                root.check(win.strip.y === Tokens.menubarHeight + Tokens.spacingSm, "c: just under the menu bar (" + win.strip.y + ")");
                root.check(Math.abs(win.strip.x + win.strip.width / 2 - 960) <= 1, "c: in the display's middle");
                root.check(win.strip.opacity === 1, "c: in full view");
                root.published = win.published;
                root.check(root.published.startsWith("OFF-1|"), "c: its boxes were published (" + root.published + ")");
                Compositor.layoutStrip(Object.assign({}, root.over, {layout: "user-1", zone: 1}));
                root.check(win.strip.layoutId === "user-1" && win.strip.zone === 1, "d: the zone under the pointer is lit");
                Compositor.layoutStrip(Object.assign({}, root.over, {fit: {zones: ["4,0,8,12"], places: []}}));
                root.check(JSON.stringify(win.strip.shown[0].disabledZones) === "[1]", "d: a zone the window does not fit is greyed");
                root.check(win.published === root.published, "d: the boxes did not move");
                root.check(Compositor.suggestionAsked !== null && Compositor.suggestionAsked.address === "abc123", "d: a drop's suggestions are awaited before the strip closes");
                Compositor.suggestionAsked = null;
                Compositor.layoutStrip({open: false});
                root.check(!host.open && host.built, "e: it fades before it goes");
                root.check(Compositor.suggestionAsked !== null && Compositor.suggestionAsked.address === "abc123", "e: the drop's suggestions are awaited");
                break;
            case 3:
                root.check(!host.built && host.window === null, "e: the surface went");
                Compositor.layoutStrip(root.over);
                break;
            case 4:
                root.check(host.open && host.built, "f: another drag");
                SessionState.locked = true;
                root.check(!host.open, "f: the lock takes it away");
                SessionState.locked = false;
                root.finish();
                return;
            }
            root.wait(700);
        }
    }

    // A run that never ends is a failure, not a hang.
    Timer {
        interval: 40000
        running: true
        onTriggered: {
            root.check(false, "the steps ended in time (stuck at step " + root.step + ")");
            root.finish();
        }
    }
}
