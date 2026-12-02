pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.menubar

// TestDesk is the harness's own singleton, staged into the menubar module (menubar/TestDesk.qml), and `barInstances` the staging's
// own property of MenuBar: qmllint reads the shipped module.
// qmllint disable unqualified missing-property

// The real menu bar (shell/menubar, staged by tests/shell/menubar_desktop.sh with a PanelWindow stand-in and the shown desktop's
// label given by the harness), offscreen (cahier des charges § 6.4; docs/design-system.md section 12.5):
//   - on the right, first of the status items, the named desktop: a desktop glyph and the name in Inter 13, named for assistive
//     technologies; it follows the desktop the display shows;
//   - a long name is elided within menubar.desktopMaxWidth (its full name goes to a tooltip, R-8.5);
//   - no desktop shown: no item; in a crowded bar it is the first to give way (an optional item, leftmost).
// Prints "menubar-desktop: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int step: 0
    property var win: null
    property bool done: false
    property real at: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    MenuBar {
        id: bar
    }

    function find(item: Item, test: var, out: var): var {
        for (const c of item.children) {
            if (test(c))
                out.push(c);
            root.find(c, test, out);
        }
        return out;
    }
    function named(name: string): var {
        const all = root.find(root.win.contentItem, c => c.objectName === name, []);
        return all.length > 0 ? all[0] : null;
    }
    // The bar window of the output (MenuBar's Variants instance, exposed by the staging as `barInstances`).
    function barWindow(): var {
        const list = bar.barInstances ?? [];
        return list.length > 0 ? list[0] : null;
    }
    function texts(item: Item): var {
        return root.find(item, c => c.text !== undefined && c.font !== undefined && c.truncated !== undefined, []);
    }

    function finish(): void {
        if (root.done)
            return;
        root.done = true;
        console.log(root.failures.length === 0 ? "menubar-desktop: PASS" : "menubar-desktop: FAIL " + root.failures.join("; "));
        Qt.quit();
    }

    Timer {
        interval: 60000
        running: true
        onTriggered: {
            root.check("finished in time (step " + root.step + ")", false);
            root.finish();
        }
    }

    Timer {
        interval: 100
        repeat: true
        running: true
        onTriggered: {
            if (root.step === 0) {
                root.win = root.barWindow();
                if (!root.win)
                    return;
                TestDesk.label = "Mail";
                root.step = 1;
                root.at = Date.now();
                return;
            }
            if (root.step === 1) {
                if (Date.now() - root.at < 300)
                    return;
                const item = root.named("menubar-desktop");
                root.check("the named desktop is in the bar", item !== null && item.visible);
                if (!item) {
                    root.finish();
                    return;
                }
                const label = root.texts(item);
                root.check("its name (" + (label.length > 0 ? label[0].text : "none") + ")", label.length === 1 && label[0].text === "Mail");
                root.check("in Inter 13", label.length === 1 && label[0].font.pixelSize === Tokens.typographyMenuSize);
                const glyph = root.find(item, c => c.name === "desktop" && c.heavy === true, []);
                root.check("with the desktop glyph", glyph.length === 1);
                root.check("named for assistive technologies", item.accessibleName.indexOf("Mail") >= 0);
                const items = root.win.statusItems;
                root.check("first of the status items, optional (" + (items.length > 0 ? items[0].key : "none") + ")", items.length > 0 && items[0].key === "desktop" && items[0].optional === true);
                const rects = root.win.statusRects();
                root.check("leftmost of the status area", rects.length > 0 && rects[0].name === item.accessibleName);
                root.check("no tooltip while the pointer is away", root.win.desktopTipWanted === false);
                TestDesk.label = "Projets de l’été, recherches et lectures du soir";
                root.step = 2;
                root.at = Date.now();
                return;
            }
            if (root.step === 2) {
                if (Date.now() - root.at < 300)
                    return;
                const item = root.named("menubar-desktop");
                const label = root.texts(item);
                root.check("it follows the desktop shown", label.length === 1 && label[0].text.indexOf("Projets") === 0);
                root.check("a long name is elided (" + (label.length === 1 ? label[0].width : -1) + ")", label.length === 1 && label[0].truncated && label[0].width <= Tokens.menubarDesktopMaxWidth);
                TestDesk.label = "";
                root.step = 3;
                root.at = Date.now();
                return;
            }
            if (root.step === 3) {
                if (Date.now() - root.at < 300)
                    return;
                const item = root.named("menubar-desktop");
                root.check("no desktop shown: no item", item !== null && !item.visible);
                root.check("and no room kept", root.win.statusItems.every(i => i.key !== "desktop"));
                root.finish();
            }
        }
    }
}
