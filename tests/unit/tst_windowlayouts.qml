import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/lib/WindowLayouts.js" as WindowLayouts
import "../../shell/platform/Minimized.js" as Minimized

// The person's own window layouts (cahier des charges R-6.14.2, R-6.14.3; ADR-0079 section 2; docs/specs/tiling.md TL36-TL39):
// shell/lib/WindowLayouts.js, what is read from the settings, sent to the compositor plugin, and every move of the Layout Editor.
TestCase {
    name: "WindowLayouts"

    readonly property int span: Tokens.tilingMinZoneSpan
    readonly property int max: Tokens.tilingLayoutNameMax
    readonly property var whole: [[0, 0, 120, 120]]
    readonly property var halves: [[0, 0, 60, 120], [60, 0, 60, 120]]
    readonly property var quarters: [[0, 0, 60, 60], [60, 0, 60, 60], [0, 60, 60, 60], [60, 60, 60, 60]]
    // A wide column and two stacked beside it, off the twelfths (fifths).
    readonly property var fifths: [[0, 0, 48, 120], [48, 0, 72, 60], [48, 60, 72, 60]]
    // Four zones round a fifth: no divider goes across the whole.
    readonly property var pinwheel: [[0, 0, 80, 40], [80, 0, 40, 80], [40, 80, 80, 40], [0, 40, 40, 80], [40, 40, 40, 40]]

    function test_theTokens() {
        compare(span, 12);
        verify(WindowLayouts.GRID / span >= WindowLayouts.MAX_ZONES, "eight columns are possible");
        verify(max > 0);
    }

    function test_theyTileTheWorkArea() {
        for (const zones of [whole, halves, quarters, fifths, pinwheel])
            verify(WindowLayouts.tilesArea(zones, span), JSON.stringify(zones));
        const bad = [[], null, "x", [[0, 0, 120]], [[0, 0, 60, 120]], [[0, 0, 70, 120], [60, 0, 60, 120]], [[0, 0, 11, 120], [11, 0, 109, 120]], [[0, 0, 60.5, 120], [60.5, 0, 59.5, 120]],
            [["0", 0, 120, 120]], [[-1, 0, 121, 120]], [[0, 0, 60, 120], [30, 0, 60, 120]], [[0, 0, 60, 120], [70, 0, 60, 120]],
            [0, 1, 2, 3, 4, 5, 6, 7, 8].map(i => [i * 12, 0, 12, 120]).concat([[108, 0, 12, 120]])];
        for (const zones of bad)
            verify(!WindowLayouts.tilesArea(zones, span), JSON.stringify(zones));
    }

    // What the settings file holds is read entry by entry: a bad one is as if it were not there.
    function test_theStoredListIsCleaned() {
        const list = [{id: "user-2", name: "  Mail\nand news ", zones: halves}, {id: "user-2", name: "Twice", zones: whole}, {id: "quarters", name: "No", zones: quarters}, {id: "user-0", name: "No", zones: whole},
            {id: "user-3", name: "  ", zones: whole}, {id: "user-4", name: "Hole", zones: [[0, 0, 60, 120]]}, null, 3, ["user-5"], {id: "user-6", name: "Five", zones: fifths, later: 1}];
        compare(WindowLayouts.fromStored(list, max, span), [{id: "user-2", name: "Mail and news", zones: halves}, {id: "user-6", name: "Five", zones: fifths}]);
        for (const v of [undefined, null, {}, "x"])
            compare(WindowLayouts.fromStored(v, max, span), []);
        const many = [];
        for (let i = 1; i <= 20; i++)
            many.push({id: "user-" + i, name: "L" + i, zones: whole});
        compare(WindowLayouts.fromStored(many, max, span).length, WindowLayouts.MAX_LAYOUTS);
        compare(WindowLayouts.fromStored([{id: "user-1", name: "n".repeat(60), zones: whole}], max, span)[0].name.length, max);
    }

    // The plugin gets the ids and the zones, never a name; the call holds nothing else.
    function test_thePayload() {
        const json = WindowLayouts.payload([{id: "user-2", name: "\"]]) os.execute(", zones: halves}]);
        compare(json, '{"layouts":[{"id":"user-2","zones":[[0,0,60,120],[60,0,60,120]]}]}');
        compare(WindowLayouts.payload([]), '{"layouts":[]}');
        const call = Minimized.layoutsCall(json);
        compare(call, "function() local p = hl.plugin and hl.plugin.grassfield; if p and p.layouts then p.layouts(\"{\\\"layouts\\\":[{\\\"id\\\":\\\"user-2\\\",\\\"zones\\\":[[0,0,60,120],[60,0,60,120]]}]}\") end end");
        verify(Minimized.layoutsCall('{"layouts":[]}') !== "");
        for (const bad of ["", "{}", '{"layouts":[]}") os.execute("x', '{"layouts":["\\"]}', '{"layouts":[' + "1,".repeat(3000) + "1]}", null, 3])
            compare(Minimized.layoutsCall(bad), "", String(bad).slice(0, 40));
        // Sixteen layouts of eight zones still go in one call.
        const eight = [0, 1, 2, 3, 4, 5, 6, 7].map(i => [i * 15, 0, 15, 120]);
        const full = [];
        for (let i = 0; i < WindowLayouts.MAX_LAYOUTS; i++)
            full.push({id: "user-" + (9000 + i), name: "x", zones: eight});
        verify(Minimized.layoutsCall(WindowLayouts.payload(full)) !== "");
    }

    // The zones as the glyphs and the plugin's names have them: twelfths, with a decimal off them.
    function test_twelfths() {
        compare(WindowLayouts.twelfths(fifths), [[0, 0, 4.8, 12], [4.8, 0, 7.2, 6], [4.8, 6, 7.2, 6]]);
        compare(WindowLayouts.twelfths(fifths)[1].join(","), "4.8,0,7.2,6", "as the plugin writes it (core zoneName)");
        compare(WindowLayouts.fromTwelfths(Tokens.tilingLayoutLeftRight), halves);
        compare(WindowLayouts.fromTwelfths(WindowLayouts.twelfths(fifths)), fifths);
        for (let n = 0; n <= 120; n++)
            compare(String(n / 10), n % 10 === 0 ? String(n / 10) : Math.floor(n / 10) + "." + (n % 10));
        compare(WindowLayouts.percent(48), 40);
        compare(WindowLayouts.percent(40), 33);
    }

    function test_ids() {
        compare(WindowLayouts.nextId([], []), "user-1");
        compare(WindowLayouts.nextId([{id: "user-3"}], [{id: "user-7"}]), "user-8", "the id of a layout removed just now does not come back");
        compare(WindowLayouts.nextId([{id: "user-9999"}, {id: "user-1"}], []), "user-2");
        for (const id of ["user-1", "user-9999"])
            verify(WindowLayouts.idOk(id));
        for (const id of ["user-0", "user-01", "user-10000", "user-", "User-1", "quarters", "", null, 1])
            verify(!WindowLayouts.idOk(id), String(id));
    }

    function test_split() {
        compare(WindowLayouts.split(whole, 0, "columns", span), halves);
        compare(WindowLayouts.split(halves, 1, "rows", span), [[0, 0, 60, 120], [60, 0, 60, 60], [60, 60, 60, 60]]);
        compare(WindowLayouts.split([[0, 0, 25, 120], [25, 0, 95, 120]], 0, "columns", span), [[0, 0, 13, 120], [13, 0, 12, 120], [25, 0, 95, 120]]);
        compare(WindowLayouts.split([[0, 0, 23, 120], [23, 0, 97, 120]], 0, "columns", span), null, "a zone too narrow");
        const eight = [0, 1, 2, 3, 4, 5, 6, 7].map(i => [i * 15, 0, 15, 120]);
        compare(WindowLayouts.split(eight, 0, "rows", span), null, "at most eight zones");
        compare(WindowLayouts.split(halves, 2, "rows", span), null);
        compare(WindowLayouts.split(halves, 0, "x", span), null);
    }

    // A divider is the shortest stretch that can move alone.
    function test_dividers() {
        const seen = zones => WindowLayouts.dividers(zones).map(d => (d.vertical ? "|" : "-") + d.at + ":" + d.from + "-" + d.to + " " + d.before.join("+") + "/" + d.after.join("+"));
        compare(seen(whole), []);
        compare(seen(halves), ["|60:0-120 0/1"]);
        compare(seen(quarters), ["|60:0-60 0/1", "|60:60-120 2/3", "-60:0-60 0/2", "-60:60-120 1/3"]);
        compare(seen(fifths), ["|48:0-120 0/1+2", "-60:48-120 1/2"]);
        compare(seen(pinwheel), ["|40:40-120 3/4+2", "|80:0-80 0+4/1", "-40:0-80 0/3+4", "-80:40-120 4+1/2"]);
    }

    function test_moveDivider() {
        const d = WindowLayouts.dividers(fifths);
        compare(WindowLayouts.reach(fifths, d[0], span), {min: 12, max: 108});
        compare(WindowLayouts.moveDivider(fifths, d[0], 60, span), [[0, 0, 60, 120], [60, 0, 60, 60], [60, 60, 60, 60]]);
        compare(WindowLayouts.moveDivider(fifths, d[1], 40.4, span), [[0, 0, 48, 120], [48, 0, 72, 40], [48, 40, 72, 80]]);
        compare(WindowLayouts.moveDivider(fifths, d[0], 500, span)[1][2], span, "no zone under the least size");
        compare(WindowLayouts.moveDivider(fifths, d[0], -5, span)[0][2], span);
        compare(WindowLayouts.moveDivider(fifths, d[0], 48.2, span), fifths, "not moved");
        compare(WindowLayouts.dividerAt(WindowLayouts.moveDivider(fifths, d[1], 40, span), false, 40, 48), 1);
        compare(WindowLayouts.dividerAt(fifths, true, 47, 0), -1);
    }

    // It stops on halves, thirds and quarters, and in line with the other dividers.
    function test_stops() {
        const d = WindowLayouts.dividers(halves)[0];
        compare(WindowLayouts.stopFor(halves, d, 41.5, 2), 40);
        compare(WindowLayouts.stopFor(halves, d, 31, 2), 30);
        compare(WindowLayouts.stopFor(halves, d, 43, 2), 43);
        compare(WindowLayouts.stopFor(halves, d, 47.6, 2), 48);
        const uneven = [[0, 0, 48, 60], [48, 0, 72, 60], [0, 60, 60, 60], [60, 60, 60, 60]];
        const low = WindowLayouts.dividers(uneven).find(x => x.vertical && x.from === 60);
        compare(WindowLayouts.stopFor(uneven, low, 49.5, 2), 48, "in line with the one above");
    }

    // Merging takes a divider with one zone on each side away.
    function test_merge() {
        const d = WindowLayouts.dividers(fifths);
        verify(!WindowLayouts.canMerge(d[0]));
        verify(WindowLayouts.canMerge(d[1]));
        verify(!WindowLayouts.canMerge(undefined));
        compare(WindowLayouts.merge(fifths, d[0]), null);
        compare(WindowLayouts.merge(fifths, d[1]), [[0, 0, 48, 120], [48, 0, 72, 120]]);
        compare(WindowLayouts.merge(halves, WindowLayouts.dividers(halves)[0]), whole);
        verify(WindowLayouts.dividers(pinwheel).every(x => !WindowLayouts.canMerge(x)));
    }

    // Whatever the moves and their order, the zones tile the work area (5000 random moves).
    function test_anyMovesKeepALayout() {
        let seed = 78;
        const random = n => {
            seed = (seed * 48271) % 2147483647;
            return seed % n;
        };
        let zones = whole;
        for (let i = 0; i < 5000; i++) {
            const lines = WindowLayouts.dividers(zones);
            const line = lines.length > 0 ? lines[random(lines.length)] : null;
            let next = null;
            switch (random(3)) {
            case 0:
                next = WindowLayouts.split(zones, random(zones.length), random(2) === 0 ? "columns" : "rows", span);
                break;
            case 1:
                next = random(3) === 0 ? WindowLayouts.merge(zones, line) : null;
                break;
            case 2:
                next = line ? WindowLayouts.moveDivider(zones, line, random(121), span) : null;
                break;
            }
            zones = next || zones;
            if (!WindowLayouts.tilesArea(zones, span))
                fail("step " + i + ": " + JSON.stringify(zones));
        }
    }

    // The editor's session: a copy; each change one step of Undo, a held move one step in all; nothing changed until Save.
    function test_theSession() {
        const saved = [{id: "user-1", name: "Work", zones: halves}, {id: "user-4", name: "Read", zones: whole}];
        let s = WindowLayouts.openSession(saved, "user-4");
        compare(WindowLayouts.shown(s).name, "Read");
        verify(!WindowLayouts.dirty(s));
        s = WindowLayouts.rezoned(s, WindowLayouts.split(whole, 0, "columns", span), false);
        const line = WindowLayouts.dividers(halves)[0];
        s = WindowLayouts.rezoned(s, WindowLayouts.moveDivider(halves, line, 70, span), false);
        s = WindowLayouts.rezoned(s, WindowLayouts.moveDivider(halves, line, 80, span), true);
        compare(WindowLayouts.shown(s).zones[0][2], 80);
        compare(s.past.length, 2);
        s = WindowLayouts.undone(s);
        compare(WindowLayouts.shown(s).zones, halves, "the whole move of the divider");
        s = WindowLayouts.renamed(s, "  Reading  ", max);
        compare(WindowLayouts.shown(s).name, "Reading");
        compare(WindowLayouts.renamed(s, " ", max), s, "a layout keeps a name");
        s = WindowLayouts.added(s, "Work", quarters, "%1 %2", max);
        compare(WindowLayouts.shown(s), {id: "user-5", name: "Work 2", zones: quarters});
        s = WindowLayouts.removed(s);
        compare(WindowLayouts.shown(s).id, "user-4");
        s = WindowLayouts.removed(s);
        s = WindowLayouts.removed(s);
        compare(s.current, -1);
        compare(WindowLayouts.shown(s), null);
        compare(WindowLayouts.removed(s), s);
        verify(WindowLayouts.dirty(s));
        s = WindowLayouts.added(s, "New", whole, "%1 %2", max);
        compare(WindowLayouts.shown(s).id, "user-5", "after every id there was when the editor opened");
        while (s.past.length > 0)
            s = WindowLayouts.undone(s);
        verify(!WindowLayouts.dirty(s));
        compare(WindowLayouts.shown(s).id, "user-4");
        compare(saved[1].zones, whole, "the list it started from is left as it was");
        // Reset: as saved; a new layout, one zone.
        s = WindowLayouts.reset(WindowLayouts.rezoned(WindowLayouts.openSession(saved, "user-1"), whole, false));
        compare(WindowLayouts.shown(s).zones, halves);
        s = WindowLayouts.reset(WindowLayouts.added(s, "New", quarters, "%1 %2", max));
        compare(WindowLayouts.shown(s).zones, whole);
    }

    function test_theSessionHoldsSixteen() {
        let s = WindowLayouts.openSession([], "");
        for (let i = 0; i < 20; i++)
            s = WindowLayouts.added(s, "n".repeat(max), whole, "%1 %2", max);
        compare(s.layouts.length, WindowLayouts.MAX_LAYOUTS);
        verify(!WindowLayouts.canAdd(s));
        verify(s.layouts.every(l => l.name.length <= max));
        compare(new Set(s.layouts.map(l => l.name)).size, WindowLayouts.MAX_LAYOUTS);
        compare(WindowLayouts.fromStored(s.layouts, max, span), s.layouts, "what Save writes reads back");
    }

    // The active layout (TL38): the desktop's own, else its display's, else the first of the class.
    function test_theActiveLayout() {
        const known = id => ["quarters", "thirds", "user-1"].indexOf(id) >= 0;
        const displays = [{display: "Studio|A1", layout: "thirds"}, {display: "Studio|A1", layout: "quarters"}, {display: "", layout: "thirds"}, {display: "Old|B", layout: "user-9"}, null];
        const desktops = [{id: 3, layout: "user-1"}, {id: 0, layout: "thirds"}, {id: "4", layout: "thirds"}, {id: 5, layout: "nope"}];
        const active = WindowLayouts.activeFromStored(displays, desktops, known);
        compare(active, {displays: {"Studio|A1": "thirds"}, desktops: {"3": "user-1"}});
        compare(WindowLayouts.activeFor(active, 3, "Studio|A1", "left-right"), "user-1");
        compare(WindowLayouts.activeFor(active, 4, "Studio|A1", "left-right"), "thirds");
        compare(WindowLayouts.activeFor(active, 4, "Other|C", "left-right"), "left-right");
        compare(WindowLayouts.activeFor(active, 4, "", "left-right"), "left-right");
        compare(WindowLayouts.activeFromStored(null, {}, known), {displays: {}, desktops: {}});
        compare(WindowLayouts.activeDisplaysToStored(active.displays), [{display: "Studio|A1", layout: "thirds"}]);
        compare(WindowLayouts.activeDesktopsToStored({"10": "thirds", "3": "user-1"}), [{id: 3, layout: "user-1"}, {id: 10, layout: "thirds"}]);
        compare(WindowLayouts.cycled(["a", "b", "c"], "c", false), "a");
        compare(WindowLayouts.cycled(["a", "b", "c"], "a", true), "c");
        compare(WindowLayouts.cycled(["a", "b"], "x", false), "a");
        compare(WindowLayouts.cycled([], "x", false), "");
    }

    // Several zones at once (TL39): only when together they are a rectangle.
    function test_unions() {
        compare(WindowLayouts.unionOf(quarters, [0, 1]), [0, 0, 120, 60]);
        compare(WindowLayouts.unionOf(quarters, [0, 1, 2, 3]), [0, 0, 120, 120]);
        compare(WindowLayouts.unionOf(quarters, [0, 3]), null);
        compare(WindowLayouts.unionOf(quarters, [0, 1, 2]), null);
        compare(WindowLayouts.unionOf(fifths, [0, 1]), null);
        compare(WindowLayouts.unionOf(fifths, [1, 2]), [48, 0, 72, 120]);
        compare(WindowLayouts.unionOf(fifths, [1]), [48, 0, 72, 60]);
        compare(WindowLayouts.unionOf(fifths, []), null);
        compare(WindowLayouts.unionOf(fifths, [7]), null);
    }

    // Where a zone lies, as the plugin places a window there (compositor/tests/TilingTest.cpp holds the same frames).
    function test_framesAreTheCompositors() {
        compare([1, 1.25, 1.5, 1.6, 2, 0, NaN].map(s => WindowLayouts.gridStep(s)), [1, 4, 2, 1, 1, 1, 1]);
        const area = {x: 0, y: 28, w: 1920, h: 968};
        const fill = [0, 0, 120, 120];
        compare(WindowLayouts.frameOf(fill, area, 0, 1), {x: 0, y: 28, w: 1920, h: 968});
        const halvesHere = halves.map(z => WindowLayouts.frameOf(z, area, 8, 1));
        compare(halvesHere, [{x: 8, y: 36, w: 948, h: 952}, {x: 964, y: 36, w: 948, h: 952}]);
        compare(halvesHere[1].x - halvesHere[0].x - halvesHere[0].w, 8, "one margin between two zones");
        // At 1.25 every edge is a whole number of device pixels.
        for (const z of fifths) {
            const f = WindowLayouts.frameOf(z, area, 8, 4);
            for (const edge of [f.x, f.y, f.x + f.w, f.y + f.h])
                compare(edge % 4, 0, JSON.stringify(f));
        }
    }
}
