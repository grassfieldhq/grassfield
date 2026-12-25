pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// The drag of a selection says how many items it carries, and a listing scrolls under files held at its edge (audit of 25 December
// 2026, E1.8; R-6.13.8; docs/specs/files.md "Views and selection").
TestCase {
    id: test
    name: "FilesDrag"
    when: windowShown
    width: 400
    height: 400
    visible: true

    QtObject {
        id: fakeApp
        property int refreshed: 0
        signal dragMoved(window: var, x: real, y: real)
        signal dragGone(window: var)
        function uriList(urls: var): string {
            return urls.join("\r\n");
        }
        function refreshDrag(window: var): void {
            fakeApp.refreshed++;
        }
    }

    QtObject {
        id: fakeTab
        readonly property var app: fakeApp
        readonly property var win: test.Window.window
        function dragStarted(): void {
        }
        function dragFinished(action: int): void {
        }
    }

    Component {
        id: sourceComponent
        DragSource {
            tab: fakeTab
        }
    }

    Component {
        id: listComponent
        ListView {
            id: list
            property alias scroller: scroller
            width: 200
            height: 200
            model: 100
            delegate: Item {
                width: 200
                height: 20
            }
            DragScroll {
                id: scroller
                view: list
                tab: fakeTab
            }
        }
    }

    Component {
        id: stripComponent
        ListView {
            id: strip
            property alias scroller: stripScroller
            width: 200
            height: 60
            orientation: ListView.Horizontal
            model: 100
            delegate: Item {
                width: 60
                height: 60
            }
            DragScroll {
                id: stripScroller
                view: strip
                tab: fakeTab
                sideways: true
            }
        }
    }

    readonly property var held: ({iconName: "text-plain", isDir: false, folderColor: "", folderGlyph: "", thumbnail: "", emblem: ""})

    function cleanup() {
        Appearance.reduceMotion = false;
        fakeApp.refreshed = 0;
    }

    function test_theNumberOfItems_data() {
        return [
            {tag: "one", count: 1, shown: false, text: "1"},
            {tag: "three", count: 3, shown: true, text: "3"},
            {tag: "thousands", count: 12345, shown: true, text: Number(12345).toLocaleString(Qt.locale(), "f", 0)}
        ];
    }

    function test_theNumberOfItems(data) {
        const source = createTemporaryObject(sourceComponent, test);
        source.prepare({selectedCount: data.count}, test.held);
        const badge = findChild(source, "dragCount");
        verify(badge !== null, "the picture is made at the press");
        // The source is never shown: what its picture shows is what each part asks for.
        compare(source.count > 1, data.shown);
        compare(findChild(source, "dragCountText").text, data.text);
        verify(badge.width >= findChild(source, "dragCountText").implicitWidth, "the number fits its counter");
        verify(badge.width <= source.width, "the counter stays on the picture");
        tryVerify(() => String(source.picture) !== "", 2000, "the picture is ready before the drag");
    }

    // The pictures of one item and of three differ by the counter, at the top right; the second press of the same view shows it
    // (an item never shown kept the picture of the first).
    function test_theCounterIsDrawn() {
        const pictures = [];
        const source = createTemporaryObject(sourceComponent, test);
        for (const count of [1, 3]) {
            source.prepare({selectedCount: count}, test.held);
            tryVerify(() => String(source.picture) !== "", 2000);
            const shown = createTemporaryQmlObject("import QtQuick; Image {}", test);
            shown.source = source.picture;
            tryCompare(shown, "status", Image.Ready);
            const pixels = grabImage(shown);
            pictures.push(pixels.pixel(shown.width - Tokens.filesDragCountSize / 2, 3));
        }
        verify(!Qt.colorEqual(pictures[0], pictures[1]), "the counter");
        fuzzyCompare(pictures[1], Appearance.colors.accent, 4);
    }

    function test_anotherPressReplacesThePicture() {
        const source = createTemporaryObject(sourceComponent, test);
        source.prepare({selectedCount: 3}, test.held);
        tryVerify(() => String(source.picture) !== "", 2000);
        source.prepare({selectedCount: 1}, test.held);
        compare(String(source.picture), "", "no picture of an older press");
        tryVerify(() => String(source.picture) !== "", 2000);
    }

    function test_theEdges() {
        const list = createTemporaryObject(listComponent, test);
        const s = list.scroller;
        compare(s.zone, 40);
        compare(s.pushAt(100), 0, "the middle");
        compare(s.pushAt(0), -1);
        compare(s.pushAt(200), 1);
        verify(s.pushAt(20) > -1 && s.pushAt(20) < 0, "slower farther from the edge");
        compare(s.pushAt(-1), 0, "outside");
        compare(s.pushAt(201), 0, "outside");
        list.height = 80;
        compare(s.zone, 20, "a small listing keeps a middle");
    }

    function test_aDragAtTheEdgeScrolls() {
        const list = createTemporaryObject(listComponent, test);
        const at = y => list.mapToItem(null, 50, y);
        const move = y => fakeApp.dragMoved(fakeTab.win, at(y).x, at(y).y);
        move(100);
        wait(60);
        compare(list.contentY, 0, "the middle does not scroll");
        move(198);
        tryVerify(() => list.contentY > 40, 2000, "scrolls while the pointer rests");
        verify(fakeApp.refreshed > 0, "the drag is told what is under it now");
        fakeApp.dragGone(fakeTab.win);
        const stopped = list.contentY;
        wait(60);
        compare(list.contentY, stopped, "a drop or a drag that left stops it");
        move(2);
        tryCompare(list, "contentY", 0, 4000, "back to the first row, no further");
        const told = fakeApp.refreshed;
        wait(60);
        compare(fakeApp.refreshed, told, "nothing left to scroll");
        fakeApp.dragMoved(null, at(198).x, at(198).y);
        wait(60);
        compare(list.contentY, 0, "another window's drag");
    }

    function test_theStripScrollsSideways() {
        const strip = createTemporaryObject(stripComponent, test);
        const p = strip.mapToItem(null, 199, 30);
        fakeApp.dragMoved(fakeTab.win, p.x, p.y);
        tryVerify(() => strip.contentX > 40, 2000);
        compare(strip.contentY, 0);
    }

    // Reduce Motion: a page at a time, at once, after the delay a drag rests.
    function test_reduceMotion() {
        Appearance.reduceMotion = true;
        const list = createTemporaryObject(listComponent, test);
        const p = list.mapToItem(null, 50, 199);
        fakeApp.dragMoved(fakeTab.win, p.x, p.y);
        wait(60);
        compare(list.contentY, 0, "no creeping");
        tryCompare(list, "contentY", 120, Tokens.filesSpringDelay * 3, "a page, two rows kept");
    }
}
