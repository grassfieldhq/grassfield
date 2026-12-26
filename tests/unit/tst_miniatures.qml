import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/miniature"
import "../../shell/platform/HyprReplies.js" as HyprReplies
import "../../shell/services/MiniaturesLogic.js" as Logic

// Live Miniature (docs/specs/window-tools.md § 2): what is asked of Hyprland, the size and the place of a miniature, the part of a
// window it shows and the frame that chooses it.
Item {
    id: stage

    width: 1000
    height: 800

    PartPicker {
        id: picker
        anchors.fill: parent
    }
    SignalSpy {
        id: chosen
        target: picker
        signalName: "chosen"
    }
    SignalSpy {
        id: cancelled
        target: picker
        signalName: "cancelled"
    }

    TestCase {
        name: "Miniatures"
        when: windowShown

        function init() {
            picker.begin({x: 100, y: 100, w: 800, h: 600});
            picker.forceActiveFocus();
            chosen.clear();
            cancelled.clear();
        }

        function test_aDragChoosesThePart() {
            mousePress(picker, 200, 200);
            mouseMove(picker, 203, 202);
            compare(picker.frame.x, 300, "a tremble draws nothing");
            mouseMove(picker, 400, 350);
            mouseMove(picker, 600, 500);
            mouseRelease(picker, 600, 500);
            compare(chosen.count, 1);
            compare(chosen.signalArguments[0][0], {x: 0.125, y: 100 / 600, w: 0.5, h: 0.5});
            compare(cancelled.count, 0);
        }

        function test_aClickChoosesNothingAndOneOutsideLeaves() {
            mouseClick(picker, 400, 400);
            compare(chosen.count + cancelled.count, 0);
            mouseClick(picker, 20, 20);
            compare(cancelled.count, 1);
            compare(chosen.count, 0);
        }

        function test_theKeysMoveResizeChooseAndLeave() {
            keyClick(Qt.Key_Left);
            keyClick(Qt.Key_Down, Qt.ShiftModifier);
            compare(picker.frame, {x: 300 - Tokens.miniaturePartStep, y: 250, w: 400, h: 300 + Tokens.miniaturePartStep});
            keyClick(Qt.Key_Return);
            compare(chosen.count, 1);
            keyClick(Qt.Key_Escape);
            compare(cancelled.count, 1);
        }

        function test_theHintStaysOffTheFrame() {
            const plate = picker.hintPlate;
            verify(plate.y + plate.height <= 700 && plate.y >= 550, "under the frame: " + plate.y);
            picker.frame = {x: 200, y: 400, w: 600, h: 300};
            verify(plate.y + plate.height <= 400, "over it when it reaches the window's lower edge: " + plate.y);
            picker.begin({x: 0, y: 0, w: 1000, h: 800});
            verify(plate.y + plate.height <= 800);
        }

        readonly property var least: ({w: 112, h: 40})
        readonly property var display: ({w: 1920, h: 1080})
        readonly property var kept: ({left: 0, right: 0, bottom: 80, top: 30})

        function test_hyprlandAnswers() {
            for (const yes of ["true", "1", "no_screen_share: true", '{"no_screen_share": true}', " true\n"])
                verify(HyprReplies.isYes(yes), yes);
            for (const no of ["false", "0", "", "prop not found", "window not found", '{"no_screen_share": false}', "10", undefined])
                verify(!HyprReplies.isYes(no), String(no));
            compare(HyprReplies.pointerOf("812, 455"), {x: 812, y: 455});
            compare(HyprReplies.pointerOf("-1280, 0\n"), {x: -1280, y: 0});
            compare(HyprReplies.pointerOf("no"), null);
        }

        function test_sizeHasTheShapeOfWhatItShows() {
            compare(Logic.sizeFor(1600, 900, null, 320, least), {w: 320, h: 180});
            compare(Logic.sizeFor(600, 1200, null, 320, least), {w: 160, h: 320});
            compare(Logic.sizeFor(1600, 900, {x: 0, y: 0, w: 0.5, h: 0.5}, 320, least), {w: 320, h: 180});
            compare(Logic.sizeFor(1600, 900, {x: 0, y: 0, w: 1, h: 0.05}, 320, least), {w: 320, h: 40}, "a strip keeps room for its buttons");
            compare(Logic.sizeFor(0, 0, null, 320, least), {w: 320, h: 200}, "before the window's size is known");
            compare(Logic.clampSide(900, 160, 640), 640);
        }

        function test_theWholePictureOrItsPart() {
            const whole = Logic.fitted(1600, 900, null, {w: 320, h: 180});
            compare(whole.clip, {x: 0, y: 0, w: 320, h: 180});
            compare([whole.view.w, whole.view.h], [320, 180]);
            const part = Logic.fitted(1600, 900, {x: 0.5, y: 0.5, w: 0.5, h: 0.5}, {w: 320, h: 180});
            compare(part.clip, {x: 0, y: 0, w: 320, h: 180});
            compare(part.view, {x: -320, y: -180, w: 640, h: 360});
            const strip = Logic.fitted(1600, 900, {x: 0, y: 0, w: 1, h: 0.05}, {w: 320, h: 40});
            fuzzyCompare(strip.clip.h, 9, 0.001);
            fuzzyCompare(strip.clip.y, 15.5, 0.001);
        }

        function test_partsAreFractionsOfTheWindow() {
            compare(Logic.validPart(null), null);
            compare(Logic.validPart({x: 0.5, y: 0, w: 1, h: 1}), {x: 0.5, y: 0, w: 0.5, h: 1});
            for (const bad of [{x: 0, y: 0, w: 0, h: 1}, {x: NaN, y: 0, w: 1, h: 1}, {x: 0, y: 0, w: "1", h: 1}, {x: 2, y: 0, w: 1, h: 1}, 5])
                compare(Logic.validPart(bad), null);
        }

        function test_newOnesStackAtTheBottomRight() {
            const size = {w: 320, h: 180};
            const first = Logic.restPlace(size, display, kept, [], 16);
            compare(first, {x: 1920 - 16 - 320, y: 1080 - 80 - 16 - 180});
            const second = Logic.restPlace(size, display, kept, [Object.assign({}, first, size)], 16);
            compare(second.x, first.x);
            verify(second.y + size.h + 16 <= first.y && second.y + size.h + 32 >= first.y, "right above the first: " + second.y);
            const small = {w: 800, h: 500};
            const low = Logic.restPlace(size, small, kept, [{x: 464, y: 224, w: 320, h: 180}], 16);
            verify(low.x + size.w + 16 <= 464, "no room above: the next column");
        }

        function test_staysOnItsDisplay() {
            compare(Logic.clampPlace({x: 5000, y: -50}, {w: 320, h: 180}, display, kept, 16), {x: 1584, y: 46});
            compare(Logic.placeAfterResize({x: 1584, y: 800}, {w: 320, h: 180}, {w: 640, h: 360}, display), {x: 1264, y: 620}, "it grows away from the corner");
            compare(Logic.placeAfterResize({x: 16, y: 46}, {w: 320, h: 180}, {w: 640, h: 360}, display), {x: 16, y: 46});
        }

        function test_theFrameOfThePartPicker() {
            const bounds = {x: 100, y: 100, w: 800, h: 600};
            compare(Logic.firstFrame(bounds, 64), {x: 300, y: 250, w: 400, h: 300});
            compare(Logic.frameBetween(500, 400, 50, 300, bounds, 64), {x: 100, y: 300, w: 400, h: 100}, "drawn backwards, cut at the window's edge");
            compare(Logic.frameBetween(895, 695, 899, 699, bounds, 64), {x: 836, y: 636, w: 64, h: 64}, "never smaller than the least");
            const f = Logic.firstFrame(bounds, 64);
            compare(Logic.keyed(f, "left", false, 16, bounds, 64).x, 284);
            compare(Logic.keyed({x: 100, y: 100, w: 64, h: 64}, "up", false, 16, bounds, 64).y, 100);
            compare(Logic.keyed(f, "right", true, 16, bounds, 64), {x: 300, y: 250, w: 416, h: 300});
            compare(Logic.keyed({x: 836, y: 100, w: 64, h: 64}, "right", true, 16, bounds, 64).w, 64);
            compare(Logic.keyed({x: 100, y: 100, w: 64, h: 64}, "left", true, 16, bounds, 64).w, 64);
            compare(Logic.partOf(f, bounds), {x: 0.25, y: 0.25, w: 0.5, h: 0.5});
            compare(Logic.partOf(bounds, bounds), null, "the whole window");
        }
    }
}
