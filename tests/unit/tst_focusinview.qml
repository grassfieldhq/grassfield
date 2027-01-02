pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml

// What takes the keyboard is in view (FocusInView): forward, backward, in a list that keeps the focus, in a page of Settings, in a sheet; and a press moves nothing.
TestCase {
    id: testCase
    name: "FocusInView"
    width: 420
    height: 260
    visible: true
    when: windowShown

    Component {
        id: viewComponent
        Flickable {
            id: scrolled
            property int clicks: 0
            property alias list: list
            width: 400
            height: 200
            contentWidth: width
            contentHeight: column.height
            FocusInView {
                view: scrolled
            }
            Column {
                id: column
                spacing: 20
                Repeater {
                    model: 12
                    Button {
                        required property int index
                        objectName: "button" + index
                        text: "Button " + index
                        onClicked: scrolled.clicks++
                    }
                }
                ListView {
                    id: list
                    width: 300
                    height: contentHeight
                    interactive: false
                    activeFocusOnTab: true
                    keyNavigationEnabled: true
                    highlightFollowsCurrentItem: false
                    model: 20
                    delegate: Item {
                        width: 300
                        height: 30
                    }
                }
            }
        }
    }

    Component {
        id: pageComponent
        SettingsQml.SettingsPage {
            width: 400
            height: 200
            title: "A page"
            SettingsQml.SettingsGroup {
                Repeater {
                    model: 10
                    SettingsQml.SettingsRow {
                        id: row
                        required property int index
                        title: "Row " + row.index
                        Toggle {
                            accessibleName: row.title
                        }
                    }
                }
            }
        }
    }

    Component {
        id: sheetComponent
        Sheet {
            id: sheet
            width: 420
            height: 260
            title: "A sheet"
            Column {
                width: parent ? parent.width : 0
                spacing: 20
                Repeater {
                    model: 10
                    Toggle {
                        required property int index
                        accessibleName: "Toggle " + index
                    }
                }
            }
        }
    }

    Component {
        id: wallpaperComponent
        Flickable {
            id: wallpaperPage
            property alias grid: pictures
            width: 400
            height: 200
            contentWidth: width
            contentHeight: pictures.height
            FocusInView {
                view: wallpaperPage
            }
            SettingsQml.WallpaperGrid {
                id: pictures
                width: 400
                expanded: true
                model: Array.from({length: 24}, (_, i) => ({kind: "art", label: "Picture " + i, color: "green"}))
            }
        }
    }

    // The focused item, whole, inside `view`.
    function inView(view: Item, item: Item): bool {
        const top = item.mapToItem(view, 0, 0).y;
        return top >= 0 && top + item.height <= view.height;
    }

    // Tab from `first`, `n` times: each stop that is in `view` is in sight.
    function walk(view: Flickable, first: Item, n: int): void {
        first.forceActiveFocus(Qt.TabFocusReason);
        const seen = new Set();
        for (const key of [Qt.Key_Tab, Qt.Key_Backtab]) {
            for (let i = 0; i < n; i++) {
                keyClick(key);
                const item = testCase.Window.activeFocusItem;
                verify(item !== null);
                let up = item;
                while (up !== null && up !== view.contentItem)
                    up = up.parent;
                if (up === null)
                    continue;
                seen.add(item);
                tryVerify(() => testCase.inView(view, item), 1000, "stop " + i + " is out of sight");
            }
        }
        verify(seen.size >= n - 1, "the walk went through the view: " + seen.size);
    }

    function test_tab(): void {
        const view = createTemporaryObject(viewComponent, testCase);
        walk(view, findChild(view, "button0"), 11);
    }

    function test_page(): void {
        const page = createTemporaryObject(pageComponent, testCase);
        const first = page.nextItemInFocusChain(true);
        walk(page, first, 9);
    }

    function test_sheet(): void {
        const sheet = createTemporaryObject(sheetComponent, testCase);
        sheet.open();
        tryVerify(() => sheet.visible);
        const view = findChild(sheet, "sheetScroller");
        tryVerify(() => view.contentHeight > view.height && view.height > 0);
        walk(view, view.contentItem.nextItemInFocusChain(true), 9);
    }

    function test_list(): void {
        const view = createTemporaryObject(viewComponent, testCase);
        view.list.forceActiveFocus(Qt.TabFocusReason);
        for (let i = 0; i < 19; i++) {
            keyClick(Qt.Key_Down);
            tryVerify(() => testCase.inView(view, view.list.currentItem), 1000, "row " + view.list.currentIndex + " is out of sight");
        }
        compare(view.list.currentIndex, 19);
    }

    // The wallpapers are one stop, taller than the page: the tile the arrows reach is in sight, also once its picture has come.
    function test_wallpapers(): void {
        const view = createTemporaryObject(wallpaperComponent, testCase);
        view.grid.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_End);
        compare(view.grid.currentIndex, 23);
        tryVerify(() => testCase.inView(view, view.grid.currentItem));
        const at = view.contentY;
        view.grid.model = view.grid.model.slice();
        wait(50);
        compare(view.contentY, at);
        keyClick(Qt.Key_Home);
        tryCompare(view, "contentY", 0);
    }

    // A button half under the edge: pressed, it stays under the pointer, and the click counts.
    function test_press(): void {
        const view = createTemporaryObject(viewComponent, testCase);
        const button = findChild(view, "button5");
        view.contentY = button.y + button.height / 2 - view.height;
        const before = view.contentY;
        const y = button.mapToItem(view, 0, 0).y + 4;
        mousePress(view, 20, y);
        wait(50);
        compare(view.contentY, before);
        mouseRelease(view, 20, y);
        wait(50);
        compare(view.clicks, 1);
        compare(view.contentY, before);
    }
}
