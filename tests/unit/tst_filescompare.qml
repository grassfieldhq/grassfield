pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// The window that compares two folders (apps/files/qml/CompareWindow.qml, docs/specs/files.md "Comparing two folders"): what it says, its keys,
// what it asks. The comparison is a stand-in; tst_foldercompare.cpp has the real one.
TestCase {
    id: test
    name: "FilesCompare"
    when: windowShown
    width: 200
    height: 200
    visible: true

    Component {
        id: comparisonComponent
        ListModel {
            property string leftName: "Images/Voyages"
            property string rightName: "Sauvegarde/Voyages"
            property string phase: "done"
            property string error: ""
            property int found: 0
            property int percent: -1
            property bool contents: false
            property bool canReadContents: true
            property string shown: "differences"
            property var counts: ({onlyLeft: 1, onlyRight: 0, newerLeft: 1, newerRight: 0, other: 1, same: 12, all: 15, differences: 3})
            property int started: 0
            property bool stopped: false
            property string aim: "compare"
            property bool removes: false
            property bool busy: false
            property var plan: test.planOf({}, {}, 0)
            property var turned: []
            function turn(row: int, step: int): void {
                turned = [...turned, row + ":" + step];
            }
            function again(): void {
                started++;
            }
            function glanceList(row: int): var {
                return {row: row};
            }
            function stop(): void {
                stopped = true;
            }
        }
    }

    QtObject {
        id: fakeApp
        property var focusWindow: null
        property string titlebarDoubleClick: "zoom"
        property bool canMinimize: true
        property var glanced: null
        property int begun: 0
        function synchronize(comparison: var): void {
            if (comparison === test.comparison)
                fakeApp.begun++;
        }
        function glance(list: var, owner: var): void {
            fakeApp.glanced = {list: list, owner: owner};
        }
    }

    QtObject {
        id: fakeBrowser
        property var shown: []
        function showCompared(left: string, right: string): void {
            fakeBrowser.shown = [left, right];
        }
    }

    Component {
        id: windowComponent
        CompareWindow {
            app: fakeApp
            browser: fakeBrowser
        }
    }

    property var comparison: null

    function planOf(left: var, right: var, items: int): var {
        const side = {added: 0, replaced: 0, removed: 0, newer: 0, server: false};
        return {left: Object.assign({}, side, left), right: Object.assign({}, side, right), bytes: 2400000, size: "2.4 MB", items: items};
    }

    function open(rows: var): var {
        fakeBrowser.shown = [];
        fakeApp.glanced = null;
        fakeApp.begun = 0;
        test.comparison = createTemporaryObject(comparisonComponent, test);
        for (const row of rows)
            test.comparison.append(Object.assign({folder: false, state: "other", says: "different", leftText: "1 KB", rightText: "2 KB", leftUrl: "file:///a/" + row.path, rightUrl: "file:///b/" + row.path, take: "", takeText: ""}, row));
        const w = windowComponent.createObject(null, {comparison: test.comparison});
        fakeApp.focusWindow = w;
        w.requestActivate();
        tryVerify(() => w.active);
        verify(waitForRendering(w.contentItem));
        return w;
    }

    readonly property var three: [{path: "2025", folder: true, state: "onlyLeft", says: "only in “Images/Voyages”", rightUrl: "", rightText: "Not there", leftText: "3 items, 23 KB"}, {path: "2024/Kribi/Plage 3.jpg", state: "newerLeft", says: "newer in “Images/Voyages”"}, {path: "Privé", folder: true, state: "unread", says: "can’t be read"}]

    function test_whatItSays() {
        const w = test.open(test.three);
        const rows = findChild(w.contentItem, "compareRows");
        compare(findChild(w.contentItem, "leftCaption").text, "Images/Voyages");
        compare(findChild(w.contentItem, "rightCaption").text, "Sauvegarde/Voyages");
        compare(findChild(w.contentItem, "compareSaid").text, "12 items are the same in both.");
        verify(!findChild(w.contentItem, "compareState").visible);
        const spoken = rows.itemAtIndex(1).Accessible;
        compare(spoken.name, "2024/Kribi/Plage 3.jpg, newer in “Images/Voyages”");
        // The kinds there are, each with its number; those with none are left out.
        const kind = findChild(w.contentItem, "compareKind");
        compare(kind.displayText, "3 differences");
        compare(kind.model.map(k => k.id), ["differences", "onlyLeft", "newerLeft", "other", "all"]);
        kind.picked("newerLeft");
        compare(test.comparison.shown, "newerLeft");
        test.comparison.counts = {onlyLeft: 0, onlyRight: 0, newerLeft: 0, newerRight: 0, other: 0, same: 1, all: 1, differences: 0};
        compare(kind.model.map(k => k.id), ["differences", "newerLeft", "all"], "the one shown stays");
        test.comparison.clear();
        const state = findChild(w.contentItem, "compareState");
        tryVerify(() => state.visible);
        compare(state.text, "No item is like this.");
        test.comparison.shown = "differences";
        compare(state.text, "These folders hold the same.");
        compare(findChild(w.contentItem, "compareSaid").text, "1 item is the same in both.");
        w.close();
    }

    function test_keys() {
        const w = test.open(test.three);
        const rows = findChild(w.contentItem, "compareRows");
        tryCompare(rows, "currentIndex", 0);
        keyClick(Qt.Key_Down);
        compare(rows.currentIndex, 1);
        keyClick(Qt.Key_Return);
        compare(fakeBrowser.shown, ["file:///a/2024/Kribi/Plage 3.jpg", "file:///b/2024/Kribi/Plage 3.jpg"].map(u => String(Qt.url(u))));
        keyClick(Qt.Key_Space);
        compare(fakeApp.glanced, {list: {row: 1}, owner: null});
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_Space);
        compare(fakeApp.glanced.list.row, 0);
        keyClick(Qt.Key_End);
        compare(rows.currentIndex, 2);
        // A double-click too.
        const row = rows.itemAtIndex(0);
        mouseDoubleClickSequence(row, 40, row.height / 2);
        compare(fakeBrowser.shown, ["file:///a/2025", ""]);
        // Tab goes to what the folders should become, then to the buttons.
        keyClick(Qt.Key_Tab);
        verify(findChild(w.contentItem, "compareAim").activeFocus);
        keyClick(Qt.Key_Tab);
        verify(findChild(w.contentItem, "compareAgain").activeFocus);
        keyClick(Qt.Key_Space);
        compare(test.comparison.started, 1);
        const c = test.comparison;
        keyPress(Qt.Key_Escape);
        keyRelease(Qt.Key_Escape);
        verify(!w || !w.visible);
        verify(c.stopped, "closing stops it");
    }

    function test_howFarItIs() {
        const w = test.open([]);
        const said = findChild(w.contentItem, "compareSaid");
        const state = findChild(w.contentItem, "compareState");
        test.comparison.phase = "listing";
        test.comparison.found = 340;
        compare(said.text, "Looking through the folders… 340 items");
        verify(!state.visible && !findChild(w.contentItem, "compareAgain").enabled && !findChild(w.contentItem, "compareKind").enabled);
        test.comparison.phase = "comparing";
        compare(said.text, "Comparing…");
        test.comparison.percent = 42;
        compare(said.text, "Reading the files… 42%");
        test.comparison.phase = "failed";
        test.comparison.error = "The folder is gone.";
        verify(state.visible && state.alert);
        compare(state.text, "The folder is gone.");
        verify(findChild(w.contentItem, "compareAgain").enabled);
        w.close();
    }

    function test_whatFilesHold() {
        const w = test.open(test.three);
        const box = findChild(w.contentItem, "compareContents");
        verify(box.enabled && !box.checked);
        mouseClick(box);
        verify(test.comparison.contents && box.checked);
        test.comparison.canReadContents = false;
        verify(!box.enabled);
        w.close();
    }

    // docs/specs/files.md, "Synchronising two folders": nothing about it until a choice is made; then a sign on each row, its words, its keys.
    function test_whatHappensToEach() {
        const w = test.open(test.three);
        const rows = findChild(w.contentItem, "compareRows");
        const go = findChild(w.contentItem, "compareGo");
        const aim = findChild(w.contentItem, "compareAim");
        const removes = findChild(w.contentItem, "compareRemoves");
        const sign = row => findChild(rows.itemAtIndex(row), "takeSign");
        verify(!go.visible && !removes.visible && !sign(0).visible);
        rows.forceActiveFocus();
        rows.currentIndex = 1;
        keyClick(Qt.Key_Right);
        compare(test.comparison.turned.length, 0, "only compared: the arrows decide nothing");
        aim.picked("likeRight");
        compare(test.comparison.aim, "likeRight");
        for (const [row, take, words] of [[0, "remove", "Removed from “Images/Voyages”"], [1, "left", "Replaced in “Images/Voyages”"]]) {
            test.comparison.setProperty(row, "take", take);
            test.comparison.setProperty(row, "takeText", words);
        }
        compare([sign(0).name, sign(1).name], ["trash", "arrow-left"]);
        verify(sign(0).visible && !sign(2).visible, "what can't be read has no sign");
        const spoken = rows.itemAtIndex(0).Accessible;
        compare(spoken.name, "2025, only in “Images/Voyages”, Removed from “Images/Voyages”");
        test.comparison.setProperty(1, "take", "right");
        compare(sign(1).name, "arrow-right");
        test.comparison.setProperty(1, "take", "nothing");
        compare(sign(1).name, "minus");
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Left);
        mouseClick(sign(0));
        compare(test.comparison.turned, ["1:1", "1:-1", "0:0"]);
        compare(rows.currentIndex, 0);
        // Its words under it, over the rows that follow.
        tryVerify(() => findChild(w.contentItem, "signTip") !== null);
        const tip = findChild(w.contentItem, "signTip");
        tryVerify(() => tip.opacity === 1);
        compare(tip.text, "Removed from “Images/Voyages”");
        compare(tip.parent.parent, w.contentItem);
        // What only one has goes only when asked.
        verify(removes.visible && !removes.checked);
        compare(removes.text, "Also remove what only “Images/Voyages” has");
        mouseClick(removes);
        verify(test.comparison.removes && removes.checked);
        aim.picked("both");
        verify(!removes.visible && go.visible && !go.enabled);
        compare(findChild(w.contentItem, "compareSaid").text, "Nothing to synchronize.");
        w.close();
    }

    // Copies only: done at once. Something replaced or removed: said first, with where it goes.
    function test_saidBeforeItIsDone() {
        const w = test.open(test.three);
        const go = findChild(w.contentItem, "compareGo");
        const said = findChild(w.contentItem, "compareSaid");
        const sheet = findChild(w.contentItem, "compareSheet");
        test.comparison.aim = "both";
        test.comparison.plan = test.planOf({}, {added: 3}, 3);
        compare(said.text, "3 items to copy: 2.4 MB");
        compare(go.text, "Synchronize");
        mouseClick(go);
        compare(fakeApp.begun, 1);
        verify(!sheet.shown);

        test.comparison.plan = test.planOf({replaced: 1}, {added: 1, replaced: 2, removed: 1, newer: 1}, 5);
        compare(said.text, "1 item to copy, 3 to replace, 1 to remove: 2.4 MB");
        compare(go.text, "Synchronize…");
        mouseClick(go);
        tryVerify(() => sheet.shown);
        compare(sheet.message, "In “Images/Voyages”, 1 item is replaced. It goes to the Trash. In “Sauvegarde/Voyages”, 2 items are replaced. 1 of them is newer than what replaces it. In “Sauvegarde/Voyages”, 1 item is removed. They go to the Trash.");
        verify(!sheet.destructive);
        keyClick(Qt.Key_Escape);
        tryVerify(() => !sheet.shown);
        verify(w.visible, "Esc closes the sheet, not the window");
        compare(fakeApp.begun, 1);

        test.comparison.plan = test.planOf({}, {removed: 2, server: true}, 2);
        mouseClick(go);
        tryVerify(() => sheet.shown);
        compare(sheet.message, "In “Sauvegarde/Voyages”, 2 items are removed. There is no Trash there: this can’t be undone.");
        verify(sheet.destructive);
        sheet.confirm();
        tryVerify(() => !sheet.shown);
        compare(fakeApp.begun, 2);
        w.close();
    }

    function test_whileItIsDone() {
        const w = test.open(test.three);
        test.comparison.aim = "both";
        test.comparison.plan = test.planOf({}, {added: 3}, 3);
        test.comparison.busy = true;
        compare(findChild(w.contentItem, "compareSaid").text, "Synchronizing…");
        for (const name of ["compareGo", "compareAim", "compareKind", "compareContents", "compareAgain"])
            verify(!findChild(w.contentItem, name).enabled, name);
        w.synchronize();
        compare(fakeApp.begun, 0);
        test.comparison.busy = false;
        verify(findChild(w.contentItem, "compareGo").enabled);
        w.close();
    }
}
