pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../../shell/capture"
import "../../shell/capture/CaptureFrozen.js" as Frozen

// The frozen screen and its loupe (ADR-0066 D-1, slices A5 and A6; docs/specs/capture-suite.md § 3.1): which frozen screen is
// shown, a point of a display at 1.25 as a device pixel of its picture, the size a choice gives, the arrow keys, and the loupe:
// what it magnifies, at an edge too, and where its plate goes.
TestCase {
    id: test

    name: "CaptureFrozen"
    width: 400
    height: 400
    visible: true
    when: windowShown

    readonly property string token: "ab".repeat(16)
    readonly property var frames: [{output: "DP-1", path: "/r/frozen/0.ppm", rect: {x: 0, y: 0, w: 960, h: 640}, scale: 1.25}]

    function frozenState(more) {
        return Object.assign({phase: "frozen", kind: "shot", token: test.token, mode: "selection", frames: test.frames}, more);
    }

    function test_follow() {
        const shown = Frozen.follow(frozenState({}), "");
        compare(shown.token, test.token);
        compare(shown.mode, "selection");
        compare(shown.frames.length, 1);
        compare(Frozen.follow(frozenState({mode: "window"}), "").mode, "window");
        compare(Frozen.follow(frozenState({}), test.token), null, "answered: it does not come back while the helper finishes");
        compare(Frozen.follow(frozenState({phase: "idle"}), ""), null);
        compare(Frozen.follow(frozenState({phase: "shooting"}), ""), null);
        compare(Frozen.follow(frozenState({token: ""}), ""), null);
        compare(Frozen.follow(frozenState({frames: []}), ""), null);
        compare(Frozen.follow(frozenState({kind: "recording"}), ""), null);
        compare(Frozen.follow(frozenState({kind: "tool"}), "", ""), null, "a tool nobody asked for");
        compare(Frozen.follow(frozenState({kind: "tool"}), "", "screenshot"), null);
        compare(Frozen.follow(frozenState({kind: "tool"}), "", "ruler").tool, "ruler");
        // Draw on Screen's pictures are its own: neither shown nor cancelled here.
        verify(Frozen.drawingsOwn(frozenState({kind: "tool"}), "draw"));
        verify(!Frozen.drawingsOwn(frozenState({kind: "tool"}), "ruler"));
        verify(!Frozen.drawingsOwn(frozenState({}), "draw"), "a screenshot's");
        verify(!Frozen.drawingsOwn(frozenState({kind: "tool", phase: "idle"}), "draw"));
        compare(Frozen.follow(frozenState({}), "", "ruler").tool, "", "a picture's frozen screen is no tool's");
    }

    function test_allLoaded() {
        const frames = [{output: "DP-1"}, {output: "DP-2"}];
        verify(!Frozen.allLoaded(frames, {"DP-1": true}, ["DP-1", "DP-2"]));
        verify(Frozen.allLoaded(frames, {"DP-1": true, "DP-2": true}, ["DP-1", "DP-2"]));
        verify(Frozen.allLoaded(frames, {"DP-1": true}, ["DP-1"]), "a display that went away holds nothing back");
        compare(Frozen.follow(null, ""), null);
        compare(Frozen.frameOf(test.frames, "DP-1").scale, 1.25);
        compare(Frozen.frameOf(test.frames, "DP-2"), null);
        compare(Frozen.frameOf(null, "DP-1"), null);
    }

    // Logical to device pixels at 1.25: 960 x 640 is 1200 x 800.
    function test_pixelAtScale125() {
        const bounds = {w: 960, h: 640};
        const pixels = {w: 1200, h: 800};
        compare(Frozen.pixelAt(0, 0, bounds, pixels), {x: 0, y: 0});
        compare(Frozen.pixelAt(0.7, 0.8, bounds, pixels), {x: 0, y: 1}, "0.875 is still the first pixel, 1.0 the second");
        compare(Frozen.pixelAt(100, 100, bounds, pixels), {x: 125, y: 125});
        compare(Frozen.pixelAt(959.99, 639.99, bounds, pixels), {x: 1199, y: 799});
        compare(Frozen.pixelAt(960, 640, bounds, pixels), {x: 1199, y: 799}, "the far edge belongs to the last pixel");
        compare(Frozen.pixelAt(-5, 9999, bounds, pixels), {x: 0, y: 799});
        compare(Frozen.pixelAt(5, 5, {w: 0, h: 0}, pixels), {x: 0, y: 0}, "a display of no size yet");
        // Every device pixel is reached, and its centre comes back to it.
        for (const n of [0, 1, 2, 3, 4, 5, 599, 1198, 1199]) {
            const p = Frozen.pointAt({x: n, y: n % 800}, bounds, pixels);
            compare(Frozen.pixelAt(p.x, p.y, bounds, pixels), {x: n, y: n % 800});
        }
    }

    function test_arrows() {
        const bounds = {w: 960, h: 640};
        const pixels = {w: 1200, h: 800};
        compare(Frozen.arrow(Qt.Key_Left, false), {dx: -1, dy: 0});
        compare(Frozen.arrow(Qt.Key_Down, true), {dx: 0, dy: 10});
        compare(Frozen.arrow(Qt.Key_Return, false), null);
        const one = Frozen.nudged(100, 100, 1, 0, bounds, pixels);
        compare(Frozen.pixelAt(one.x, one.y, bounds, pixels), {x: 126, y: 125}, "one device pixel, not one logical one");
        const edge = Frozen.nudged(0.1, 0.1, -10, -10, bounds, pixels);
        compare(Frozen.pixelAt(edge.x, edge.y, bounds, pixels), {x: 0, y: 0}, "it stops at the edge");
    }

    // The helper's own crop (tests/shell/capture.d/freeze.py): 101,53 203x77 at 1.25 is 254 x 97, rounded outwards.
    function test_cropSize() {
        const pixels = {w: 1200, h: 800};
        compare(Frozen.cropSize({x: 101, y: 53, w: 203, h: 77}, 1.25, pixels), {w: 254, h: 97});
        compare(Frozen.cropSize({x: 0, y: 0, w: 960, h: 640}, 1.25, pixels), {w: 1200, h: 800});
        compare(Frozen.cropSize({x: 10, y: 5, w: 100, h: 50}, 1, {w: 600, h: 400}), {w: 100, h: 50});
        compare(Frozen.sizeText({w: 254, h: 97}), "254 × 97");
    }

    function test_loupeCount() {
        compare(Frozen.loupeCount(136, 1), 17);
        compare(Frozen.loupeCount(136, 1.25), 21);
        compare(Frozen.loupeCount(136, 2), 33, "34 is even: one pixel is in the middle");
        compare(Frozen.loupeCount(5, 1), 3);
        for (const ratio of [1, 1.25, 1.5, 2])
            compare(Frozen.loupeSide(Frozen.loupeCount(136, ratio), ratio) * ratio, Frozen.loupeCount(136, ratio) * 8, "eight device pixels for one at " + ratio);
    }

    // The middle is always the pixel under the pointer, at an edge of the display too.
    function test_loupeSource() {
        const bounds = {w: 960, h: 640};
        const pixels = {w: 1200, h: 800};
        const s = Frozen.loupeSource({x: 125, y: 60}, 21, bounds, pixels);
        fuzzyCompare(s.x, 115 * 0.8, 1e-9);
        fuzzyCompare(s.y, 50 * 0.8, 1e-9);
        fuzzyCompare(s.w, 21 * 0.8, 1e-9);
        const corner = Frozen.loupeSource({x: 0, y: 799}, 21, bounds, pixels);
        fuzzyCompare(corner.x, -10 * 0.8, 1e-9);
        fuzzyCompare(corner.y, 789 * 0.8, 1e-9);
        compare(corner.w, s.w, "it reaches past the picture rather than shrink or move");
    }

    function test_loupePlace() {
        const size = {w: 144, h: 164};
        const bounds = {w: 960, h: 640};
        compare(Frozen.loupePlace(100, 100, size, bounds, 14), {x: 114, y: 114});
        compare(Frozen.loupePlace(900, 100, size, bounds, 14), {x: 742, y: 114}, "near the right edge: on the left of the pointer");
        compare(Frozen.loupePlace(100, 600, size, bounds, 14), {x: 114, y: 422}, "near the bottom: above it");
        compare(Frozen.loupePlace(959, 639, size, bounds, 14), {x: 801, y: 461});
        const small = {w: 150, h: 170};
        for (let x = 0; x <= 150; x += 25) {
            const p = Frozen.loupePlace(x, x, size, small, 14);
            verify(p.x >= 0 && p.y >= 0 && p.x + size.w <= small.w && p.y + size.h <= small.h, "whole on a display hardly wider than it: " + x);
        }
    }

    // The loupe as drawn: the pixel under the pointer in the middle, its neighbours eight pixels wide beside it.
    Item {
        id: desk

        width: 200
        height: 200

        Rectangle {
            width: 100
            height: 200
            color: "#ff0000"
        }

        Rectangle {
            x: 100
            width: 100
            height: 200
            color: "#0000ff"
        }
    }

    Component {
        id: loupe

        FrozenLoupe {
            picture: desk
            bounds: ({w: 200, h: 200})
            pixels: ({w: 200, h: 200})
            at: Qt.point(100.5, 50.5)
            text: "1 × 1"
        }
    }

    function test_loupeDrawn() {
        // The magnified pixels are a texture of the picture: the software scene graph draws none (run it under Xvfb with OpenGL).
        if (desk.GraphicsInfo.api === GraphicsInfo.Software)
            skip("no GPU scene graph");
        const item = createTemporaryObject(loupe, test);
        verify(item !== null);
        compare(item.pixel, {x: 100, y: 50});
        compare(item.count % 2, 1);
        verify(item.x >= 0 && item.x + item.width <= 200 && item.y >= 0 && item.y + item.height <= 200);
        compare(item.Accessible.name, "1 × 1");
        waitForRendering(item);
        const image = grabImage(item);
        const cell = item.side / item.count;
        // A point of the row under the middle one, `n` pixels right of the middle, away from the grid.
        const at = n => image.pixel(Math.round((item.width - item.side) / 2 + (item.count / 2 + n) * cell), Math.round(item.inset + (item.count / 2 + 2) * cell));
        verify(at(0).b > 0.9 && at(0).r < 0.1, "the first blue pixel is in the middle: " + at(0));
        verify(at(-1).r > 0.9 && at(-1).b < 0.1, "the last red one beside it: " + at(-1));
        verify(at(3).b > 0.9 && at(-3).r > 0.9);
    }

    // One display's view, 160 x 100 at 1.25: any picture of 200 x 125 pixels stands for the helper's frame.
    Component {
        id: display

        FrozenView {
            width: 160
            height: 100
            active: true
            windows: [{x: 10, y: 10, w: 40, h: 30, stamp: 2}, {x: 0, y: 0, w: 80, h: 60, stamp: 1}]
            frame: ({output: "DP-1", path: Qt.resolvedUrl("screenshot/golden/ellipse@1.25.png").toString().replace("file://", ""), rect: {x: 1000, y: 0, w: 160, h: 100}, scale: 1.25})
        }
    }

    SignalSpy {
        id: taken
        signalName: "taken"
    }

    function shownDisplay(props) {
        const view = createTemporaryObject(display, test, props);
        verify(view !== null);
        tryCompare(view, "ready", true);
        compare(view.pixels, {w: 200, h: 125});
        taken.target = view;
        taken.clear();
        return view;
    }

    function test_viewChoice() {
        const view = shownDisplay({});
        mouseDrag(view, 100, 20, 30, 40);
        compare(taken.count, 1);
        compare(taken.signalArguments[0][0], {x: 100, y: 20, w: 30, h: 40}, "a drag takes an area");
        view.corner = null;
        mouseClick(view, 20, 20);
        compare(taken.signalArguments[1][0], {x: 10, y: 10, w: 40, h: 30}, "a click, the window under it");
        mouseMove(view, 20, 20);
        mouseClick(view, 20, 20, Qt.RightButton);
        compare(taken.count, 2, "another button takes nothing");
        mouseClick(view, 150, 90);
        compare(taken.signalArguments[2][0], {x: 0, y: 0, w: 160, h: 100}, "no window there: the display");
    }

    function test_viewWindowsOnly() {
        const view = shownDisplay({windowsOnly: true});
        mouseDrag(view, 60, 50, 30, 30);
        compare(taken.count, 0, "a drag draws no area, and no window is under its end");
        verify(view.corner === null);
        mouseClick(view, 60, 50);
        compare(taken.signalArguments[0][0], {x: 0, y: 0, w: 80, h: 60});
        view.press(Qt.Key_Space, false);
        verify(view.corner === null, "Space starts no area there");
        compare(taken.count, 2, "it takes the window");
    }

    function test_viewKeys() {
        const view = shownDisplay({});
        view.pointed = false; // the test's pointer may already be on it
        view.press(Qt.Key_Return, false);
        compare(taken.count, 1);
        compare(taken.signalArguments[0][0].w, 160, "nothing looked at yet: the display");
        view.point(100, 60);
        view.press(Qt.Key_Right, true);
        fuzzyCompare(view.at.x, 108.4, 0.001, "ten device pixels at 1.25: the middle of pixel 135");
        view.press(Qt.Key_Space, false);
        verify(view.corner !== null);
        for (let i = 0; i < 2; i++) {
            view.press(Qt.Key_Right, true);
            view.press(Qt.Key_Down, true);
        }
        verify(view.area.w === 16 && view.area.h === 16, JSON.stringify(view.area));
        const area = view.area;
        view.press(Qt.Key_Space, false);
        compare(taken.signalArguments[1][0], area);
        view.frame = null;
        verify(view.corner === null && !view.pointed, "the pictures are gone: nothing is kept");
        view.press(Qt.Key_Return, false);
        compare(taken.count, 2);
    }
}
