pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// Folders expanded in place in Files' list view (docs/specs/files.md F4; plan of the Files audit, E2.1): the chevron and the Right and
// Left keys expand and close, the rows inside stand further in, and where nothing expands the rows are as before. The order and the
// listing are FolderModel's (tst_expandinplace.cpp).
TestCase {
    id: test
    name: "FilesExpand"
    when: windowShown
    visible: true
    width: 900
    height: 600

    ListModel {
        id: listing

        property int groupBy: 0
        property var groups: []
        property int currentRow: -1
        property var chosen: []
        property bool loading: false
        property bool isApplications: false
        property bool isFileSearch: false
        property bool expandable: true
        property string error: ""
        property url url: "file:///sandbox"
        property var asked: []

        signal revealRequested(int row, bool rename)
        signal expandFailed(string name, string sentence)

        function requestPreview(row: int, large: bool): void {
        }
        function cancelPreview(url: url, large: bool): void {
        }
        function select(row: int, modifiers: int): void {
            listing.currentRow = row;
            listing.chosen = [row];
        }
        function selectedRows(): var {
            return listing.chosen;
        }
        function selectedUrls(): var {
            return [];
        }
        function selectUrls(urls: var): void {
        }
        function clearSelection(): void {
        }
        function isDirAt(row: int): bool {
            return listing.get(row).isDir;
        }
        function isExpanded(row: int): bool {
            return listing.get(row).expanded;
        }
        function setExpanded(row: int, on: bool): void {
            listing.asked.push((on ? "+" : "-") + row);
            listing.setProperty(row, "expanded", on);
        }
        function holderRow(row: int): int {
            const deep = row < listing.count ? listing.get(row).depth : 0;
            let r = row;
            while (r >= 0 && listing.get(r).depth >= deep && deep > 0)
                r--;
            return deep > 0 ? r : -1;
        }
    }

    QtObject {
        id: fakeTab

        property string searchText: ""
        property int sortKey: 0
        property bool sortDescending: false
        property bool springWaiting: false
        property url springTarget: ""
        property var listColumns: [{id: "size"}]
        property var passed: []
        property string banner: ""
        property QtObject app: QtObject {
            function refreshDrag(window: var): void {
            }
        }
        property QtObject win: QtObject {
            function showBanner(text: string): void {
                fakeTab.banner = text;
            }
        }
        function isRenaming(model: var, url: url): bool {
            return false;
        }
        function handleViewKey(event: var, model: var, mover: var): void {
            fakeTab.passed.push(event.key);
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

    function init() {
        listing.clear();
        for (const [name, depth, isDir, expanded] of [["Album", 0, true, true], ["2024", 1, true, false], ["cover", 1, false, false], ["Zoo", 0, true, false], ["note", 0, false, false]])
            listing.append({name: name, url: "file:///sandbox/" + name, iconName: "", emblem: "", thumbnail: "", canPreview: false, isPicture: false, selected: false,
                            isDir: isDir, folderColor: "", folderGlyph: "", hidden: false, cut: false, dimmed: false, tagColors: [], modifiedText: "", sizeText: "12 KB",
                            depth: depth, expanded: expanded, expanding: false});
        listing.expandable = true;
        listing.asked = [];
        listing.chosen = [];
        listing.currentRow = -1;
        fakeTab.passed = [];
        fakeTab.banner = "";
        view.focusView();
        verify(waitForRendering(view));
    }

    function rowAt(row: int): var {
        return view.children.find(c => c.itemAtIndex !== undefined).itemAtIndex(row);
    }

    function test_theRowsInsideStandFurtherIn() {
        const icon = row => test.rowAt(row).children.find(c => c.folderGlyph !== undefined && c.emblem !== undefined && c.size !== undefined).x;
        const step = icon(1) - icon(0);
        verify(step > 0);
        compare(icon(2), icon(1), "a file inside stands with the folders beside it");
        compare(icon(3), icon(0));
        const mark = row => findChild(test.rowAt(row), "disclosure");
        compare(mark(0).name, "chevron-down");
        compare(mark(1).name, "chevron-right");
        verify(mark(2) === null, "a file has nothing to show");
        // A search, the Trash, a panel: no room kept for a mark that never shows.
        const before = icon(0);
        listing.expandable = false;
        tryVerify(() => mark(0) === null);
        compare(icon(0), before - step);
        compare(icon(1), icon(0));
        // However deep, a name keeps half of its column.
        listing.expandable = true;
        listing.setProperty(1, "depth", 60);
        verify(icon(1) <= view.nameWidth / 2 + Tokens.spacingMd, icon(1) + " of " + view.nameWidth);
    }

    function test_theChevron() {
        const zone = row => findChild(test.rowAt(row), "disclosureZone");
        verify(zone(0).width >= Tokens.densityMinHit, "wide enough to hit: " + zone(0).width);
        mouseClick(zone(3));
        compare(listing.asked, ["+3"]);
        compare(listing.currentRow, -1, "it selects nothing");
        mouseClick(zone(0));
        compare(listing.asked, ["+3", "-0"]);
        verify(zone(3).Accessible.name !== zone(1).Accessible.name, "the name says what the press does");
        verify(test.rowAt(3).Accessible.expandable && test.rowAt(3).Accessible.expanded);
        verify(!test.rowAt(4).Accessible.expandable);
    }

    // A row is made for each line in view when a folder opens: what only a folder needs is made for folders alone.
    function test_aFileMakesNoPartOfAFolder() {
        const drops = row => {
            const found = [];
            const walk = item => {
                if (item.containsDrag !== undefined)
                    found.push(item);
                item.children.forEach(walk);
            };
            walk(test.rowAt(row));
            return found.length;
        };
        compare(drops(3), 1, "a folder takes a drop");
        compare(drops(4), 0);
        for (const part of ["disclosure", "disclosureZone", "dropRing", "springLine", "expandLine"])
            compare(findChild(test.rowAt(4), part), null, part);
        verify(findChild(test.rowAt(3), "dropRing") !== null);
        compare(findChild(test.rowAt(3), "springLine"), null, "only while a drag waits over it");
    }

    function test_theKeyboard() {
        listing.select(3, 0);
        keyClick(Qt.Key_Right);
        compare(listing.asked, ["+3"]);
        // Expanded already: the first item inside, when there is one.
        keyClick(Qt.Key_Right);
        compare(listing.currentRow, 3, "nothing inside");
        listing.select(0, 0);
        keyClick(Qt.Key_Right);
        compare(listing.currentRow, 1);
        // Left: up to the folder that holds the item, then that one closes.
        listing.select(2, 0);
        keyClick(Qt.Key_Left);
        compare(listing.currentRow, 0);
        keyClick(Qt.Key_Left);
        compare(listing.asked, ["+3", "-0"]);
        // Several folders at once, from the last up.
        listing.asked = [];
        listing.chosen = [0, 1, 4];
        keyClick(Qt.Key_Right);
        compare(listing.asked, ["+1", "+0"]);
        compare(fakeTab.passed.length, 0);
        // Any other key, a modifier, or a listing that does not expand: the views' own handling.
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Right, Qt.ControlModifier);
        listing.expandable = false;
        keyClick(Qt.Key_Right);
        compare(fakeTab.passed.filter(k => k !== Qt.Key_Control), [Qt.Key_Down, Qt.Key_Right, Qt.Key_Right]);
    }

    function test_aFolderThatTakesLong() {
        listing.setProperty(3, "expanding", true);
        tryVerify(() => findChild(test.rowAt(3), "expandLine") !== null);
        const line = findChild(test.rowAt(3), "expandLine");
        verify(!line.visible, "a quick folder shows no wait");
        tryVerify(() => line.visible, 5000);
        verify(line.Accessible.name !== "");
        listing.setProperty(3, "expanding", false);
        tryVerify(() => findChild(test.rowAt(3), "expandLine") === null);
        listing.expandFailed("Zoo", "You can’t read it.");
        verify(fakeTab.banner.includes("Zoo") && fakeTab.banner.includes("You can’t read it."), fakeTab.banner);
    }
}
