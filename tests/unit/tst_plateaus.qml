import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/platform/Minimized.js" as Minimized
import "../../shell/platform/StagesState.js" as StagesState
import "../../shell/plateaus/Tiers.js" as Tiers

// Plateaus (cahier des charges section 6.5, R-4.8.2, R-4.8.3, R-7.3, R-8.3 and R-8.5; docs/design-system.md 12.14, sections 4.3,
// 8 and 13; docs/specs/stages.md "Shell side"): the window groups other than the current one on plates staged in tiers, the
// front tier the lowest and largest, each tier behind raised and a little smaller, each plate with its group's name; what a
// click, a drop or a key asks of the plugin; the tier's plate, names, keys and fades (Tier.qml, offscreen); the words and the
// module's identifiers. Plateaus.qml itself needs Quickshell (its Reduce Motion gate is tests/shell/reduce_motion_wiring.sh).
// Test names state the user-visible rule. Run with QML_XHR_ALLOW_FILE_READ=1 (the source checks read files).
TestCase {
    id: testCase
    name: "Plateaus"
    when: windowShown
    width: 800
    height: 600
    visible: true

    readonly property var t: ({
            tileWidth: Tokens.plateausTileWidth,
            tileHeight: Tokens.plateausTileHeight,
            tierScale: Tokens.plateausTierScale,
            minTierScale: Tokens.plateausMinTierScale,
            tierGap: Tokens.spacingLg,
            treadDepth: Tokens.plateausTreadDepth,
            plateHeight: Tokens.plateausPlateHeight,
            platePad: Tokens.spacingSm,
            edgeMargin: Tokens.spacingMd,
            maxTiers: Tokens.plateausMaxTiers,
            revealZone: Tokens.plateausRevealZone,
            labelRoom: Tokens.plateausLabelRoom,
            ringRoom: 2 * (Tokens.selectionRingWidth + Tokens.selectionRingGap)
        })
    readonly property var screen: ({x: 0, y: 0, width: 1920, height: 1080})
    readonly property var insets: ({left: 0, top: Tokens.menubarHeight, bottom: 0})

    function event(extra) {
        const base = {v: "gfc/1", type: "stages", on: true, monitors: [{monitor: "GF-REF", workspace: 2, active: 5, hidden: false, overlap: false,
                stages: [{id: 5, slot: -1, windows: [{address: "aa"}]},
                         {id: 7, slot: 0, windows: [{address: "b1", x: 10, y: 20, w: 100, h: 80}, {address: "b2", x: 12, y: 22, w: 100, h: 80}]},
                         {id: 9, slot: 1, windows: [{address: "0xC3"}]}]}]};
        return JSON.stringify(Object.assign(base, extra || {}));
    }

    function mon() {
        return StagesState.parse(event()).monitors["GF-REF"];
    }

    function read(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        return xhr.responseText;
    }

    function inside(r, box) {
        return r.x >= box.x - 1e-9 && r.y >= box.y - 1e-9 && r.x + r.w <= box.x + box.w + 1e-9 && r.y + r.h <= box.y + box.h + 1e-9;
    }

    // ---- the tiers (docs/design-system.md 12.14) ----

    function test_theFrontTierIsTheLowestAndLargestAndEachTierBehindIsRaisedAndSmaller() {
        const g = Tiers.geometry(screen, insets, 4, t);
        compare(g.tiles.length, 4);
        for (let k = 0; k + 1 < g.tiles.length; k++) {
            const front = g.tiles[k], back = g.tiles[k + 1];
            verify(back.w < front.w && back.h < front.h, "tier " + (k + 1) + " is smaller than tier " + k);
            verify(back.y + back.h <= front.y - t.tierGap, "tier " + (k + 1) + " stands above tier " + k + ", a gap between them");
            fuzzyCompare(back.w / front.w, Tokens.plateausTierScale, 0.02);
        }
        compare(g.tiles[0].w, Tokens.plateausTileWidth);
        compare(g.tiles[0].h, Tokens.plateausTileHeight);
    }

    function test_theTiersShareOneAxisSoTheyNarrowAsTheyRise() {
        const g = Tiers.geometry(screen, insets, 5, t);
        const axis = g.tiles[0].x + g.tiles[0].w / 2;
        for (const r of g.tiles)
            fuzzyCompare(r.x + r.w / 2, axis, 1);
        for (const tier of g.tiers)
            fuzzyCompare(tier.plate.x + tier.plate.w / 2, tier.tile.x + tier.tile.w / 2, 1);
    }

    function test_theFrontTierStandsAtTheBottomOfTheFreeHeight() {
        const g = Tiers.geometry(screen, insets, 2, t);
        const front = g.tiers[0];
        compare(g.surface.y + front.plate.y + front.plate.h, screen.height - t.edgeMargin);
        const lifted = Tiers.geometry(screen, {left: 0, top: insets.top, bottom: 90}, 2, t);
        compare(lifted.surface.y + lifted.tiers[0].plate.y + lifted.tiers[0].plate.h, screen.height - 90, "above a Dock at the bottom");
        verify(g.surface.y >= insets.top, "below the menu bar");
    }

    function test_tiersNeverShrinkUnderTheSmallestScale() {
        for (let k = 0; k < 12; k++)
            verify(Tiers.tierScale(k, t) >= Tokens.plateausMinTierScale - 1e-9);
        const last = Tiers.tileSize(t.maxTiers - 1, t);
        compare(last.w, Math.round(Tokens.plateausTileWidth * Tokens.plateausMinTierScale));
        verify(last.w >= 16 && last.h >= 16, "the plugin's smallest side");
    }

    // Each group stands on its plateau: the tread right under the thumbnail, from the tile's width at the back to the plate's at
    // the front, then the plate; shallower treads on the tiers behind.
    function test_eachThumbnailStandsOnItsPlateau() {
        const g = Tiers.geometry(screen, insets, 3, t);
        for (let k = 0; k < g.tiers.length; k++) {
            const tier = g.tiers[k];
            compare(tier.tread.y, tier.tile.y + tier.tile.h, "the tread starts at the thumbnail's foot");
            compare(tier.plate.y, tier.tread.y + tier.tread.h, "the plate under the tread");
            compare(tier.tread.w, tier.plate.w);
            compare(tier.tread.x, tier.plate.x);
            verify(tier.tile.x > tier.tread.x && tier.tile.x + tier.tile.w < tier.tread.x + tier.tread.w, "the tread widens toward the front");
            compare(tier.plate.w, tier.tile.w + 2 * t.platePad);
            compare(tier.plate.h, t.plateHeight);
            compare(tier.tread.h, Tiers.treadDepth(k, t));
            verify(inside(tier.tile, tier.outline) && inside(tier.tread, tier.outline) && inside(tier.plate, tier.outline), "the outline holds the whole tier");
            if (k > 0)
                verify(tier.tread.h <= g.tiers[k - 1].tread.h, "shallower behind");
        }
        compare(g.tiers[0].tread.h, Tokens.plateausTreadDepth);
    }

    function test_onlyTheTiersThatFitAreAskedFor() {
        compare(Tiers.capacity(100, t), 1);
        compare(Tiers.capacity(100000, t), Tokens.plateausMaxTiers);
        compare(Tiers.tileCount(0, 1000, t), 1);
        compare(Tiers.tileCount(20, 1000, t), Tiers.capacity(1000 - Tiers.moreHeight(t), t), "the line that says how many more has its place");
        compare(Tiers.tileCount(Tiers.capacity(1000, t), 1000, t), Tiers.capacity(1000, t), "every group fits: no line, no place kept");
        for (const h of [300, 652, 964]) {
            const n = Tiers.capacity(h, t);
            verify(Tiers.stackHeight(n, t) <= h || n === 1, h + ": " + n + " tiers fit");
            verify(n === Tokens.plateausMaxTiers || Tiers.stackHeight(n + 1, t) > h, h + ": one more would not");
        }
    }

    // R-8.5: the smallest supported screen with the Dock at the bottom and the largest Text size still stages several groups.
    function test_theTiersFitTheSmallestScreenAtTheLargestTextSize() {
        const small = {x: 0, y: 0, width: 1366, height: 768};
        const big = Object.assign({}, t, {plateHeight: Math.ceil(Tokens.plateausPlateHeight * 1.3)});
        const ins = {left: 0, top: Tokens.menubarHeight, bottom: 80};
        const avail = small.height - ins.top - t.edgeMargin - ins.bottom;
        const n = Tiers.capacity(avail, big);
        verify(n >= 3, "tiers at 1366 x 768: " + n);
        const g = Tiers.geometry(small, ins, n, big);
        for (const r of g.tiles)
            verify(r.y >= Tokens.menubarHeight && r.y + r.h <= small.height, "on the screen, under the menu bar");
    }

    // The bench of 2026-12-30: with a compositor slower than the state's fetch, a state unknown for a moment asked the plugin for no
    // tier, its notice asked for the state again, and the two never stopped (one generation every few seconds, nobody there).
    function test_anUnknownStateAsksThePluginForNothing() {
        const full = JSON.stringify(Tiers.onRequest([{monitor: "A", hidden: false, tiles: [{x: 1, y: 1, w: 100, h: 80}]}], 350, [0.2, 0, 0, 1]));
        const empty = JSON.stringify(Tiers.onRequest([{monitor: "A", hidden: true, tiles: []}], 350, [0.2, 0, 0, 1]));
        verify(Tiers.worthSending(false, "", empty), "Stages comes on: the plugin is asked before any state");
        verify(Tiers.worthSending(true, empty, full), "the state came: its tiers");
        verify(!Tiers.worthSending(false, full, empty), "the state is unknown for a moment: nothing is asked");
        verify(!Tiers.worthSending(true, full, full), "it is known again, the same: nothing either");
        verify(Tiers.worthSending(true, full, empty), "a known state with no group left: the tiers go");
        verify(Tiers.worthSending(false, "", full), "the plugin asked for it again (no-strip, interrupted, a reload)");
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/plateaus/Plateaus.qml"), false);
        xhr.send();
        const text = xhr.responseText;
        verify(/if \(!Tiers\.worthSending\(StagesLink\.state !== null, root\.sent, next\)\)\s*return;\s*if \(StagesLink\.send\(request\)\)\s*root\.sent = next;/.test(text), "the surface asks it before each request");
        for (const f of ["onResumed\\(\\): void", "onResendNeeded\\(reason: string\\): void", "onActiveChanged\\(\\): void"])
            verify(new RegExp("function " + f + " \\{[^}]*root\\.sent = \"\";").test(text), f + " forgets what was sent");
    }

    function test_whatTheTiersAskForIsWithinTheContractLimits() {
        // The plugin validates strictly (docs/specs/stages.md contract 3); the shell's own requests stay inside the limits.
        const g = Tiers.geometry(screen, insets, Tokens.plateausMaxTiers, t);
        const req = Tiers.onRequest([{monitor: "GF-REF", hidden: false, tiles: g.tiles}], 350, [0.2, 0, 0, 1]);
        verify(Minimized.stagesCall(req).length < 8192);
        compare(g.tiles.length, Tokens.plateausMaxTiers);
        const monitor = {x: screen.x, y: screen.y, w: screen.width, h: screen.height};
        const surface = g.surface;
        for (let i = 0; i < g.tiles.length; i++) {
            const r = g.tiles[i];
            verify(r.w >= 16 && r.w <= 800 && r.h >= 16 && r.h <= 800, "sides");
            verify(Number.isInteger(r.x) && Number.isInteger(r.y), "whole pixels");
            verify(inside(r, surface), "inside the surface");
            for (let j = i + 1; j < g.tiles.length; j++) {
                const o = g.tiles[j];
                verify(r.x + r.w <= o.x || o.x + o.w <= r.x || r.y + r.h <= o.y || o.y + o.h <= r.y, "tiles " + i + " and " + j + " do not overlap");
            }
        }
        // The plugin's own check: on the monitor (here at the free height's edge, the screen is tall enough for every tier).
        const tall = Tiers.geometry({x: 0, y: 0, width: 1920, height: 1600}, insets, Tokens.plateausMaxTiers, t);
        for (const r of tall.tiles)
            verify(inside(r, {x: 0, y: 0, w: 1920, h: 1600}), "on the monitor");
    }

    function test_theInputBoxCoversEveryTierAndTheSurfaceHoldsTheFullNames() {
        const g = Tiers.geometry(screen, insets, 4, t);
        for (const tier of g.tiers)
            verify(inside(tier.outline, g.box), "the input box covers tier " + g.tiers.indexOf(tier));
        verify(inside(g.box, {x: 0, y: 0, w: g.surface.w, h: g.surface.h}));
        verify(g.surface.w >= g.box.x + g.box.w + Tokens.plateausLabelRoom, "room for a plate's full name beside it");
        compare(g.edge.w, Tokens.plateausRevealZone);
        compare(g.edge.h, g.surface.h);
    }

    // Audit of 2026-12-25, A3-09: the ring round the front tier has its room under it, Dock or no Dock.
    function test_theFrontTiersRingIsWhole() {
        for (const ins of [insets, {left: 0, top: insets.top, bottom: 90}]) {
            const g = Tiers.geometry(screen, ins, 2, t);
            const foot = g.tiers[0].outline.y + g.tiers[0].outline.h;
            verify(g.surface.h - foot >= Tokens.selectionRingWidth + Tokens.selectionRingGap, "under the front tier: " + (g.surface.h - foot));
            verify(g.surface.y + g.surface.h <= screen.y + screen.height, "on the display");
            compare(g.surface.y + foot, screen.y + screen.height - Math.max(ins.bottom, t.edgeMargin), "the tier stays where it was");
        }
    }

    // S1-28: the groups that have no tier are told, on a line over the last one.
    function test_theGroupsThatDoNotFitAreTold() {
        const ins = {left: 0, top: Tokens.menubarHeight, bottom: 80};
        const small = {x: 0, y: 0, width: 1366, height: 768};
        const avail = small.height - ins.top - t.edgeMargin - ins.bottom;
        const n = Tiers.tileCount(8, avail, t);
        verify(n >= 3 && n < 8, "tiers: " + n);
        compare(Tiers.moreCount(8, n), 8 - n);
        compare(Tiers.moreCount(n, n), 0);
        const g = Tiers.geometry(small, ins, n, t, 8 - n);
        const last = g.tiers[n - 1];
        verify(g.more !== null && g.more.y >= 0 && g.more.y + g.more.h <= last.tile.y, "over the last tier, on the surface");
        compare([g.more.x, g.more.w, g.more.h], [last.plate.x, last.plate.w, t.plateHeight], "a plate as the tier's own");
        verify(inside(g.more, g.box), "the pointer reaches it");
        compare(Tiers.geometry(small, ins, n, t, 0).more, null);
        compare(Tiers.geometry(small, ins, n, t).more, null);
    }

    function test_aDockOnTheLeftPushesTheTiersRight() {
        const g = Tiers.geometry(screen, {left: 80, top: insets.top, bottom: 0}, 1, t);
        compare(g.surface.x, 80);
        compare(g.surface.x + g.tiers[0].plate.x, 80 + t.edgeMargin);
    }

    function test_hiddenTiersSlideOutOfTheSurfaceToTheLeft() {
        const g = Tiers.geometry(screen, insets, 3, t);
        verify(g.hideShift < 0);
        verify(g.box.x + g.box.w + g.hideShift <= 0, "every plate leaves the surface");
    }

    function test_theTiersHideWhileAWindowOverlapsUnlessRevealed() {
        verify(Tiers.shown(true, 2, false, false));
        verify(!Tiers.shown(true, 2, true, false));
        verify(Tiers.shown(true, 2, true, true));
        verify(!Tiers.shown(true, 0, false, false));
        verify(!Tiers.shown(false, 2, false, false));
        // VQ-047: the plates showed through the Layout Editor's zones.
        verify(!Tiers.shown(true, 2, false, false, true));
        verify(!Tiers.shown(true, 2, true, true, true), "nor when the pointer had revealed them");
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/shell.qml"), false);
        xhr.send();
        const shell = xhr.responseText;
        verify(/Plateaus \{\n\s*coveredScreen: layoutEditor\.open \? layoutEditor\.screenName : ""/.test(shell), "the editor says which display it covers");
    }

    function test_theInputRegionIsNeverEmptyWhileOn() {
        verify(Tiers.edgeActive(true, false));
        verify(!Tiers.edgeActive(true, true));
        verify(!Tiers.edgeActive(false, false));
    }

    // ---- clicks, drops and keys ----

    function test_clickingAPlateBringsItsGroupForwardAndShiftMergesIt() {
        compare(JSON.stringify(Tiers.clickRequest(mon(), 0, false)), JSON.stringify({op: "activate", stage: 7}));
        compare(JSON.stringify(Tiers.clickRequest(mon(), 1, true)), JSON.stringify({op: "merge", stage: 9}));
        compare(Tiers.clickRequest(mon(), 5, false), null);
        compare(Tiers.clickRequest(mon(), -1, false), null);
        compare(Tiers.clickRequest(null, 0, false), null);
    }

    function test_droppingInFrontMovesTheFrontWindowIntoTheCurrentGroup() {
        const geo = Tiers.geometry(screen, insets, 2, t);
        const target = Tiers.dropTarget(geo.box.x + geo.box.w + 40, 100, geo);
        compare(target.kind, "front");
        const req = Tiers.dropRequest(mon(), 0, target);
        compare(req.op, "move");
        compare(req.address, "0xb2");
        compare(req.stage, 5);
    }

    function test_droppingOnAnotherTierMovesItIntoThatGroup() {
        const geo = Tiers.geometry(screen, insets, 2, t);
        const r = geo.tiers[1].plate;
        const target = Tiers.dropTarget(r.x + 10, r.y + 5, geo);
        compare(target.kind, "tier");
        compare(target.slot, 1);
        compare(Tiers.dropRequest(mon(), 0, target).stage, 9);
        // on its own tier or on nothing: nothing is asked
        compare(Tiers.dropRequest(mon(), 1, target), null);
        compare(Tiers.dropRequest(mon(), 0, {kind: "none"}), null);
        compare(Tiers.dropTarget(geo.box.x + 1, geo.box.y + 1, geo).kind, "none", "beside a narrower tier");
    }

    function test_thePlateShowsTheFrontWindowsAppFirst() {
        const apps = {b1: "org.a", b2: "org.b", aa: "org.c"};
        const ids = Tiers.appIds(mon().stages[1], a => apps[a] || "");
        compare(ids[0], "org.b");
        compare(ids.length, 2);
        compare(Tiers.appIds(null, a => "x").length, 0);
    }

    // cahier des charges section 6.5: each plate with its group's name, front app first.
    function test_aGroupIsNamedByItsAppsFrontFirst() {
        compare(JSON.stringify(Tiers.nameParts(["Files"])), JSON.stringify({first: "Files", second: "", more: 0}));
        compare(JSON.stringify(Tiers.nameParts(["Files", "Terminal"])), JSON.stringify({first: "Files", second: "Terminal", more: 1}));
        compare(Tiers.nameParts(["Files", "Terminal", "Viewer", "Files"]).more, 2, "a name counted once");
        compare(Tiers.nameParts(["", "Terminal"]).first, "Terminal", "an app without a name is skipped");
        compare(Tiers.nameParts([]).first, "");
        compare(Tiers.nameParts(null).more, 0);
    }

    // R-8.3: Up goes to the tier behind, Down to the tier in front, Home and End to the ends, never past them.
    function test_theKeyboardMovesBetweenTiersWithoutPassingEitherEnd() {
        compare(Tiers.keyStep(0, "back", 3), 1);
        compare(Tiers.keyStep(2, "back", 3), 2);
        compare(Tiers.keyStep(1, "front", 3), 0);
        compare(Tiers.keyStep(0, "front", 3), 0);
        compare(Tiers.keyStep(1, "first", 3), 0);
        compare(Tiers.keyStep(0, "last", 3), 2);
        compare(Tiers.keyStep(7, "front", 3), 1, "from a tier that went");
        // The focused tier's group went: the focus stays at its place, clamped (the last tier going leaves it on the one just in
        // front, never two tiers away).
        compare(Tiers.keyStep(2, "stay", 2), 1);
        compare(Tiers.keyStep(1, "stay", 3), 1);
        compare(Tiers.keyStep(0, "stay", 0), -1);
        compare(Tiers.keyStep(0, "back", 0), -1, "no tier");
    }

    // ---- a tier (Tier.qml, offscreen) ----

    Item {
        id: host
        width: 600
        height: 400
    }

    function makeTier(props) {
        const c = Qt.createComponent(Qt.resolvedUrl("../../shell/plateaus/Tier.qml"));
        verify(c.status === Component.Ready, c.errorString());
        const base = {outline: {x: 20, y: 20, w: 208, h: 162}, tile: {x: 28, y: 20, w: 192, h: 128}, tread: {x: 20, y: 148, w: 208, h: 10},
            plate: {x: 20, y: 158, w: 208, h: 24}, present: true, groupId: 7, name: "Files", description: "2 windows, plateau 1 of 2"};
        const tier = createTemporaryObject(c, host, Object.assign(base, props || {}));
        verify(tier !== null);
        return tier;
    }

    function find(item, test) {
        const stack = [item];
        while (stack.length > 0) {
            const it = stack.shift();
            if (test(it))
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }

    function test_aPlateIsMistOfThePanelClassUnderItsThumbnail() {
        const tier = makeTier();
        const plate = find(tier, it => it.mistClass !== undefined && it.fillColor !== undefined);
        verify(plate !== null);
        compare(plate.mistClass, "panel");
        compare(plate.y, 158 - 20, "the plate's place in the tier");
        const tread = find(tier, it => it.preferredRendererType !== undefined && it.y === 148 - 20);
        verify(tread !== null, "the tread above the plate");
        compare(tread.width, 208);
        verify(Qt.colorEqual(tread.data[0].fillColor, plate.fillColor), "the tread in the plate's Mist");
        compare(plate.width, 208);
        const text = find(tier, it => it.text === "Files" && it.elide !== undefined);
        verify(text !== null, "the group's name on its plate");
    }

    function test_aPlateIsNamedAndPressableForTheScreenReader() {
        const tier = makeTier();
        compare(tier.Accessible.role, Accessible.Button);
        compare(tier.Accessible.name, "Files");
        compare(tier.Accessible.description, "2 windows, plateau 1 of 2");
        const spy = createTemporaryObject(spyComponent, testCase, {target: tier, signalName: "activated"});
        tier.activated(false);
        compare(spy.count, 1);
    }

    // R-8.5: a long name is cut short by an ellipsis, its full text in a tooltip beside the plate.
    function test_aLongNameIsCutShortWithItsFullTextInATooltip() {
        const long = "A Very Long Application Name That Does Not Fit On Its Plate";
        const tier = makeTier({name: long, plate: {x: 20, y: 158, w: 112, h: 24}});
        tryVerify(() => tier.elided, 1000, "cut short");
        const tip = find(tier, it => it.tailSide !== undefined);
        verify(tip !== null);
        compare(tip.text, long);
        verify(tip.x >= 112, "beside the plate");
        verify(!makeTier({name: "Files"}).elided);
    }

    function test_returnBringsTheGroupForwardShiftMergesAndArrowsMove() {
        const tier = makeTier({keyboard: true});
        const activated = createTemporaryObject(spyComponent, testCase, {target: tier, signalName: "activated"});
        const steps = createTemporaryObject(spyComponent, testCase, {target: tier, signalName: "stepRequested"});
        tier.forceActiveFocus();
        verify(tier.activeFocus);
        keyClick(Qt.Key_Return);
        compare(activated.count, 1);
        compare(activated.signalArguments[0][0], false);
        keyClick(Qt.Key_Return, Qt.ShiftModifier);
        compare(activated.signalArguments[1][0], true, "Shift+Return merges");
        keyClick(Qt.Key_Space);
        compare(activated.count, 3);
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_End);
        compare(steps.count, 4);
        compare(JSON.stringify(steps.signalArguments.map(a => a[0])), JSON.stringify(["back", "front", "first", "last"]));
    }

    // docs/design-system.md section 11: the focus ring for the keyboard only.
    function test_theFocusRingShowsOnlyForTheKeyboard() {
        const tier = makeTier({keyboard: false});
        tier.forceActiveFocus();
        const ring = find(tier, it => it.objectName === "selectionRing"); // the keyboard's selection ring (K11), not the DropRing
        verify(ring !== null);
        verify(!ring.visible, "no ring without the keyboard mode");
        tier.keyboard = true;
        verify(ring.visible, "the ring with it");
        compare(tier.activeFocusOnTab, true, "Tab reaches the tier");
        // Its group goes: the focus stays at this place (on the tier that takes it), and the empty tier fades out of the Tab chain.
        const steps = createTemporaryObject(spyComponent, testCase, {target: tier, signalName: "stepRequested"});
        tier.present = false;
        compare(steps.count, 1);
        compare(steps.signalArguments[0][0], "stay");
        tryVerify(() => !tier.visible, 1000, "an empty tier is invisible, so Tab skips it");
    }

    // R-7.3 and docs/design-system.md section 8: a group arriving on a tier fades its name in over motion.slow (with the
    // plugin's thumbnail); under Reduce Motion it is a fade of at most motion.reducedMax.
    function test_aGroupArrivingFadesInAndUnderReduceMotionOnlyBriefly() {
        const tier = makeTier();
        let fade = null;
        for (let i = 0; i < tier.data.length; i++) {
            const o = tier.data[i];
            if (o.property === "opacity" && o.from === 0 && o.to === 1)
                fade = o;
        }
        verify(fade !== null, "the arrival fade");
        compare(fade.duration, Tokens.motionSlow);
        Appearance.reduceMotion = true;
        verify(fade.duration <= Tokens.motionReducedMax, "Reduce Motion: " + fade.duration);
        tier.groupId = 9;
        verify(fade.running, "a new group on the tier fades in");
        Appearance.reduceMotion = false;
    }

    Component {
        id: spyComponent
        SignalSpy {}
    }

    // ---- words and identifiers ----

    // R-4.8.2 and docs/design-system.md section 13: the user sees "Plateaus" (fr « Plateaux »), never "Stages".
    function test_theVisibleWordIsPlateausNeverStages() {
        const visible = /(?:qsTr\(|QT_TRANSLATE_NOOP\(\s*"[^"]*"\s*,)\s*"([^"]*)"/g;
        const files = ["shell/plateaus/Plateaus.qml", "shell/plateaus/Tier.qml", "shell/overlay/controlcenter/PlateausToggle.qml",
            "apps/settings/qml/DesktopPage.qml", "apps/settings/qml/WindowsPage.qml", "ui/Grassfield/Ui/Bindings.js"];
        for (const f of files) {
            const text = read(f);
            verify(text.length > 0, f + " read");
            let m;
            while ((m = visible.exec(text)) !== null)
                verify(!/\bStages?\b/.test(m[1]), f + ": " + m[1]);
        }
        verify(read("shell/overlay/controlcenter/PlateausToggle.qml").indexOf("qsTr(\"Plateaus\")") > 0, "the Quick Settings tile");
        verify(read("apps/settings/qml/WindowsPage.qml").indexOf("title: qsTr(\"Plateaus\")") > 0, "the Settings row (Windows, split from Desktop & Dock)");
        const lua = read("config/hypr/grassfield/bindings.lua");
        const bind = /(?:bind|keep|fixed)\("[^"]*",\s*"([^"]*)"/g;
        let b;
        while ((b = bind.exec(lua)) !== null)
            verify(!/\bStages?\b/i.test(b[1]), "a shortcut's description: " + b[1]);
        verify(lua.indexOf("\"Bring plateau 1 to 4 forward\"") > 0);
        verify(lua.indexOf("bind(\"SUPER + ALT + P\", \"Focus the plateaus\", shell(\"stages\", \"keyboard\"))") > 0, "the keyboard's way in");
        compare(SearchIndex.matchPages(SearchIndex.pages(), "plateaus")[0].page.id, "windows", "Search and Settings find the page by the word");
    }

    // R-4.8.3: the reworked module is renamed (shell/plateaus, qs.plateaus), and nothing it declares carries the old name; it
    // reaches the wire only through the platform's StagesLink and StagesState (the gfc/1 feature keeps "stages").
    function test_theModulesOwnIdentifiersUseNoOldName() {
        verify(read("shell/stages/Stages.qml") === "", "the old module is gone");
        verify(/^module qs\.plateaus$/m.test(read("shell/plateaus/qmldir")));
        verify(/^import qs\.plateaus$/m.test(read("shell/shell.qml")));
        const declared = /\b(?:property\s+[\w<>.]+\s+(\w+)|function\s+(\w+)\s*\(([^)]*)\)|(?:const|let|var)\s+(\w+)|id:\s*(\w+)|signal\s+(\w+)|(\w+)\s*=>)/g;
        for (const f of ["shell/plateaus/Plateaus.qml", "shell/plateaus/Tier.qml", "shell/plateaus/Tiers.js"]) {
            const code = read(f).replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/[^\n]*/g, "").replace(/"(?:[^"\\]|\\.)*"/g, "\"\"");
            verify(code.length > 0, f);
            let m;
            while ((m = declared.exec(code)) !== null) {
                const names = [m[1], m[2], m[4], m[5], m[6], m[7]].concat(m[3] ? m[3].split(",").map(p => p.split(":")[0].trim()) : []);
                for (const n of names.filter(x => x))
                    verify(!/stage/i.test(n), f + " declares " + n);
            }
        }
    }
}
