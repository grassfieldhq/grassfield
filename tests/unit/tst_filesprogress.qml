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
        property var reports: []
        function dismissReport(id: int): void {
            fakeApp.reports = fakeApp.reports.filter(report => report.id !== id);
        }
        function dismissReports(): void {
            fakeApp.reports = [];
        }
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
            const at = fakeApp.jobs.findIndex(job => job.id === id);
            if (at > 1)
                fakeApp.jobs = [...fakeApp.jobs.slice(0, at - 1), fakeApp.jobs[at], fakeApp.jobs[at - 1], ...fakeApp.jobs.slice(at + 1)];
        }
    }

    Component {
        id: spyComponent
        SignalSpy {}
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
        verify(waitForRendering(win.contentItem));
        mouseClick(test.buttons(win, "up")[1]);
        compare(fakeApp.jobs.map(job => job.id), [1, 3, 2]);
        mouseClick(test.buttons(win, "pause")[2]);
        compare(fakeApp.asked, ["up 3", "resume 2"]);
        // One left: the box stays, to turn it off.
        fakeApp.jobs = [test.job(3, "running")];
        compare(test.buttons(win, "oneAtATime").length, 1);
        verify(win.height >= test.buttons(win, "oneAtATime")[0].height + Tokens.filesProgressRowHeight);
        fakeApp.oneTransferAtATime = false;
        compare(test.buttons(win, "oneAtATime").length, 0);
    }

    // The amounts change several times a second: a button that is pressed, or has the keyboard, stays.
    function test_theAmountsMoveUnderThePress() {
        fakeApp.oneTransferAtATime = false;
        const win = test.open([test.job(1, "running")]);
        const button = test.buttons(win, "pause")[0];
        mousePress(button);
        fakeApp.jobs = [Object.assign(test.job(1, "running"), {detail: "1.5 MB of 2 MB", percent: 75})];
        mouseRelease(button);
        compare(fakeApp.asked, ["pause 1"]);
        // A new row: the window has its room, with no old bound.
        const height = win.height;
        fakeApp.jobs = [test.job(1, "running"), test.job(2, "running")];
        compare(win.height, height + Tokens.filesProgressRowHeight + Tokens.filesProgressFooterHeight);
        compare(win.minimumHeight, win.height);
        compare(win.maximumHeight, win.height);
    }

    // The keyboard follows the transfer that moves up.
    function test_theKeyboardFollowsMoveUp() {
        fakeApp.oneTransferAtATime = true;
        const win = test.open([test.job(1, "running"), test.job(2, "waiting"), test.job(3, "waiting")]);
        win.requestActivate();
        tryVerify(() => win.active);
        test.buttons(win, "up")[1].forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        compare(fakeApp.jobs.map(job => job.id), [1, 3, 2]);
        verify(test.buttons(win, "up")[0].activeFocus);
        fakeApp.oneTransferAtATime = false;
    }

    // The report of a copy that left items where they were: its list opens and closes, and Return shows an item in its folder.
    function test_theReport() {
        fakeApp.oneTransferAtATime = false;
        const item = n => ({name: n + ".txt", url: Qt.url("file:///from/" + n + ".txt"), reason: "The name was taken"});
        fakeApp.reports = [{id: 9, title: "9 items weren’t copied", detail: "“from” to “to” – 3 items copied", left: 9, items: [1, 2, 3, 4, 5, 6, 7, 8, 9].map(item)},
                           {id: 10, title: "1 items weren’t copied", detail: "", left: 1, items: [{name: "Could not read x.txt.", url: "", reason: ""}]}];
        const win = test.open([test.job(1, "running")]);
        const shown = createTemporaryObject(spyComponent, test, {target: win, signalName: "showRequested"});
        win.requestActivate();
        tryVerify(() => win.active);
        compare(win.height, win.fitHeight);
        const closed = win.height;
        const toggle = test.buttons(win, "items")[0];
        mouseClick(toggle);
        compare(win.height, closed + Tokens.filesProgressReportRows * Tokens.filesListRowHeight + Tokens.spacingSm);
        const list = test.buttons(win, "left")[0];
        compare(list.count, 9);
        toggle.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab); // Close the Report
        keyClick(Qt.Key_Tab);
        verify(list.activeFocus);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        compare(shown.count, 1);
        compare(String(shown.signalArguments[0][0]), "file:///from/2.txt");
        // Another one opens: one list at a time.
        verify(waitForRendering(win.contentItem));
        mouseClick(test.buttons(win, "items")[1]);
        compare(win.height, closed + Tokens.filesListRowHeight + Tokens.spacingSm);
        mouseClick(test.buttons(win, "dismiss")[1]);
        compare(fakeApp.reports.length, 1);
        compare(win.openReport, -1);
        compare(win.height, closed - Tokens.filesProgressRowHeight);
        win.close();
        compare(fakeApp.reports.length, 0, "closed: seen");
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
