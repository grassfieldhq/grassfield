pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import qs.dock
import qs.platform
import qs.services

// The real Dock (shell/dock/Dock.qml, staged by tests/shell/dock_forms.sh with a PanelWindow stand-in), offscreen, in its three forms
// (cahier des charges R-4.2.1 to R-4.2.6; docs/design-system.md section 12.4):
//   - the horizon line by default: the shelf is not drawn (Material.surfaceVisible false) and blurs nothing; the line runs along the
//     whole Dock, its middle dock.indicatorGap + half the thick line below the icons;
//   - nothing magnified: the Dock has no scale at all, and the test pointer on a tile leaves every tile its size and place (R-4.2.1);
//   - a launch shows a pale line a quarter of the icon wide that pulses (R-4.2.2, R-4.2.4);
//   - a hovered icon raises the Mist veil behind it (the Dock then blurs under the veil only);
//   - the Mist shelf (Settings dock.form "shelf", live): the shelf is drawn as Highland Mist, the long line goes, a hovered icon
//     rises dock.shelfLift and no veil shows;
//   - open air (dock.form "open", live; Q-58): neither shelf nor long line, and a hovered icon raises the veil and stays still;
//   - a tile carries its own kind's items only (one icon per tile, no capture outside a minimized tile);
//   - Remove from Dock (docs/design-system.md section 8): the icon dissolves into Mist where it was let go, in motion.normal, the
//     removal sound with it; it neither moves nor grows; under Reduce Motion a fade within motion.reducedMax, no veil; then it
//     is gone;
//   - another edge (dock.position, live): the Dock takes its size and its place in one step (requirement 26).
// Prints "dock-forms: PASS" or the failures.
ShellRoot {
    id: root

    property var win: null
    property var failures: []
    property bool done: false
    property string restXs: ""
    property var opacities: []

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    Dock {
        id: dock
    }

    function find(item: Item, test: var, out: var): var {
        for (const c of item.children) {
            if (test(c))
                out.push(c);
            root.find(c, test, out);
        }
        return out;
    }
    function named(name: string): var {
        const all = root.find(root.win.contentItem, c => c.objectName === name, []);
        return all;
    }
    function gridOf(w: var): Item {
        const g = root.find(w.contentItem, c => c.columns !== undefined && c.rows !== undefined && c.flow !== undefined, []);
        return g.length > 0 ? g[0] : null;
    }
    function tiles(): var {
        return root.gridOf(root.win).children.filter(c => c.width > 0 && c.modelData !== undefined);
    }

    function finish(): void {
        if (root.done)
            return;
        root.done = true;
        console.log(root.failures.length === 0 ? "dock-forms: PASS (" + dock.items.length + " tiles)" : "dock-forms: FAIL " + root.failures.join("; "));
        Qt.quit();
    }

    Timer {
        interval: 60000
        running: true
        onTriggered: {
            root.check("finished in time", false);
            root.finish();
        }
    }

    // Start once the Dock is revealed with its tiles.
    Timer {
        id: start
        interval: 100
        repeat: true
        running: true
        onTriggered: {
            const owners = Object.keys(Compositor.dockOwners);
            const w = owners.length > 0 ? Compositor.dockOwners[owners[0]] : null;
            if (!w || !w.reveal || !w.isDockScreen || dock.items.length < 4 || root.gridOf(w) === null)
                return;
            running = false;
            root.win = w;
            root.horizon();
        }
    }

    // ---- the horizon line, the default ----
    function horizon(): void {
        const w = root.win;
        root.check("the default form is the horizon line (" + w.form + ")", w.form === "horizon");
        const shelf = root.named("dockShelf")[0];
        root.check("the shelf is there to lay the tiles out", shelf !== undefined);
        root.check("but not drawn", shelf && !shelf.surfaceVisible && !shelf.blurActive);
        const line = root.named("dockHorizon")[0];
        root.check("the horizon line shows", line && line.visible);
        if (line && shelf) {
            root.check("along the whole Dock (" + line.width + " for " + shelf.width + ")", Math.abs(line.width - shelf.width) < 0.5 && line.x === 0);
            root.check("dock.lineThickness thick", line.height === Tokens.dockLineThickness);
            const middle = line.y + line.height / 2;
            root.check("its middle below the icons (" + middle + ")", Math.abs(middle - (Tokens.dockPadding + w.iconSize + Tokens.dockIndicatorGap + Tokens.dockIndicatorThickness / 2)) < 0.01);
        }
        root.check("no magnification: the Dock has no scale", w.maxScale === undefined && w.scaleList === undefined);
        root.restXs = root.tiles().map(c => c.x + "/" + c.width).join(",");
        dock.testPointerX = w.baseCenters[1];
        pointerSettle.start();
    }

    Timer {
        id: pointerSettle
        interval: 400
        onTriggered: {
            const w = root.win;
            root.check("the pointer grows no tile", root.tiles().every(c => c.width === w.iconSize || c.width === w.separatorWidth));
            root.check("and moves no tile", root.tiles().map(c => c.x + "/" + c.width).join(",") === root.restXs);
            dock.testPointerX = -1;
            root.launch();
        }
    }

    // ---- a launch: the pale pulsing quarter line ----
    property var launchTile: null
    function launch(): void {
        const t = root.tiles().find(c => (c.modelData.kind === "app") && c.modelData.windows.length === 0);
        root.check("an app tile without a window", t !== undefined);
        if (!t) {
            root.hover();
            return;
        }
        root.launchTile = t;
        const next = Object.assign({}, dock.launching);
        next[t.modelData.key] = Date.now();
        dock.launching = next;
        sampler.running = true;
    }

    FrameAnimation {
        id: sampler
        onTriggered: {
            const line = root.find(root.launchTile, c => c.objectName === "dockLine", [])[0];
            if (line)
                root.opacities.push(line.opacity);
            if (root.opacities.length >= 40 && elapsedTime > 0.7) {
                running = false;
                root.judgeLaunch(line);
            }
        }
    }

    function judgeLaunch(line: var): void {
        const w = root.win;
        root.check("the launching tile's state", root.launchTile.lineState === "launching");
        root.check("its line shows", line && line.visible);
        if (line) {
            root.check("a quarter of the icon (" + line.width + ")", line.width === Math.round(w.iconSize * Tokens.dockIndicatorOne));
            root.check("dock.indicatorThickness thick", line.height === Tokens.dockIndicatorThickness);
            const lo = Math.min(...root.opacities), hi = Math.max(...root.opacities);
            root.check("pale (" + hi + ")", hi <= Tokens.dockLaunchingOpacity + 0.001);
            root.check("and pulsing (" + lo + " to " + hi + ")", hi - lo > 0.05);
        }
        dock.launching = ({});
        root.hover();
    }

    // ---- hover: the veil ----
    // The region the compositor is asked to blur is where the veil is drawn, in numbers (a region that follows an item does not hear
    // its tile move).
    function blurIsUnder(veil: Item, where: string): void {
        const region = root.win.BackgroundEffect.blurRegion;
        const at = veil.mapToItem(null, 0, 0);
        root.check("the blur is the veil's place " + where + " (" + (region ? region.x + "," + region.y + " " + region.width + "x" + region.height : "none") + " for " + at.x + "," + at.y + " " + veil.width + "x" + veil.height + ")",
            region !== null && region.item === null && Math.abs(region.x - at.x) <= 0.5 && Math.abs(region.y - at.y) <= 0.5 && Math.abs(region.width - veil.width) <= 0.5 && Math.abs(region.height - veil.height) <= 0.5);
    }
    property var hoverTile: null
    function hover(): void {
        root.hoverTile = root.tiles().find(c => c.modelData.kind === "app" || c.modelData.kind === "files");
        root.hoverTile.hoverHeld = true;
        veilSettle.start();
    }

    Timer {
        id: veilSettle
        interval: 400
        onTriggered: {
            const w = root.win;
            const veil = root.find(root.hoverTile, c => c.objectName === "dockVeil", [])[0];
            root.check("the veil rises behind the hovered icon", veil !== undefined && veil.visible && veil.mist && veil.mistClass === "dock");
            if (veil) {
                root.check("the veil is the Dock's Mist, whole (" + veil.opacity + ")", veil.opacity === 1);
                root.check("dock.veilRadius at this size", Math.abs(veil.radius - Tokens.dockVeilRadius * w.iconSize / Tokens.dockIconSize) < 0.001);
                root.check("the icon inset in it", veil.width === w.iconSize + 2 * Math.round(Tokens.dockVeilInset / 2));
            }
            root.check("the Dock blurs under the veil", w.veilItem !== null);
            if (veil) {
                root.blurIsUnder(veil, "under a tile at rest");
                // An app that opens meanwhile moves the row under the pointer: the blur goes with the veil (VQ-063).
                root.hoverTile.glide = 24;
                root.blurIsUnder(veil, "under a tile that glides");
                root.hoverTile.glide = 0;
            }
            root.check("the horizon line keeps the icon still", root.hoverTile.hoverLift === 0);
            // Over another icon, then back before the first veil has faded: the Dock still blurs under the hovered icon's veil
            // once the other one has gone.
            root.otherTile = root.tiles().find(c => c !== root.hoverTile && c.modelData.kind !== "separator");
            root.hoverTile.hoverHeld = false;
            root.otherTile.hoverHeld = true;
            backToFirst.start();
        }
    }

    property var otherTile: null
    Timer {
        id: backToFirst
        interval: 40
        onTriggered: {
            root.otherTile.hoverHeld = false;
            root.hoverTile.hoverHeld = true;
            veilBack.start();
        }
    }

    Timer {
        id: veilBack
        interval: 600
        onTriggered: {
            const w = root.win;
            const veil = root.find(root.hoverTile, c => c.objectName === "dockVeil", [])[0];
            root.check("the other icon's veil went", root.find(root.otherTile, c => c.objectName === "dockVeil", []).length === 0);
            root.check("back on an icon whose veil was still fading, the Dock blurs under it", veil !== undefined && w.veilItem === veil);
            root.hoverTile.hoverHeld = false;
            Settings.setDockForm("shelf");
            shelfSettle.start();
        }
    }

    // ---- the Mist shelf ----
    property point restTile
    property point restIcon
    function iconBoxOf(t: Item): Item {
        return root.find(t, c => c.objectName === "dockIconBox", [])[0];
    }
    Timer {
        id: shelfSettle
        interval: 300
        onTriggered: {
            const w = root.win;
            root.check("the form follows the setting live (" + w.form + ")", w.form === "shelf");
            const shelf = root.named("dockShelf")[0];
            root.check("the shelf is drawn", shelf && shelf.surfaceVisible);
            root.check("as Highland Mist", shelf && shelf.mist && shelf.mistClass === "dock");
            const line = root.named("dockHorizon")[0];
            root.check("the long line goes", line && !line.visible);
            root.restTile = root.hoverTile.mapToItem(null, 0, 0);
            root.restIcon = root.iconBoxOf(root.hoverTile).mapToItem(null, 0, 0);
            root.hoverTile.hoverHeld = true;
            liftSettle.start();
        }
    }

    Timer {
        id: liftSettle
        interval: 400
        onTriggered: {
            root.check("a hovered icon rises dock.shelfLift (" + root.hoverTile.hoverLift + ")", root.hoverTile.hoverLift === Tokens.dockShelfLift);
            const tileNow = root.hoverTile.mapToItem(null, 0, 0);
            const iconNow = root.iconBoxOf(root.hoverTile).mapToItem(null, 0, 0);
            root.check("the tile and its hit box stay put (the hover never leaves from under the pointer)", tileNow.x === root.restTile.x && tileNow.y === root.restTile.y);
            root.check("the icon itself rises (" + (root.restIcon.y - iconNow.y) + ")", Math.abs(root.restIcon.y - iconNow.y - Tokens.dockShelfLift) < 0.01);
            root.check("no veil on the shelf", root.find(root.hoverTile, c => c.objectName === "dockVeil", []).length === 0);
            root.hoverTile.hoverHeld = false;
            // One kind per tile: no tile holds more than one themed icon, and only a minimized tile holds a capture.
            for (const t of root.tiles()) {
                const icons = root.find(t, c => c.oversample !== undefined && c.modeActive !== undefined, []);
                root.check("one icon item in a " + t.modelData.kind + " tile (" + icons.length + ")", icons.length <= 1);
                const captures = root.find(t, c => c.captureSource !== undefined, []);
                root.check("no capture in a " + t.modelData.kind + " tile", captures.length === 0);
            }
            Settings.setDockForm("open");
            openSettle.start();
        }
    }

    // ---- open air (Q-58) ----
    Timer {
        id: openSettle
        interval: 300
        onTriggered: {
            const w = root.win;
            root.check("open air follows the setting live (" + w.form + ")", w.form === "open");
            const shelf = root.named("dockShelf")[0];
            root.check("open air draws no shelf", shelf && !shelf.surfaceVisible && !shelf.blurActive);
            const line = root.named("dockHorizon")[0];
            root.check("and no long line", line && !line.visible);
            root.hoverTile.hoverHeld = true;
            openVeilSettle.start();
        }
    }

    Timer {
        id: openVeilSettle
        interval: 400
        onTriggered: {
            const w = root.win;
            const veil = root.find(root.hoverTile, c => c.objectName === "dockVeil", [])[0];
            root.check("in open air the veil rises behind the hovered icon", veil !== undefined && veil.visible && veil.mist && veil.mistClass === "dock");
            root.check("the Dock blurs under that veil only", w.veilItem !== null);
            root.check("open air keeps the icon still", root.hoverTile.hoverLift === 0);
            root.hoverTile.hoverHeld = false;
            Settings.setDockForm("horizon");
            root.dissolveStage(false);
        }
    }

    // ---- Remove from Dock: the dissolve ----
    property var ghost: null
    property bool ghostReduced: false
    property var soundsAsked: []
    function layer(): Item {
        return root.named("dockDissolveLayer")[0];
    }
    function dissolveStage(reduced: bool): void {
        const app = root.tiles().find(c => c.modelData.kind === "app");
        root.check("an app tile to remove", app !== undefined);
        if (!app) {
            root.finish();
            return;
        }
        root.ghostReduced = reduced;
        root.soundsAsked = [];
        const argvBefore = Sounds.lastArgv;
        root.ghost = root.win.dissolve(app.modelData, app.label, Qt.point(12, 8));
        const g = root.ghost;
        const tag = reduced ? " (Reduce Motion)" : "";
        root.check("the dissolve starts" + tag, g !== null && g.objectName === "dockDissolve" && g.running);
        if (!g) {
            root.finish();
            return;
        }
        root.check("over the tiles, where the icon was let go" + tag, g.parent === root.layer() && g.x === 12 && g.y === 8 && g.width === root.win.iconSize);
        const asked = root.soundsAsked.indexOf("dock-remove") >= 0 || (Sounds.lastArgv !== argvBefore && Sounds.lastArgv !== null && Sounds.lastArgv.join(" ").indexOf("grassfield-dock-remove.wav") >= 0);
        root.check("the removal sound starts with it" + tag, asked);
        const veil = root.find(g, c => c.objectName === "dockDissolveVeil", [])[0];
        if (reduced) {
            root.check("Reduce Motion: a fade within motion.reducedMax", g.plan.duration <= Tokens.motionReducedMax);
            root.check("Reduce Motion: no veil", veil !== undefined && !veil.visible);
        } else {
            root.check("motion.normal", g.plan.duration === Tokens.motionNormal);
            root.check("into the Dock's Mist", veil !== undefined && veil.visible && veil.mist && veil.mistClass === "dock" && Math.abs(veil.radius - Tokens.dockVeilRadius * g.size / Tokens.dockIconSize) < 0.001);
        }
        midDissolve.interval = Math.round(g.plan.duration / 2);
        midDissolve.start();
    }
    Connections {
        target: Sounds

        function onDevSuppressed(what: string): void {
            root.soundsAsked.push(what);
        }
    }
    Timer {
        id: midDissolve
        onTriggered: {
            const g = root.ghost;
            const tag = root.ghostReduced ? " (Reduce Motion)" : "";
            root.check("half way the icon is fading (" + g.iconAmount + ")" + tag, g.iconAmount > 0 && g.iconAmount < 1);
            root.check("it does not move or grow" + tag, g.x === 12 && g.y === 8 && g.scale === 1 && g.width === root.win.iconSize);
            if (!root.ghostReduced)
                root.check("the veil is up (" + g.veilAmount + ")", g.veilAmount > 0);
            dissolveDone.interval = Math.round(g.plan.duration / 2) + 300;
            dissolveDone.start();
        }
    }
    Timer {
        id: dissolveDone
        onTriggered: {
            const tag = root.ghostReduced ? " (Reduce Motion)" : "";
            root.check("then it is gone" + tag, root.layer().children.length === 0);
            if (!root.ghostReduced) {
                // The harness has no shell.qml to bind Appearance to the settings (shell.qml does): set it as the shell would.
                Appearance.reduceMotion = true;
                reducedSettle.start();
            } else {
                Appearance.reduceMotion = false;
                root.edge("left");
            }
        }
    }
    Timer {
        id: reducedSettle
        interval: 200
        onTriggered: root.dissolveStage(true)
    }

    // ---- another edge: the size and the place in one step ----
    // The window takes its new shape after the edge has changed; measured in the window, the Dock shrank to its smallest size
    // first, and the windows that follow its place could stop there (tiling.md TL42).
    property var zones: []
    property string edgeAsked: ""
    function edge(name: string): void {
        root.edgeAsked = name;
        root.zones = [];
        Settings.setDockPosition(name);
        edgeSettle.start();
    }
    Connections {
        target: root.win

        function onExclusiveZoneChanged(): void {
            root.zones.push(root.win.exclusiveZone);
        }
    }
    Timer {
        id: edgeSettle
        interval: 800
        onTriggered: {
            const w = root.win, name = root.edgeAsked;
            root.check("on the " + name + " edge", w.edge === name);
            // The stand-in's window keeps its first shape: the size is the display's, whatever the window has.
            root.check("its size on the " + name + " (" + w.iconSize + ")", w.iconSize === Settings.dockSize);
            root.check("its place in one step at most on the " + name + " (" + root.zones.join(", ") + ")", root.zones.length <= 1);
            if (name === "left")
                root.edge("bottom");
            else
                root.finish();
        }
    }
}
