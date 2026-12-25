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
        verify(Zoom.mustFollow(2, {x: 5, y: 5}, field, size), "the pointer at the top left, the password field below");
        verify(Zoom.mustFollow(2, null, field, size), "a pointer nobody has seen");
        verify(!Zoom.mustFollow(1, {x: 5, y: 5}, field, size), "no zoom, nothing to follow");
        verify(!Zoom.mustFollow(2, {x: 640, y: 560}, field, size), "near enough: the pointer is left alone");
        // A letter further on the line moves nothing; a line that leaves the picture does.
        verify(!Zoom.mustFollow(2, {x: 400, y: 300}, {x: 409, y: 292, w: 1, h: 17}, size));
        verify(Zoom.mustFollow(2, {x: 400, y: 300}, {x: 700, y: 292, w: 1, h: 17}, size));
        verify(Zoom.mustFollow(5, {x: 400, y: 300}, {x: 500, y: 292, w: 1, h: 17}, size), "a stronger zoom shows less");
        compare(JSON.stringify(Zoom.middle(field)), JSON.stringify({x: 640, y: 576}));
        compare(Zoom.moveRequest(640.4, 575.6), "hl.dsp.cursor.move({ x = 640, y = 576 })");
        compare(Zoom.moveRequest(NaN, 3), "");
    }
}
