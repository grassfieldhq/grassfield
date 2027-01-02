import QtQuick
import QtTest
import Grassfield.Ui

// The one popover (docs/design-system.md section 12.10; UI audit of 2026-12-09, T4): the panel Mist at the menu's elevation, the
// floating corner, an optional 19 x 13 tail on one edge pointing at what opened it, kept clear of the corners and filled with the
// body's own Mist.
TestCase {
    id: tc

    Component {
        id: dockMenuShape

        Popover {
            width: 200
            height: 100
            mistClass: "menu"
            radius: Tokens.radiusMenu
            tailBase: Tokens.dockMenuTailWidth
            tailDepth: Tokens.dockMenuTailHeight
            tailEdge: "bottom"
        }
    }
    name: "Popover"
    width: 400
    height: 400
    visible: true
    when: windowShown

    // An opaque ground under a second popover near the window's corner, for the pixel check below.
    Rectangle {
        id: ground
        width: 400
        height: 400
        color: "#336699"

        Popover {
            id: zoomPop
            x: 8
            y: 8
            width: 100
            height: 60
            tailEdge: "bottom"
            tailAt: 50
        }
    }

    Popover {
        id: pop
        x: 100
        y: 100
        width: 200
        height: 120

        Text {
            id: label
            text: "Now Playing"
        }
    }

    function init() {
        pop.tailEdge = "none";
        pop.tailAt = Qt.binding(() => (pop.tailEdge === "left" || pop.tailEdge === "right" ? pop.height : pop.width) / 2);
    }

    function test_theForm() {
        compare(pop.radius, Tokens.radiusPopover, "the floating corner");
        compare(Tokens.radiusPopover, Tokens.radiusPanel);
        compare(pop.body.mistClass, "panel", "the panel class");
        compare(pop.body.elevation, "menu", "the menu's elevation");
        compare(pop.body.radius, Tokens.radiusPopover);
        compare(pop.body.width, pop.width);
        compare(pop.body.height, pop.height);
        verify(!pop.tail.visible, "no tail unless asked");
        compare(Tokens.popoverTailWidth, 19);
        compare(Tokens.popoverTailHeight, 13);
        compare(Tokens.dockMenuTailWidth, Tokens.popoverTailWidth, "the Dock menu's tail is this one");
    }

    // The Dock's menu and its folder panel have their own class, elevation and corner, and the one tail (audit of January 2027, VQ-007).
    function test_anotherSurfaceWithATail() {
        const menu = createTemporaryObject(dockMenuShape, tc);
        compare(menu.body.mistClass, "menu");
        compare(menu.body.radius, Tokens.radiusMenu);
        verify(!menu.body.fillEnabled && !menu.body.borderEnabled, "the one shape fills and edges the body");
        verify(menu.outline.visible && menu.tail.visible);
        verify(menu.outlinePath(0, false).indexOf("A " + Tokens.radiusMenu + " ") > 0, "the menu's corner");
        compare(menu.tail.y + menu.tail.height, menu.height + menu.tailHeight, "the tail under the menu");
    }

    function test_theContentIsAbove() {
        compare(label.parent.parent, pop, "the content goes in the popover's own layer");
        verify(label.parent.z >= pop.body.z);
        compare(label.parent.width, pop.width);
    }

    function test_aTailOnTop() {
        pop.tailEdge = "top";
        verify(pop.tail.visible);
        verify(pop.outline.visible, "the body and the tail are one shape");
        compare(pop.tail.width, pop.tailWidth);
        compare(pop.tail.height, pop.tailHeight + pop.seam, "its box takes the body's edge pixel under its base");
        compare(pop.tail.y, -pop.tailHeight);
        // The tail's size in whole device pixels (19 x 13 is 23.75 x 16.25 at 1.25; PixelGrid, ADR-0073).
        fuzzyCompare(pop.tailWidth, Tokens.popoverTailWidth, 0.5 / pop.pixelRatio);
        fuzzyCompare(pop.tailHeight, Tokens.popoverTailHeight, 0.5 / pop.pixelRatio);
        verify(PixelGrid.onGrid(pop.tailWidth, pop.pixelRatio) && PixelGrid.onGrid(pop.tailHeight, pop.pixelRatio));
        // Within half a device pixel: the tail is placed on the device grid (PixelGrid, ADR-0073), so a tail of odd width centres
        // on the nearest pixel edge.
        fuzzyCompare(pop.tail.x + pop.tail.width / 2, pop.width / 2, 0.5 / pop.pixelRatio, "centred by default");
        verify(PixelGrid.onGrid(pop.tail.x, pop.pixelRatio), "on the device grid");
        pop.tailAt = 60;
        fuzzyCompare(pop.tail.x + pop.tail.width / 2, 60, 0.5 / pop.pixelRatio, "at the anchor");
    }

    function test_theTailStaysClearOfTheCorners() {
        pop.tailEdge = "bottom";
        pop.tailAt = 0;
        // On the device grid, so within one device pixel of the corner's end, never on the curve.
        verify(pop.tail.x >= pop.radius && pop.tail.x < pop.radius + pop.seam, "never on the curve at the start: " + pop.tail.x);
        pop.tailAt = pop.width;
        const end = pop.tail.x + pop.tail.width;
        verify(end <= pop.width - pop.radius && end > pop.width - pop.radius - pop.seam, "nor at the end: " + end);
        compare(pop.tail.y, pop.height - pop.seam);
    }

    function test_aTailOnASide() {
        pop.tailEdge = "left";
        compare(pop.tail.width, pop.tailHeight + pop.seam);
        compare(pop.tail.height, pop.tailWidth);
        compare(pop.tail.x, -pop.tailHeight);
        fuzzyCompare(pop.tail.y + pop.tail.height / 2, pop.height / 2, 0.5 / pop.pixelRatio);
        pop.tailEdge = "right";
        compare(pop.tail.x, pop.width - pop.seam);
    }

    function test_theBlurOfTheTail_data() {
        return [{tag: "top"}, {tag: "bottom"}, {tag: "left"}, {tag: "right"}];
    }

    // What the host blurs under the tail is its triangle, in steps of a pixel, never its box: the ground on both sides of the tip was blurred
    // too (audit of January 2027, VQ-076).
    function test_theBlurOfTheTail(data) {
        compare(pop.tailSteps.length, 0, "nothing without a tail");
        pop.tailEdge = data.tag;
        pop.tailAt = 60;
        const across = data.tag === "left" || data.tag === "right";
        const tip = pop.tailStart + pop.tailWidth / 2;
        compare(pop.tailSteps.length, Math.ceil(pop.tailHeight));
        let area = 0;
        for (const step of pop.tailSteps) {
            const along = across ? step.y : step.x, length = across ? step.height : step.width;
            // How far its outer and inner sides are from the body.
            const near = data.tag === "top" ? -step.y - step.height : data.tag === "left" ? -step.x - step.width : data.tag === "bottom" ? step.y - pop.height : step.x - pop.width;
            const far = near + (across ? step.width : step.height);
            verify(near >= 0 && far <= pop.tailHeight + 0.001, "between the body and the tip: " + near + " to " + far);
            // Half a pixel of rounding, and half a step of the slope.
            const half = pop.tailWidth / 2 * (1 - near / pop.tailHeight) + 0.5;
            verify(along >= tip - half && along + length <= tip + half, "inside the triangle, " + near + " px from the body: " + along + " to " + (along + length));
            area += length * (far - near);
        }
        fuzzyCompare(area, pop.tailWidth * pop.tailHeight / 2, pop.tailHeight / 2, "the whole triangle");
        // It follows the tail along its edge.
        const before = across ? pop.tailSteps[0].y : pop.tailSteps[0].x;
        pop.tailAt = 70;
        compare(across ? pop.tailSteps[0].y : pop.tailSteps[0].x, before + 10);
    }

    // Every surface that floats a popover draws this one (UI audit of 2026-12-12, K6: seven drew their own, four at the menu's
    // corner without a tail): no Material and no menu corner of their own; those opened from an item point their tail at it.
    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    function test_thePopoversAreThePopover_data() {
        return [
            {tag: "colour well", path: "apps/settings/qml/ColorWell.qml", tail: true},
            {tag: "Viewer's Info", path: "apps/preview/qml/Viewer.qml", tail: true},
            {tag: "About This Wallpaper", path: "shell/desktop/AttributionCard.qml", tail: false},
            {tag: "tiling suggestions", path: "shell/overlay/TilingSuggestions.qml", tail: false},
            {tag: "Emoji & Characters", path: "shell/overlay/EmojiPanel.qml", tail: false},
            {tag: "weather location", path: "shell/widgets/LocationEditor.qml", tail: false},
            {tag: "Now Playing", path: "shell/overlay/NowPlayingPopover.qml", tail: false},
            {tag: "Agent Usage", path: "shell/overlay/AgentUsagePopover.qml", tail: false},
            {tag: "World Clock", path: "shell/overlay/WorldClockPopover.qml", tail: false},
            {tag: "José", path: "shell/jose/JosePanel.qml", tail: false},
            {tag: "System Stats", path: "shell/overlay/SystemStatsPopover.qml", tail: false},
            {tag: "In Progress", path: "shell/overlay/OngoingPopover.qml", tail: true}
        ];
    }

    function test_thePopoversAreThePopover(data) {
        const text = source(data.path);
        compare((text.match(/\bPopover \{/g) ?? []).length, 1, data.path + " draws the one popover");
        verify(!/\bMaterial \{/.test(text), data.path + " draws no Mist of its own");
        verify(text.indexOf("Tokens.radiusMenu") < 0, data.path + ": no menu corner on a popover");
        compare(/tailEdge: (card\.tailEdge|"top"|"bottom"|"left"|"right")/.test(text), data.tail, data.path + (data.tail ? ": its tail points at what opened it" : ": no tail, nothing to point at"));
    }

    // One shape, one fill (UI audit of 2026-12-12, P11): with a tail, the body's own fill and edge are off and the outline fills the
    // body and the tail once with the body's Mist and edges them once, one device pixel inside; the dew rim follows the outline's
    // top when the tail is on top. Without a tail the Material draws as every Mist does.
    function test_theTailIsTheBodysMist() {
        verify(pop.body.fillEnabled && pop.body.borderEnabled && pop.body.highlightEnabled && !pop.outline.visible, "no tail: the Material's own");
        pop.tailEdge = "top";
        const fill = pop.outline.data[0];
        const edge = pop.outline.data[1];
        const rim = pop.outline.data[2];
        verify(Qt.colorEqual(fill.fillColor, pop.body.fillColor));
        verify(fill.strokeWidth < 0, "the fill has no stroke");
        verify(!pop.body.fillEnabled && !pop.body.borderEnabled, "the body does not fill or edge itself under the shape");
        compare(edge.strokeWidth, pop.seam, "the matt edge: one device pixel");
        verify(Qt.colorEqual(edge.strokeColor, Appearance.withAlpha(pop.body.mistEdgeColor, pop.body.mistEdgeOpacity)));
        verify(!pop.body.highlightEnabled && rim.strokeWidth === pop.seam, "the rim round the tail on top");
        pop.tailEdge = "bottom";
        verify(pop.body.highlightEnabled && rim.strokeWidth < 0, "the Material's rim when the tail is elsewhere");
    }

    // The outline is closed and runs through the tail's tip: on top, the tip is tailHeight above the body, at the tail's centre.
    function test_theOutlineRunsThroughTheTip() {
        pop.tailEdge = "top";
        pop.tailAt = 100;
        const p = pop.outlinePath(0, false);
        verify(p.indexOf("M ") === 0 && p.lastIndexOf(" Z") === p.length - 2, p);
        verify(p.indexOf(" L " + (pop.tailStart + pop.tailWidth / 2) + " " + (-pop.tailHeight) + " ") > 0, p);
        pop.tailEdge = "left";
        const q = pop.outlinePath(0, false);
        verify(q.indexOf(" L " + (-pop.tailHeight) + " " + (pop.tailStart + pop.tailWidth / 2) + " ") > 0, q);
    }

    // The zoomed check of P11, read back in device pixels: down the tail's centre column, from three logical pixels inside the body
    // to two below its base, every device row is the body's own colour (the shadow and the grain off, so only the tint and the
    // edge draw). A tail laid over the body tinted the row under its base twice and kept the body's edge across it.
    // Inside an app's window nothing is blurred behind it: over the window's paper what it covers never shows (Files' View Options).
    function test_paperHidesWhatItCovers() {
        for (const edge of ["bottom", "none"]) {
            zoomPop.tailEdge = edge;
            zoomPop.paper = false;
            waitForRendering(ground);
            const y = zoomPop.y + zoomPop.height / 2, x = zoomPop.x + zoomPop.width / 2;
            const over = c => {
                ground.color = c;
                waitForRendering(ground);
                return String(grabImage(ground).pixel(x, y));
            };
            verify(over("#336699") !== over("#ffffff"), "Mist lets the ground through");
            zoomPop.paper = true;
            const dark = over("#336699");
            compare(over("#ffffff"), dark, edge);
        }
        ground.color = "#336699";
        zoomPop.paper = false;
        zoomPop.tailEdge = "bottom";
    }

    function test_noRowIsTintedTwice() {
        zoomPop.body.shadowEnabled = false;
        zoomPop.body.grainHeld = true;
        wait(50);
        const k = zoomPop.pixelRatio;
        // grabImage gives the window's device pixels from the item's corner.
        const img = grabImage(ground);
        const x = Math.floor((zoomPop.x + zoomPop.tail.x + zoomPop.tail.width / 2) * k);
        const inside = Math.floor((zoomPop.y + zoomPop.height / 2) * k);
        const want = img.pixel(x, inside);
        verify(!Qt.colorEqual(want, ground.color), "the body draws over the ground");
        const first = Math.floor((zoomPop.y + zoomPop.height - 3) * k);
        const last = Math.floor((zoomPop.y + zoomPop.height + 2) * k);
        for (let y = first; y <= last; y++) {
            const got = img.pixel(x, y);
            const off = Math.max(Math.abs(got.r - want.r), Math.abs(got.g - want.g), Math.abs(got.b - want.b)) * 255;
            verify(off <= 2, "device row " + y + " (body " + inside + "): " + got + " against " + want);
        }
        zoomPop.body.shadowEnabled = true;
        zoomPop.body.grainHeld = false;
    }
}
