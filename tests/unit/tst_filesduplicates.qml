pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// The window of the files that hold the same (apps/files/qml/DuplicatesWindow.qml, docs/specs/files.md "Finding duplicates"): what it says, its
// boxes, its keys. What is found is a stand-in; tst_folderduplicates.cpp has the real one.
TestCase {
    id: test
    name: "FilesDuplicates"
    when: windowShown
    width: 200
    height: 200
    visible: true

    Component {
        id: duplicatesComponent
        ListModel {
            property string name: "Images"
            property string phase: "done"
            property string error: ""
            property int found: 0
            property int percent: -1
            property string keep: "every"
            property int copies: 3
            property string copiesSize: "4.8 MB"
            property int marked: 0
            property string markedSize: ""
            property int leftOut: 0
            property bool busy: false
            property int spared: 0
            property var asked: []
            property int started: 0
            property bool stopped: false
            function mark(row: int): bool {
                asked = [...asked, row];
                if (get(row).last)
                    return false;
                setProperty(row, "marked", !get(row).marked);
                return true;
            }
            function groupText(group: string): string {
                return ["3 files of 2.4 MB", "2 files of 12 KB"][parseInt(group)];
            }
            function glanceList(row: int): var {
                return {row: row};
            }
            function again(): void {
                started++;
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
        property int trashed: 0
        function glance(list: var, owner: var): void {
            fakeApp.glanced = {list: list, owner: owner};
        }
        function trashDuplicates(duplicates: var): void {
            if (duplicates === test.duplicates)
                fakeApp.trashed++;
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
        DuplicatesWindow {
            app: fakeApp
            browser: fakeBrowser
        }
    }

    property var duplicates: null

    readonly property var five: [["0", "Kribi.jpg"], ["0", "2024/Kribi (1).jpg"], ["0", "2024/Kribi (2).jpg"], ["1", "Notes.txt"], ["1", "old/Notes.txt"]]

    function open(rows: var): var {
        fakeBrowser.shown = [];
        fakeApp.glanced = null;
        fakeApp.trashed = 0;
        test.duplicates = createTemporaryObject(duplicatesComponent, test);
        for (const [group, path] of rows)
            test.duplicates.append({group: group, path: path, url: "file:///i/" + path, date: "11/4/25 at 10:12 AM", marked: false, last: false});
        const w = windowComponent.createObject(null, {duplicates: test.duplicates});
        fakeApp.focusWindow = w;
        w.requestActivate();
        tryVerify(() => w.active);
        verify(waitForRendering(w.contentItem));
        return w;
    }

    function said(w: var): string {
        return findChild(w.contentItem, "duplicatesSaid").text;
    }

    function test_whatItSays() {
        const w = test.open(test.five);
        const rows = findChild(w.contentItem, "duplicatesRows");
        compare(w.title, "Duplicates in “Images”");
        compare(test.said(w), "3 files too many, 4.8 MB");
        verify(!findChild(w.contentItem, "duplicatesState").visible);
        const spoken = rows.itemAtIndex(1).Accessible;
        compare(spoken.name, "Kribi (1).jpg, in 2024, 11/4/25 at 10:12 AM");
        verify(spoken.checkable && !spoken.checked);
        test.duplicates.setProperty(1, "last", true);
        compare(spoken.name, "Kribi (1).jpg, in 2024, 11/4/25 at 10:12 AM, always stays");
        verify(!findChild(rows.itemAtIndex(1), "duplicatesBox").enabled && findChild(rows.itemAtIndex(0), "duplicatesBox").enabled);

        test.duplicates.leftOut = 1;
        const leftOut = findChild(w.contentItem, "duplicatesLeftOut");
        verify(leftOut.visible);
        compare(leftOut.text, "1 item couldn’t be read");
        test.duplicates.spared = 2;
        compare(test.said(w), "2 files have changed, and stay");
        test.duplicates.marked = 2;
        test.duplicates.markedSize = "2.4 MB";
        compare(test.said(w), "2 files to the Trash, 2.4 MB");
        test.duplicates.name = "";
        compare(w.title, "Duplicates");
        w.close();
        verify(test.duplicates.stopped, "closing it stops the reading");
    }

    // The keys, the boxes; the last of a group says why it stays.
    function test_ticking() {
        const w = test.open(test.five);
        const rows = findChild(w.contentItem, "duplicatesRows");
        const box = row => findChild(rows.itemAtIndex(row), "duplicatesBox");
        tryCompare(rows, "currentIndex", 0);
        keyClick(Qt.Key_Delete);
        verify(box(0).checked);
        keyClick(Qt.Key_Backspace, Qt.ControlModifier);
        verify(!box(0).checked);
        mouseClick(box(2), 8, box(2).height / 2);
        verify(box(2).checked);
        compare(test.duplicates.asked, [0, 0, 2]);
        compare(rows.currentIndex, 0);
        keyClick(Qt.Key_Down);
        test.duplicates.setProperty(1, "last", true);
        keyClick(Qt.Key_Delete);
        compare(test.said(w), "One of them always stays.");
        verify(!box(1).checked);
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Delete);
        verify(test.said(w) !== "One of them always stays.");

        keyClick(Qt.Key_Space);
        compare(fakeApp.glanced, {list: {row: 0}, owner: null});
        keyClick(Qt.Key_End);
        compare(rows.currentIndex, 4);
        keyClick(Qt.Key_Return);
        compare(fakeBrowser.shown, ["file:///i/old/Notes.txt", ""]);
        mouseDoubleClickSequence(rows.itemAtIndex(3), 300, rows.itemAtIndex(3).height / 2);
        compare(fakeBrowser.shown, ["file:///i/Notes.txt", ""]);
        keyClick(Qt.Key_Escape);
        verify(!w || !w.visible);
    }

    function test_toTheTrash() {
        const w = test.open(test.five);
        const go = findChild(w.contentItem, "duplicatesGo");
        const keep = findChild(w.contentItem, "duplicatesKeep");
        verify(!go.enabled && keep.enabled);
        keep.picked("oldest");
        compare(test.duplicates.keep, "oldest");
        test.duplicates.marked = 1;
        test.duplicates.markedSize = "12 KB";
        compare(test.said(w), "1 file to the Trash, 12 KB");
        mouseClick(go);
        compare(fakeApp.trashed, 1);
        test.duplicates.busy = true;
        compare(test.said(w), "Moving to the Trash…");
        verify(!go.enabled && !keep.enabled && !findChild(w.contentItem, "duplicatesAgain").enabled);
        findChild(w.contentItem, "duplicatesRows").forceActiveFocus();
        keyClick(Qt.Key_Delete);
        compare(test.duplicates.asked.length, 0, "nothing changes meanwhile");
        w.close();
    }

    function test_howFarItIs() {
        const w = test.open([]);
        const state = findChild(w.contentItem, "duplicatesState");
        test.duplicates.copies = 0;
        verify(state.visible);
        compare(state.text, "No two files here hold the same.");
        verify(!findChild(w.contentItem, "duplicatesKeep").enabled);
        test.duplicates.phase = "looking";
        test.duplicates.found = 340;
        compare(test.said(w), "Looking for the files… 340");
        verify(!state.visible);
        test.duplicates.phase = "reading";
        compare(test.said(w), "Reading the files of the same size…");
        test.duplicates.percent = 42;
        compare(test.said(w), "Reading the files… 42%");
        test.duplicates.phase = "failed";
        test.duplicates.error = "There are too many.";
        verify(state.visible && state.alert);
        compare(state.text, "There are too many.");
        mouseClick(findChild(w.contentItem, "duplicatesAgain"));
        compare(test.duplicates.started, 1);
        w.close();
    }
}
