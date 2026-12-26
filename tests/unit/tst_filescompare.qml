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

    function open(rows: var): var {
        fakeBrowser.shown = [];
        fakeApp.glanced = null;
        test.comparison = createTemporaryObject(comparisonComponent, test);
        for (const row of rows)
            test.comparison.append(Object.assign({folder: false, state: "other", says: "different", leftText: "1 KB", rightText: "2 KB", leftUrl: "file:///a/" + row.path, rightUrl: "file:///b/" + row.path}, row));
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
        // Tab goes to the buttons and comes back.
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
}
