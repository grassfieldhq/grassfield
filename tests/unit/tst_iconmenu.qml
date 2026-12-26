import QtQuick
import QtTest

// The desktop's context menus (shell/desktop/IconMenu.qml): which actions each kind offers, in which
// order, and when the conditional rows (Paste, Open With ▸) appear.
TestCase {
    id: testCase
    name: "IconMenu"

    function menu(props: var): var {
        const c = Qt.createComponent(Qt.resolvedUrl("../../shell/desktop/IconMenu.qml"));
        verify(c.status === Component.Ready, c.errorString());
        const m = c.createObject(testCase, props);
        verify(m !== null);
        return m;
    }

    function ids(m: var): var {
        return m.model.filter(i => !i.separator).map(i => i.id);
    }

    function test_noRowHighlightedAtOpen() {
        const d = menu({kind: "desktop"});
        compare(d.currentIndex, -1);
        d.destroy();
        const i = menu({kind: "icon", count: 1, singleName: "Report.pdf"});
        compare(i.currentIndex, -1);
        i.destroy();
    }

    function test_desktopMenu() {
        const m = menu({kind: "desktop"});
        compare(ids(m), ["newFolder", "getInfo", "wallpaper", "editWidgets", "cleanUp", "cleanUpByMenu", "groupKinds", "iconSizeMenu"]);
        const by = m.model.find(i => i.id === "cleanUpByMenu").submenu.filter(i => !i.separator).map(i => i.id);
        compare(by, ["cleanUpBy:name", "cleanUpBy:kind", "cleanUpBy:modified", "cleanUpBy:created", "cleanUpBy:size", "keepOrder"]);
        m.destroy();
    }

    // A11-49: the files grouped by kind: a row of the desktop's menu, and the menu of a group.
    function test_groupByKind() {
        const off = menu({kind: "desktop"});
        const row = m => m.model.find(i => i.id === "groupKinds");
        compare(row(off).text, "Group by Kind");
        compare(row(off).checked, false);
        off.destroy();
        const on = menu({kind: "desktop", groupKinds: true});
        compare(row(on).checked, true);
        compare(on.model.find(i => i.id === "cleanUp").enabled, false, "the desktop places the icons itself");
        on.destroy();
        const closed = menu({kind: "group", groupKinds: true, showKeyHints: true});
        compare(ids(closed), ["open", "groupKinds"]);
        compare([closed.model[0].text, closed.model[0].shortcut], ["Open", "Return"]);
        closed.destroy();
        const open = menu({kind: "group", groupKinds: true, groupOpen: true});
        compare(open.model[0].text, "Close");
        open.destroy();
    }

    // Audit of 2026-12-24: the desktop's last change can be taken back, by name, first in its menu.
    function test_undoIsOfferedByName() {
        const words = {rename: "Undo Rename", trash: "Undo Move to Trash", folder: "Undo New Folder", copy: "Undo Duplicate", link: "Undo Make Link", archive: "Undo Compress", paste: "Undo Paste", move: "Undo Move"};
        for (const what in words) {
            const change = ["rename", "trash", "move"].indexOf(what) >= 0 ? {kind: what} : {kind: "made", what: what};
            const m = menu({kind: "desktop", undoable: change, showKeyHints: true});
            compare(ids(m)[0], "undo");
            compare(m.model[0].text, words[what]);
            compare(m.model[0].shortcut, "Ctrl+Z");
            m.destroy();
        }
        const other = menu({kind: "desktop", undoable: {kind: "rename"}, itemsHere: false});
        verify(ids(other).indexOf("undo") < 0, "not on a display without the icons");
        other.destroy();
    }

    // Another display than the one with the icons: the menu opens there too, without New Folder, Paste (their rename field and
    // result are on the icons' screen) and Clean Up.
    function test_secondDisplayOffersNoArrangement() {
        const m = menu({kind: "desktop", itemsHere: false, pasteCount: 1});
        compare(ids(m), ["getInfo", "wallpaper", "editWidgets"]);
        verify(!m.model[0].separator, "no separator first");
        m.destroy();
    }

    // Show Desktop Items off: the surface is still there; nothing that makes or arranges items is offered.
    function test_itemsHiddenKeepsTheRest() {
        const m = menu({kind: "desktop", itemsHere: false, pasteCount: 2});
        compare(ids(m), ["getInfo", "wallpaper", "editWidgets"]);
        verify(!m.model[0].separator);
        m.destroy();
    }

    function test_pasteOnlyWithFilesOnTheClipboard() {
        const one = menu({kind: "desktop", pasteCount: 1});
        compare(ids(one).slice(0, 2), ["newFolder", "paste"]);
        compare(one.model[1].text, "Paste Item");
        one.destroy();
        const two = menu({kind: "desktop", pasteCount: 2});
        compare(two.model[1].text, "Paste 2 Items");
        two.destroy();
    }

    function test_iconMenu() {
        const m = menu({kind: "icon", count: 1, singleName: "Report.pdf"});
        compare(ids(m), ["open", "openWithMenu", "trash", "getInfo", "rename", "compress", "duplicate", "alias", "quickLook", "copy"]);
        // The name goes in the row's name (drawn shortened in its middle when long: menu.nameMaxWidth).
        compare(m.model.find(i => i.id === "compress").text, "Compress “%1”");
        compare(m.model.find(i => i.id === "compress").name, "Report.pdf");
        compare(m.model.find(i => i.id === "quickLook").text, "Glance at “%1”");
        compare(m.model.find(i => i.id === "quickLook").name, "Report.pdf");
        verify(m.model.find(i => i.id === "rename").enabled);
        m.destroy();
    }

    function test_severalItems() {
        const m = menu({kind: "icon", count: 3});
        compare(m.model.find(i => i.id === "compress").text, "Compress 3 Items");
        compare(m.model.find(i => i.id === "copy").text, "Copy 3 Items");
        // Several items would need a batch rename window; there is none: Rename is off.
        compare(m.model.find(i => i.id === "rename").enabled, false);
        m.destroy();
    }

    function test_openWithListsTheDefaultFirst() {
        const m = menu({kind: "icon", count: 1, singleName: "a.txt", openWithApps: [{id: "editor", name: "Editor"}, {id: "viewer", name: "Viewer"}]});
        compare(ids(m).slice(0, 2), ["open", "openWithMenu"]);
        const sub = m.model.find(i => i.id === "openWithMenu").submenu;
        compare(sub.map(i => i.id), ["openWith:editor", "openWith:viewer"]);
        compare(sub[0].text, "Editor (default)");
        compare(sub[1].text, "Viewer");
        m.destroy();
    }

    // A4-09: the row stands in its place, greyed, before the answer, with the apps and without any: nothing moves under the pointer.
    function test_openWithNeverMovesTheRowsUnderIt() {
        const at = props => {
            const m = menu(Object.assign({kind: "icon", count: 1, singleName: "a.txt"}, props));
            const out = {trash: m.model.findIndex(i => i.id === "trash"), row: m.model.find(i => i.id === "openWithMenu")};
            const row = {enabled: out.row.enabled, submenu: out.row.submenu !== undefined, detail: out.row.detail ?? ""};
            m.destroy();
            return {trash: out.trash, row: row};
        };
        const waiting = at({openWithReady: false});
        const none = at({openWithReady: true});
        const some = at({openWithReady: true, openWithApps: [{id: "editor", name: "Editor"}]});
        compare(none.trash, waiting.trash);
        compare(some.trash, waiting.trash);
        compare(waiting.row.enabled, false);
        compare(none.row.enabled, false);
        compare(none.row.detail, "No app");
        verify(some.row.submenu);
    }

    // A11-49: a picture or a text on the clipboard; the size of the icons; the order they keep; a memory stick.
    function test_whatADesktopOffersMore() {
        const picture = menu({kind: "desktop", pasteContent: "image"});
        compare(picture.model.find(i => i.id === "paste").text, "Paste Picture");
        picture.destroy();
        const text = menu({kind: "desktop", pasteContent: "text"});
        compare(text.model.find(i => i.id === "paste").text, "Paste Text");
        text.destroy();
        const m = menu({kind: "desktop", iconSize: "large", keptOrder: "modified"});
        compare(m.model.find(i => i.id === "iconSizeMenu").submenu.filter(i => i.checked).map(i => i.id), ["iconSize:large"]);
        compare(m.model.find(i => i.id === "cleanUpByMenu").submenu.filter(i => i.checked).map(i => i.id), ["cleanUpBy:modified", "keepOrder"]);
        compare(m.model.find(i => i.id === "cleanUp").enabled, false, "nothing to align in an order that is kept");
        m.destroy();
        const drive = menu({kind: "volume", singleName: "CLÉ"});
        compare(ids(drive), ["open", "eject"]);
        drive.destroy();
    }
}
