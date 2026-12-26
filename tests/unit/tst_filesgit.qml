pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// What Git says of an item, in the views (R-6.13.14; ADR-0091; docs/specs/files.md, "Git"), on a stand-in listing and tab: a symbol with a
// name, said to a screen reader too, which leaves the item's name its room, and nothing at all for an item Git says nothing of.
TestCase {
    id: test
    name: "FilesGit"
    when: windowShown
    visible: true
    width: 700
    height: 500

    ListModel {
        id: listing

        property int groupBy: 0
        property var groups: []
        property int currentRow: -1

        signal revealRequested(int row, bool rename)

        function requestPreview(row: int, large: bool): void {
        }
        function cancelPreview(url: url, large: bool): void {
        }
        function urlAt(row: int): url {
            return listing.get(row).url;
        }
        function selectedUrls(): var {
            return [];
        }
        function info(row: int): var {
            return null;
        }
        function select(row: int, modifiers: int): void {
        }
        function isSelected(row: int): bool {
            return false;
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
        property real paneWidth: Tokens.filesPreviewPaneWidth
        property var win: null
        property var app: QtObject {
            property bool galleryInfo: false
            function isRecents(url: url): bool {
                return false;
            }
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
        id: listComponent
        FileList {
            anchors.fill: parent
            tab: fakeTab
            model: listing
        }
    }

    Component {
        id: iconsComponent
        IconView {
            anchors.fill: parent
            tab: fakeTab
            model: listing
        }
    }

    Component {
        id: galleryComponent
        GalleryView {
            anchors.fill: parent
            tab: fakeTab
            model: listing
        }
    }

    readonly property string longName: "a name long enough to be cut in any column of the list view, whatever the font, and then some more of it.txt"

    function init() {
        listing.clear();
        for (const [name, isDir, sign, text] of [["src", true, "pencil", "Changes Inside"], ["kept.txt", false, "", ""], [test.longName, false, "plus", "New"]])
            listing.append({name: name, url: "file:///sandbox/" + encodeURIComponent(name), iconName: "", emblem: "", thumbnail: "", largeThumbnail: "", canPreview: false, isPicture: false,
                            selected: false, isDir: isDir, folderColor: "", folderGlyph: "", hidden: false, cut: false, dimmed: false, tagColors: [], sizeText: "12 KB",
                            gitSign: sign, gitText: text});
    }

    // Everything under `item` that `matches`.
    function all(item: var, matches: var): var {
        let out = matches(item) ? [item] : [];
        for (const child of item.children ?? [])
            out = out.concat(test.all(child, matches));
        return out;
    }

    // The signs under `item`, as "symbol: name".
    function signs(item: var): var {
        return test.all(item, i => i.sign !== undefined && i.plate !== undefined);
    }

    function named(view: var, name: string): var {
        return test.all(view, i => i.Accessible.name === name && i.gitSign !== undefined);
    }

    function test_everyViewShowsTheSignAndItsName_data() {
        return [{tag: "list", component: listComponent, plate: false}, {tag: "icons", component: iconsComponent, plate: true}, {tag: "gallery", component: galleryComponent, plate: true}];
    }

    function test_everyViewShowsTheSignAndItsName(data) {
        const view = createTemporaryObject(data.component, test);
        tryVerify(() => test.signs(view).length === 2, 3000, "two of the three items have one");
        verify(waitForRendering(view));
        for (const [name, sign, text] of [["src", "pencil", "Changes Inside"], [test.longName, "plus", "New"]]) {
            const items = test.named(view, name + ", " + text);
            compare(items.length, 1, name);
            const found = test.signs(items[0])[0];
            compare(found.sign, sign);
            compare(found.name, text);
            compare(found.plate, data.plate);
            verify(found.width > 0 && found.height > 0);
            // Inside its item, on whole device pixels of it.
            const at = found.mapToItem(items[0], 0, 0);
            verify(at.x >= 0 && at.x + found.width <= items[0].width, "x " + at.x);
            verify(at.y >= 0 && at.y + found.height <= items[0].height, "y " + at.y);
        }
        // As committed: the name alone, and nothing made for it.
        const plain = test.named(view, "kept.txt");
        compare(plain.length, 1);
        compare(test.signs(plain[0]).length, 0);
        // It follows.
        listing.setProperty(1, "gitText", "In Conflict");
        listing.setProperty(1, "gitSign", "exclamationmark-triangle");
        tryVerify(() => test.named(view, "kept.txt, In Conflict").length === 1);
        compare(test.signs(test.named(view, "kept.txt, In Conflict")[0]).length, 1);
        listing.setProperty(0, "gitSign", "");
        listing.setProperty(0, "gitText", "");
        tryVerify(() => test.named(view, "src").length === 1 && test.signs(test.named(view, "src")[0]).length === 0);
    }

    function test_aLongNameEndsBeforeTheSign() {
        const view = createTemporaryObject(listComponent, test);
        tryVerify(() => test.signs(view).length === 2);
        verify(waitForRendering(view));
        const row = test.named(view, test.longName + ", New")[0];
        const text = test.all(row, i => i.truncated !== undefined && i.text === test.longName)[0];
        const sign = test.signs(row)[0];
        verify(text.truncated);
        verify(text.mapToItem(row, 0, 0).x + text.width < sign.mapToItem(row, 0, 0).x, "the name stops before it");
        // The signs stand in one column.
        compare(sign.mapToItem(row, 0, 0).x, test.signs(test.named(view, "src, Changes Inside")[0])[0].mapToItem(row, 0, 0).x);
    }

    function test_thePointerOverASignSaysItsName_data() {
        return test.test_everyViewShowsTheSignAndItsName_data();
    }

    function test_thePointerOverASignSaysItsName(data) {
        const view = createTemporaryObject(data.component, test);
        tryVerify(() => test.signs(view).length === 2);
        verify(waitForRendering(view));
        const sign = test.signs(test.named(view, "src, Changes Inside")[0])[0];
        verify(findChild(test.Window.window.contentItem, "gitTip") === null, "nothing at rest");
        mouseMove(sign, sign.width / 2, sign.height / 2);
        tryVerify(() => {
            const tip = findChild(test.Window.window.contentItem, "gitTip");
            return tip !== null && tip.visibleNow && tip.text === "Changes Inside";
        }, 3000);
        mouseMove(view, view.width - 2, view.height - 2);
        tryVerify(() => findChild(test.Window.window.contentItem, "gitTip") === null, 3000);
    }
}
