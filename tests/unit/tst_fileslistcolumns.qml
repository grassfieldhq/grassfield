pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"
import "../../apps/files/qml/Nav.js" as Nav

// The list view's columns (R-6.13.10, docs/specs/files.md F4) on a stand-in listing and tab: the folder's own columns in their
// order and widths, the edge between two headers, a header dragged to another place, a double-click that fits a column, the keyboard's
// way to all of them, and a column added out of sight brought into view.
TestCase {
    id: test
    name: "FilesListColumns"
    when: windowShown
    visible: true
    width: 900
    height: 400

    // The columns of a folder without its own, with a width of 90 for Size.
    readonly property var three: [{id: "modified"}, {id: "size", width: 90}, {id: "kind"}]

    ListModel {
        id: listing

        property int groupBy: 0
        property var groups: []
        property int currentRow: -1
        property int selectedCount: 0
        property bool loading: false
        property bool isApplications: false
        property bool isFileSearch: false
        property string error: ""
        property url url: "file:///sandbox"

        signal revealRequested(int row, bool rename)

        function selectedUrls(): var {
            return [];
        }
        function clearSelection(): void {
        }
        function urlAt(row: int): url {
            return listing.get(row).url;
        }
        function requestPreview(row: int, large: bool): void {
        }
        function cancelPreview(url: url, large: bool): void {
        }
    }

    QtObject {
        id: fakeTab

        property string searchText: ""
        property int sortKey: 0
        property bool sortDescending: false
        property var listColumns: Nav.defaultListColumns(false)
        property var sorted: []
        property var menus: []
        property var app: QtObject {
            function isRecents(url: url): bool {
                return false;
            }
        }
        function setListColumns(columns: var): void {
            fakeTab.listColumns = columns;
        }
        function listColumnMenu(x: real, y: real, from: Item, keyboard: bool): void {
            fakeTab.menus.push(keyboard);
        }
        function isRenaming(model: var, url: url): bool {
            return false;
        }
        function handleViewKey(event: var, model: var, mover: var): void {
        }
        function sortBy(key: int, toggle: bool): void {
            fakeTab.sorted.push(key);
        }
        function contextMenu(model: var, row: int, x: real, y: real, keyboard: bool): void {
        }
    }

    FileList {
        id: view
        anchors.fill: parent
        tab: fakeTab
        model: listing
    }

    function initTestCase() {
        for (let i = 0; i < 4; i++)
            listing.append({name: "File " + i, url: "file:///sandbox/f" + i, iconName: "", emblem: "", thumbnail: "", canPreview: false, isPicture: false, selected: false, isDir: false, folderColor: "",
                            folderGlyph: "", hidden: false, cut: false, dimmed: false, tagColors: [], modifiedText: "Today", sizeText: "12 KB",
                            kind: "A kind with a name much longer than its column", createdText: "Yesterday", openedText: "Monday", tagsText: "Red, Work",
                            application: "Notes"});
    }

    function init() {
        test.width = 900;
        fakeTab.listColumns = test.three;
        fakeTab.sorted = [];
        fakeTab.menus = [];
        view.focusView();
        verify(waitForRendering(view));
    }

    function header(): var {
        return findChild(view, "listHeader");
    }

    // Every text of a row, from left to right.
    function cells(row: int): var {
        const item = view.children.find(c => c.itemAtIndex !== undefined).itemAtIndex(row);
        return item.children.filter(c => c.objectName.startsWith("cell-")).sort((a, b) => a.x - b.x).map(c => c.text);
    }

    function widths(): var {
        return [view.nameWidth].concat(view.columnWidths);
    }

    function test_theFoldersOwnColumns() {
        compare(test.cells(0), ["Today", "12 KB", "A kind with a name much longer than its column"]);
        compare(test.widths(), [900 - 420, 180, 90, 150]);
        fakeTab.listColumns = [{id: "tags"}, {id: "created", width: 120}, {id: "application"}, {id: "opened"}];
        compare(test.cells(1), ["Red, Work", "Yesterday", "Notes", "Monday"]);
        compare(view.columnWidths, [150, 120, 150, 180]);
        compare(view.nameWidth, 300, "Name takes what is left");
        fakeTab.listColumns = [];
        compare(test.cells(0), []);
        compare(view.nameWidth, 900, "Name alone");
    }

    // The table keeps its width: what one column gains, its neighbour gives, then the next one.
    function test_theEdgeBetweenTwoHeaders() {
        const edge = findChild(view, "columnEdge1");
        mousePress(edge, 4, 5);
        mouseMove(edge, 24, 5);
        compare(test.widths(), [480, 200, 70, 150], "while it is dragged");
        compare(fakeTab.listColumns, test.three, "kept when it is let go only");
        mouseRelease(edge, 4, 5);
        compare(fakeTab.listColumns, [{id: "modified", width: 200}, {id: "size", width: 70}, {id: "kind"}]);
        compare(test.widths(), [480, 200, 70, 150]);
        verify(fakeTab.sorted.length === 0, "an edge is no header");
    }

    function test_aDraggedHeaderMovesItsColumn() {
        const head = test.header();
        // Kind (its middle at 825) to the gap after Name.
        mousePress(head, 825, 10);
        mouseMove(head, 700, 10);
        const mark = findChild(view, "columnGap");
        verify(mark.visible, "where it will go is shown");
        mouseMove(head, 500, 10);
        compare(Math.round(mark.x + mark.width / 2), 480);
        mouseRelease(head, 500, 10);
        verify(!mark.visible);
        compare(fakeTab.listColumns.map(c => c.id), ["kind", "modified", "size"]);
        compare(fakeTab.sorted, [], "a drag is no click");
        // Name stays the first one.
        mousePress(head, 100, 10);
        mouseMove(head, 700, 10);
        mouseRelease(head, 700, 10);
        compare(fakeTab.listColumns.map(c => c.id), ["kind", "modified", "size"]);
        mouseClick(head, 500, 10);
        compare(fakeTab.sorted, [1], "a click sorts");
        mouseClick(head, 500, 10, Qt.RightButton);
        compare(fakeTab.menus, [false]);
        compare(fakeTab.sorted, [1]);
    }

    function test_aDoubleClickFitsAColumn() {
        fakeTab.listColumns = [{id: "kind"}, {id: "size", width: 90}];
        const edge = findChild(view, "columnEdge1");
        mouseDoubleClickSequence(edge, 4, 5);
        const width = fakeTab.listColumns[0].width;
        verify(width > 150, "wide enough for the longest kind: " + width);
        const cell = view.children.find(c => c.itemAtIndex !== undefined).itemAtIndex(0).children.find(c => c.objectName === "cell-kind");
        verify(!cell.truncated);
        compare(fakeTab.listColumns[1], {id: "size", width: 90}, "the others keep theirs, Name gives");
    }

    // R-6.13.9: all of it without the pointer.
    function test_theKeyboard() {
        const head = test.header();
        head.forceActiveFocus(Qt.BacktabFocusReason);
        head.current = 0;
        keyClick(Qt.Key_Right);
        compare(head.current, 1);
        keyClick(Qt.Key_Space);
        compare(fakeTab.sorted, [2]);
        keyClick(Qt.Key_Right, Qt.ShiftModifier);
        compare(fakeTab.listColumns[0], {id: "modified", width: 180 + Tokens.spacingSm});
        keyClick(Qt.Key_Left, Qt.ShiftModifier);
        compare(fakeTab.listColumns[0], {id: "modified"}, "back to its own width: nothing is kept");
        keyClick(Qt.Key_Right, Qt.ControlModifier);
        compare(fakeTab.listColumns.map(c => c.id), ["size", "modified", "kind"]);
        compare(head.current, 2, "the keyboard follows its column");
        keyClick(Qt.Key_Left, Qt.ControlModifier);
        keyClick(Qt.Key_Left, Qt.ControlModifier);
        compare(fakeTab.listColumns.map(c => c.id), ["modified", "size", "kind"], "never before Name");
        keyClick(Qt.Key_F10, Qt.ShiftModifier);
        compare(fakeTab.menus, [true]);
        keyClick(Qt.Key_Down);
        verify(!head.activeFocus, "back to the rows");
    }

    function test_aColumnOutOfSightComesIntoView() {
        test.width = 500;
        const list = view.children.find(c => c.itemAtIndex !== undefined);
        compare(list.contentX, 0);
        fakeTab.listColumns = fakeTab.listColumns.concat([{id: "tags"}]);
        view.showColumn(4);
        tryVerify(() => list.contentX + list.width >= list.contentWidth - 1, 1000, "the added column is shown");
        const head = test.header();
        head.current = 4;
        head.forceActiveFocus(Qt.TabFocusReason);
        head.current = 0;
        tryCompare(list, "contentX", 0);
    }
}
