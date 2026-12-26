import QtQuick
import QtTest
import "../../apps/settings/qml/InputOverride.js" as InputOverride
import "../../apps/settings/qml/Keyboard.js" as Keyboard
import "../../apps/settings/qml/MouseTrackpad.js" as MT

// Settings > Keyboard, Mouse, Trackpad: a choice the person's own input.lua overrides is told, and can be taken back (audit of
// 2026-12-25, A11-60).
TestCase {
    name: "InputOverride"

    // As Hyprland 0.57.2 answers `hyprctl -j --batch "getoption …;getoption …"` (captured on the test machine).
    readonly property string answer: '{"option": "input:kb_layout", "str": "fr", "set": true }\n\n\n{"option": "input:kb_variant", "str": "", "set": true }\n\n\n'
        + '{"option": "input:repeat_rate", "int": 40, "set": true }\n\n\n{"option": "input:repeat_delay", "int": 500, "set": true }\n\n\n'
        + '{"option": "input:sensitivity", "float": 0.330000, "set": true }\n\n\n{"option": "input:natural_scroll", "bool": false, "set": true }\n\n\n{"option": "input:left_handed", "bool": false, "set": true }\n\n\n'
        + '{"option": "input:touchpad:natural_scroll", "bool": true, "set": true }\n\n\n{"option": "input:touchpad:tap_to_click", "bool": true, "set": true }\n\n\n'
        + '{"option": "input:touchpad:clickfinger_behavior", "bool": true, "set": true }\n'

    function test_theAnswerIsRead() {
        const live = InputOverride.parse(answer);
        compare(Object.keys(live).length, InputOverride.OPTIONS.length);
        compare(live["input:kb_layout"], "fr");
        compare(live["input:repeat_delay"], 500);
        compare(live["input:touchpad:tap_to_click"], true);
        compare(InputOverride.parse("no such option\n{broken\n{\"option\": \"misc:x\", \"int\": 1}"), {});
    }

    function test_nothingIsSaidWhenBothAgree() {
        const live = InputOverride.parse(answer);
        compare(InputOverride.differing(InputOverride.keyboard(40, 500, [{layout: "fr", variant: ""}]), live), []);
        const s = Object.assign(MT.defaults(), {sensitivity: 0.33});
        compare(InputOverride.differing(InputOverride.mouse(s), live), []);
        compare(InputOverride.differing(InputOverride.trackpad(s), live), []);
        compare(InputOverride.differing(InputOverride.mouse(s), {}), [], "no answer");
    }

    function test_whatThePersonsFileDecidesIsTold() {
        const live = InputOverride.parse(answer);
        compare(InputOverride.differing(InputOverride.keyboard(25, 500, [{layout: "fr", variant: ""}, {layout: "us", variant: ""}]), live), ["input:repeat_rate", "input:kb_layout"]);
        const s = Object.assign(MT.defaults(), {sensitivity: 0.33, natural_scroll: false});
        compare(InputOverride.differing(InputOverride.trackpad(s), live), ["input:touchpad:natural_scroll"]);
    }

    function test_theQuestionIsTheOneTheGuardAllows() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../apps/settings/src/systemguard.cpp"), false);
        xhr.send();
        const words = xhr.responseText.replace(/"\s*(\/\/[^\n]*)?\n\s*"/g, "");
        verify(words.indexOf('QStringLiteral("' + InputOverride.QUERY[3] + '")') > 0);
        compare(InputOverride.QUERY.slice(0, 3), ["hyprctl", "-j", "--batch"]);
    }

    function test_theLastWordIsKeptInBothFiles() {
        const k = Keyboard.parse(Keyboard.serialize({rate: 25, wins: true}));
        compare([k.rate, k.wins], [25, true]);
        verify(Keyboard.serialize({rate: 25}).indexOf("wins =") < 0);
        const on = MT.with_(MT.defaults(), "wins", true);
        compare(MT.parse(MT.serialize(on)).wins, true);
        compare(MT.with_(on, "tap_to_click", false).wins, true, "another choice keeps it");
        verify(MT.serialize(MT.with_(on, "wins", false)).indexOf("wins =") < 0);
    }
}
