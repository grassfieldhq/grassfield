pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"
import "../../apps/files/qml/Nav.js" as Nav

// The icon view's size (R-6.13.10, docs/specs/files.md F3) on a stand-in listing and tab: the cells follow it, Ctrl and the wheel
// change it round the item under the pointer, any other change keeps the current item where it is, with and without groups.
TestCase {
    id: test
    name: "FilesIconSize"
    when: windowShown
    visible: true
    width: 900
    height: 600

    ListModel {
        id: listing

        property int groupBy: 0
        property var groups: []
        property int currentRow: -1
        property int previewSize: 128
        property int asked: 0

        signal revealRequested(int row, bool rename)

        function requestPreview(row: int, large: bool): void {
            listing.asked++;
        }
        function cancelPreview(url: url, large: bool): void {
        }
        function urlAt(row: int): url {
            return listing.get(row).url;
        }
        function selectUrls(urls: var): void {
        }
        function clearSelection(): void {
        }
        function selectedUrls(): var {
            return [];
        }
    }

    QtObject {
        id: fakeTab

        property string searchText: ""
        property bool springWaiting: false
        property url springTarget: ""
        property int iconSize: Tokens.filesIconSize
        property Item held: null
        property var app: QtObject {
            function isRecents(url: url): bool {
                return false;
            }
        }
        function setIconSize(size: int): void {
            (fakeTab.held as IconView).resize(() => fakeTab.iconSize = size);
        }
        function zoomIcons(steps: int): void {
            fakeTab.setIconSize(Nav.nextIconSize(Tokens.filesIconSizes, fakeTab.iconSize, steps));
        }
        function isRenaming(model: var, url: url): bool {
            return false;
        }
        function handleViewKey(event: var, model: var, mover: var): void {
        }
        function contextMenu(model: var, row: int, x: real, y: real, keyboard: bool): void {
        }
    }

    Component {
        id: viewComponent
        IconView {
            anchors.fill: parent
            tab: fakeTab
            model: listing
        }
    }

    property var view: null

    function open(count: int, groups: var): void {
        listing.clear();
        listing.groups = groups;
        listing.groupBy = groups.length > 0 ? 2 : 0;
        listing.currentRow = -1;
        fakeTab.iconSize = Tokens.filesIconSize;
        const rows = [];
        for (let i = 0; i < count; i++)
            rows.push({name: "item " + i, url: "file:///sandbox/item" + i, iconName: "", emblem: "", thumbnail: "", canPreview: true, isPicture: false, selected: false,
                       isDir: false, folderColor: "", folderGlyph: "", hidden: false, cut: false, dimmed: false, tagColors: [], group: ""});
        listing.append(rows);
        test.view = createTemporaryObject(viewComponent, test);
        fakeTab.held = test.view;
        tryVerify(() => test.view.flick.contentHeight > 0);
        wait(50);
    }

    // Where the middle of `row` stands in the view.
    function place(row: int): real {
        return test.view.rowMiddle(row) - (test.view.flick.contentY - test.view.flick.originY);
    }

    function test_cellsFollowTheSize() {
        test.open(60, []);
        const columns = test.view.columns;
        const height = test.view.cellHeight;
        fakeTab.setIconSize(256);
        verify(test.view.columns < columns);
        compare(test.view.cellHeight - height, 256 - Tokens.filesIconSize, "the same room round the icon");
        verify(test.view.cellWidth >= 256);
        fakeTab.setIconSize(32);
        compare(test.view.columns, columns, "a name needs as much room under a small icon");
        verify(test.view.cellHeight < height);
    }

    function test_wheel() {
        test.open(400, []);
        const flick = test.view.flick;
        flick.contentY = 20 * test.view.cellHeight;
        wait(50);
        const x = 2.5 * test.view.cellWidth, y = 250;
        const row = test.view.rowAt(x, y);
        verify(row > 0);
        const before = test.place(row);
        mouseWheel(test.view, x, y, 0, 120, Qt.NoButton, Qt.ControlModifier);
        compare(fakeTab.iconSize, Nav.nextIconSize(Tokens.filesIconSizes, Tokens.filesIconSize, 1), "one size for a notch");
        fuzzyCompare(test.place(row), before, 1, "the item under the pointer stays");
        // A trackpad's parts of a notch add up.
        const size = fakeTab.iconSize;
        mouseWheel(test.view, x, y, 0, -60, Qt.NoButton, Qt.ControlModifier);
        compare(fakeTab.iconSize, size);
        mouseWheel(test.view, x, y, 0, -60, Qt.NoButton, Qt.ControlModifier);
        compare(fakeTab.iconSize, Tokens.filesIconSize);
        fuzzyCompare(test.place(row), before, 1);
        // Without Ctrl it scrolls.
        const top = flick.contentY;
        mouseWheel(test.view, x, y, 0, -120);
        tryVerify(() => flick.contentY > top);
        compare(fakeTab.iconSize, Tokens.filesIconSize);
    }

    function test_theCurrentItemStaysInView_data() {
        return [{tag: "one grid", groups: []},
                {tag: "groups", groups: [{title: "A", first: 0, count: 150}, {title: "B", first: 150, count: 250}]}];
    }
    function test_theCurrentItemStaysInView(data) {
        test.open(400, data.groups);
        if (data.groups.length > 0)
            test.view.expanded = {A: true, B: true};
        tryVerify(() => test.view.flick.contentHeight > 5000);
        listing.currentRow = 203;
        const middle = test.view.rowMiddle(203);
        test.view.flick.contentY = test.view.flick.originY + middle - 300;
        wait(50);
        fuzzyCompare(test.place(203), 300, 1);
        for (const size of [128, 256, 48, 64]) {
            fakeTab.setIconSize(size);
            fuzzyCompare(test.place(203), 300, 1);
        }
    }

    // At the top of a folder the icons grow in place: the first line is never cut.
    function test_theTopStays() {
        test.open(60, []);
        const flick = test.view.flick;
        for (const row of [-1, 2]) {
            listing.currentRow = row;
            fakeTab.setIconSize(128);
            compare(flick.contentY, flick.originY);
            fakeTab.setIconSize(64);
            compare(flick.contentY, flick.originY);
        }
    }

    // The cells in view ask for a thumbnail of the new size.
    function test_newThumbnails() {
        test.open(12, []);
        const asked = listing.asked;
        verify(asked >= 12);
        listing.previewSize = 256;
        compare(listing.asked, asked + 12);
        listing.previewSize = 128;
    }
}
