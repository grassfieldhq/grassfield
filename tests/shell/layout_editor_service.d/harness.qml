pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.layouts
import qs.lib
import qs.platform
import qs.services

// The Layout Editor as the shell runs it (docs/specs/tiling.md TL37) and the active layouts (TL38): shell/layouts staged by
// tests/shell/layout_editor_service.sh with a PanelWindow stand-in, offscreen, a dev session with scratch state. The compositor's
// features are given by the test (Capabilities.features). Steps:
//   a  the plugin takes no layouts of the person's: nothing opens
//   b  locked, then a security sheet: nothing opens
//   c  open: the two surfaces are built, the editor starts with a copy of the display's layout, not stored
//   d  the lock closes it with changes: they wait, the window goes
//   e  open again: the changes are there; Save stores them and the window goes
//   f  the person's layout is offered first; chosen for a desktop it is active there, and goes with the desktop
//   g  without the plugin the built-in ones are active, and the choices of the person's layouts stay kept
//   h  a layout that no longer exists is no choice, and a later one with its id takes nothing of it
// Prints "layout-editor-service: PASS" or FAIL and the first failure.
ShellRoot {
    id: root

    property string failure: ""
    property var features: []
    property var kept: []
    property int step: 0

    function check(cond: bool, what: string): void {
        console.info("layout-editor-service: " + (cond ? "ok " : "BAD ") + what);
        if (!cond && root.failure === "")
            root.failure = what;
    }

    function finish(): void {
        console.info("layout-editor-service: " + (root.failure === "" ? "PASS" : "FAIL " + root.failure));
        Qt.quit();
    }

    LayoutEditorHost {
        id: host
        locked: SessionState.locked
    }

    Timer {
        id: tick
        interval: 600
        running: true
        onTriggered: {
            const editor = host.window ? host.window.editor : null;
            switch (root.step) {
            case 0:
                if (!Settings.loaded || Screens.names.length === 0) {
                    tick.restart();
                    return;
                }
                Layouts.edit("OFF-1", "");
                root.check(!host.open && !Layouts.canEdit, "a: nothing opens without the compositor extension's layouts");
                Capabilities.features = ["window-tiling", "tiling-arrange", "tiling-layouts", "tiling-custom-layouts"];
                Capabilities.pluginPresent = true;
                SessionState.locked = true;
                Layouts.edit("OFF-1", "");
                root.check(Layouts.canEdit && !host.open && !host.built, "b: nothing opens while the session is locked");
                SessionState.locked = false;
                SessionState.securityKeyboard = true;
                Layouts.edit("OFF-1", "");
                root.check(!host.open, "b: nothing opens under a security sheet");
                SessionState.securityKeyboard = false;
                Layouts.edit("OFF-1", "");
                break;
            case 1:
                root.check(host.open && host.built && editor !== null, "c: the editor is up");
                root.check(host.window.progress === 1, "c: it has faded in");
                root.check(editor !== null && editor.session.layouts.length === 1 && !editor.changed && editor.canSave, "c: a first layout to start with");
                root.check(editor !== null && editor.width === 1920 && editor.height === 1080, "c: over the display's work area");
                root.check(Settings.windowLayouts.length === 0, "c: nothing is stored yet");
                editor.showZone(0);
                editor.splitZone("rows");
                root.check(editor.zones.length === 3, "c: a zone was split (" + editor.zones.length + " zones)");
                SessionState.locked = true;
                break;
            case 2:
                root.check(!host.open && !host.built && host.window === null, "d: the lock closed it and the window went");
                root.check(host.draft !== null && Settings.windowLayouts.length === 0, "d: the changes wait, not stored");
                SessionState.locked = false;
                Layouts.edit("", "");
                break;
            case 3:
                root.check(host.open && editor !== null && editor.zones.length === 3 && editor.changed, "e: the changes are there again");
                editor.save();
                break;
            case 4:
                root.check(!host.open && !host.built && host.draft === null, "e: saved, the window went");
                root.check(Settings.windowLayouts.length === 1 && Settings.windowLayouts[0].zones.length === 3, "e: one layout stored with three zones");
                root.check(Layouts.own.length === 1 && Layouts.layoutsOn("OFF-1")[0].id === Layouts.own[0].id && Layouts.layoutsOn("OFF-1").length > 1,
                    "f: it is offered before the built-in ones");
                root.check(Layouts.activeOn("OFF-1", 3) === "left-right", "f: the display's first built-in layout is active by default");
                Layouts.choose(3, Layouts.own[0].id);
                root.check(Layouts.activeOn("OFF-1", 3) === Layouts.own[0].id && Layouts.activeOn("OFF-1", 4) === "left-right", "f: active on its desktop only");
                Layouts.choose(3, "no-such-layout");
                root.check(Layouts.activeOn("OFF-1", 3) === Layouts.own[0].id, "f: an unknown layout is refused");
                break;
            case 5:
                Compositor.desktopRemoved(3);
                break;
            case 6:
                root.check(Layouts.activeOn("OFF-1", 3) === "left-right", "f: the choice went with the desktop");
                Layouts.choose(4, Layouts.own[0].id);
                // Without the plugin no layout of the person's is offered, and what another desktop has stays kept.
                root.features = Array.from(Capabilities.features);
                Capabilities.features = [];
                root.check(Layouts.activeOn("OFF-1", 4) === "left-right", "g: no plugin: the built-in one is active");
                root.check(Layouts.cycle("OFF-1", false) === "", "g: no plugin: no next layout");
                Layouts.choose(5, "quarters");
                Compositor.desktopRemoved(5);
                break;
            case 7:
                Capabilities.features = root.features;
                root.check(Layouts.activeOn("OFF-1", 4) === Layouts.own[0].id, "g: the plugin back, the choice is there again (" + Layouts.activeOn("OFF-1", 4) + ")");
                root.kept = Settings.windowLayouts;
                Settings.setWindowSets([{id: "set-1", name: "Work", windows: [{app: "web", display: "x", desktop: 1, frame: [0, 0, 500, 500], layout: root.kept[0].id, zone: 1}]}]);
                Layouts.save([]);
                break;
            case 8:
                root.check(Layouts.own.length === 0 && Layouts.activeOn("OFF-1", 4) === "left-right", "h: a layout that is gone is no choice");
                Settings.setWindowLayouts(root.kept);
                break;
            case 9:
                root.check(Layouts.own.length === 1 && Layouts.activeOn("OFF-1", 4) === "left-right", "h: a new one with its id takes nothing of it");
                root.check(Settings.windowSets.length === 1 && Settings.windowSets[0].windows[0].layout === undefined, "h: nor in Mise en place");
                root.finish();
                return;
            }
            root.step++;
            tick.restart();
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
