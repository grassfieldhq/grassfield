import QtQuick
import QtTest
import Grassfield.Ui

// GrassfieldMark (ADR-0040, "Horizon"; docs/specs/ui-api.md): the mark's horizon line is sharp at every size and scale. At pixel
// ratios 1, 1.25, 1.5 and 2 and at the sizes the mark is drawn at (14, 15, 16, 25, 30 and 64), placed off the device grid as a
// host may place it: the line's top and bottom and the hills' bottom are whole device pixels of the window, the mist gap is at
// least one device pixel, and the proportions are the mark.* tokens'. scripts/dev/test.sh also runs this file with the window
// itself at 1.25, 1.5 and 2 (QT_SCALE_FACTOR). Then the drawing at scale 1: the line's rows are solid, the gap's row is clear.
TestCase {
    id: tc

    name: "GrassfieldMark"
    width: 400
    height: 300
    visible: true
    when: windowShown

    readonly property var ratios: [1, 1.25, 1.5, 2]
    readonly property var sizes: [14, 15, 16, 25, 30, 64]

    Rectangle {
        id: ground
        width: 200
        height: 120
        color: "#FFFFFF" // literal-ok colour: a white test ground, so the drawn ink can be read

        // Off the grid at every ratio: a host centres the mark in a row, or a pane scrolls it by a fraction.
        Item {
            id: host
            x: 3.3
            y: 7.7
            width: 120
            height: 80
        }
    }

    Component {
        id: markComponent

        GrassfieldMark {
            color: "#000000" // literal-ok colour: black ink on the white ground
        }
    }

    readonly property real windowRatio: PixelGrid.ratio(ground.Window.window, Screen.devicePixelRatio)

    function whole(v, r) {
        return PixelGrid.onGrid(v, r);
    }

    function make(size, ratio) {
        const m = createTemporaryObject(markComponent, host, {size: size, pixelRatio: ratio});
        verify(m);
        // align() runs once the mark is laid out (Qt.callLater).
        wait(0);
        return m;
    }

    function test_theLineAndTheBaseAreOnWholeDevicePixels_data() {
        const rows = [];
        for (const r of tc.ratios)
            for (const s of tc.sizes)
                rows.push({tag: "size " + s + " at " + r, size: s, ratio: r});
        return rows;
    }

    function test_theLineAndTheBaseAreOnWholeDevicePixels(data) {
        const r = data.ratio;
        const m = make(data.size, r);
        const tag = data.tag;
        const lineTop = m.lineItem.mapToItem(null, 0, 0);
        const lineBottom = m.lineItem.mapToItem(null, 0, m.lineItem.height);
        const hillsBottom = m.hillsItem.mapToItem(null, 0, m.hillsItem.height);
        verify(whole(lineTop.y, r), tag + ": line top " + lineTop.y * r);
        verify(whole(lineBottom.y, r), tag + ": line bottom " + lineBottom.y * r);
        verify(whole(hillsBottom.y, r), tag + ": hills' bottom " + hillsBottom.y * r);
        verify(whole(lineTop.x, r), tag + ": line's left end " + lineTop.x * r);
        verify(whole(lineTop.x + m.lineItem.width, r), tag + ": line's right end");
        verify(m.lineItem.height * r >= 1 - 1e-6, tag + ": a line of at least one device pixel");
        const gap = (lineTop.y - hillsBottom.y) * r;
        verify(gap >= 1 - 1e-6, tag + ": a gap of at least one device pixel, " + gap);
        verify(whole(gap / r, r), tag + ": a gap of whole device pixels");
        // The ink's size in device pixels is the mark's: width, hills, gap, line.
        compare(m.widthPixels, Math.max(1, Math.round(data.size * r)), tag);
        compare(Math.round(m.lineItem.width * r), m.widthPixels, tag);
        compare(Math.round(m.hillsItem.height * r), m.hillsPixels, tag);
        compare(m.heightPixels, m.hillsPixels + m.gapPixels + m.linePixels, tag);
        // The proportions are the tokens', within the rounding to whole device pixels.
        const lineShare = m.full ? Tokens.markFullLine : Tokens.markOpticalLine;
        verify(Math.abs(m.linePixels - m.widthPixels * lineShare) <= 0.5 + 1e-6, tag + ": line " + m.linePixels);
        const hillShare = m.full ? Tokens.markFullHills : Tokens.markOpticalHills;
        verify(Math.abs(m.hillsPixels - m.widthPixels * hillShare) <= 0.5 + 1e-6, tag + ": hills " + m.hillsPixels);
        // The implicit box is the ink's: a host that lays the mark out sees its real size.
        compare(Math.round(m.implicitWidth * r), m.widthPixels, tag);
        compare(Math.round(m.implicitHeight * r), m.heightPixels, tag);
    }

    // At 16 px and scale 1 the optical version's line is 2 pixels under a 1 pixel mist (grassfield-logo.svg's); at 1.25 (20 device
    // pixels) 3 pixels, where the static file drew 2.5 and a grey band.
    function test_theOpticalVersionAtSixteen() {
        let m = make(16, 1);
        verify(!m.full);
        compare(m.linePixels, 2);
        compare(m.gapPixels, 1);
        m = make(16, 1.25);
        compare(m.widthPixels, 20);
        compare(m.linePixels, 3);
        compare(m.gapPixels, 1);
    }

    // "auto": the optical version under mark.fullFrom, the full one from there; "optical" and "full" force one at any size.
    function test_theVersionFollowsTheSize() {
        verify(!make(30, 1).full);
        verify(!make(Tokens.markFullFrom - 1, 2).full);
        verify(make(Tokens.markFullFrom, 1).full);
        const big = make(64, 1);
        verify(big.full);
        verify(big.hillsItem.source.toString().endsWith("mark/grassfield-mark-hills.svg"), big.hillsItem.source);
        verify(make(16, 1).hillsItem.source.toString().endsWith("mark/grassfield-mark-hills-optical.svg"));
        const forced = make(39, 1);
        forced.version = "optical";
        verify(!forced.full, "optical forced above mark.fullFrom");
        compare(forced.linePixels, Math.round(39 * Tokens.markOpticalLine));
        forced.version = "full";
        verify(forced.full);
        const small = make(16, 1);
        small.version = "full";
        verify(small.full, "full forced under mark.fullFrom");
    }

    // The device rows at the window's own ratio (QT_SCALE_FACTOR: 1, 1.25, 1.5, 2 in scripts/dev/test.sh), read from the item
    // geometry the scene graph draws, with no ratio given to the mark: the mark binds the window's ratio itself, and the hills,
    // the gap and the line take whole device rows of the window, one after the other.
    function test_theDeviceRowsAtTheWindowsRatio_data() {
        return tc.sizes.map(s => ({tag: "size " + s, size: s}));
    }

    function test_theDeviceRowsAtTheWindowsRatio(data) {
        const r = tc.windowRatio;
        const m = createTemporaryObject(markComponent, host, {size: data.size});
        verify(m);
        wait(0);
        compare(m.pixelRatio, r, "the window's ratio");
        const row = y => y * r;
        const hillsTop = row(m.hillsItem.mapToItem(null, 0, 0).y);
        const hillsBottom = row(m.hillsItem.mapToItem(null, 0, m.hillsItem.height).y);
        const lineTop = row(m.lineItem.mapToItem(null, 0, 0).y);
        const lineBottom = row(m.lineItem.mapToItem(null, 0, m.lineItem.height).y);
        for (const [name, v] of [["hills' top", hillsTop], ["hills' bottom", hillsBottom], ["line's top", lineTop], ["line's bottom", lineBottom]])
            verify(Math.abs(v - Math.round(v)) < 0.01, data.tag + " at " + r + ": the " + name + " on device row " + v);
        compare(Math.round(hillsBottom - hillsTop), m.hillsPixels, data.tag + ": the hills' rows");
        compare(Math.round(lineTop - hillsBottom), m.gapPixels, data.tag + ": the gap's rows");
        verify(m.gapPixels >= 1, data.tag + ": at least one clear row");
        compare(Math.round(lineBottom - lineTop), m.linePixels, data.tag + ": the line's rows");
        compare(m.linePixels, Math.max(1, Math.round(Math.max(1, Math.round(data.size * r)) * (m.full ? Tokens.markFullLine : Tokens.markOpticalLine))),
                data.tag + ": the line's thickness from the tokens");
    }

    // Text Size: a mark that follows it grows as a symbol does; a fixed one keeps its size.
    function test_followsText() {
        const was = Appearance.textScale;
        Appearance.textScale = 1.3;
        try {
            const fixed = make(16, 1);
            compare(fixed.scaledSize, 16);
            const row = createTemporaryObject(markComponent, host, {size: 15, pixelRatio: 1, followsText: true});
            compare(row.scaledSize, Appearance.symbolSize(15));
            verify(row.scaledSize > 15);
        } finally {
            Appearance.textScale = was;
        }
    }

    // The Updates row and the Settings > About heading (on-screen captures of PR #98 at 1.25, GPU renderer): the mark is a Loader's
    // item, the Loader in a row anchored to its host's vertical centre, inside an item that a control or a Flickable re-parents
    // after the mark is built (T.AbstractButton's contentItem, a Flickable's contentItem). The host then moves. The ink must be on
    // the window's device grid after each step.
    Component {
        id: loaderCase

        Item {
            id: box
            property alias loader: markLoader
            property alias row: lead
            width: 120
            height: 37

            Item {
                id: lead
                anchors.verticalCenter: parent.verticalCenter
                x: 7.3
                width: 30
                height: 23

                Loader {
                    id: markLoader
                    x: (parent.width - width) / 2
                    y: Math.round(parent.height / 2 - height / 2)
                    sourceComponent: GrassfieldMark {
                        size: 20
                        pixelRatio: 1.25
                        color: "#000000" // literal-ok colour: black ink on the white ground
                    }
                }
            }
        }
    }

    Component {
        id: detachedParent

        Item {}
    }

    function onGrid(m) {
        const r = m.pixelRatio;
        const top = m.lineItem.mapToItem(null, 0, 0);
        const hills = m.hillsItem.mapToItem(null, 0, m.hillsItem.height);
        return whole(top.y, r) && whole(top.x, r) && whole(hills.y, r) && whole(top.y + m.lineItem.height, r);
    }

    function test_aLoadersMarkFollowsLateReparentingAndMoves() {
        // Built under a parent that is not in the window yet, as a control's contentItem is, then re-parented into the scene.
        const limbo = createTemporaryObject(detachedParent, null);
        const box = createTemporaryObject(loaderCase, limbo);
        tryVerify(() => box.loader.status === Loader.Ready);
        wait(0);
        box.parent = host;
        box.y = 3.1;
        wait(0);
        const m = box.loader.item;
        verify(m && m.isGrassfieldMark);
        verify(onGrid(m), "after the re-parenting: line top " + m.lineItem.mapToItem(null, 0, 0).y * m.pixelRatio);
        // The host moves (a scroll, a layout): the ancestors above the re-parenting point are watched too.
        host.y = 9.45;
        wait(0);
        verify(onGrid(m), "after the host moved: line top " + m.lineItem.mapToItem(null, 0, 0).y * m.pixelRatio);
        ground.x = 0.3;
        wait(0);
        verify(onGrid(m), "after the ground moved");
        // The row's own height changes, its vertical centre moves the Loader by a fraction.
        box.height = 38.3;
        wait(0);
        verify(onGrid(m), "after the row's centre moved");
        ground.x = 0;
        host.y = 7.7;
    }

    // The ink goes back on the grid when an ancestor moves (a Row's layout, a scroll).
    function test_followsItsAncestors() {
        const r = 1.25;
        const m = make(16, r);
        host.y = 9.1;
        wait(0);
        verify(whole(m.lineItem.mapToItem(null, 0, 0).y, r), "after the host moved");
        host.y = 7.7;
        wait(0);
        verify(whole(m.lineItem.mapToItem(null, 0, 0).y, r));
    }

    // A picture, silent unless a host names it.
    function test_accessibility() {
        const m = make(16, 1);
        compare(m.Accessible.role, Accessible.Graphic);
        verify(m.Accessible.ignored);
        m.accessibleName = "Grassfield";
        verify(!m.Accessible.ignored);
        compare(m.Accessible.name, "Grassfield");
    }

    // The drawing: in the line's rows the ink is solid across the middle, and the gap's rows above it and the row below it are
    // clear (no grey band); the hills' bottom row is solid under the near hill. Pixels are read at scale 1 only, and this is
    // not coverage of the fractional scales: the offscreen runs use Qt's software scene graph, whose grabImage returns logical
    // pixels at 1.25, 1.5 and 2 and which rounds a Rectangle's logical size up there (a 2.4 px line drawn 4 device rows tall at
    // 1.25, a plain Rectangle as well), where the GPU scene graph draws it on its 3 rows. The rows at those scales are checked
    // from the item geometry instead (test_theDeviceRowsAtTheWindowsRatio, test_theLineAndTheBaseAreOnWholeDevicePixels); the
    // drawn pixels there need the nested session's captures. The software scene graph does not run ShaderEffect either: the
    // tint is not drawn, so the decoded hills Image itself is shown, the texture the tint samples one texel per device pixel.
    function test_theLineIsDrawnSharp_data() {
        return tc.sizes.map(s => ({tag: "size " + s, size: s}));
    }

    function test_theLineIsDrawnSharp(data) {
        const r = tc.windowRatio;
        if (r !== 1)
            skip("pixels read at scale 1 only: at " + r + " the software scene graph's grab is in logical pixels and it rounds the "
                 + "line's logical height up; the device rows are checked from the item geometry (test_theDeviceRowsAtTheWindowsRatio)");
        const m = make(data.size, r);
        tryVerify(() => m.hillsItem.status === Image.Ready, 3000);
        m.hillsItem.visible = true;
        wait(50);
        const img = grabImage(ground);
        const k = img.width / ground.width;
        fuzzyCompare(k, r, 1e-3, "the grab is in device pixels");
        const o = m.lineItem.mapToItem(ground, 0, 0);
        const top = Math.round(o.y * k);
        const left = Math.round(o.x * k);
        const mid = left + Math.round(m.widthPixels / 2);
        const dark = (x, y) => img.pixel(x, y).r < 0.15;
        const clear = (x, y) => img.pixel(x, y).r > 0.9;
        for (let y = top; y < top + m.linePixels; y++)
            verify(dark(mid, y), data.tag + ": the line's row " + (y - top) + " is solid (" + img.pixel(mid, y) + ")");
        verify(clear(mid, top + m.linePixels), data.tag + ": the row under the line is clear (" + img.pixel(mid, top + m.linePixels) + ")");
        for (let y = top - m.gapPixels; y < top; y++)
            verify(clear(mid, y), data.tag + ": the gap's row " + (y - top) + " is clear (" + img.pixel(mid, y) + ")");
        // The near hill's middle (a quarter of the width in), on the bottom row of the hills.
        const base = top - m.gapPixels - 1;
        verify(dark(left + Math.round(m.widthPixels / 4), base), data.tag + ": the hills' bottom row is solid ("
            + img.pixel(left + Math.round(m.widthPixels / 4), base) + ")");
    }
}
