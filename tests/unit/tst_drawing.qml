import QtQuick
import QtTest
import "../../shell/services/DrawingLogic.js" as Logic

// A computer that draws without a graphics card (cahier des charges 5.2; audit of 2026-12-25, A11-43): lowered once, told by
// `material.lowered`, the person's own choices kept, and put back when a graphics card draws again.
TestCase {
    name: "DrawingLogic"

    readonly property var fresh: ({lowered: false, level: "mist", reduceMotion: false})

    function test_theFirstLoginOnTheProcessorLowers() {
        compare(Logic.changes(true, fresh), {"material.lowered": true, "material.level": "opaque", "accessibility.reduceMotion": true});
    }

    function test_onlyOnce() {
        compare(Logic.changes(true, {lowered: true, level: "opaque", reduceMotion: true}), {});
        compare(Logic.changes(true, {lowered: true, level: "mist", reduceMotion: false}), {}, "what the person set back stays");
    }

    function test_aChoiceMadeIsKept() {
        compare(Logic.changes(true, {lowered: false, level: "light", reduceMotion: true}), {"material.lowered": true});
    }

    function test_aGraphicsCardPutsTheDefaultsBack() {
        compare(Logic.changes(false, {lowered: true, level: "opaque", reduceMotion: true}), {"material.lowered": false, "material.level": "mist", "accessibility.reduceMotion": false});
        compare(Logic.changes(false, {lowered: true, level: "light", reduceMotion: false}), {"material.lowered": false});
        compare(Logic.changes(false, fresh), {});
        compare(Logic.changes(false, {lowered: false, level: "opaque", reduceMotion: true}), {}, "never lowered by the shell: theirs");
    }

    function test_noAnswerChangesNothing() {
        compare(Logic.answer(0), true);
        compare(Logic.answer(1), false);
        for (const code of [2, 127, undefined])
            compare(Logic.changes(Logic.answer(code), fresh), {});
        compare(Logic.changes(null, {lowered: true, level: "opaque", reduceMotion: true}), {});
    }
}
