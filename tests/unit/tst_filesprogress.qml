pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// The window of the copies and moves (apps/files/qml/ProgressWindow.qml, docs/specs/files.md "Transfers"): the buttons of each state, the
// order, and One at a time. FilesApp is a stand-in; transferqueue.cpp and the pause of a real copy have their own tests.
TestCase {
    id: test
    name: "FilesProgress"
    when: windowShown

    QtObject {
        id: fakeApp
        property string titlebarDoubleClick: "fill"
        property bool canMinimize: true
        property bool oneTransferAtATime: false
        property var jobs: []
        property var asked: []
        function cancelJob(id: int): void {
            fakeApp.asked = fakeApp.asked.concat(["stop " + id]);
        }
        function pauseJob(id: int): void {
            fakeApp.asked = fakeApp.asked.concat(["pause " + id]);
        }
        function resumeJob(id: int): void {
            fakeApp.asked = fakeApp.asked.concat(["resume " + id]);
        }
        function moveJobUp(id: int): void {
            fakeApp.asked = fakeApp.asked.concat(["up " + id]);
        }
    }

    Component {
        id: windowComponent
        ProgressWindow {
            app: fakeApp
        }
    }

    function job(id: int, state: string): var {
        return {id: id, title: "Copying “" + id + "” to “Docs”", detail: "1 MB of 2 MB", percent: 50, transfer: true, state: state};
    }

    function buttons(win: var, name: string): var {
        const found = [];
        const look = item => {
            if (item.objectName === name && item.visible)
                found.push(item);
            for (const child of item.children)
                look(child);
        };
        look(win.contentItem);
        return found;
    }

    function open(jobs: var): var {
        fakeApp.asked = [];
        fakeApp.jobs = jobs;
        const win = createTemporaryObject(windowComponent, test);
        win.show();
        verify(waitForRendering(win.contentItem));
        return win;
    }

    function test_whatIsNoTransferOnlyStops() {
        fakeApp.oneTransferAtATime = false;
        const win = test.open([{id: 3, title: "Emptying the Trash…", detail: "", percent: -1, transfer: false, state: "running"}]);
        compare(test.buttons(win, "pause").length, 0);
        compare(test.buttons(win, "up").length, 0);
        compare(test.buttons(win, "oneAtATime").length, 0);
        mouseClick(test.buttons(win, "stop")[0]);
        compare(fakeApp.asked, ["stop 3"]);
    }

    function test_pauseAndResume() {
        fakeApp.oneTransferAtATime = false;
        const win = test.open([test.job(1, "running")]);
        const height = win.height;
        const button = test.buttons(win, "pause")[0];
        compare(button.accessibleName, "Pause");
        compare(button.iconName, "media-pause");
        mouseClick(button);
        fakeApp.jobs = [test.job(1, "paused")];
        const again = test.buttons(win, "pause")[0];
        compare(again.accessibleName, "Resume");
        compare(again.iconName, "media-play", "the sign says it, not a colour");
        mouseClick(again);
        compare(fakeApp.asked, ["pause 1", "resume 1"]);
        compare(test.buttons(win, "oneAtATime").length, 0, "one transfer has no order");
        compare(win.height, height);
    }

    function test_oneAtATime() {
        fakeApp.oneTransferAtATime = false;
        const win = test.open([test.job(1, "running"), test.job(2, "running"), test.job(3, "running")]);
        const box = test.buttons(win, "oneAtATime")[0];
        verify(!box.checked);
        compare(test.buttons(win, "up").length, 0, "together: no order");
        mouseClick(box, 8, box.height / 2);
        compare(fakeApp.oneTransferAtATime, true);
        fakeApp.jobs = [test.job(1, "running"), test.job(2, "waiting"), test.job(3, "waiting")];
        compare(test.buttons(win, "up").length, 2, "those that wait");
        compare(test.buttons(win, "pause").map(b => b.accessibleName), ["Pause", "Start Now", "Start Now"]);
        mouseClick(test.buttons(win, "up")[1]);
        mouseClick(test.buttons(win, "pause")[2]);
        compare(fakeApp.asked, ["up 3", "resume 3"]);
        // One left: the box stays, to turn it off.
        fakeApp.jobs = [test.job(3, "running")];
        compare(test.buttons(win, "oneAtATime").length, 1);
        verify(win.height >= test.buttons(win, "oneAtATime")[0].height + Tokens.filesProgressRowHeight);
        fakeApp.oneTransferAtATime = false;
        compare(test.buttons(win, "oneAtATime").length, 0);
    }

    // The keyboard reaches each button, and the texts end before them.
    function test_theKeyboardAndTheRoom() {
        fakeApp.oneTransferAtATime = true;
        const win = test.open([test.job(1, "running"), test.job(2, "waiting")]);
        win.requestActivate();
        tryVerify(() => win.active);
        const up = test.buttons(win, "up")[0];
        up.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_Space);
        compare(fakeApp.asked, ["up 2", "resume 2", "stop 2"]);
        const bar = up.parent.parent.children.find(c => c.indeterminate !== undefined);
        verify(bar.x + bar.width <= up.parent.x + (up.width - up.glyphSize), "the bar ends before the sign of the first button");
        fakeApp.oneTransferAtATime = false;
    }
}
