pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/layouts"
import "../../shell/lib/layouts"

// The Layout Strip offscreen (cahier des charges R-6.14.4; ADR-0079 section 2.4; docs/specs/tiling.md TL40): the layouts it has room
// for, the active one always among them, the zone under the pointer drawn in full, and the boxes the plugin finds the zones by.
TestCase {
    id: testCase
    name: "LayoutStrip"
    when: windowShown
    width: 1366
    height: 200
    visible: true

    LayoutCatalogue {
        id: catalogue
    }

    readonly property var six: Object.keys(catalogue.names).slice(0, 6).map(id => ({id: id, name: catalogue.names[id], zones: catalogue.zones[id], disabledZones: []}))

    Component {
        id: component

        LayoutStrip {
            room: 1366
        }
    }

    function glyphs(item: var): var {
        const out = [];
        const walk = i => {
            for (const c of i.children) {
                if (c instanceof TileGlyph)
                    out.push(c);
                else
                    walk(c);
            }
        };
        walk(item);
        return out;
    }

    function test_everyLayoutShowsWhenThereIsRoom() {
        const strip = createTemporaryObject(component, testCase, {layouts: six, activeId: six[0].id});
        compare(strip.shown.map(l => l.id), six.map(l => l.id));
        compare(strip.width, 6 * Tokens.tilingStripGlyphWidth + 7 * Tokens.tilingStripGap);
        compare(glyphs(strip).map(g => g.Accessible.name), six.map(l => l.name), "each miniature is named");
    }

    function test_aNarrowDisplayKeepsTheActiveLayout() {
        const room = 3 * Tokens.tilingStripGlyphWidth + 4 * Tokens.tilingStripGap;
        const strip = createTemporaryObject(component, testCase, {layouts: six, activeId: six[4].id, room: room});
        compare(strip.shown.map(l => l.id), [six[0].id, six[1].id, six[4].id]);
        verify(strip.width <= room);
        strip.activeId = six[1].id;
        compare(strip.shown.map(l => l.id), [six[0].id, six[1].id, six[2].id]);
        strip.room = 0;
        compare(strip.shown.map(l => l.id), [six[1].id], "one at least: the active one");
    }

    function test_onlyTheZoneUnderThePointerIsDrawnInFull() {
        const strip = createTemporaryObject(component, testCase, {layouts: six});
        for (const g of glyphs(strip))
            compare(g.own, g.zones.length, "none before the pointer reaches one");
        strip.layoutId = six[2].id;
        strip.zone = 1;
        compare(glyphs(strip).map(g => g.own === g.zones.length ? -1 : g.own), [-1, -1, 1, -1, -1, -1]);
    }

    // The plugin divides each box as the zones do: a zone drawn at the box's middle is the zone there.
    function test_thePayloadSaysWhereTheZonesAre() {
        const strip = createTemporaryObject(component, testCase, {layouts: six.slice(0, 2)});
        const sent = JSON.parse(strip.payload("DP-1", 1500.004, -160));
        compare(sent.output, "DP-1");
        compare(sent.box, [1500, -160, strip.width, strip.height]);
        compare(sent.layouts.map(l => l.layout), six.slice(0, 2).map(l => l.id));
        const g = glyphs(strip)[1];
        const at = g.mapToItem(strip, 0, 0);
        const box = sent.layouts[1].box;
        fuzzyCompare(box[0], 1500 + at.x + g.innerX, 0.01);
        fuzzyCompare(box[1], -160 + at.y + g.innerX, 0.01);
        fuzzyCompare(box[2], g.innerW, 0.01);
        fuzzyCompare(box[3], g.innerH, 0.01);
        verify(box[0] >= sent.box[0] && box[0] + box[2] <= sent.box[0] + sent.box[2], "inside the strip");
        compare(createTemporaryObject(component, testCase, {}).payload("DP-1", 0, 0), "", "nothing to say without a layout");
    }

    function test_aZoneTheWindowDoesNotFitIsGreyed() {
        const layout = Object.assign({}, six[0], {disabledZones: [1]});
        const strip = createTemporaryObject(component, testCase, {layouts: [layout]});
        compare(glyphs(strip)[0].disabledZones, [1]);
    }
}
