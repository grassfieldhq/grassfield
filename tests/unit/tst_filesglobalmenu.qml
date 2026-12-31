pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../../apps/files/qml"

// The global menu's Customize Folder item follows the selection (apps/files/qml/GlobalMenu.qml customizeEnabled): going
// from one file to one folder (the number of selected items stays 1) must enable it. The old binding depended on `count`
// and an untracked function and stayed stale. The tab and window items (docs/specs/files.md "Tabs and windows") follow
// the window, its tabs and the closed-tab stack; Sort By shows the shown folder's own arrangement.
TestCase {
    id: test
    name: "FilesGlobalMenu"
    when: windowShown

    QtObject {
        id: folderItem
        property int selectedCount: 0
        property var dirs: ({})
        property var rows: []
        signal selectionChanged
        function selectedRows(): var {
            return folderItem.rows;
        }
        function isDirAt(row: int): bool {
            return folderItem.dirs[row] === true;
        }
        function glanceList(): var {
            const urls = selectedUrls();
            return urls.length === 0 ? {} : {urls: urls, places: urls, current: 0, several: urls.length > 1, total: urls.length};
        }
        function selectedUrls(): var {
            return folderItem.rows.map(r => "file:///sandbox/item" + r);
        }
        function nameAt(row: int): string {
            return "item" + row;
        }
        property bool isTrash: false
        property bool isApplications: false
        property bool writable: true
        property bool isSearch: false
    }

    QtObject {
        id: fakeApp
        property int folderStyleRevision: 0
        property int tagRevision: 0
        // Everything the menu binds to, so that a real binding error is never hidden among fixture warnings (GF-073).
        property bool canUndo: false
        property var templates: []
        property bool canRedo: false
        property bool canPaste: false
        property bool galleryInfo: false
        property bool sortDescending: false
        property bool foldersFirst: true
        property bool showHidden: false
        property bool devSession: false
        property bool tabBarShown: false
        property bool sidebarShown: true
        property bool pathBarShown: false
        property bool statusBarShown: false
        property url newWindowUrl: "file:///sandbox"
        property var places: ({trashEmpty: true})
        function folderStyleUnavailable(urls: var): string {
            return "";
        }
        property int factsRevision: 0
        function factsOf(target: url, stamp: string): var {
            return [];
        }
        function tagsUnavailable(urls: var): string {
            return "";
        }
        function colorTagStates(urls: var): var {
            return [];
        }
        // The Go menu (FP-75): no recent folder, no shortcut of its own; no alias selected.
        property var recentFolders: []
        function placeShortcut(kind: string, target: url): string {
            return "";
        }
        property var links: []
        // The files José can read, and the ones she was asked about.
        property var readable: []
        property var askedAbout: []
        function askJose(target: url): void {
            fakeApp.askedAbout = fakeApp.askedAbout.concat([String(target)]);
        }
        function linkTarget(target: url): url {
            return fakeApp.links.includes(String(target)) ? "file:///sandbox/original" : "";
        }
        // Applications that could open the files: always one, so that only the menu's own rule can empty the list.
        property bool archivesAsFolders: false
        property bool showsGit: true
        property bool hasGit: true
        // The folder of the selected archive ("": it is no archive).
        property string archive: ""
        function archiveFolder(url: url): url {
            return fakeApp.archive;
        }
        function itemOf(folder: url): url {
            return folder;
        }
        function applicationsFor(urls: var): var {
            return [{storageId: "editor", name: "Editor"}];
        }
    }

    QtObject {
        id: fakeManager
        property var closedTabs: []
        property var windows: [fakeWin]
        property int reopened: 0
        property int merged: 0
        function reopenClosedTab(win: var): void {
            fakeManager.reopened++;
        }
        function mergeAllWindows(win: var): void {
            fakeManager.merged++;
        }
    }

    QtObject {
        id: fakeWin
        property var app: fakeApp
        property var manager: fakeManager
        property bool tabBarVisible: false
        property var tab: ({canBack: false, canForward: false, segments: [], sortKey: 2, sortDescending: true, groupBy: 8, selection: () => [], joseTarget: f => fakeApp.readable.includes(f.selectedUrls()[0]) ? f.selectedUrls()[0] : "", pickedFolders: () => folderItem.rows.every(r => folderItem.isDirAt(r)) ? folderItem.selectedUrls() : [],
            listShown: false, iconsShown: true, canEnlargeIcons: true, canReduceIcons: true, listColumns: [{id: "tags"}], listColumnChoices: [{id: "size", text: "Size"}, {id: "tags", text: "Tags"}],
            toggleListColumn: id => fakeWin.toggled = id, resetListColumns: () => fakeWin.toggled = "default"})
        property string toggled: ""
        property var folder: folderItem
        property var tabs: []
        property int currentIndex: 0
        // Two folders (BrowserWindow.facing).
        property var facing: null
        property var asked: []
        function toggleTwoFolders(): void {
            fakeWin.asked = fakeWin.asked.concat(["two"]);
        }
        function compareShown(): void {
            fakeWin.asked = fakeWin.asked.concat(["compare"]);
        }
        function findDuplicates(): void {
            fakeWin.asked = fakeWin.asked.concat(["duplicates"]);
        }
        function goToOtherFolder(): void {
            fakeWin.asked = fakeWin.asked.concat(["other"]);
        }
        property bool canEject: false
        property bool ejectUnmounts: false
        property int ejected: 0
        function ejectVolume(): bool {
            fakeWin.ejected++;
            return true;
        }
        // BrowserWindow.menuName: the name shortened in its middle (here: a marker).
        function menuName(name: string): string {
            return "<" + name + ">";
        }
    }

    Component {
        id: menuComponent

        GlobalMenu {
            win: fakeWin
        }
    }

    function select(rows, dirs) {
        // The model changes the rows first, then the count (NOTIFY), like FolderModel.
        folderItem.dirs = dirs;
        folderItem.rows = rows;
        folderItem.selectedCount = rows.length;
        folderItem.selectionChanged();
    }

    function test_customizeFollowsTheSelection() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        compare(bar.customizeEnabled, false, "nothing selected");
        select([0], {0: false});
        compare(bar.customizeEnabled, false, "one file");
        // One file -> one folder: selectedCount stays 1.
        folderItem.dirs = {1: true};
        folderItem.rows = [1];
        folderItem.selectedCount = 0;
        folderItem.selectedCount = 1;
        compare(bar.customizeEnabled, true, "one folder");
        select([2, 3], {2: true, 3: false});
        compare(bar.customizeEnabled, false, "a folder and a file");
        select([2, 4], {2: true, 4: true});
        compare(bar.customizeEnabled, true, "two folders");
        select([], {});
        compare(bar.customizeEnabled, false, "nothing again");
    }

    // Ask José… follows it too, from one single item to the next: on for a file she can read, and about that one.
    function test_askJoseFollowsTheSelection() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        fakeApp.readable = ["file:///sandbox/item1", "file:///sandbox/item3"];
        fakeApp.askedAbout = [];
        const ask = findItem(bar, "Ask José…", true);
        verify(ask !== null, "the Ask José… item");
        const pick = rows => {
            folderItem.rows = rows;
            folderItem.selectedCount = 0;
            folderItem.selectedCount = rows.length;
        };
        compare(ask.enabled, false, "nothing selected");
        pick([0]);
        compare(ask.enabled, false, "a file she cannot read");
        pick([1]);
        compare(ask.enabled, true, "one she can");
        pick([3]);
        ask.triggered();
        compare(fakeApp.askedAbout, ["file:///sandbox/item3"], "about the one that is selected now");
        pick([2]);
        compare(ask.enabled, false, "from it to one she cannot read");
        pick([1, 3]);
        compare(ask.enabled, false, "two files");
        pick([]);
        fakeApp.readable = [];
    }

    // Show Original follows the selection from one single item to the next (the number of selected items stays 1): on for a link,
    // off for a file and for several items.
    function test_showOriginalFollowsTheSelection() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        fakeApp.links = ["file:///sandbox/item1"];
        const original = findItem(bar, "Show Original");
        verify(original !== null, "the Show Original item");
        const pick = rows => {
            // The model's NOTIFY fires on every change of the selection, also from one item to another one.
            folderItem.rows = rows;
            folderItem.selectedCount = 0;
            folderItem.selectedCount = rows.length;
        };
        pick([0]);
        compare(original.enabled, false, "a file");
        pick([1]);
        compare(original.enabled, true, "then a link");
        pick([0]);
        compare(original.enabled, false, "then a file again");
        pick([0, 1]);
        compare(original.enabled, false, "two items");
        pick([]);
        compare(original.enabled, false, "nothing");
        fakeApp.links = [];
    }

    // The Applications location: the items are applications, not files. Open With offers nothing (a desktop entry is not a file to
    // open with another application) and Glance is off, in a folder of files both are there.
    function test_applicationsOffersNoOpenWithAndNoGlance() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        select([0], {0: false});
        compare(bar.inApplications, false);
        compare(bar.openWithApps.length, 1, "a file of a folder has Open With");
        folderItem.isApplications = true;
        compare(bar.inApplications, true);
        compare(bar.openWithApps.length, 0, "no Open With in Applications");
        const glance = findItem(bar, "Glance");
        verify(glance !== null, "the Glance item is found");
        compare(glance.enabled, false, "no Glance in Applications");
        folderItem.isApplications = false;
        compare(glance.enabled, true, "Glance in a folder of files");
    }

    // Open With > Other… (ADR-0035 5c-1): for files, whatever the applications for them; it asks the tab for the Choose
    // Application panel. Not for a folder, not in Applications.
    // File > Quick Actions: the selected pictures', as in the item menu (BrowserTab.quickActions).
    function test_quickActions() {
        const tab = fakeWin.tab;
        const ran = [];
        fakeWin.tab = Object.assign({}, tab, {
            quickActionItems: (f, withFolder) => (f.selectedUrls().includes("file:///sandbox/item3") ? [{id: "rotateLeft", text: "Rotate Left"}, {id: "rotateRight", text: "Rotate Right"}, {separator: true}] : []).concat(withFolder ? [{id: "actionsFolder", text: "Open Actions Folder"}] : []),
            runAction: (id, f) => ran.push(id)
        });
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        const menu = findMenu(bar, "Quick Actions");
        verify(menu !== null);
        select([0], {0: false});
        compare(Array.from(menu.items).map(i => i.text), ["Open Actions Folder"], "where the person's own go is always there");
        // One item to one item: the count stays 1.
        folderItem.rows = [3];
        folderItem.selectedCount = 0;
        folderItem.selectedCount = 1;
        verify(menu.enabled);
        compare(Array.from(menu.items).map(i => i.text), ["Rotate Left", "Rotate Right", "", "Open Actions Folder"]);
        verify(menu.items[2].separator);
        findAny(bar, "Rotate Right").triggered();
        compare(ran, ["rotateRight"]);
        select([], {});
        verify(menu.enabled);
        findAny(bar, "Open Actions Folder").triggered();
        compare(ran, ["rotateRight", "actionsFolder"]);
        fakeWin.tab = tab;
    }

    // File > Open as Folder, for one archive; Expand when opening it shows what it holds.
    function test_anArchive() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        select([0], {0: false});
        verify(!findAny(bar, "Open as Folder").enabled);
        fakeApp.archive = "zip:/docs/Trip.zip";
        verify(findAny(bar, "Open as Folder").enabled);
        select([0], {0: true});
        verify(!findAny(bar, "Open as Folder").enabled, "a folder");
        select([0], {0: false});
        fakeApp.archivesAsFolders = true;
        verify(findAny(bar, "Expand").enabled);
        fakeApp.archivesAsFolders = false;
        fakeApp.archive = "";
    }

    // View > Two Folders and Go > Other Folder.
    function test_twoFolders() {
        fakeWin.asked = [];
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        const two = findAny(bar, "Two Folders");
        const other = findAny(bar, "Other Folder");
        verify(two.enabled && !two.checked && !other.enabled, "one folder");
        fakeWin.facing = {};
        verify(two.checked && other.enabled);
        two.triggered();
        other.triggered();
        compare(fakeWin.asked, ["two", "other"]);
        verify(two.checked, "the mark says what is shown");
        fakeWin.facing = null;
        verify(!two.checked && !other.enabled);
        // View > Compare Folders…: two folders shown, or two selected.
        fakeWin.facing = {};
        const comparison = findAny(bar, "Compare Folders…");
        verify(comparison.enabled);
        comparison.triggered();
        compare(fakeWin.asked, ["two", "other", "compare"]);
        fakeWin.facing = null;
        verify(!comparison.enabled);
        test.select([1, 2], {1: true, 2: true});
        verify(comparison.enabled);
        test.select([1, 2], {1: true});
        verify(!comparison.enabled, "a folder and a file");
        test.select([], {});
    }

    // View > Find Duplicates…: in the folder shown, whatever is selected; not in the Trash.
    function test_findDuplicates() {
        const bar = createTemporaryObject(menuComponent, test);
        const item = findAny(bar, "Find Duplicates…");
        fakeWin.asked = [];
        verify(item.enabled);
        item.triggered();
        compare(fakeWin.asked, ["duplicates"]);
        folderItem.isTrash = true;
        verify(!item.enabled);
        folderItem.isTrash = false;
        verify(item.enabled);
    }

    // Edit > Copy and Move to the Other Folder; File > Open Beside.
    function test_betweenTwoFolders() {
        const tab = fakeWin.tab;
        const ran = [];
        fakeWin.tab = Object.assign({}, tab, {otherFolder: null, itemsEditable: m => m.writable, sendSelection: move => ran.push(move), runAction: id => ran.push(id)});
        const bar = createTemporaryObject(menuComponent, test);
        const copy = findAny(bar, "Copy to the Other Folder");
        const move = findAny(bar, "Move to the Other Folder");
        const beside = findAny(bar, "Open Beside");
        select([1], {1: true});
        verify(!copy.enabled && !move.enabled, "one folder, or one that takes nothing");
        verify(beside.enabled);
        fakeWin.tab = Object.assign({}, fakeWin.tab, {otherFolder: folderItem});
        verify(copy.enabled && move.enabled);
        folderItem.writable = false;
        verify(copy.enabled && !move.enabled, "what can't leave its folder is copied");
        folderItem.writable = true;
        verify(move.enabled);
        copy.triggered();
        move.triggered();
        beside.triggered();
        compare(ran, [false, true, "beside"]);
        select([], {});
        verify(!copy.enabled && !move.enabled && !beside.enabled);
        fakeWin.tab = tab;
    }

    // File > Open in New Tab and Open in New Window, for one folder; File > New File, an empty file and the person's templates.
    function test_newWindowAndNewFile() {
        const tab = fakeWin.tab;
        const ran = [];
        fakeWin.tab = Object.assign({}, tab, {
            targetFolder: folderItem,
            newFileItems: () => [{id: "newFile:", text: "Text File"}, {separator: true}].concat(fakeApp.templates.map(t => ({id: "newFile:" + t.file, text: t.name}))),
            runAction: (id, f) => ran.push([id, f])
        });
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        const inTab = findAny(bar, "Open in New Tab");
        const inWindow = findAny(bar, "Open in New Window");
        select([], {});
        verify(!inTab.enabled && !inWindow.enabled, "nothing selected");
        select([0], {0: false});
        verify(!inWindow.enabled, "a file");
        folderItem.dirs = {1: true};
        folderItem.rows = [1];
        folderItem.selectedCount = 0;
        folderItem.selectedCount = 1;
        verify(inTab.enabled && inWindow.enabled, "one folder");
        select([1, 2], {1: true, 2: true});
        verify(!inTab.enabled && !inWindow.enabled, "two folders");
        select([1], {1: true});
        inTab.triggered();
        inWindow.triggered();
        const menu = findMenu(bar, "New File");
        verify(menu !== null && menu.enabled);
        compare(Array.from(menu.items).map(i => i.separator ? "-" : i.text), ["Text File", "-"]);
        fakeApp.templates = [{file: "Letter & Co.odt", name: "Letter & Co"}];
        compare(Array.from(menu.items).map(i => i.separator ? "-" : i.text), ["Text File", "-", "Letter && Co"], "read again when the templates change");
        findAny(bar, "Letter && Co").triggered();
        compare(ran.map(r => r[0]), ["newTab", "newWindow", "newFile:Letter & Co.odt"]);
        folderItem.writable = false;
        verify(!menu.enabled, "a folder that can't be written in");
        folderItem.writable = true;
        fakeApp.templates = [];
        select([], {});
        fakeWin.tab = tab;
    }

    function test_openWithOther() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        select([0], {0: false});
        compare(bar.openWithFiles, true, "a file");
        const other = findAny(bar, "Other…");
        verify(other !== null, "Open With has Other…");
        // The type's applications, a separator, Other….
        const menu = findMenu(bar, "Open With");
        verify(menu !== null, "the Open With menu");
        compare(Array.from(menu.items).filter(i => i.visible).map(i => i.separator ? "-" : i.text), ["Editor", "-", "Other…"]);
        const asked = [];
        const tab = fakeWin.tab;
        fakeWin.tab = Object.assign({}, tab, {
            runAction: (id, f) => asked.push(id)
        });
        other.triggered();
        fakeWin.tab = tab;
        compare(asked, ["openWithOther"]);
        select([0], {0: true});
        compare(bar.openWithFiles, false, "a folder");
        select([0], {0: false});
        folderItem.isApplications = true;
        compare(bar.openWithFiles, false, "Applications");
        folderItem.isApplications = false;
        folderItem.isTrash = true;
        compare(bar.openWithFiles, false, "the Trash");
        folderItem.isTrash = false;
        select([], {});
        compare(bar.openWithFiles, false, "nothing selected");
    }

    // The menu titled `title` below `item`.
    function findMenu(item: var, title: string): var {
        const stack = [item];
        const seen = [];
        while (stack.length > 0 && seen.length < 2000) {
            const it = stack.pop();
            if (it === null || it === undefined || seen.indexOf(it) >= 0)
                continue;
            seen.push(it);
            if (it.title === title && it.items !== undefined)
                return it;
            for (const list of [it.menus, it.items, it.data]) {
                if (list !== undefined && list !== null && list.length !== undefined) {
                    for (let i = 0; i < list.length; i++)
                        stack.push(list[i]);
                }
            }
            if (it.subMenu !== undefined)
                stack.push(it.subMenu);
        }
        return null;
    }

    // Any menu item (with or without a shortcut) whose text is `text`, below `item`, submenus included.
    function findAny(item: var, text: string): var {
        const stack = [item];
        const seen = [];
        while (stack.length > 0 && seen.length < 2000) {
            const it = stack.pop();
            if (it === null || it === undefined || seen.indexOf(it) >= 0)
                continue;
            seen.push(it);
            if (it.text === text && it.triggered !== undefined)
                return it;
            for (const list of [it.menus, it.items, it.data]) {
                if (list !== undefined && list !== null && list.length !== undefined) {
                    for (let i = 0; i < list.length; i++)
                        stack.push(list[i]);
                }
            }
            if (it.subMenu !== undefined)
                stack.push(it.subMenu);
        }
        return null;
    }

    // The menu item whose text starts with `prefix`, below `item`: through the menus' `menus` and `items` (the items hold their
    // menu, so every object is visited once).
    // `bare`: an item without a shortcut.
    function findItem(item: var, prefix: string, bare: var): var {
        const stack = [item];
        const seen = [];
        while (stack.length > 0 && seen.length < 2000) {
            const it = stack.pop();
            if (it === null || it === undefined || seen.indexOf(it) >= 0)
                continue;
            seen.push(it);
            if ((bare === true || it.shortcut !== undefined) && it.text !== undefined && String(it.text).startsWith(prefix))
                return it;
            for (const list of [it.menus, it.items]) {
                if (list !== undefined && list !== null && list.length !== undefined) {
                    for (let i = 0; i < list.length; i++)
                        stack.push(list[i]);
                }
            }
        }
        return null;
    }

    // File > Eject (Ctrl+E) follows the window's canEject and ejects through the window: the keyboard path to the sidebar's
    // eject button, which is out of the Tab chain.
    function test_fileMenuHasEject() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        let item = null;
        const file = bar.menus[0];
        for (let i = 0; i < file.items.length; i++) {
            if (file.items[i].text === "Eject")
                item = file.items[i];
        }
        verify(item !== null, "File has an Eject item");
        compare(item.shortcut.toString(), "Ctrl+E");
        compare(item.enabled, false, "nothing to eject");
        fakeWin.canEject = true;
        compare(item.enabled, true);
        item.triggered();
        compare(fakeWin.ejected, 1);
        fakeWin.ejectUnmounts = true;
        compare(item.text, "Unmount", "a volume that does not leave its drive");
        fakeWin.ejectUnmounts = false;
        fakeWin.canEject = false;
    }

    // File > New Terminal at Folder (owner report 2026-11-22): Ctrl+Alt+T, live where the tab has a folder on this computer to
    // open (BrowserTab.terminalTarget), and it opens through the tab.
    function test_fileMenuNewTerminalAtFolder() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        const before = fakeWin.tab;
        let target = "";
        let opened = 0;
        fakeWin.tab = Object.assign({}, before, {terminalTarget: m => target, openTerminal: m => opened++});
        const entry = test.item(bar.menus[0], "Open Terminal Here");
        verify(entry !== null, "File has New Terminal at Folder");
        compare(entry.shortcut.toString(), "Ctrl+Alt+T");
        compare(entry.enabled, false, "no folder on this computer to open");
        target = "file:///sandbox";
        fakeWin.tab = Object.assign({}, fakeWin.tab);
        compare(entry.enabled, true);
        entry.triggered();
        compare(opened, 1);
        fakeWin.tab = before;
    }

    function item(menu: var, text: string): var {
        for (let i = 0; i < menu.items.length; i++) {
            if (menu.items[i].text === text)
                return menu.items[i];
        }
        return null;
    }

    function test_tabAndWindowItems() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        const file = bar.menus[0];
        const view = bar.menus[2];
        const reopen = test.item(file, "Reopen Closed Tab");
        verify(reopen !== null);
        compare(reopen.shortcut.toString(), "Ctrl+Alt+Shift+T");
        compare(reopen.enabled, false, "no closed tab");
        fakeManager.closedTabs = [{url: "file:///sandbox/a"}];
        compare(reopen.enabled, true);
        reopen.triggered();
        compare(fakeManager.reopened, 1);
        fakeManager.closedTabs = [];

        const bar1 = test.item(view, "Show Tab Bar");
        verify(bar1 !== null, "Show Tab Bar while the bar is hidden");
        compare(bar1.shortcut.toString(), "Ctrl+Shift+T");
        fakeWin.tabBarVisible = true;
        verify(test.item(view, "Hide Tab Bar") !== null, "Hide Tab Bar while it shows");
        fakeWin.tabBarVisible = false;

        const merge = test.item(view, "Merge All Windows");
        verify(merge !== null);
        compare(merge.enabled, false, "one window");
        fakeManager.windows = [fakeWin, fakeApp];
        compare(merge.enabled, true);
        merge.triggered();
        compare(fakeManager.merged, 1);
        fakeManager.windows = [fakeWin];
        compare(test.item(view, "Move Tab to New Window").enabled, false, "one tab");
        compare(test.item(file, "Close Window").visible, true, "one tab: Close Window is the Cmd-W item");
    }

    // View > Show/Hide Sidebar, Path Bar and Status Bar (decision F-11: the bars hidden, the sidebar shown by default).
    function test_barItems() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        const view = bar.menus[2];
        const sidebar = test.item(view, "Hide Sidebar");
        verify(sidebar !== null);
        compare(sidebar.shortcut.toString(), "Ctrl+Meta+S");
        sidebar.triggered();
        compare(fakeApp.sidebarShown, false);
        verify(test.item(view, "Show Sidebar") !== null);
        fakeApp.sidebarShown = true;

        const path = test.item(view, "Show Path Bar");
        verify(path !== null);
        compare(path.shortcut.toString(), "Ctrl+Alt+P");
        path.triggered();
        compare(fakeApp.pathBarShown, true);
        verify(test.item(view, "Hide Path Bar") !== null);
        fakeApp.pathBarShown = false;

        const status = test.item(view, "Show Status Bar");
        verify(status !== null);
        compare(status.shortcut.toString(), "Ctrl+/");
        status.triggered();
        compare(fakeApp.statusBarShown, true);
        fakeApp.statusBarShown = false;
    }

    // Use Groups and Group By check the tab's grouping (the shown folder's own); Sort By lists the Finder's keys.
    function test_groupByFollowsTheTab() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        const view = bar.menus[2];
        const use = test.item(view, "Use Groups");
        verify(use !== null);
        compare(use.shortcut.toString(), "Ctrl+Meta+0");
        compare(use.checked, true, "the tab groups");
        const group = bar.groupMenu;
        const titles = [];
        let checked = "";
        for (let i = 0; i < group.items.length; i++) {
            titles.push(group.items[i].text);
            if (group.items[i].checked)
                checked = group.items[i].text;
        }
        compare(titles, ["None", "Name", "Kind", "App", "Date Last Opened", "Date Modified", "Date Created", "Size", "Tags"]);
        compare(checked, "Tags");
        const sorts = [];
        for (let i = 0; i < bar.sortMenu.items.length; i++)
            sorts.push(bar.sortMenu.items[i].text);
        compare(sorts.slice(0, 8), ["Name", "Kind", "App", "Date Last Opened", "Date Modified", "Date Created", "Size", "Tags"]);
    }

    // Sort By checks the tab's arrangement (the shown folder's own), not a global setting.
    function test_sortByFollowsTheTab() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        const sort = bar.sortMenu;
        verify(sort !== null);
        let checked = [];
        for (let i = 0; i < sort.items.length; i++) {
            if (sort.items[i].checked)
                checked.push(sort.items[i].text);
        }
        compare(checked.indexOf("Date Modified") >= 0, true, "the tab sorts by date");
        compare(checked.indexOf("Descending") >= 0, true, "descending");
        compare(checked.indexOf("Name") >= 0, false);
    }

    // An item's name in a label (Edit > Copy “name”, File > Compress “name”) goes through the window's menuName, which shortens
    // a long one in its middle: the menu bar draws the label it is sent as it is (owner report 2026-11-07).
    // View > List Columns (files.md F4): in the list view only, the shown columns checked.
    function test_listColumns() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar !== null);
        const menu = bar.listColumnsMenu;
        compare(menu.title, "List Columns");
        compare(menu.enabled, false, "another view");
        fakeWin.tab = Object.assign({}, fakeWin.tab, {listShown: true});
        compare(menu.enabled, true);
        const items = Array.from(menu.items);
        compare(items.filter(i => i.checkable).map(i => i.text + ":" + i.checked), ["Size:false", "Tags:true"]);
        items[0].triggered();
        compare(fakeWin.toggled, "size");
        items[items.length - 1].triggered();
        compare(fakeWin.toggled, "default");
        fakeWin.tab = Object.assign({}, fakeWin.tab, {listShown: false});
    }

    function test_theNameInALabelIsTheShortenedOne() {
        const bar = createTemporaryObject(menuComponent, test);
        verify(bar);
        select([3], {});
        compare(bar.firstName, "<item3>");
        select([1, 2], {});
        compare(bar.firstName, "");
        select([], {});
    }
}
