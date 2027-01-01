import QtQuick
import QtTest

// The steps of the joined windows (shell/platform/StepQueue.qml; docs/specs/tiling.md TL44): in their order, a gap apart; without one
// (Reduce Motion) at once. Made from its source: its module's singletons need Quickshell.
TestCase {
    id: root
    name: "StepQueue"

    property var done: []
    property var queue: null

    function initTestCase() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/platform/StepQueue.qml"), false);
        xhr.send();
        verify(xhr.responseText.length > 0, "StepQueue.qml read");
        queue = Qt.createQmlObject(xhr.responseText, root, Qt.resolvedUrl("stepqueue-standalone/StepQueue.qml"));
    }
    function init() {
        done = [];
    }
    function steps(...names) {
        return names.map(n => () => done.push(n));
    }

    function test_withoutAGapAllAtOnce() {
        queue.gap = 0;
        queue.add(steps("a", "b", "c"));
        compare(done.join(""), "abc");
        compare(queue.waiting.length, 0);
    }

    function test_aGapApart() {
        queue.gap = 40;
        queue.add(steps("a", "b"));
        compare(done.join(""), "", "the first after a gap too");
        tryCompare(root, "done", ["a"]);
        queue.add(steps("c"));
        tryVerify(() => done.length === 3);
        compare(done.join(""), "abc");
        tryVerify(() => !queue.turn.running);
        // Asked again, it goes again.
        queue.add(steps("d"));
        tryVerify(() => done.length === 4);
    }

    function test_finishedAtOnce() {
        queue.gap = 40;
        queue.add(steps("a", "b"));
        queue.finish();
        compare(done.join(""), "ab");
        wait(80);
        compare(done.length, 2, "nothing twice");
        queue.finish();
        compare(done.length, 2);
    }

    // A step that asks for more, and the motion turned down while some wait: nothing is lost, nothing is done twice.
    function test_aStepThatAsksForMore() {
        queue.gap = 0;
        queue.add([() => {
                done.push("a");
                queue.add(steps("c"));
            }, () => done.push("b")]);
        compare(done.join(""), "abc");
        queue.gap = 40;
        queue.add(steps("d", "e"));
        queue.gap = 0;
        queue.add(steps("f"));
        compare(done.join(""), "abcdef");
        wait(80);
        compare(done.length, 6);
    }
}
