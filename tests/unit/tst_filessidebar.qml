pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// Files' sidebar eject: with the toolbar buttons out of the Tab chain, the keyboard reaches Eject through File > Eject (Ctrl+E)
// and the sidebar item's context menu. Sidebar.ejectRow names the volume the sidebar points at (the row
// the keyboard is on while the sidebar has the focus, else the one whose folder is shown); it is -1 for anything else.
TestCase {
    id: tc

    name: "FilesSidebar"
    width: 400
    height: 600
    visible: true
    when: windowShown

    property var ejected: []
    property var mountedRows: []
    property var menus: []

    ListModel {
        id: placesItem

        property string current: "file:///media/usb"

        ListElement {
            section: "favorites"
            name: "Home"
            url: "file:///home/u"
            iconName: "home"
            kind: "folder"
            mounted: true
            ejectable: false
            unmountable: false
            locked: false
            busy: false
            tag: ""
            tagColor: -1
            unavailable: false
        }

        ListElement {
            section: "locations"
            name: "USB"
            url: "file:///media/usb"
            iconName: "drive-external"
            kind: "volume"
            mounted: true
            ejectable: true
            unmountable: false
            locked: false
            busy: false
            tag: ""
            tagColor: -1
            unavailable: false
        }

        ListElement {
            section: "locations"
            name: "Busy disk"
            url: "file:///media/busy"
            iconName: "drive-external"
            kind: "volume"
            mounted: true
            ejectable: true
            unmountable: false
            locked: false
            busy: true
            tag: ""
            tagColor: -1
            unavailable: false
        }

        // Last here so the rows above keep their numbers (first in the real sidebar).
        ListElement {
            section: "favorites"
            name: "Applications"
            url: "grassfield-apps:/"
            iconName: "apps"
            kind: "applications"
            mounted: true
            ejectable: false
            unmountable: false
            locked: false
            busy: false
            tag: ""
            tagColor: -1
            unavailable: false
        }

        ListElement {
            section: "recents"
            name: "Recents"
            url: "grassfield-recents:/"
            iconName: "clock"
            kind: "recents"
            mounted: true
            ejectable: false
            unmountable: false
            locked: false
            busy: false
            tag: ""
            tagColor: -1
            unavailable: false
        }

        // A folder the user added to Favorites (row 5; PlacesModel lists them after the standard places).
        ListElement {
            section: "favorites"
            name: "Projects"
            url: "file:///home/u/Projects"
            iconName: "folder"
            kind: "pinned"
            mounted: true
            ejectable: false
            unmountable: false
            locked: false
            busy: false
            tag: ""
            tagColor: -1
            unavailable: false
        }

        // An internal disk's volume: unmounted, never ejected (row 6).
        ListElement {
            section: "locations"
            name: "Data"
            url: "file:///run/media/u/Data"
            iconName: "drive-internal"
            kind: "volume"
            mounted: true
            ejectable: false
            unmountable: true
            locked: false
            busy: false
            tag: ""
            tagColor: -1
            unavailable: false
        }

        // An encrypted volume nobody unlocked (row 7).
        ListElement {
            section: "locations"
            name: "Vault"
            url: ""
            iconName: "drive-external"
            kind: "volume"
            mounted: false
            ejectable: false
            unmountable: false
            locked: true
            busy: false
            tag: ""
            tagColor: -1
            unavailable: false
        }

        // A phone (row 8): opened by a click, and nothing is dropped on its top, where there are only its memories.
        ListElement {
            section: "locations"
            name: "Pixel 7"
            url: "mtp:/Pixel 7"
            iconName: "phone"
            kind: "phone"
            mounted: true
            ejectable: false
            unmountable: false
            locked: false
            busy: false
            tag: ""
            tagColor: -1
            unavailable: false
        }

        property int firstPinnedRow: 5
        property int pinnedCount: 1

        function rowForUrl(url): int {
            for (let i = 0; i < placesItem.count; i++) {
                if (String(placesItem.get(i).url) === String(url))
                    return i;
            }
            return -1;
        }
        function eject(row: int): void {
            tc.ejected = tc.ejected.concat([row]);
        }
        function mount(row: int): void {
            tc.mountedRows = tc.mountedRows.concat([row]);
        }
    }

    QtObject {
        id: fakeApp

        property var places: placesItem
        property var hiddenTags: []
        // Favorites editing, recorded.
        property var added: []
        property var removed: []
        property var moved: []
        // A drop at a gap also names the place to fall back to (items with no folder go into it) and the sidebar's token.
        property var lastFallback: ""
        property string lastToken: ""
        signal sidebarDropFallback(string token, var urls, url destination)
        function addToSidebar(urls: var, position: int, fallback: url, token: string): void {
            fakeApp.added = fakeApp.added.concat([{urls: urls.map(u => String(u)), position: position}]);
            fakeApp.lastFallback = String(fallback);
            fakeApp.lastToken = token;
        }
        function removeFromSidebar(url: url): void {
            fakeApp.removed = fakeApp.removed.concat([String(url)]);
        }
        function moveInSidebar(url: url, position: int): void {
            fakeApp.moved = fakeApp.moved.concat([{url: String(url), position: position}]);
        }
    }

    QtObject {
        id: fakeTab

        property var url: "file:///media/usb"
        // An Open or Save panel's tab has one (the sidebar edits nothing there).
        property var chooser: null
        property var win: QtObject {
            property var menuLayer: QtObject {
                function open(items, x, y, cb, back, flag): void {
                    tc.menus = tc.menus.concat([{items: items, cb: cb, keyboard: flag}]);
                }
            }
            property var manager: QtObject {
                property var windows: []
                function newWindow(url, tab): void {
                    fakeTab.win.manager.windows = fakeTab.win.manager.windows.concat([String(url)]);
                }
            }
            property var tabs: []
            function newTab(url, restore): void {
                fakeTab.win.tabs = fakeTab.win.tabs.concat([String(url)]);
            }
        }
        property var drops: []
        function dropUrls(urls, destination, model): void {
            fakeTab.drops = fakeTab.drops.concat([String(destination)]);
        }
        property var navigated: []
        function navigate(url, record): void {
            fakeTab.navigated = fakeTab.navigated.concat([String(url)]);
        }
        // BrowserTab's spring state, set by the test: the target that waits and whether its delay runs.
        property bool springWaiting: false
        property url springTarget
        property var hovered: []
        function springHover(url): void {
            fakeTab.hovered = fakeTab.hovered.concat([String(url)]);
        }
        function springLeave(url): void {
        }
    }

    // A drag from elsewhere (Drag.Internal: delivered within this window, like the system drag reaches the DropAreas).
    Item {
        id: incoming
        width: 4
        height: 4
        z: 10
        Drag.keys: ["text/uri-list"]
        Drag.mimeData: {"text/uri-list": "file:///home/u/New"}
        Drag.dragType: Drag.Internal
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
        Drag.hotSpot.x: 2
        Drag.hotSpot.y: 2
    }

    Sidebar {
        id: sidebar

        width: 200
        height: 520
        app: fakeApp
        tab: fakeTab
    }

    function init() {
        tc.ejected = [];
        tc.mountedRows = [];
        tc.menus = [];
        fakeTab.url = "file:///media/usb";
        tc.forceActiveFocus();
        sidebar.keyRow = -1;
        tryCompare(sidebar, "ejectRow", 1);
    }

    // The sidebar edge to edge in Mist (cahier des charges § 6.3, docs/design-system.md section 12.9; ADR-0068 lot 4), also in an
    // Open or Save panel (topInset 0 there, no capsule): from the sidebar slot's left, top and bottom edges, no corner of its own,
    // and the rows inside it, the window's inset from its edges as before.
    function test_theSidebarRunsEdgeToEdgeAndTheRowsStayInsideIt() {
        const inset = Tokens.windowSidebarPanelInset;
        let panel = null;
        let list = null;
        const stack = [sidebar];
        while (stack.length > 0) {
            const it = stack.shift();
            if (String(it).indexOf("SidebarPanel") === 0)
                panel = it;
            if (it.Accessible && it.Accessible.name === "Sidebar" && it.contentY !== undefined)
                list = it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        verify(panel !== null, "the sidebar");
        verify(list !== null, "the list");
        compare(panel.x, 0);
        compare(panel.y, 0);
        compare(panel.height, sidebar.height);
        compare(panel.width, sidebar.width);
        compare(panel.radius, 0, "the window's corners clip it");
        const at = list.mapToItem(sidebar, 0, 0);
        verify(at.y >= inset + Tokens.spacingSm, "the first row starts inside the sidebar, not on its edge: " + at.y);
        verify(at.x >= inset, "the window's inset from the left edge");
        verify(at.y + list.height <= panel.y + panel.height - inset, "the window's inset from the bottom edge");
    }

    // Grassfield's symbols, not the installed icon theme's (UI audit of 2026-12-12, T3): each row draws the model's symbol name
    // with Grassfield.Ui's Icon from branding/icons/symbolic, and Eject is the set's own eject symbol.
    function test_theRowsWearGrassfieldsSymbols() {
        const glyphs = [];
        let ejectGlyph = null;
        const stack = [sidebar];
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.directory !== undefined && it.followsText !== undefined && it.name !== undefined) {
                if (it.name === "eject")
                    ejectGlyph = it;
                else if (it.name !== "" && it.visible)
                    glyphs.push(it);
            }
            verify(!(it.tint !== undefined && it.name !== undefined && String(it.name).endsWith("-symbolic")), "no theme icon: " + it.name);
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        const names = glyphs.map(g => g.name);
        for (const n of ["home", "drive-external", "apps", "clock", "folder", "lock"])
            verify(names.indexOf(n) >= 0, n + " drawn: " + names);
        for (const g of glyphs) {
            verify(String(g.directory).endsWith("/icons/"), "the shared set: " + g.directory);
            verify(g.followsText, "a place's symbol follows Text Size with its name: " + g.name);
            // A state's sign beside the name is the eject symbol's size.
            compare(g.size, g.name === "lock" ? Tokens.filesSidebarEjectSize : Tokens.filesSidebarIconSize);
        }
        verify(ejectGlyph !== null, "Eject draws the set's eject symbol");
        verify(!ejectGlyph.followsText, "inside the eject button's fixed box");
        compare(ejectGlyph.size, Tokens.filesSidebarEjectSize);
    }

    function test_theVolumeShownIsTheEjectTarget() {
        compare(sidebar.ejectRow, 1);
        verify(sidebar.eject());
        compare(tc.ejected, [1]);
    }

    function test_aFolderBusyOrUnknownRowIsNoTarget() {
        fakeTab.url = "file:///home/u";
        tryCompare(sidebar, "ejectRow", -1);
        verify(!sidebar.eject());
        fakeTab.url = "file:///media/busy";
        tryCompare(sidebar, "ejectRow", -1);
        verify(!sidebar.eject());
        compare(tc.ejected, [], "nothing was ejected");
    }

    function test_theKeyboardRowWinsWhileTheSidebarHasTheFocus() {
        fakeTab.url = "file:///home/u";
        sidebar.forceActiveFocus();
        sidebar.keyRow = 1;
        tryCompare(sidebar, "ejectRow", 1);
        sidebar.keyRow = 0;
        tryCompare(sidebar, "ejectRow", -1);
        sidebar.keyRow = 2;
        tryCompare(sidebar, "ejectRow", -1, 1000, "a busy volume is not ejected twice");
    }

    // The ring stands outside its row: nothing above the row may cut it (R-6.13.9), on the first row as on the others.
    function test_theRingOfTheKeyboardIsWhole() {
        const list = tc.findList(sidebar);
        list.forceActiveFocus(Qt.TabFocusReason);
        sidebar.keyRow = 0;
        const row = findChild(list.itemAtIndex(0), "filesSidebarRow");
        verify(row);
        const out = Tokens.controlFocusOutline + Tokens.controlFocusGap;
        for (let above = row.parent; above; above = above.parent) {
            if (!above.clip)
                continue;
            const at = row.mapToItem(above, -out, -out);
            verify(at.x >= 0 && at.y >= 0, "cut at " + at.x + ", " + at.y);
            verify(at.x + row.width + 2 * out <= above.width, "cut on the right");
        }
    }

    // The context menu of an ejectable volume row offers Eject, and it ejects that row.
    function test_contextMenuOfAVolumeRowOffersEject() {
        // The row of "USB": click it with the right button through the list item.
        const listView = findList(sidebar);
        verify(listView !== null);
        const item = listView.itemAtIndex(1);
        verify(item !== null);
        mouseClick(item, 20, item.height / 2, Qt.RightButton);
        compare(tc.menus.length, 1);
        compare(tc.menus[0].items.map(i => i.text), ["Eject"]);
        tc.menus[0].cb("eject");
        compare(tc.ejected, [1]);
        // A busy volume row has no menu.
        mouseClick(listView.itemAtIndex(2), 20, 8, Qt.RightButton);
        compare(tc.menus.length, 1);
    }

    // Any mounted volume but the system's can be unmounted (R-6.13.11), by the same paths: its menu, File > Unmount and Ctrl+E. It
    // has no eject button: it does not leave its drive.
    function test_anInternalVolumeIsUnmounted() {
        fakeTab.url = "file:///run/media/u/Data";
        tryCompare(sidebar, "ejectRow", 6);
        verify(sidebar.ejectUnmounts, "the File menu says Unmount");
        const listView = findList(sidebar);
        const item = listView.itemAtIndex(6);
        verify(item !== null);
        mouseClick(item, 20, item.height / 2, Qt.RightButton);
        compare(tc.menus.length, 1);
        compare(tc.menus[0].items.map(i => i.text), ["Unmount"]);
        tc.menus[0].cb("eject");
        compare(tc.ejected, [6]);
        fakeTab.url = "file:///media/usb";
        tryCompare(sidebar, "ejectRow", 1);
        verify(!sidebar.ejectUnmounts, "a stick is ejected");
    }

    // A locked volume has its place, a sign and a name, and asks for its password on a click or from its menu (R-6.13.11, R-8.4).
    function test_aLockedVolumeIsShownAndUnlocked() {
        const listView = findList(sidebar);
        const item = listView.itemAtIndex(7);
        verify(item !== null);
        compare(item.Accessible.name, "Vault, locked");
        verify(findChild(item, "lockGlyph").visible);
        verify(!findChild(listView.itemAtIndex(6), "lockGlyph").visible, "only a locked one");
        mouseClick(item, 20, item.height / 2);
        compare(tc.mountedRows, [7]);
        mouseClick(item, 20, item.height / 2, Qt.RightButton);
        compare(tc.menus.length, 1);
        compare(tc.menus[0].items.map(i => i.text), ["Unlock…"]);
        tc.menus[0].cb("unlock");
        compare(tc.mountedRows, [7, 7]);
    }

    // The spring delay of a place under a resting drag shows as the horizon line filling along the place's bottom (owner
    // decision Q-53, docs/design-system.md section 12.19); only on the place that waits, a still full line under Reduce Motion.
    function test_theSpringWaitIsTheHorizonLine() {
        const listView = findList(sidebar);
        const home = listView.itemAtIndex(0);
        const other = listView.itemAtIndex(1);
        const lineOf = item => findChild(item, "springLine");
        verify(lineOf(home) !== null, "every place can show the wait");
        verify(!lineOf(home).visible, "no line while nothing waits");
        fakeTab.springTarget = "file:///home/u";
        fakeTab.springWaiting = true;
        verify(lineOf(home).visible && lineOf(home).waiting, "Home waits to open");
        verify(!lineOf(other).visible, "only the place that waits");
        tryVerify(() => lineOf(home).filled > 0.5, Tokens.dropSpringDelay * 2, "the line fills over drop.springDelay");
        compare(lineOf(home).waitDuration, Tokens.dropSpringDelay);
        fakeTab.springWaiting = false;
        verify(!lineOf(home).visible, "gone when the delay ends");
        Appearance.reduceMotion = true;
        fakeTab.springWaiting = true;
        compare(lineOf(home).filled, 1, "a still full line under Reduce Motion");
        fakeTab.springWaiting = false;
        Appearance.reduceMotion = false;
        fakeTab.springTarget = "";
    }

    // Recents takes no drop and does not spring open (Finder); a folder place takes the drag and springs.
    function test_recentsTakesNoDrop() {
        const listView = findList(sidebar);
        verify(listView !== null);
        fakeTab.hovered = [];
        for (const row of [{index: 4, accepted: false}, {index: 8, accepted: false}, {index: 0, accepted: true}]) {
            const item = listView.itemAtIndex(row.index);
            verify(item !== null);
            const p = item.mapToItem(tc, item.width / 2, item.height / 2);
            incoming.x = p.x - 2;
            incoming.y = p.y - 2;
            incoming.Drag.active = true;
            incoming.y += 1;
            wait(20);
            if (row.accepted)
                verify(incoming.Drag.target !== null, "Home takes the drag");
            else
                compare(incoming.Drag.target, null, "Recents and a phone take no drag");
            if (!row.accepted)
                compare(incoming.Drag.drop(), Qt.IgnoreAction);
            incoming.Drag.active = false;
        }
        compare(fakeTab.hovered, ["file:///home/u"], "only Home sprang");
    }

    // A phone opens with a click, and has nothing to eject (docs/specs/files.md, Phones).
    function test_aPhoneOpensAndIsNotEjected() {
        const listView = findList(sidebar);
        const item = listView.itemAtIndex(8);
        verify(item !== null);
        fakeTab.navigated = [];
        mouseClick(item, 20, item.height / 2);
        compare(fakeTab.navigated.map(u => decodeURI(u)), ["mtp:/Pixel 7"]);
        compare(tc.mountedRows, []);
        mouseClick(item, 20, item.height / 2, Qt.RightButton);
        compare(tc.menus, [], "nothing to eject, nor to remove");
    }

    // The Applications place (kind "applications") is an ordinary place to the sidebar: a click opens its location in the tab
    // (a new tab and Back/Forward are the tab's, as for a folder); it has no eject menu.
    function test_applicationsPlaceOpensItsLocation() {
        const listView = findList(sidebar);
        verify(listView !== null);
        const item = listView.itemAtIndex(3);
        verify(item !== null);
        fakeTab.navigated = [];
        mouseClick(item, 20, item.height / 2);
        compare(fakeTab.navigated, ["grassfield-apps:/"]);
        mouseClick(item, 20, item.height / 2, Qt.RightButton);
        compare(tc.menus.length, 1, "the Favorites place menu");
        compare(tc.menus[0].items.filter(i => i.text).map(i => i.text), ["Open in New Tab", "Open in New Window", "Open Beside", "Remove from Sidebar"], "no Eject on a place that cannot be ejected");
    }

    // A standard folder whose disk does not answer is listed, dimmed (PlacesModel's "unavailable"; re-review of 24bdf58,
    // MINOR 4).
    function test_anUnavailablePlaceIsDimmed() {
        const listView = findList(sidebar);
        verify(listView !== null);
        compare(listView.itemAtIndex(0).opacity, 1);
        placesItem.setProperty(0, "unavailable", true);
        tryCompare(listView.itemAtIndex(0), "opacity", Tokens.materialDisabledOpacity);
        placesItem.setProperty(0, "unavailable", false);
        tryCompare(listView.itemAtIndex(0), "opacity", 1);
    }

    // Favorites editing (FP-27; owner report 2026-11-07: "there is no way to pin a folder in the sidebar, neither with right-click
    // nor by drag and drop"). A Favorites folder place's menu: Open in New Tab, Open in New Window and Remove from Sidebar, for a folder of the
    // user's and a standard one alike (FilesApp hides a standard place); the Menu key opens the keyboard row's menu.
    function test_aFavoritesPlaceMenuRemovesItFromTheSidebar() {
        const listView = findList(sidebar);
        fakeApp.removed = [];
        fakeTab.win.tabs = [];
        for (const row of [5, 0]) {
            tc.menus = [];
            const item = listView.itemAtIndex(row);
            mouseClick(item, 20, item.height / 2, Qt.RightButton);
            compare(tc.menus.length, 1, "row " + row + " has a menu");
            compare(tc.menus[0].items.filter(i => i.text).map(i => i.text), ["Open in New Tab", "Open in New Window", "Open Beside", "Remove from Sidebar"]);
            tc.menus[0].cb("unlist");
        }
        compare(fakeApp.removed, ["file:///home/u/Projects", "file:///home/u"]);
        tc.menus[0].cb("newTab");
        compare(fakeTab.win.tabs, ["file:///home/u"]);
        tc.menus[0].cb("newWindow");
        compare(fakeTab.win.manager.windows, ["file:///home/u"]);
        // The keyboard: the Menu key on the row the keyboard is on.
        tc.menus = [];
        sidebar.forceActiveFocus();
        listView.forceActiveFocus();
        sidebar.keyRow = 5;
        keyClick(Qt.Key_Menu);
        compare(tc.menus.length, 1, "the Menu key opens the row's menu");
        verify(tc.menus[0].keyboard, "opened for the keyboard (its first row selected)");
        compare(tc.menus[0].items.filter(i => i.text).map(i => i.text), ["Open in New Tab", "Open in New Window", "Open Beside", "Remove from Sidebar"]);
        // A panel's sidebar edits nothing.
        tc.menus = [];
        fakeTab.chooser = {filter: {}};
        mouseClick(listView.itemAtIndex(5), 20, 8, Qt.RightButton);
        compare(tc.menus.length, 0, "no menu in an Open or Save panel");
        fakeTab.chooser = null;
    }

    // A drag at the edge of a Favorites row shows the insertion line and a drop there adds the items to the user's folders at
    // that position (FilesApp keeps the folders); in the middle of a place the items go into it, as before. The drag is
    // tracked by the rows' drop areas for real; an internal drag carries no URLs, so the drop's items are handed to the row
    // as its onDropped hands a system drag's (PlaceRow.dropItems).
    function test_aDropBetweenFavoritesRowsAddsToTheSidebar() {
        const listView = findList(sidebar);
        fakeApp.added = [];
        fakeTab.drops = [];
        const dragTo = (row, y) => {
            const item = listView.itemAtIndex(row);
            const p = item.mapToItem(tc, item.width / 2, y);
            incoming.x = p.x - 2;
            incoming.y = p.y - 2;
            incoming.Drag.active = true;
            incoming.y += 0.5;
            wait(20);
        };
        const items = ["file:///home/u/New"];
        const pinned = listView.itemAtIndex(5);
        dragTo(5, pinned.height - 3);
        compare(sidebar.insertGap, 1, "the bottom edge of the user's first folder: after it");
        const line = findLine();
        verify(line !== null && line.visible, "the insertion line shows");
        fuzzyCompare(line.y + line.height / 2, pinned.y + pinned.height, 0.5, "under the user's first folder");
        verify(pinned.dropItems(items));
        incoming.Drag.active = false;
        compare(fakeApp.added, [{urls: items, position: 1}]);
        compare(fakeApp.lastFallback, "file:///home/u/Projects", "items with no folder would go into Projects itself");
        compare(sidebar.insertGap, -1, "the line goes with the drop");
        verify(!line.visible);
        dragTo(5, 3);
        compare(sidebar.insertGap, 0, "its top edge: before it");
        verify(pinned.dropItems(items));
        incoming.Drag.active = false;
        dragTo(0, 3);
        compare(sidebar.insertGap, 0, "a standard place's edge: before the user's folders");
        incoming.Drag.active = false;
        sidebar.insertGap = -1;
        dragTo(0, pinned.height / 2);
        compare(sidebar.insertGap, -1, "the middle of a place: into it");
        verify(listView.itemAtIndex(0).dropItems(items));
        incoming.Drag.active = false;
        compare(fakeTab.drops, ["file:///home/u"], "the items went into Home");
        compare(fakeApp.added.length, 2);
        // A panel's sidebar takes no insertion.
        fakeTab.chooser = {filter: {}};
        dragTo(5, pinned.height - 3);
        compare(sidebar.insertGap, -1);
        incoming.Drag.active = false;
        fakeTab.chooser = null;
    }

    // A folder of the user's drags: dropped at another gap it moves there, released out of the sidebar it leaves Favorites
    // (the Finder's drag out); the folder itself is untouched.
    function test_aFolderOfTheUsersMovesAndDragsOut() {
        const listView = findList(sidebar);
        fakeApp.moved = [];
        fakeApp.removed = [];
        const pinned = listView.itemAtIndex(5);
        const start = pinned.mapToItem(tc, 40, pinned.height / 2);
        // To the top edge of Home (gap 0: before the user's folders).
        const home = listView.itemAtIndex(0);
        const to = home.mapToItem(tc, 40, 3);
        // The pointer moves in steps, the event loop turning between them (an internal drag reaches the drop areas then).
        const dragAlong = (from, dx, dy) => {
            mousePress(tc, from.x, from.y);
            for (let i = 1; i <= 8; i++) {
                mouseMove(tc, from.x + dx * i / 8, from.y + dy * i / 8);
                wait(10);
            }
            mouseRelease(tc, from.x + dx, from.y + dy);
        };
        dragAlong(start, 0, to.y - start.y);
        compare(fakeApp.moved, [{url: "file:///home/u/Projects", position: 0}]);
        compare(fakeApp.removed, [], "a move is no removal");
        // Out of the sidebar (to its right).
        dragAlong(start, 320, 0);
        compare(fakeApp.removed, ["file:///home/u/Projects"]);
        // A standard place does not drag.
        fakeApp.removed = [];
        dragAlong(home.mapToItem(tc, 40, home.height / 2), 320, 0);
        compare(fakeApp.removed, []);
    }

    // Integrator review, L4: items with no folder among them dropped at the edge of a place go into that place (FilesApp answers
    // with sidebarDropFallback for the token this sidebar sent); an answer for another sidebar's token is not this one's.
    function test_anEdgeDropWithNoFolderGoesIntoThePlace() {
        const listView = findList(sidebar);
        fakeTab.drops = [];
        const home = listView.itemAtIndex(0);
        const p = home.mapToItem(tc, home.width / 2, 3);
        incoming.x = p.x - 2;
        incoming.y = p.y - 2;
        incoming.Drag.active = true;
        incoming.y += 0.5;
        wait(20);
        compare(sidebar.insertGap, 0, "Home's top edge is a gap");
        verify(home.dropItems(["file:///home/u/note.txt"]));
        incoming.Drag.active = false;
        compare(fakeApp.lastFallback, "file:///home/u", "Home is the place to fall back to");
        verify(fakeApp.lastToken !== "", "with this sidebar's token");
        fakeApp.sidebarDropFallback("another-sidebar", ["file:///home/u/note.txt"], "file:///home/u");
        compare(fakeTab.drops, [], "another sidebar's answer is ignored");
        fakeApp.sidebarDropFallback(fakeApp.lastToken, ["file:///home/u/note.txt"], "file:///home/u");
        compare(fakeTab.drops, ["file:///home/u"], "the items go into Home, as a drop in its middle");
        fakeApp.sidebarDropFallback(fakeApp.lastToken, ["file:///home/u/note.txt"], "file:///home/u");
        compare(fakeTab.drops, ["file:///home/u"], "once");
    }

    // Integrator re-review of 771cbddc, L1: a second edge drop made before the first one's folder check returns keeps the first
    // drop's answer valid; each answer goes to its own drop, in whatever order they come.
    function test_twoQuickEdgeDropsEachGetTheirAnswer() {
        const listView = findList(sidebar);
        fakeTab.drops = [];
        const dropAtTopOf = row => {
            const item = listView.itemAtIndex(row);
            const p = item.mapToItem(tc, item.width / 2, 3);
            incoming.x = p.x - 2;
            incoming.y = p.y - 2;
            incoming.Drag.active = true;
            incoming.y += 0.5;
            wait(20);
            verify(item.dropItems(["file:///home/u/" + row + ".txt"]));
            incoming.Drag.active = false;
            return fakeApp.lastToken;
        };
        const first = dropAtTopOf(0);
        const second = dropAtTopOf(5);
        verify(first !== second, "one token per drop");
        // The second answer comes first, then the first one: both drops are moved, each into its own place.
        fakeApp.sidebarDropFallback(second, ["file:///home/u/5.txt"], "file:///home/u/Projects");
        fakeApp.sidebarDropFallback(first, ["file:///home/u/0.txt"], "file:///home/u");
        compare(fakeTab.drops, ["file:///home/u/Projects", "file:///home/u"]);
        fakeApp.sidebarDropFallback(first, ["file:///home/u/0.txt"], "file:///home/u");
        compare(fakeTab.drops.length, 2, "each answer is taken once");
    }

    // The insertion line (a Rectangle with lineY in the list's content).
    function findLine(): var {
        const stack = [findList(sidebar).contentItem];
        while (stack.length) {
            const it = stack.pop();
            if (it.lineY !== undefined)
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }

    function findList(item: Item): var {
        const stack = [item];
        while (stack.length) {
            const it = stack.pop();
            if (it.itemAtIndex !== undefined && it.count !== undefined)
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }
}
