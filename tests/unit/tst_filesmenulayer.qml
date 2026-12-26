import QtQuick
import QtTest
import "../../apps/files/qml"

// The layer that holds the menus of a Files window (apps/files/qml/MenuLayer.qml): a menu opened with the pointer has no row selected, whatever the
// menu before it was.
TestCase {
    id: test
    name: "FilesMenuLayer"
    when: windowShown
    width: 900
    height: 560
    visible: true

    Component {
        id: layerComponent
        MenuLayer {}
    }

    function rows(count: int): var {
        const list = [];
        for (let i = 0; i < count; i++)
            list.push({id: "row" + i, text: "Row " + i});
        return list;
    }

    function menuOf(layer: var): var {
        for (const child of layer.children)
            if (child.hasOwnProperty("openIndex"))
                return child;
        return null;
    }

    // Showing the menu lets a pointer that rests there in, on the row under it. The menu was then still where the one before was: its fifth row,
    // Move to Trash, was selected, one Return away. The test's pointer isn't the screen's, so the row is selected here in its stead.
    function test_aMenuOpensWithNoRowSelected() {
        const layer = createTemporaryObject(layerComponent, test);
        const menu = test.menuOf(layer);
        const chosen = [];
        const shownAt = [];
        layer.visibleChanged.connect(() => {
            if (!layer.visible)
                return;
            shownAt.push(menu.y);
            menu.currentIndex = 4;
        });
        // More rows than there is room for below: the menu goes up.
        layer.open(test.rows(20), 372, 100, id => chosen.push(id), null, false);
        waitForRendering(layer);
        verify(menu.y < 100);
        compare(menu.currentIndex, -1);
        keyClick(Qt.Key_Escape);
        verify(!layer.visible);
        layer.open(test.rows(6), 372, 100, id => chosen.push(id), null, false);
        compare(shownAt.length, 2);
        compare(shownAt[1], 100, "in its place before it shows");
        compare(menu.currentIndex, -1);
        keyClick(Qt.Key_Return);
        compare(chosen, []);
        layer.close();
        // From the keyboard, its first row.
        layer.open(test.rows(6), 372, 100, id => chosen.push(id), null, true);
        compare(menu.currentIndex, 0);
        keyClick(Qt.Key_Return);
        compare(chosen, ["row0"]);
    }
}
