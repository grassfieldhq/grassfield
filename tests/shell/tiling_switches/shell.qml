pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.platform
import qs.services
import "platform/WindowTiling.js" as WindowTiling

// Tiling step 5 (docs/specs/tiling.md TL32, ADR-0036 D36-D38; integrator review of 1c08d6b): the switches of Settings >
// Desktop & Dock > Windows gate the shell itself, on the REAL singletons (scripts/dev/test.sh: offscreen, a dev session whose
// config is under the scratch dir; no compositor: the plugin's features are set by hand). Each step writes grassfield.json
// as the Settings app does (a new file renamed over it) with ONE switch off, waits until Settings shows it, then checks:
//  - all on: a hover "enter" is not refused for the switch, groupForward goes on to groupFront, an arrangement asks for its
//    suggestion, the plugin is sent every switch on and the double-click as set;
//  - a suggestion on screen stays while a setting that is not its switch changes (the control for the next step);
//  - layouts off: TilingHover.show refuses an "enter" ("off"), not an "open" (Super+Ctrl+L, the Window menu); the plugin is
//    sent tilingLayouts false;
//  - suggestions off: the suggestion on screen ends, an arrangement asks for none; the plugin is sent tilingSuggestions false;
//  - tile groups off: groupForward says "off", groupFront (Show Tile Group) still goes on; no key is sent for it;
//  - Fill: sent as zoom without tiling-arrange, as fill with it (D36); each tiling key goes only with its own feature.
//  - the place of the Dock and of the menu bar (TL42): a change of one of their settings asks the tiles to follow, once, with
//    tiling-follow only; the values read at the start, another setting and the same values again do not.
// Each switch changed in the file reaches the plugin: a push follows, holding its new value.
// A plugin that comes back is sent the drop at once, never the fold first (two requests may arrive the other way round).
// The file that was there before is put back at the end. Prints "tiling-switches: PASS (n checks)" or the failures.
// It refuses to run anywhere but scripts/dev/test.sh's scratch config, before touching anything (integrator re-review of
// eb99ef8): run by hand, `qs -p` would point Settings at ~/.config/grassfield, which the live shell applies at once, and the
// Compositor singleton would push the switches to the live compositor.
ShellRoot {
    id: root

    readonly property string file: Settings.configDir + "/grassfield.json"
    readonly property var features: ["config", "window-tiling", "tile-hover", "tiling-layouts", "tiling-groups", "minimize-effect", "drop"]
    readonly property var allOn: [["tilingEdges", "true"], ["tilingMenuBar", "true"], ["tilingOptionDrag", "true"], ["tilingMargins", "true"], ["tilingLayouts", "true"], ["tilingSuggestions", "true"]]
    property var failures: []
    property int checks: 0
    property int step: -1
    property real started: 0
    // When the plugin's features were set: TilingLink fetches the tile groups then, and a fetch that never answers (no
    // hyprctl) ends at its deadline by dropping any suggestion; the steps that show one start after it.
    property real featuresAt: 0
    // The plugin pushes so far when a step acted (Compositor.tilingSendCount).
    property int sendsBefore: 0
    property int turnsShown: 0
    // The effect that each push to a plugin that knows it held.
    property var effects: []

    Connections {
        target: Compositor

        function onTilingSendCountChanged(): void {
            if (Capabilities.has("minimize-effect"))
                root.effects.push(Compositor.minimizeEffect);
        }
    }

    function check(name: string, ok: bool): void {
        checks++;
        if (!ok)
            failures.push(name);
    }

    Process {
        id: sh
    }

    function run(script: string, args: var): void {
        sh.command = ["sh", "-c", script, "sh", root.file].concat(args);
        sh.running = true;
    }

    // grassfield.json with these windows.* keys (the others at their defaults: on), renamed over the file.
    function writeWindows(windows: var): void {
        writeDocument({version: 1, windows: windows});
    }

    function writeDocument(document: var): void {
        run('mkdir -p "$(dirname "$1")" && printf "%s" "$2" > "$1.tmp" && mv "$1.tmp" "$1"', [JSON.stringify(document)]);
    }

    // A step of TL42: `document` is written, and the tiles are asked to follow `sends` more times once `shown`.
    function place(name: string, document: var, shown: var, sends: int): var {
        return {
            name: name,
            act: () => {
                root.sendsBefore = Compositor.reservedPlaceSends;
                root.turnsShown = 0;
                root.writeDocument(Object.assign({version: 1}, document));
            },
            // Compositor asks once the change is complete (Qt.callLater), so the count is read two turns after the setting shows: at once,
            // on a busy machine, it was read before.
            until: () => {
                root.turnsShown = !sh.running && shown() ? root.turnsShown + 1 : 0;
                return root.turnsShown > 2;
            },
            check: () => root.check(name + ": the tiles are asked to follow " + sends + " time(s) (" + (Compositor.reservedPlaceSends - root.sendsBefore) + ")", Compositor.reservedPlaceSends - root.sendsBefore === sends)
        };
    }

    function switches(layouts: bool, suggestions: bool, groups: bool, doubleClick: string): var {
        return {tilingLayouts: layouts, tilingSuggestions: suggestions, tilingGroups: groups, titlebarDoubleClick: doubleClick};
    }

    function shows(layouts: bool, suggestions: bool, groups: bool, doubleClick: string): bool {
        return !sh.running && Settings.windowsTilingLayouts === layouts && Settings.windowsTilingSuggestions === suggestions
            && Settings.windowsTilingGroups === groups && Settings.titlebarDoubleClick === doubleClick;
    }

    // Why this run may not touch its config, "" when it may: test.sh's dev session sets GRASSFIELD_CONFIG_HOME under its scratch
    // GRASSFIELD_TEST_TMP and unsets HYPRLAND_INSTANCE_SIGNATURE; Settings must read that folder and no other.
    function refusal(): string {
        const tmp = Quickshell.env("GRASSFIELD_TEST_TMP");
        const home = Quickshell.env("GRASSFIELD_CONFIG_HOME");
        if (!tmp || !home)
            return "GRASSFIELD_TEST_TMP and GRASSFIELD_CONFIG_HOME are not both set (scripts/dev/test.sh sets them)";
        if (String(home).indexOf(String(tmp) + "/") !== 0)
            return "GRASSFIELD_CONFIG_HOME (" + home + ") is not under GRASSFIELD_TEST_TMP (" + tmp + ")";
        if (Settings.configDir !== String(home))
            return "Settings reads " + Settings.configDir + ", not GRASSFIELD_CONFIG_HOME (" + home + ")";
        if (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE"))
            return "HYPRLAND_INSTANCE_SIGNATURE is set: the switches would be pushed to a live compositor";
        return "";
    }

    function hover(state: string): var {
        return {address: "a", state: state, light: {x: 0, y: 0, w: 14, h: 14}, tileable: true};
    }

    function pushed(key: string): string {
        const pair = Compositor.tilingPushes().find(p => p[0] === key);
        return pair ? pair[1] : "";
    }

    readonly property var suggestion: ({gen: 1, address: "a", layout: "thirds", output: "", zones: [{zone: 1, x: 0, y: 0, w: 600, h: 400}], windows: ["b"]})

    function steps(): var {
        return [{
                name: "backup",
                act: () => {
                    Capabilities.features = root.features;
                    Capabilities.pluginPresent = true;
                    root.featuresAt = Date.now();
                    root.run('if [ -e "$1" ]; then cp -p "$1" "$1.tiling-switches"; fi', []);
                },
                until: () => !sh.running
            }, {
                name: "all on",
                act: () => root.writeWindows(root.switches(true, true, true, "zoom")),
                until: () => root.shows(true, true, true, "zoom") && Date.now() - root.featuresAt > WindowTiling.suggestionWaitMs + 500,
                check: () => {
                    const why = TilingHover.show(root.hover("enter"));
                    root.check("all on: a hover enter is not refused for the switch (" + why + ")", why !== "off");
                    const group = Compositor.groupForward("a");
                    root.check("all on: groupForward goes on to groupFront (" + group + ")", group === "no group");
                    Compositor.askSuggestion("a");
                    root.check("all on: an arrangement asks for its suggestion", Compositor.suggestionAsked !== null && Compositor.suggestionAsked.address === "a");
                    root.check("all on: the plugin is sent every switch on (" + JSON.stringify(Compositor.tilingPushes()) + ")",
                        JSON.stringify(Compositor.tilingPushes()) === JSON.stringify(root.allOn));
                    root.check("all on: the double-click is sent as set (" + Compositor.titlebarDoubleClick + ")", Compositor.titlebarDoubleClick === "zoom");
                }
            }, {
                name: "control",
                act: () => {
                    TilingLink.suggestion = root.suggestion;
                    root.writeWindows(root.switches(true, true, true, "minimize"));
                },
                until: () => root.shows(true, true, true, "minimize"),
                check: () => root.check("control: a suggestion on screen stays while another setting changes", TilingLink.suggestion !== null)
            }, {
                name: "layouts off",
                act: () => {
                    root.sendsBefore = Compositor.tilingSendCount;
                    root.writeWindows(root.switches(false, true, true, "minimize"));
                },
                until: () => root.shows(false, true, true, "minimize"),
                check: () => {
                    const enter = TilingHover.show(root.hover("enter"));
                    root.check("layouts off: a hover enter is refused (" + enter + ")", enter === "off");
                    const open = TilingHover.show(root.hover("open"));
                    root.check("layouts off: an open (Super+Ctrl+L, the Window menu) is not refused for it (" + open + ")", open !== "off");
                    root.check("layouts off: the plugin is sent tilingLayouts false", root.pushed("tilingLayouts") === "false");
                    root.check("layouts off: the change was pushed (" + JSON.stringify(Compositor.tilingSent) + ")", Compositor.tilingSendCount > root.sendsBefore
                        && JSON.stringify(Compositor.tilingSent).indexOf('["tilingLayouts","false"]') >= 0);
                    root.check("layouts off: the other switches are still sent on", root.pushed("tilingSuggestions") === "true" && root.pushed("tilingOptionDrag") === "true");
                    root.check("layouts off: the suggestion on screen stays (not its switch)", TilingLink.suggestion !== null);
                    root.check("layouts off: groupForward is not refused for it", Compositor.groupForward("a") === "no group");
                }
            }, {
                name: "suggestions off",
                act: () => {
                    Compositor.askSuggestion("a");
                    root.sendsBefore = Compositor.tilingSendCount;
                    root.writeWindows(root.switches(true, false, true, "minimize"));
                },
                until: () => root.shows(true, false, true, "minimize"),
                check: () => {
                    root.check("suggestions off: the suggestion on screen ends", TilingLink.suggestion === null);
                    Compositor.askSuggestion("a");
                    root.check("suggestions off: an arrangement asks for none", Compositor.suggestionAsked === null);
                    root.check("suggestions off: the plugin is sent tilingSuggestions false", root.pushed("tilingSuggestions") === "false");
                    root.check("suggestions off: the change was pushed (" + JSON.stringify(Compositor.tilingSent) + ")", Compositor.tilingSendCount > root.sendsBefore
                        && JSON.stringify(Compositor.tilingSent).indexOf('["tilingSuggestions","false"]') >= 0 && JSON.stringify(Compositor.tilingSent).indexOf('["tilingLayouts","true"]') >= 0);
                    const why = TilingHover.show(root.hover("enter"));
                    root.check("suggestions off: a hover enter is not refused for it (" + why + ")", why !== "off");
                }
            }, {
                name: "groups off",
                act: () => root.writeWindows(root.switches(true, true, false, "minimize")),
                until: () => root.shows(true, true, false, "minimize"),
                check: () => {
                    const forward = Compositor.groupForward("a");
                    root.check("groups off: groupForward brings the window alone (" + forward + ")", forward === "off");
                    const front = Compositor.groupFront("a");
                    root.check("groups off: Show Tile Group (groupFront) still goes on (" + front + ")", front === "no group");
                    root.check("groups off: no key is sent for it (" + JSON.stringify(Compositor.tilingPushes()) + ")",
                        JSON.stringify(Compositor.tilingPushes()) === JSON.stringify(root.allOn));
                    Compositor.askSuggestion("a");
                    root.check("groups off: an arrangement still asks for its suggestion", Compositor.suggestionAsked !== null);
                }
            }, {
                name: "fill",
                act: () => root.writeWindows(root.switches(true, true, true, "fill")),
                until: () => root.shows(true, true, true, "fill"),
                check: () => {
                    root.check("fill: sent as zoom without tiling-arrange (" + Compositor.titlebarDoubleClick + ")", Compositor.titlebarDoubleClick === "zoom");
                    Capabilities.features = root.features.concat(["tiling-arrange"]);
                    root.check("fill: sent as fill with tiling-arrange (" + Compositor.titlebarDoubleClick + ")", Compositor.titlebarDoubleClick === "fill");
                    Capabilities.features = ["config", "window-tiling"];
                    root.check("features: with window-tiling alone only the drag keys go (" + JSON.stringify(Compositor.tilingPushes()) + ")",
                        JSON.stringify(Compositor.tilingPushes().map(p => p[0])) === JSON.stringify(["tilingEdges", "tilingMenuBar", "tilingOptionDrag", "tilingMargins"]));
                    Capabilities.features = ["config", "tile-hover"];
                    root.check("features: tilingLayouts goes with tile-hover", JSON.stringify(Compositor.tilingPushes()) === JSON.stringify([["tilingLayouts", "true"]]));
                    Capabilities.features = ["config", "tiling-layouts"];
                    root.check("features: tilingSuggestions goes with tiling-layouts", JSON.stringify(Compositor.tilingPushes()) === JSON.stringify([["tilingSuggestions", "true"]]));
                    Capabilities.features = ["config", "tiling-join"];
                    root.check("features: tilingJoin goes with tiling-join", JSON.stringify(Compositor.tilingPushes()) === JSON.stringify([["tilingJoin", "true"]]));
                    Capabilities.features = ["config", "tiling-drag-layouts"];
                    root.check("features: the keys of the layouts during a drag go with tiling-drag-layouts",
                        JSON.stringify(Compositor.tilingPushes()) === JSON.stringify([["tilingShiftDrag", "true"], ["tilingStrip", "true"]]));
                    Capabilities.pluginPresent = false;
                    root.check("features: nothing goes without the plugin", Compositor.tilingPushes().length === 0);
                }
            }, {
                name: "place, before",
                act: () => {
                    root.check("place: nothing is asked for the values read at the start, nor without tiling-follow", Compositor.reservedPlaceSends === 0);
                    root.effects = [];
                    Capabilities.features = root.features.concat(["tiling-arrange", "tiling-follow"]);
                    Capabilities.pluginPresent = true;
                },
                until: () => root.effects.length > 0,
                check: () => root.check("a plugin that comes back is sent the drop alone (" + root.effects + ")", root.effects.every(effect => effect === "drop"))
            },
            root.place("place: the Dock hides", {dock: {autohide: true}}, () => Settings.dockAutohide, 1),
            root.place("place: another setting", {dock: {autohide: true}, windows: {tilingMargins: false}}, () => !Settings.windowsTilingMargins, 0),
            root.place("place: the Dock stays", {windows: {tilingMargins: false}}, () => !Settings.dockAutohide, 1),
            root.place("place: the Dock on the left, larger", {dock: {position: "left", size: 72}}, () => Settings.dockPosition === "left" && Settings.dockSize === 72, 1),
            root.place("place: the menu bar hides", {dock: {position: "left", size: 72}, menubar: {autoHide: "always"}}, () => Settings.menubarAutoHide === "always", 1), {
                name: "place, an older plugin",
                act: () => {
                    Capabilities.features = root.features;
                    root.sendsBefore = Compositor.reservedPlaceSends;
                    root.writeDocument({version: 1});
                },
                until: () => !sh.running && Settings.dockPosition === "bottom" && Settings.menubarAutoHide === "fullscreen",
                check: () => root.check("place: nothing is asked without tiling-follow", Compositor.reservedPlaceSends === root.sendsBefore)
            }, {
                name: "restore",
                act: () => root.run('if [ -e "$1.tiling-switches" ]; then mv "$1.tiling-switches" "$1"; else rm -f "$1"; fi', []),
                until: () => !sh.running
            }];
    }

    function begin(i: int): void {
        root.step = i;
        root.started = Date.now();
        root.steps()[i].act();
    }

    function finish(): void {
        ticker.stop();
        if (root.failures.length === 0) {
            console.log("tiling-switches: PASS (" + root.checks + " checks)");
            Qt.exit(0);
        } else {
            console.log("tiling-switches: FAIL: " + root.failures.join("; "));
            Qt.exit(1);
        }
    }

    // Each step acts, then waits until Settings shows its file (at most 8 s: the store watches the file and also polls it),
    // then checks. A step that times out is a failure; the next steps still run, the restore last.
    function tick(): void {
        if (root.step < 0) {
            const why = root.refusal();
            if (why !== "") {
                ticker.stop();
                console.log("tiling-switches: FAIL: refused to run, it would replace " + root.file + ": " + why);
                Qt.exit(1);
                return;
            }
            root.begin(0);
            return;
        }
        const s = root.steps()[root.step];
        if (!s.until()) {
            if (Date.now() - root.started < 8000)
                return;
            root.check(s.name + ": timed out waiting for the file and Settings (8 s)", false);
        } else if (s.check) {
            s.check();
        }
        if (root.step + 1 < root.steps().length)
            root.begin(root.step + 1);
        else
            root.finish();
    }

    Timer {
        id: ticker
        interval: 100
        repeat: true
        running: true
        onTriggered: root.tick()
    }
}
