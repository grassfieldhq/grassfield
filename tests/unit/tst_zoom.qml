import QtQuick
import QtTest
import "../../shell/platform/Zoom.js" as Zoom

// Screen magnification (GF-064): the factor the compositor gets and the Lua request that carries it.
TestCase {
    name: "Zoom"

    function test_factorIsOneWhileOff() {
        compare(Zoom.factor(false, 3), 1);
        compare(Zoom.factor(undefined, 3), 1);
        compare(Zoom.factor(true, 3), 3);
    }

    function test_levelIsClampedAndSnapped() {
        compare(Zoom.clampLevel(1), 1.5);
        compare(Zoom.clampLevel(9), 5);
        compare(Zoom.clampLevel(2.3), 2.5);
        compare(Zoom.clampLevel("x"), 2);
        compare(Zoom.clampLevel(NaN), 2);
    }

    function test_stepsStopAtTheEnds() {
        compare(Zoom.step(2, 1), 2.5);
        compare(Zoom.step(2, -1), 1.5);
        compare(Zoom.step(1.5, -1), 1.5);
        compare(Zoom.step(5, 1), 5);
    }

    // The Settings page offers every step the keys reach: 1.5, 2, 2.5 ... 5.
    function test_keysReachEveryLevelOfTheSettingsPage() {
        const seen = [];
        let level = 1.5;
        while (seen.length < 20 && seen.indexOf(level) < 0) {
            seen.push(level);
            level = Zoom.step(level, 1);
        }
        compare(seen, [1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5]);
    }

    function test_requestIsALuaFunctionWithAPlainNumber() {
        compare(Zoom.request(2), "function() pcall(hl.config, { cursor = { zoom_factor = 2.00 } }) end");
        compare(Zoom.request(1), "function() pcall(hl.config, { cursor = { zoom_factor = 1.00 } }) end");
    }

    function test_requestRefusesAnythingElse() {
        compare(Zoom.request(0.5), "");
        compare(Zoom.request(6), "");
        compare(Zoom.request("2); os.execute('x'"), "");
        compare(Zoom.request(NaN), "");
        compare(Zoom.request(undefined), "");
    }

    // A8-19: the picture follows the keyboard: the pointer goes to what is typed or focused when it could be out of sight.
    function test_thePictureFollowsTheKeyboard() {
        const size = {w: 1280, h: 720};
        const field = {x: 530, y: 560, w: 220, h: 32};
        const place = (f, at, box) => JSON.stringify(Zoom.placeFor(f, at, box, size));
        const at = (x, y) => JSON.stringify({x: x, y: y});
        compare(place(1, {x: 5, y: 5}, field), "null", "no zoom, nothing to follow");
        compare(place(2, null, field), at(640, 576), "a pointer nobody has seen: the middle");
        // The picture moves only as far as keeps the pointer: at the far end of the field, the whole field shows.
        compare(place(2, {x: 5, y: 5}, field), at(749, 591), "the pointer at the top left, the password field below");
        compare(place(2, {x: 1200, y: 700}, field), at(530, 560), "from the other side");
        compare(place(2, {x: 640, y: 570}, field), "null", "the pointer is on it: left alone");
        // A wide field: the end it is entered by stays in the picture.
        compare(place(2, {x: 5, y: 300}, {x: 100, y: 290, w: 1000, h: 20}), at(100 + 0.8 * 640, 300));
        // The text cursor: the pointer may stand at the picture's border, so a letter further is followed.
        compare(place(2, {x: 400, y: 300}, {x: 404, y: 292, w: 1, h: 17}), "null", "a hair moves nothing");
        compare(place(2, {x: 400, y: 300}, {x: 409, y: 292, w: 1, h: 17}), at(409, 300));
        compare(place(5, {x: 400, y: 300}, {x: 404, y: 292, w: 1, h: 17}), at(404, 300), "a stronger zoom shows less");
        compare(Zoom.moveRequest(640.4, 575.6), "hl.dsp.cursor.move({ x = 640, y = 576 })");
        compare(Zoom.moveRequest(NaN, 3), "");
    }
}
