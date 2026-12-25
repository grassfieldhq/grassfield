pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../../shell/capture"
import "../../shell/capture/FrozenPixels.js" as Pixels

// Pick Color and Ruler on the frozen screen (ADR-0079 section 3.2, R-6.14.7; docs/specs/capture-suite.md § 3.1): the helper's frame
// read as it is, the four forms of a colour, the edges round a point, a distance brought to the edges near its ends, and both
// tools driven by the pointer and by the keys on one display.
TestCase {
    id: test

    name: "FrozenPixels"
    when: windowShown
    width: 400
    height: 300
    visible: true

    // A binary PPM: `paint(x, y)` gives [r, g, b].
    function ppm(w, h, paint, header) {
        const head = header || "P6\n" + w + " " + h + "\n255\n";
        const bytes = new Uint8Array(head.length + 3 * w * h);
        for (let i = 0; i < head.length; i++)
            bytes[i] = head.charCodeAt(i);
        for (let y = 0; y < h; y++) {
            for (let x = 0; x < w; x++)
                bytes.set(paint(x, y), head.length + 3 * (y * w + x));
        }
        return bytes.buffer;
    }

    // A light page with a blue card at 40,30 (80 x 50 device pixels) and a faint gradient everywhere.
    function page(x, y) {
        return x >= 40 && x < 120 && y >= 30 && y < 80 ? [47, 111, 212] : [240 + x % 8, 240, 240];
    }

    function test_read() {
        const p = Pixels.read(ppm(4, 3, (x, y) => [x, y, 7]));
        compare([p.w, p.h], [4, 3]);
        compare(Pixels.colourAt(p, 3, 2), [3, 2, 7]);
        compare(Pixels.colourAt(p, 4, 0), null);
        compare(Pixels.colourAt(p, 0, -1), null);
        const plain = (x, y) => [1, 2, 3];
        for (const [header, why] of [["P5\n4 3\n255\n", "grey"], ["P6\n4 3\n65535\n", "16 bits"], ["P6\n0 3\n255\n", "no width"], ["P6\n4 4\n255\n", "short of pixels"],
                                     ["P6\n4 -3\n255\n", "negative"], ["P64 3 255\n", "no space"], ["P6\n9999999 9999999\n255\n", "too large"], ["P6 4 3", "cut"]])
            compare(Pixels.read(ppm(4, 3, plain, header)), null, why);
        compare(Pixels.read(null), null);
        compare(Pixels.read(new ArrayBuffer(4)), null);
    }

    function test_colourText_data() {
        return [
            {tag: "blue", rgb: [47, 111, 212], hex: "#2F6FD4", rgbText: "rgb(47, 111, 212)", hsl: "hsl(217, 66%, 51%)", oklch: "oklch(0.556 0.169 259.4)"},
            {tag: "red", rgb: [255, 0, 0], hex: "#FF0000", rgbText: "rgb(255, 0, 0)", hsl: "hsl(0, 100%, 50%)", oklch: "oklch(0.628 0.258 29.2)"},
            {tag: "white", rgb: [255, 255, 255], hex: "#FFFFFF", rgbText: "rgb(255, 255, 255)", hsl: "hsl(0, 0%, 100%)", oklch: "oklch(1 0 0)"},
            {tag: "black", rgb: [0, 0, 0], hex: "#000000", rgbText: "rgb(0, 0, 0)", hsl: "hsl(0, 0%, 0%)", oklch: "oklch(0 0 0)"},
            {tag: "pink", rgb: [255, 0, 1], hex: "#FF0001", rgbText: "rgb(255, 0, 1)", hsl: "hsl(0, 100%, 50%)", oklch: ""}
        ];
    }

    function test_colourText(row) {
        compare(Pixels.colourText(row.rgb, "hex"), row.hex);
        compare(Pixels.colourText(row.rgb, "rgb"), row.rgbText);
        compare(Pixels.colourText(row.rgb, "hsl"), row.hsl);
        if (row.oklch !== "")
            compare(Pixels.colourText(row.rgb, "oklch"), row.oklch);
        compare(Pixels.colourText(row.rgb, "other"), row.hex, "an unknown form is hexadecimal");
        compare(Pixels.colourText(null, "hex"), "");
    }

    function test_room() {
        const p = Pixels.read(ppm(200, 125, page));
        compare(Pixels.roomAt(p, 50, 40), {x: 40, y: 30, w: 80, h: 50}, "inside the card: the card");
        compare(Pixels.roomAt(p, 10, 40), {x: 0, y: 0, w: 40, h: 125}, "beside it: up to its edge and the picture's, the gradient no edge");
        compare(Pixels.roomAt(p, 199, 124), {x: 0, y: 0, w: 200, h: 125});
        compare(Pixels.roomAt(p, 200, 0), null);
    }

    function test_snapped() {
        const p = Pixels.read(ppm(200, 125, page));
        compare(Pixels.snapped(p, 43.2, 27.6, 6), {x: 40, y: 30}, "near the corner: its two edges, from outside too");
        compare(Pixels.snapped(p, 80, 55, 6), {x: 80, y: 55}, "no edge near: where it is");
        compare(Pixels.snapped(p, 197, 2, 6), {x: 200, y: 0}, "the picture's own edges");
        compare(Pixels.snapped(p, 47, 55, 6), {x: 47, y: 55}, "7 pixels away is too far");
        compare(Pixels.between({x: 120, y: 30}, {x: 40, y: 80}), {x: 40, y: 30, w: 80, h: 50});
    }

    // One display of 160 x 100 at 1.25; any picture of 200 x 125 pixels stands for the drawn one, `page` for its bytes.
    Component {
        id: display

        FrozenTool {
            width: 160
            height: 100
            active: true
            barBottom: -300 // the bar out of this small display's way
            bytes: test.ppm(200, 125, test.page)
            frame: ({output: "DP-1", path: Qt.resolvedUrl("screenshot/golden/ellipse@1.25.png").toString().replace("file://", ""), rect: {x: 0, y: 0, w: 160, h: 100}, scale: 1.25})
        }
    }

    SignalSpy {
        id: picked
        signalName: "picked"
    }

    SignalSpy {
        id: failed
        signalName: "failed"
    }

    function shown(props) {
        const view = createTemporaryObject(display, test, props);
        verify(view !== null);
        picked.target = view;
        picked.clear();
        return view;
    }

    function test_pickColor() {
        const view = shown({});
        tryCompare(view, "ready", true);
        mouseMove(view, 60, 40);
        compare(view.value, "#2F6FD4");
        view.format = "rgb";
        mouseClick(view, 60, 40);
        compare(picked.count, 1);
        compare(picked.signalArguments[0][0], "rgb(47, 111, 212)");
        mouseClick(view, 60, 40, Qt.RightButton);
        compare(picked.count, 1, "the left button only");
        view.press(Qt.Key_Return, false);
        compare(picked.count, 2);
        view.copied = true;
        view.press(Qt.Key_Return, false);
        mouseClick(view, 60, 40);
        compare(picked.count, 2, "copied: nothing more is taken");
    }

    function test_rulerRoom() {
        const view = shown({tool: "ruler"});
        tryCompare(view, "ready", true);
        mouseMove(view, 60, 40);
        compare(view.measure, {x: 40, y: 30, w: 80, h: 50});
        compare(view.value, "", "no colour under the ruler");
        mouseClick(view, 60, 40);
        compare(picked.count, 0);
        compare(view.kept, null, "a click keeps nothing");
    }

    function test_rulerDistance() {
        const view = shown({tool: "ruler"});
        tryCompare(view, "ready", true);
        // From just outside the card's top left corner (32, 24) to just inside its bottom right one (96, 64).
        mouseDrag(view, 31, 23, 64, 40);
        compare(view.kept, {x: 40, y: 30, w: 80, h: 50}, "both ends brought to the card's edges");
        mouseMove(view, 10, 90);
        compare(view.measure, {x: 40, y: 30, w: 80, h: 50}, "it stays while the pointer moves away");
        mouseClick(view, 10, 90);
        compare(view.kept, null, "a click lets go of it");
        view.point(60.4, 40);
        view.press(Qt.Key_Space, false);
        for (let i = 0; i < 2; i++)
            view.press(Qt.Key_Right, true);
        compare(view.span.w, 20, "twenty device pixels with the keys, no edge near");
        view.press(Qt.Key_Space, false);
        compare(view.kept.w, 20);
        view.tool = "color";
        compare(view.kept, null, "another tool starts afresh");
    }

    function test_unreadable() {
        const view = createTemporaryObject(display, test, {bytes: null});
        failed.target = view;
        failed.clear();
        verify(!view.ready, "no bytes yet: nothing to read");
        view.bytes = ppm(200, 125, page);
        compare(failed.count, 0, "bytes that arrive later are read");
        tryCompare(view, "ready", true);
        view.bytes = new ArrayBuffer(20);
        compare(failed.count, 1);
        view.bytes = ppm(100, 100, page);
        verify(!view.ready, "a picture of another size is not taken for it");
    }

    Component {
        id: bar

        FrozenToolBar {}
    }

    SignalSpy {
        id: chosen
    }

    function test_bar() {
        const item = createTemporaryObject(bar, test);
        verify(item !== null);
        chosen.signalName = "formatChosen";
        chosen.target = item;
        findChild(item, "format_oklch").clicked();
        compare(chosen.signalArguments[0][0], "oklch");
        verify(findChild(item, "format_hex").checked && !findChild(item, "format_oklch").checked, "the bar follows its owner");
        const wide = item.width;
        item.tool = "ruler";
        tryVerify(() => item.width < wide, 1000, "the ruler has no form to choose");
        compare(item.Accessible.name, findChild(item, "tool_ruler").Accessible.name);
    }
}
