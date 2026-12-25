import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/platform/PointerReports.js" as Reports
import "../../shell/platform/Minimized.js" as Minimized
import "../../shell/platform/shortcuts/Shortcuts.js" as Shortcuts
import "../../shell/services/PointerMarksLogic.js" as Logic

// The pointer's marks (Show Clicks, Find Pointer; ADR-0066 slices D1 and A11, ADR-0079 section 5; docs/specs/capture-suite.md § 3.4): what the
// plugin's event may say, when it is asked for, on which display a mark goes. The window and its wiring are
// read as source here and run by tests/shell/pointer_marks.sh. Run with QML_XHR_ALLOW_FILE_READ=1.
TestCase {
    id: testCase
    name: "PointerMarks"

    function read(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    function test_aClickIsAPlaceAndNothingElse() {
        compare(Reports.click('{"v":"gfc/1","type":"pointer-click","x":-12,"y":340}'), {x: -12, y: 340});
        // Whatever else an event says is not read.
        compare(Reports.click('{"v":"gfc/1","type":"pointer-click","x":1,"y":2,"key":"a","window":"0x1"}'), {x: 1, y: 2});
        for (const text of ["", "not json", "null", "[]", '{"v":"gfc/2","type":"pointer-click","x":1,"y":2}', '{"v":"gfc/1","type":"stages","x":1,"y":2}',
                '{"v":"gfc/1","type":"pointer-click","x":"1","y":2}', '{"v":"gfc/1","type":"pointer-click","x":1}',
                '{"v":"gfc/1","type":"pointer-click","x":1e9,"y":2}', undefined, "x".repeat(2000)])
            compare(Reports.click(text), null, String(text).slice(0, 60));
    }

    function test_whenItIsAsked() {
        //                         always, while recording, recording, locked
        verify(!Logic.clicksWanted(false, false, true, false));
        verify(!Logic.clicksWanted(false, true, false, false), "no recording runs");
        verify(Logic.clicksWanted(false, true, true, false));
        verify(Logic.clicksWanted(true, false, false, false));
        for (const always of [true, false])
            verify(!Logic.clicksWanted(always, true, true, true), "never under the lock");
        verify(!Logic.clicksWanted(true, true, true, undefined), "a lock state not known is locked");
        verify(!Logic.clicksWanted("true", "true", true, false), "only a boolean true");
    }

    function test_aShakeAndThePointersPlace() {
        compare(Reports.shake('{"v":"gfc/1","type":"pointer-shake","x":5,"y":6}'), {x: 5, y: 6});
        compare(Reports.shake('{"v":"gfc/1","type":"pointer-click","x":5,"y":6}'), null);
        compare(Reports.click('{"v":"gfc/1","type":"pointer-shake","x":5,"y":6}'), null);
        compare(Reports.position('{"x": 812, "y": -30}'), {x: 812, y: -30});
        for (const text of ["", "unknown request", "[]", '{"x": "1", "y": 2}', '{"x": 1}', undefined])
            compare(Reports.position(text), null, String(text));
        verify(Logic.shakeWanted(true, false));
        verify(!Logic.shakeWanted(true, true) && !Logic.shakeWanted(true, undefined) && !Logic.shakeWanted(false, false));
        verify(Minimized.configCall("pointerShake", "true") !== "");
    }

    // The ring goes round the pointer, whatever its size (pointer.size 24 to 96).
    function test_aRingRoundThePointer() {
        compare(Logic.around(Tokens.presentationFindSize, 24), Tokens.presentationFindSize);
        compare(Logic.around(Tokens.presentationFindSize, 96), 192);
        compare(Logic.around(Tokens.presentationClickSize, 24), Tokens.presentationClickSize);
        compare(Logic.around(50, undefined), 50);
    }

    // The key is bound once and is one of the shell's known requests.
    function test_theKey() {
        const lua = read("config/hypr/grassfield/bindings.lua");
        compare(lua.split("SUPER + ALT + code:18").length, 2);
        verify(lua.indexOf('bind("SUPER + ALT + code:18", "Find the pointer", shell("pointer", "find"))') > 0);
        compare(Shortcuts.parseKey("gfkey/1 pointer find"), {target: "pointer", fn: "find", args: []});
    }

    function test_theDisplayItIsOn() {
        const left = {x: -1920, y: 0, width: 1920, height: 1080};
        const main = {x: 0, y: 0, width: 2560, height: 1440};
        compare(Logic.placeOn(left, {x: -20, y: 30}), {x: 1900, y: 30});
        compare(Logic.placeOn(main, {x: -20, y: 30}), null);
        compare(Logic.placeOn(main, {x: 0, y: 0}), {x: 0, y: 0});
        compare(Logic.placeOn(left, {x: 0, y: 0}), null, "the edge belongs to one display");
        compare(Logic.placeOn(null, {x: 0, y: 0}), null);
        compare(Logic.placeOn(main, null), null);
    }

    function test_thePluginIsAskedByItsConfig() {
        verify(Minimized.configCall("pointerClicks", "true").indexOf('p.config("pointerClicks", "true")') > 0);
        verify(Minimized.configCall("pointerClicks", "false") !== "");
        compare(Minimized.configCall("pointerClicks", "yes"), "");
    }

    // The accent does not hold 3:1 on every picture; beside the hairlines, the colour of its text, it does (A2, glyphs).
    function test_theRingIsSeenOnAnyGround() {
        function luminance(c) {
            const f = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
            return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
        }
        const ratio = (a, b) => (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
        for (const dark of [false, true]) {
            Appearance.dark = dark;
            const accent = luminance(Qt.color(String(Appearance.colors.accent)));
            const rim = luminance(Qt.color(String(Appearance.colors.accentText)));
            verify(ratio(accent, rim) >= 3, "dark " + dark + ": " + ratio(accent, rim));
        }
        Appearance.dark = false;
    }

    // Input and the keyboard go through; the layer goes away with the last mark; Reduce Motion has its still form.
    function test_theWindow() {
        const w = read("shell/osd/PointerMarksWindow.qml");
        verify(/mask: Region \{\}/.test(w));
        verify(/keyboardFocus: WlrKeyboardFocus\.None/.test(w));
        verify(/visible: clicks\.count > 0 \|\| win\.findPlace !== null/.test(w));
        verify(/width: found\.still \? found\.closed/.test(w));
        verify(/duration: Appearance\.duration\(Tokens\.motionSlow\)/.test(w));
        verify(/ring\.still \? Tokens\.presentationClickHoldMs : 0/.test(w));
        verify(/\(PointerMarks\.clicksOn \|\| PointerMarks\.finding\) && !root\.deferredHeld/.test(read("shell/shell.qml")));
        verify(/namespace = "\^grassfield-pointer-marks\$" \}, no_anim = true/.test(read("config/hypr/grassfield/windows.lua")));
    }
}
