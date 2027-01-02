pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Nav.js" as Nav
import "PanelLogic.js" as PanelLogic
import "TagColors.js" as TagColors
import "TabsLogic.js" as TabsLogic

// A Files window: sidebar, toolbar (back/forward, title, view switcher, Action menu, search), tab bar
// (from two tabs), the current tab's view, path bar and status bar. Keyboard shortcuts follow the
// habits kept from the file manager people know, with Ctrl as the command key.
Window {
    id: browserWin
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(browserWin, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    required property var app
    // Main.qml: the windows, closed tabs and moves of tabs between windows.
    required property var manager
    required property url startUrl
    // A tab of another window that this window takes as its first tab (Move Tab to New Window, a tab dragged out).
    property var adoptTab: null
    // The tabs of a window of last time ({url, view}), the `startIndex`th shown (Main.qml restoreWindow).
    property var startTabs: []
    property int startIndex: 0
    property int startFacing: -1
    // Every tab left for another window: closing then remembers no tab (Reopen Closed Tab).
    property bool emptied: false

    property var tabs: []
    property int currentIndex: 0
    readonly property var tab: browserWin.tabs.length > 0 ? browserWin.tabs[Math.min(browserWin.currentIndex, browserWin.tabs.length - 1)] : null
    readonly property var folder: browserWin.tab ? browserWin.tab.activeFolder : null
    readonly property alias menuLayer: menuLayer
    // Where this window's tabs live (Main.qml moves a tab into another window's host).
    readonly property alias tabHost: tabHostItem
    readonly property bool tabBarVisible: TabsLogic.barVisible(browserWin.app.tabBarShown, browserWin.tabs.length)
    // How far a preview pane's fill reaches up behind the toolbar (to the top of the window); not past the tab
    // bar, a search's rows or a banner.
    readonly property real previewExtension: browserWin.tabBarVisible || scopeBar.visible || banner.visible ? 0 : tabHostItem.y
    // The view switcher folds into its pop-up where the whole one would leave the title less than its room (measured with the whole switcher,
    // so folding cannot unfold it again). The search field counts at the width it takes, open or folded: opening it never folds a switcher
    // that has its room (VQ-097; the UI audit of 2026-12-12).
    readonly property bool compactViews: {
        const field = searchCapsule.expanded ? Tokens.filesSearchWidth : Tokens.toolbarGroupButtonWidth;
        const trailing = viewSwitcher.fullWidth + Tokens.filesGroupButtonWidth + tagsGroup.implicitWidth + field + 4 * Tokens.spacingSm;
        const room = toolbar.width - toolbar.titleStart - Tokens.windowItemsGap - trailing - toolbar.contentEnd;
        return room < (searchCapsule.expanded ? browserWin.searchTitleRoom : Math.min(titleMetrics.advanceWidth, Tokens.filesToolbarTitleMinWidth));
    }
    // The room the open search field and the title share right of back and forward, with the view switcher as it is, and Tags and Action
    // or without them (UI audit 2026-11-05 U11).
    function searchRoom(withTags: bool): real {
        const others = (browserWin.compactViews ? Tokens.filesViewPopupWidth : viewSwitcher.fullWidth) + Tokens.filesGroupButtonWidth + 2 * Tokens.spacingSm + (withTags ? tagsGroup.implicitWidth + Tokens.spacingSm : 0);
        return toolbar.width - toolbar.titleStart - Tokens.windowItemsGap - others - toolbar.contentEnd;
    }
    // The title's room beside a search's field while there is room for both.
    readonly property real searchTitleRoom: Math.min(titleMetrics.advanceWidth, Math.max(Tokens.filesToolbarTitleMinWidth, toolbar.width / 3))
    // Tags and Action yield first where the open search field would otherwise be narrower than its own width (U11).
    readonly property bool toolbarTagsShown: !searchCapsule.expanded || browserWin.searchRoom(true) - browserWin.searchTitleRoom >= Tokens.filesSearchWidth
    property string notice: ""
    // ADR-0015: the window draws its own chrome; the apps' tagger (apps/windowchrome.h) names its role for the
    // compositor, whose plugin then draws no titlebar on it.
    property string gfChromeRole: "browser"
    // What this window shows, read when Connect asks (apps/shownwindows.h): a folder on the disk; the Trash, a search or a server
    // mean nothing on another computer.
    readonly property url gfShows: browserWin.tab && String(browserWin.tab.url).startsWith("file:") ? browserWin.tab.url : ""
    property string bannerText: ""
    // What the banner is about when it could be told who has it open ("" otherwise): it offers Used By….
    property url bannerItem
    // The registrar is there: the window exports its menus to the global menu bar (GlobalMenu.qml).
    readonly property bool globalMenu: browserWin.manager.globalMenu

    title: browserWin.tab ? browserWin.tab.title : qsTr("Files")
    width: Tokens.filesWindowWidth
    height: Tokens.filesWindowHeight
    minimumWidth: Tokens.filesWindowMinWidth
    minimumHeight: Tokens.filesWindowMinHeight
    color: Appearance.colors.windowBackground
    visible: true

    onClosing: {
        if (!browserWin.emptied) {
            for (let i = 0; i < browserWin.tabs.length; i++)
                browserWin.manager.rememberClosedTab(browserWin.tabs[i]);
        }
        browserWin.keepSize();
        browserWin.manager.forgetWindow(browserWin);
        Qt.callLater(browserWin.destroy);
    }

    Component.onCompleted: {
        browserWin.manager.registerWindow(browserWin);
        if (browserWin.adoptTab)
            browserWin.adopt(browserWin.adoptTab, 0);
        else if (browserWin.startTabs.length > 0)
            browserWin.openTabs(browserWin.startTabs, browserWin.startIndex, browserWin.startFacing);
        else
            browserWin.newTab(browserWin.startUrl, null);
    }

    // What the next start needs to open this window again (WindowsMemory.qml), null once its tabs went to another one.
    readonly property var kept: browserWin.tabs.length === 0 ? null : {
        width: browserWin.ownSize.width,
        height: browserWin.ownSize.height,
        current: browserWin.tabs.indexOf(browserWin.tab),
        facing: browserWin.facing ? browserWin.tabs.indexOf(browserWin.facing) : -1,
        tabs: browserWin.tabs.map(t => ({url: String(t.place), view: t.viewMode}))
    }

    // The size the person gave this window, kept for the next one (ADR-0026 part 1) and for this one when it comes back (ADR-0086 B); a
    // zoomed, full-screen or tiled window's never is. FilesApp asks the session which it is: Hyprland tells every window that it is
    // maximized, so `visibility` says nothing. Empty until it has one: the window then comes back at the usual size.
    property size ownSize: Qt.size(0, 0)
    function keepSize(): void {
        const size = Qt.size(browserWin.width, browserWin.height);
        browserWin.app.rememberWindowSize(size.width, size.height, () => {
            if (browserWin)
                browserWin.ownSize = size;
        });
    }

    onWidthChanged: sizeTimer.restart()
    onHeightChanged: sizeTimer.restart()

    Timer {
        id: sizeTimer
        interval: Tokens.filesWindowSizeDelay
        onTriggered: browserWin.keepSize()
    }

    // Tabs -----------------------------------------------------------------------------------

    // A new tab at the end of the bar (Finder); `restore`: a closed tab's snapshot (Reopen Closed Tab).
    function newTab(url: url, restore: var): void {
        const t = browserWin.manager.tabComponent.createObject(tabHostItem, {app: browserWin.app, win: browserWin, startUrl: url, tabId: browserWin.manager.nextTabId(), restore: restore ? restore : null});
        if (!t)
            return;
        const list = browserWin.tabs.slice();
        list.push(t);
        browserWin.tabs = list;
        browserWin.currentIndex = list.length - 1;
        browserWin.focusTabLater();
    }

    // The tabs of last time, the `index`th shown. The others wait to be shown before they list their folder: no server is asked for a tab
    // that nobody looks at. `facing`: the one shown beside it, -1 for one folder.
    function openTabs(list: var, index: int, facing: int): void {
        const made = [];
        for (let i = 0; i < list.length; i++) {
            const restore = {url: list[i].url, history: [list[i].url], historyIndex: 0, viewMode: list[i].view, sortKey: browserWin.app.sortKey,
                             sortDescending: browserWin.app.sortDescending};
            const t = browserWin.manager.tabComponent.createObject(tabHostItem, {app: browserWin.app, win: browserWin, startUrl: list[i].url, tabId: browserWin.manager.nextTabId(), restore: restore,
                                                                                asleep: i !== index});
            if (t)
                made.push(t);
        }
        browserWin.currentIndex = Math.max(0, Math.min(index, made.length - 1));
        browserWin.tabs = made;
        if (facing >= 0 && facing < made.length && facing !== browserWin.currentIndex)
            browserWin.pair = [browserWin.tab, made[facing]];
        browserWin.focusTabLater();
    }

    onTabChanged: {
        if (browserWin.tab)
            browserWin.tab.wake();
    }

    // Two folders (docs/specs/files.md, "Two folders"; R-6.13.13): two tabs of this window shown face to face, in any order here; empty
    // with one folder. Another tab hides them both until one of them is shown again.
    property var pair: []
    // F3 made one of them: it goes when F3 shows one folder again.
    property bool pairMade: false
    readonly property var panes: TabsLogic.panes(browserWin.pair, browserWin.tabs)
    // The one shown beside the current tab, which has the keyboard and the toolbar.
    readonly property var facing: browserWin.tab !== null && browserWin.panes.includes(browserWin.tab) ? browserWin.panes.find(t => t !== browserWin.tab) : null
    // The scopes of a search and what it lacks stay while the other folder has the keyboard: nothing moves under the pointer.
    readonly property var searchTab: browserWin.facing !== null && browserWin.facing.fileSearch && browserWin.tab !== null && !browserWin.tab.fileSearch ? browserWin.facing : browserWin.tab

    onFacingChanged: {
        if (browserWin.facing)
            browserWin.facing.wake();
    }

    // The keyboard goes into the other folder (a click, Tab): it is the current one.
    Connections {
        target: browserWin.facing
        function onActiveFocusChanged(): void {
            const other = browserWin.facing;
            if (other?.activeFocus === true)
                browserWin.currentIndex = browserWin.tabs.indexOf(other);
        }
    }

    // View > Two Folders (F3): the folder shown opens a second time beside itself, or the one with the keyboard stays alone.
    function toggleTwoFolders(): void {
        const other = browserWin.facing;
        if (other) {
            const made = browserWin.pairMade;
            browserWin.leavePair(other);
            if (made)
                browserWin.closeTab(browserWin.tabs.indexOf(other));
            return;
        }
        const first = browserWin.tab;
        if (first)
            browserWin.makeBeside(first.place, first.fileSearch ? null : first.snapshot());
    }

    // A new tab at the right of the current one, beside it; it gets the keyboard.
    function makeBeside(url: url, restore: var): void {
        const first = browserWin.tab;
        const at = browserWin.currentIndex + 1;
        browserWin.newTab(url, restore);
        browserWin.moveTab(browserWin.currentIndex, at);
        browserWin.pair = [first, browserWin.tab];
        browserWin.pairMade = true;
    }

    // A folder's menu > Open Beside: in the other folder, made when there is none. The keyboard stays where it is.
    function openBeside(url: url): void {
        if (browserWin.facing) {
            browserWin.facing.navigate(url, true);
            return;
        }
        browserWin.makeBeside(url, null);
        browserWin.goToOtherFolder();
    }

    // A tab of the bar beside the current one.
    function showBeside(tab: var): void {
        if (!tab || tab === browserWin.tab || tab === browserWin.facing)
            return;
        browserWin.pairMade = false;
        browserWin.pair = [browserWin.tab, tab];
    }

    // Go > Other Folder (F6).
    function goToOtherFolder(): void {
        if (browserWin.facing)
            browserWin.selectTab(browserWin.tabs.indexOf(browserWin.facing));
    }

    function focusTabLater(): void {
        Qt.callLater(() => {
            if (browserWin.tab)
                browserWin.tab.focusView();
        });
    }

    function closeTab(index: int): void {
        if (index < 0 || index >= browserWin.tabs.length)
            return;
        if (browserWin.tabs.length <= 1) {
            browserWin.close();
            return;
        }
        const list = browserWin.tabs.slice();
        const t = list.splice(index, 1)[0];
        // One of two folders closed: the other one stays shown.
        const stays = t === browserWin.tab ? browserWin.facing : null;
        browserWin.manager.rememberClosedTab(t);
        browserWin.leavePair(t);
        browserWin.currentIndex = stays ? list.indexOf(stays) : TabsLogic.indexAfterClose(browserWin.currentIndex, index, browserWin.tabs.length);
        browserWin.tabs = list;
        t.destroy();
        browserWin.focusTabLater();
    }

    function leavePair(tab: var): void {
        if (!browserWin.pair.includes(tab))
            return;
        browserWin.pair = [];
        browserWin.pairMade = false;
    }

    function closeOtherTabs(keep: var): void {
        const others = browserWin.tabs.filter(t => t !== keep);
        for (let i = 0; i < others.length; i++)
            browserWin.closeTab(browserWin.tabs.indexOf(others[i]));
    }

    // A tab of another window (or of this one) placed at `index` (-1: the end) and shown.
    function adopt(tab: var, index: int): void {
        const list = browserWin.tabs.filter(t => t !== tab);
        const at = index < 0 || index > list.length ? list.length : index;
        list.splice(at, 0, tab);
        browserWin.app.reparent(tab, tabHostItem);
        tab.parent = tabHostItem;
        tab.win = browserWin;
        browserWin.tabs = list;
        browserWin.currentIndex = at;
        browserWin.focusTabLater();
    }

    // Takes `tab` out of this window without closing it (it moves to another window); the window closes when it was
    // the last one.
    function detach(tab: var): void {
        const index = browserWin.tabs.indexOf(tab);
        if (index < 0)
            return;
        const list = browserWin.tabs.slice();
        list.splice(index, 1);
        if (list.length === 0) {
            browserWin.emptied = true;
            browserWin.tabs = list;
            Qt.callLater(browserWin.close);
            return;
        }
        browserWin.leavePair(tab);
        browserWin.currentIndex = TabsLogic.indexAfterClose(browserWin.currentIndex, index, browserWin.tabs.length);
        browserWin.tabs = list;
    }

    // A tab dragged along this window's own bar.
    function moveTab(from: int, to: int): void {
        if (from < 0 || from >= browserWin.tabs.length || from === to)
            return;
        const current = browserWin.tab;
        browserWin.tabs = TabsLogic.moved(browserWin.tabs, from, to);
        browserWin.currentIndex = Math.max(0, browserWin.tabs.indexOf(current));
    }

    function selectTab(index: int): void {
        if (browserWin.tabs.length === 0)
            return;
        browserWin.currentIndex = (index + browserWin.tabs.length) % browserWin.tabs.length;
        browserWin.tab.focusView();
    }

    // Dialogs --------------------------------------------------------------------------------

    Component {
        id: cardComponent
        CardWindow {}
    }

    Component {
        id: compareComponent
        CompareWindow {}
    }

    // View > Compare Folders… (Shift+F3): the two folders shown, or the two selected ones (docs/specs/files.md, "Comparing two folders").
    function compareShown(): void {
        const picked = browserWin.tab?.pickedFolders() ?? [];
        if (picked.length === 2)
            browserWin.compareFolders(picked[0], picked[1]);
        else if (browserWin.panes.length === 2)
            browserWin.compareFolders(browserWin.panes[0].targetFolder.url, browserWin.panes[1].targetFolder.url);
        else
            browserWin.showNotice(qsTr("Show two folders, or select two, to compare them."));
    }
    function compareFolders(left: url, right: url): void {
        const why = browserWin.app.compareRefusal(left, right);
        if (why !== "")
            browserWin.showNotice(why);
        else
            browserWin.openOwnWindow(compareComponent, {app: browserWin.app, browser: browserWin, comparison: browserWin.app.compareFolders(left, right)});
    }

    Component {
        id: duplicatesComponent
        DuplicatesWindow {}
    }

    // View > Find Duplicates…: in the folders selected, or in the folder shown (docs/specs/files.md, "Finding duplicates").
    function findDuplicates(): void {
        const m = browserWin.tab?.activeFolder;
        const rows = m ? m.selectedRows() : [];
        const folders = rows.length > 0 && rows.every(r => m.isDirAt(r)) ? m.selectedUrls() : browserWin.tab?.targetFolder ? [browserWin.tab.targetFolder.url] : [];
        const why = browserWin.app.duplicatesRefusal(folders);
        if (why !== "")
            browserWin.showNotice(why);
        else
            browserWin.openOwnWindow(duplicatesComponent, {app: browserWin.app, browser: browserWin, duplicates: browserWin.app.findDuplicates(folders)});
    }

    // An item of a comparison, in the folder it is in on each side: face to face when it is in both.
    function showCompared(left: string, right: string): void {
        const inFolder = (tab, url) => {
            if (url === "")
                return;
            tab.navigate(Qt.url(PanelLogic.parentUrl(url)), true);
            tab.showItems([Qt.url(url)]);
        };
        if (left !== "" && right !== "" && browserWin.facing === null)
            browserWin.makeBeside(Qt.url(PanelLogic.parentUrl(right)), null);
        const sides = browserWin.facing !== null ? browserWin.panes : [browserWin.tab, browserWin.tab];
        inFolder(sides[0], left);
        inFolder(sides[1], right);
        // The keyboard goes where the item is.
        browserWin.selectTab(browserWin.tabs.indexOf(left !== "" ? sides[0] : sides[1]));
        browserWin.requestActivate();
    }

    Component {
        id: customizeComponent
        CustomizeFolderWindow {}
    }

    Component {
        id: versionsComponent
        VersionsWindow {}
    }

    // The windows this window opened for itself and that are still open (Get Info, Customize Folder): its transient
    // children, placed and stacked with it and closed with it.
    property var ownWindows: []
    // One of them is the key window (FilesApp.focusWindow; never `active`: Qt reports a window and its transient children
    // active together, whichever has the keyboard). Qt still counts this window as active then, and the shortcut matcher
    // of QtQuick.Templates, loaded with Grassfield.Ui's controls (GF-085), matches this window's Shortcuts and its global
    // menu's keys on that ground: Ctrl+W typed in Get Info closed this window, and Get Info with it. A key belongs to the
    // key window alone, so this window's keys wait meanwhile (and those windows' own keys wait while this one is
    // the key window: CardWindow, CustomizeFolderWindow).
    readonly property bool childIsKey: browserWin.app.focusWindow !== null && browserWin.app.focusWindow !== undefined && browserWin.ownWindows.indexOf(browserWin.app.focusWindow) >= 0
    // A sheet of this window is up: the window under it takes no key meanwhile (Delete typed on a confirmation's button
    // trashed the selection behind the sheet; audit 2026-11 F1).
    readonly property bool sheetUp: goSheet.shown || confirmSheet.shown || extensionSheet.shown || pictureSheet.shown || compressSheet.shown || saveSheet.shown || renameSheet.shown || usedBySheet.shown || tagsSheet.shown || kioSheets.shownId >= 0
    // This window's Shortcuts and its global menu's keys wait (GlobalMenu.keysHere).
    readonly property bool keysHeld: browserWin.childIsKey || browserWin.sheetUp
    // A text field has the keyboard (a name being edited, the search field): the keys that act on the selection or that
    // edit text are the field's then. Qt's TextInput keeps only some of them for itself: Ctrl+Backspace typed to delete a
    // word moved the item being renamed to the Trash.
    readonly property bool typing: browserWin.activeFocusItem instanceof TextInput || browserWin.activeFocusItem instanceof TextEdit

    function openOwnWindow(component: Component, props: var): var {
        const w = component.createObject(browserWin, Object.assign({transientParent: browserWin}, props));
        if (w) {
            browserWin.ownWindows = browserWin.ownWindows.concat([w]);
            w.closing.connect(() => browserWin.ownWindows = browserWin.ownWindows.filter(o => o !== w));
        }
        return w;
    }

    // Customize Folder for local folder URLs (a window per request, like Get Info).
    function customizeFolders(urls: var, name: string, iconName: string): void {
        if (urls && urls.length > 0)
            browserWin.openOwnWindow(customizeComponent, {app: browserWin.app, urls: urls, folderName: name, iconName: iconName});
    }

    // Previous Versions… of one item (ADR-0104). `info`: FolderModel.info().
    function showVersions(info: var): void {
        const path = info && info.url !== undefined ? browserWin.app.versions.pathOf(info.url) : "";
        if (path !== "")
            browserWin.openOwnWindow(versionsComponent, {app: browserWin.app, path: path, name: info.name, iconName: info.iconName, browser: browserWin}); // raw-name-ok (the window shows it through DisplayName)
    }

    // Shows a file in its folder, selected (a version that came back).
    function revealFile(url: url, folder: url): void {
        browserWin.requestActivate();
        browserWin.tab.navigate(folder, true);
        browserWin.tab.folder.expect(url, false);
    }

    // The card of one item (FolderModel.info) or of several (FolderModel.sharedInfo).
    function showInfo(info: var, follows: bool): var {
        if (info.name === undefined && info.urls === undefined)
            return null;
        return browserWin.openOwnWindow(cardComponent, {app: browserWin.app, info: info, browser: browserWin, follows: follows});
    }

    // The selection card (View > Show Selection Card): one for this window, turned to what is selected in it.
    property var selectionCard: null
    function toggleSelectionCard(): void {
        if (browserWin.selectionCard) {
            browserWin.selectionCard.close();
            return;
        }
        const card = browserWin.tab ? browserWin.showInfo(browserWin.tab.cardInfo(), true) : null;
        if (!card)
            return;
        card.closing.connect(() => browserWin.selectionCard = null);
        browserWin.selectionCard = card;
    }

    function confirm(title: string, message: string, confirmText: string, action: var): void {
        confirmSheet.title = title;
        confirmSheet.message = message;
        confirmSheet.confirmText = confirmText;
        confirmSheet.confirmHandler = () => {
            action();
            return "";
        };
        confirmSheet.focusBack = browserWin.tab ? browserWin.tab.view : null;
        confirmSheet.open();
    }

    function goToFolder(): void {
        goSheet.focusBack = browserWin.tab ? browserWin.tab.view : null;
        goSheet.open();
    }

    function goToStandardFolder(which: string): void {
        const url = browserWin.app.standardFolder(which);
        if (String(url) !== "")
            browserWin.tab.navigate(url, true);
    }

    // Go > Connect to Server… (FP-77): its own window, one per browser window, connected to this window's tab.
    property var connectWindow: null
    function connectToServer(): void {
        if (!browserWin.connectWindow) {
            browserWin.connectWindow = connectComponent.createObject(browserWin, {app: browserWin.app, browser: browserWin});
            if (!browserWin.connectWindow) {
                console.warn("grassfield-files: cannot create Connect to Server:", connectComponent.errorString());
                return;
            }
        }
        browserWin.connectWindow.show();
        browserWin.connectWindow.raise();
        browserWin.connectWindow.requestActivate();
    }

    Component {
        id: connectComponent
        ConnectWindow {}
    }

    // File > New Smart Folder: a new window on a search that asks nothing yet, its field open with the keyboard and a first rule to
    // choose (FolderState says what to do).
    function newSmartFolder(): void {
        const w = browserWin.manager.newWindow(browserWin.app.searchUrl({text: "", folder: "", criteria: [browserWin.app.searchCriterion("kind")]}), null);
        if (w)
            Qt.callLater(w.focusSearch);
    }

    function focusSearch(): void {
        searchCapsule.focusField();
    }

    // A place of the sidebar (Go menu): opened like a sidebar click.
    function openPlace(row: int, url: url, mounted: bool): void {
        sidebar.openRow(row, url, mounted);
    }

    function showNotice(text: string): void {
        browserWin.notice = text;
        noticeTimer.restart();
    }

    // `details`: what the system said of a failure, behind the banner's Show Details.
    property string bannerDetails: ""
    function showBanner(text: string, details: string): void {
        browserWin.bannerText = text;
        browserWin.bannerDetails = details ?? "";
        browserWin.bannerItem = "";
        bannerTimer.restart();
    }

    Timer {
        id: noticeTimer
        interval: Tokens.filesNoticeTimeout
        onTriggered: browserWin.notice = ""
    }

    Timer {
        id: bannerTimer
        interval: Tokens.filesBannerTimeout
        // Only time during which it can be read counts: a window behind another, or on another desktop, keeps it.
        onTriggered: {
            if (browserWin.active)
                browserWin.bannerText = "";
        }
    }

    // App-wide errors show in the window the user last worked in: an action chosen in the global menu runs while the
    // shell's menu holds the keyboard, so no window is active at that moment.
    onActiveChanged: {
        if (browserWin.active) {
            browserWin.manager.lastActiveWindow = browserWin;
            browserWin.localSendShown = browserWin.app.localSendAvailable();
            if (browserWin.bannerText !== "")
                bannerTimer.restart();
        }
    }

    // The toolbar's Share button exists while there is something to share with: a paired device in reach (ADR-0103), or
    // LocalSend (ADR-0045 OC-13), looked up when the window opens and each time it becomes active, so installing or removing
    // it shows on the next visit.
    property bool localSendShown: browserWin.app.localSendAvailable()
    readonly property bool shareShown: browserWin.localSendShown || browserWin.app.connectDevices.length > 0

    // Or the window under the Choose Application panel the user works in (Main.qml; review of step 5c, MINOR 1).
    function showsErrors(): bool {
        const last = browserWin.manager.lastActiveWindow;
        return browserWin.active || last === browserWin || (last && last.transientParent === browserWin);
    }

    Connections {
        target: browserWin.app
        // What an undo took back, in a window that shows none of the folders it changed.
        function onUndone(what: string, folders: var): void {
            if (browserWin.manager.lastActiveWindow !== browserWin)
                return;
            const shown = browserWin.tab ? browserWin.tab.url : "";
            const other = folders.filter(folder => browserWin.app.sameUrl(folder, shown)).length === 0;
            if (other && folders.length > 0)
                browserWin.showNotice(qsTr("Undone in “%1”: %2").arg(DisplayName.text(browserWin.folderName(folders[folders.length - 1]))).arg(what));
        }
        function onNoticed(message: string): void {
            if (browserWin.manager.lastActiveWindow === browserWin)
                browserWin.showNotice(message);
        }
        function onOperationFailed(message: string, details: string): void {
            if (browserWin.showsErrors())
                browserWin.showBanner(message, details);
        }
        // An eject or a removal that failed over an item in use: the same banner, with a button. It stays until it is answered.
        function onInUse(message: string, item: url): void {
            if (!browserWin.showsErrors())
                return;
            browserWin.showBanner(message, browserWin.bannerText === message ? browserWin.bannerDetails : "");
            browserWin.bannerItem = item;
            bannerTimer.stop();
        }
    }

    function folderName(url: url): string {
        const segments = browserWin.app.pathSegments(url);
        return segments.length > 0 ? segments[segments.length - 1].label : String(url);
    }

    // Global menu (T1) ------------------------------------------------------------------------

    // An item's name as the global menu shows it inside a label (Edit > Copy “name”): shortened in its middle to
    // menu.nameMaxWidth in the menus' font, as PopupMenu draws a row's name (MenuItem.name), since the menu bar draws the
    // labels it is sent as they are (owner report 2026-11-07: a long name widened the menu).
    FontMetrics {
        id: menuNameMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyMenuSize
        font.variableAxes: Appearance.axes(Tokens.typographyMenuSize)
        font.weight: Tokens.typographySmallWeight
    }

    function menuName(name: string): string {
        return menuNameMetrics.elidedText(name, Qt.ElideMiddle, Tokens.menuNameMaxWidth);
    }

    Loader {
        active: browserWin.globalMenu
        sourceComponent: GlobalMenu {
            win: browserWin
        }
        // One log line per change (tests/apps/files_registrar.sh reads them: the menu bar exists only while the
        // registrar does).
        onItemChanged: console.info("grassfield: global menu " + (item ? "created" : "destroyed"))
    }

    // Shortcuts ------------------------------------------------------------------------------
    // Every key here except Delete is also the shortcut of a global menu item (GlobalMenu.qml): Qt then hands each
    // press to one of the two, so a Shortcut acts on activatedAmbiguously exactly as on activated. None is live while one
    // of this window's own windows is the key window (childIsKey) or a sheet is up (keysHeld): those keys are theirs. The keys
    // of the selection and of text editing also wait while a text field has the keyboard (typing).

    Shortcut {
        sequence: "Ctrl+T"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.newTab(browserWin.app.newWindowUrl, null)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+W"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.closeTab(browserWin.currentIndex)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Shift+W"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.close()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Alt+W"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.manager.closeAllWindows()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+N"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.manager.newWindow(browserWin.app.newWindowUrl, null)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Shift+T"
        enabled: !browserWin.keysHeld && browserWin.tabs.length <= 1
        onActivated: browserWin.app.tabBarShown = !browserWin.app.tabBarShown
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Alt+Shift+T"
        enabled: !browserWin.keysHeld && browserWin.manager.closedTabs.length > 0
        onActivated: browserWin.manager.reopenClosedTab(browserWin)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequences: ["Ctrl+Tab", "Ctrl+Shift+]"]
        enabled: !browserWin.keysHeld
        onActivated: browserWin.selectTab(browserWin.currentIndex + 1)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequences: ["Ctrl+Shift+Tab", "Ctrl+Shift+["]
        enabled: !browserWin.keysHeld
        onActivated: browserWin.selectTab(browserWin.currentIndex - 1)
        onActivatedAmbiguously: activated()
    }
    // A mouse's side buttons and XF86Back / XF86Forward: Back and Forward over every view and the sidebar.
    HistoryButtons {
        tab: browserWin.tab
        live: !browserWin.keysHeld
    }
    Shortcut {
        sequences: ["Ctrl+[", "Alt+Left"]
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.back()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequences: ["Ctrl+]", "Alt+Right"]
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.forward()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequences: ["Ctrl+Up", "Alt+Up"]
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.up()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequences: ["Ctrl+O", "Ctrl+Down", "Alt+Down"]
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.openSelection()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Backspace"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.trashSelection()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Delete"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: {
            if (!browserWin.folder.isTrash)
                browserWin.tab.trashSelection();
        }
    }
    Shortcut {
        sequence: "F2"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.renameSelection()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+C"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.copySelection(false)
        onActivatedAmbiguously: activated()
    }
    // Cut (owner request 2026-11-07, which wins over the Finder here): Paste then moves the items; Esc or a new Copy cancels.
    Shortcut {
        sequence: "Ctrl+X"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.copySelection(true)
        onActivatedAmbiguously: activated()
    }
    // Two folders: straight into the other one, the clipboard left alone.
    Shortcut {
        sequence: "Shift+F5"
        enabled: !browserWin.keysHeld && !browserWin.typing && browserWin.facing !== null
        onActivated: browserWin.tab.sendSelection(false)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Shift+F6"
        enabled: !browserWin.keysHeld && !browserWin.typing && browserWin.facing !== null
        onActivated: browserWin.tab.sendSelection(true)
        onActivatedAmbiguously: activated()
    }
    // Move Item Here (the Finder's ⌥⌘V): the copied items moved into the shown folder.
    Shortcut {
        sequence: "Ctrl+Alt+V"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.moveHere(null)
        onActivatedAmbiguously: activated()
    }
    // Empty Trash from anywhere (Shift+Cmd+Backspace) and Delete Immediately (Alt+Cmd+Backspace), both confirmed.
    Shortcut {
        sequence: "Ctrl+Shift+Backspace"
        enabled: !browserWin.keysHeld && !browserWin.typing && !browserWin.app.devSession && !browserWin.app.places.trashEmpty
        onActivated: browserWin.tab.emptyTrash()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Alt+Backspace"
        enabled: !browserWin.keysHeld && !browserWin.typing && browserWin.folder !== null && browserWin.folder.selectedCount > 0
        onActivated: browserWin.tab.deleteImmediately()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+V"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.paste(null)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+A"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.folder.selectAll()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+D"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.duplicateSelection()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+I"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.getInfo()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Alt+I"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.toggleSelectionCard()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Shift+N"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.newFolder(null)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Z"
        enabled: !browserWin.keysHeld && !browserWin.typing && browserWin.app.canUndo
        onActivated: browserWin.app.undo()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        // Shift+Cmd+Z only: Cmd+Y is Glance (Finder's Quick Look).
        sequence: "Ctrl+Shift+Z"
        enabled: !browserWin.keysHeld && !browserWin.typing && browserWin.app.canRedo
        onActivated: browserWin.app.redo()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Alt+N"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.newSmartFolder()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: !browserWin.keysHeld
        onActivated: searchCapsule.focusField()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+H"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.app.showHidden = !browserWin.app.showHidden
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequences: ["Ctrl+Shift+G", "Ctrl+L"]
        enabled: !browserWin.keysHeld
        onActivated: browserWin.goToFolder()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Shift+H"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.navigate(Qt.url("file://" + browserWin.app.homePath), true)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Shift+A"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.navigate(browserWin.app.applicationsUrl(), true)
        onActivatedAmbiguously: activated()
    }
    // The Go menu's places (Finder): Desktop, Documents, Downloads, Computer, Network (decision F-1: no Utilities folder).
    Instantiator {
        model: [{keys: "Ctrl+Shift+D", place: "desktop"}, {keys: "Ctrl+Shift+O", place: "documents"}, {keys: "Ctrl+Alt+L", place: "downloads"},
                {keys: "Ctrl+Shift+C", place: "computer"}, {keys: "Ctrl+Shift+K", place: "network"}]

        delegate: Shortcut {
            required property var modelData
            sequence: modelData.keys
            enabled: !browserWin.keysHeld && browserWin.tab !== null
            onActivated: browserWin.goToStandardFolder(modelData.place)
            onActivatedAmbiguously: activated()
        }
    }
    // Show Hidden Files, the other key (the menus show Ctrl+H, the same on every keyboard).
    Shortcut {
        // The dot with Shift, as the layouts name it: ">" on most, ";" on the French one, where Shift types the dot (as FilePanel.qml).
        sequences: ["Ctrl+Shift+.", "Ctrl+>", "Ctrl+Shift+;"]
        enabled: !browserWin.keysHeld
        onActivated: browserWin.app.showHidden = !browserWin.app.showHidden
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+K"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.connectToServer()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        // F5 reads the folder again, whatever is selected: it never leaves the folder.
        sequence: "F5"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.folder.reload()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        // Show Original when one link is selected; otherwise Ctrl+R reloads, as F5.
        sequence: "Ctrl+R"
        enabled: !browserWin.keysHeld
        onActivated: {
            const urls = browserWin.tab.selection();
            if (urls.length === 1 && String(browserWin.app.linkTarget(urls[0])) !== "")
                browserWin.tab.showOriginal();
            else
                browserWin.tab.folder.reload();
        }
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Meta+A"
        enabled: !browserWin.keysHeld && !browserWin.typing && browserWin.folder !== null && browserWin.folder.selectedCount > 0
        onActivated: browserWin.app.makeAlias(browserWin.tab.selection(), browserWin.folder)
        onActivatedAmbiguously: activated()
    }
    // New Terminal at Folder (owner report 2026-11-22): the folder selected, else the folder shown (BrowserTab.terminalTarget).
    Shortcut {
        sequence: "Ctrl+Alt+T"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.openTerminal(null)
        onActivatedAmbiguously: activated()
    }
    // Add to Sidebar (the Finder's ⌃⌘T; FP-27).
    Shortcut {
        sequence: "Ctrl+Meta+T"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.addToSidebar()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Meta+N"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.newFolderWithSelection()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Alt+C"
        enabled: !browserWin.keysHeld && !browserWin.typing && browserWin.folder !== null && browserWin.folder.selectedCount > 0
        onActivated: browserWin.app.copyPaths(browserWin.tab.selection())
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+1"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.setViewModeByNumber(1)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+2"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.setViewModeByNumber(2)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+3"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.setViewModeByNumber(3)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+4"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.setViewModeByNumber(4)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Alt+P"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.app.pathBarShown = !browserWin.app.pathBarShown
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+/"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.app.statusBarShown = !browserWin.app.statusBarShown
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Y"
        enabled: !browserWin.keysHeld && !browserWin.typing
        onActivated: browserWin.tab.toggleGlance()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Shift+F"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.navigate(browserWin.app.recentsUrl(), true)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Meta+0"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.toggleGroups()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "F3"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.toggleTwoFolders()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Shift+F3"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.compareShown()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "F6"
        enabled: !browserWin.keysHeld && browserWin.facing !== null
        onActivated: browserWin.goToOtherFolder()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Meta+S"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.app.sidebarShown = !browserWin.app.sidebarShown
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+Shift+P"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.togglePreview()
        onActivatedAmbiguously: activated()
    }
    // The icon view's size. The plus sign needs Shift on many layouts: the key without it counts too.
    Shortcut {
        sequences: ["Ctrl++", "Ctrl+="]
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.zoomIcons(1)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+-"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.zoomIcons(-1)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+0"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.tab.resetIconSize()
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+,"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.manager.openSettings(browserWin)
        onActivatedAmbiguously: activated()
    }
    Shortcut {
        sequence: "Ctrl+J"
        enabled: !browserWin.keysHeld
        onActivated: browserWin.toggleViewOptions(Qt.ShortcutFocusReason)
        onActivatedAmbiguously: activated()
    }

    // Layout ---------------------------------------------------------------------------------

    // File > Eject (Ctrl+E): the volume the sidebar points at (Sidebar.ejectRow).
    readonly property bool canEject: sidebar.ejectRow >= 0
    readonly property bool ejectUnmounts: sidebar.ejectUnmounts

    function ejectVolume(): bool {
        return sidebar.eject();
    }

    Shortcut {
        sequence: "Ctrl+E"
        enabled: !browserWin.keysHeld && browserWin.canEject
        onActivated: browserWin.ejectVolume()
        onActivatedAmbiguously: activated()
    }

    // A dragged tab anywhere over the window (under every other drop target): over its own window nothing happens (the
    // drag is not a tear-off); over another window the tab moves there, last (Main.qml dropTab).
    // drop-ring-exempt: the whole window is the target; a ring outside its shape would fall outside the window
    DropArea {
        anchors.fill: parent
        keys: [TabsLogic.tabMimeType]
        onEntered: browserWin.manager.tabDragAreas++
        onExited: browserWin.manager.tabDragAreas = Math.max(0, browserWin.manager.tabDragAreas - 1)
        onDropped: drop => {
            const id = TabsLogic.tabIdFrom(drop.getDataAsString(TabsLogic.tabMimeType), browserWin.app.processId);
            if (id >= 0)
                browserWin.manager.dropTab(id, browserWin, -1);
            drop.accept(Qt.MoveAction);
        }
    }

    // Right-click or Cmd-click on the title: the enclosing folders, the shown one first (Finder's title menu).
    function titleMenu(x: real, y: real): void {
        const segments = browserWin.tab ? browserWin.tab.segments : [];
        const items = [];
        for (let i = segments.length - 1; i >= 0; i--)
            items.push({id: String(i), text: DisplayName.text(segments[i].label), iconName: "folder"});
        if (items.length > 0)
            browserWin.menuLayer.open(items, x, y, id => browserWin.tab.navigate(segments[parseInt(id)].url, true), browserWin.tab.view, false);
    }

    // View > Hide Sidebar (Ctrl+Cmd+S): the lights move into the toolbar.
    Sidebar {
        id: sidebar
        objectName: "sidebar"
        visible: browserWin.app.sidebarShown
        // Above the content (the capsule's toolbar below is above both).
        z: 1
        // The person's width, else the one the places' names ask for.
        width: visible ? Nav.paneWidth(sidebarEdge.dragged || browserWin.app.sidebarWidth, sidebar.fittedWidth, Tokens.filesSidebarMinWidth, sidebarEdge.to) : 0
        height: parent.height
        app: browserWin.app
        tab: browserWin.tab
        topInset: sidebarToolbar.height
    }

    // The sidebar's edge (files.md, "Widths"): under the toolbar, whose empty places move the window.
    PaneEdge {
        id: sidebarEdge
        objectName: "sidebarEdge"
        // The width while the edge moves, 0 when it does not.
        property real dragged: 0
        z: 2
        visible: sidebar.visible
        x: sidebar.width
        y: sidebarToolbar.height
        height: parent.height - y
        name: qsTr("Width of the sidebar")
        value: sidebar.width
        from: Tokens.filesSidebarMinWidth
        // The rest of the window keeps the room it has in the smallest one; the places' names have theirs in any window.
        to: Math.max(sidebar.fittedWidth, browserWin.width - (Tokens.filesWindowMinWidth - Tokens.filesSidebarWidth))
        onMoved: width => sidebarEdge.dragged = width
        onChosen: width => {
            browserWin.app.sidebarWidth = width;
            sidebarEdge.dragged = 0;
        }
        onReset: browserWin.app.sidebarWidth = 0
        onDismissed: browserWin.tab?.focusView()
    }

    // The capsule in the corner of the sidebar when it sits on the left (ADR-0015; cahier des charges R-4.1.5); the toolbar over
    // the content holds the title, and the capsule when it sits on the right.
    UnifiedToolbar {
        id: sidebarToolbar
        z: 2
        visible: sidebar.visible
        edges: "left"
        width: sidebar.width
        window: browserWin
        showTitle: false
        doubleClickAction: browserWin.app.titlebarDoubleClick
        canMinimize: browserWin.app.canMinimize
    }

    Item {
        id: main
        x: sidebar.width
        width: parent.width - x
        height: parent.height

        // Toolbar: the title and the app's items in the unified toolbar of grassfield-ui (ADR-0015); the lights are in the
        // sidebar's corner (sidebarToolbar above).
        UnifiedToolbar {
            id: toolbar
            // Over the tab's content: a preview pane's fill runs up behind it (previewExtension).
            z: 1
            width: parent.width
            window: browserWin
            edges: sidebar.visible ? "right" : "both"
            title: browserWin.title
            doubleClickAction: browserWin.app.titlebarDoubleClick
            canMinimize: browserWin.app.canMinimize

            TextMetrics {
                id: titleMetrics
                text: browserWin.title
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.windowTitleSize
                font.weight: Tokens.typographyTitleWeight
            }

            // Over the title only: a plain press still moves the window (the toolbar's drag area below).
            MouseArea {
                x: toolbar.titleStart
                width: Math.max(0, Math.min(titleMetrics.advanceWidth, toolbar.titleEnd - toolbar.titleStart))
                height: parent.height
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton || (mouse.modifiers & Qt.ControlModifier)) {
                        const p = mapToItem(null, 0, height - Tokens.spacingSm);
                        browserWin.titleMenu(p.x, p.y);
                        return;
                    }
                    mouse.accepted = false;
                }
            }

            // A folder that can't be written: a lock after its name.
            Icon {
                visible: browserWin.tab !== null && browserWin.tab.readOnly === true && titleMetrics.advanceWidth + size < toolbar.titleEnd - toolbar.titleStart
                x: toolbar.titleStart + titleMetrics.advanceWidth + Tokens.spacingXs
                anchors.verticalCenter: parent.verticalCenter
                name: "lock"
                size: Tokens.typographyBodySize
                color: Appearance.windowSecondary
                Accessible.role: Accessible.Graphic
                Accessible.name: qsTr("Read-only folder")
            }

            // Back and forward: the toolbar's one group with its divider.
            leading: NavCapsule {
                tab: browserWin.tab
            }

            trailing: Row {
                id: tools
                spacing: Tokens.spacingSm

                ViewSwitcher {
                    id: viewSwitcher
                    objectName: "viewSwitcher"
                    anchors.verticalCenter: parent.verticalCenter
                    tab: browserWin.tab
                    compact: browserWin.compactViews
                    menuLayer: browserWin.menuLayer
                }

                // Group By (Finder): a capsule with the groups glyph and a chevron; its menu groups and sorts the folder.
                RimmedCapsule {
                    // Whole device pixels, as tall as a ToolbarGroup (46.5 x 26 is 58.125 x 32.5 at 1.25; PixelGrid, P9).
                    width: PixelGrid.snap(Tokens.filesGroupButtonWidth, browserWin.pixelRatio)
                    height: PixelGrid.snapUp(Tokens.toolbarCapsule, browserWin.pixelRatio)
                    fillOpacity: Tokens.toolbarCapsuleFillOpacity
                    anchors.verticalCenter: parent.verticalCenter

                    ToolButton {
                        id: groupButton
                        anchors.fill: parent
                        capsule: true
                        buttonSize: Tokens.toolbarCapsule
                        plateInset: Tokens.toolbarButtonInset
                        enabled: browserWin.tab !== null && browserWin.tab.groupsShown
                        accessibleName: qsTr("Group By")
                        onClicked: {
                            const p = groupButton.mapToItem(null, 0, groupButton.height + Tokens.spacingXs);
                            const items = browserWin.tab.groupSubmenu().submenu.concat([{separator: true}, browserWin.tab.sortSubmenu()]);
                            browserWin.menuLayer.open(items, p.x, p.y, id => browserWin.tab.runAction(id, browserWin.folder), browserWin.tab.view, false);
                        }

                        Item {
                            width: groupButton.width
                            height: groupButton.height

                            ViewGlyph {
                                x: Tokens.filesGroupButtonInset
                                anchors.verticalCenter: parent.verticalCenter
                                size: Tokens.filesGroupGlyphWidth
                                kind: "group"
                                color: groupButton.glyphColor
                            }

                            Icon {
                                followsText: false
                                x: Tokens.filesGroupButtonInset + Tokens.filesGroupGlyphWidth + Tokens.filesGroupChevronGap
                                anchors.verticalCenter: parent.verticalCenter
                                name: "chevron-down"
                                size: Tokens.filesGroupChevronSize
                                color: groupButton.glyphColor
                            }
                        }
                    }
                }

                // Share, Tags and Action: one toolbar group, as every toolbar's buttons (docs/design-system.md section 12.9;
                // the UI audit of 2026-12-09, 8.2: they were bare glyphs beside capsules). Share only while there is something
                // to share with (a paired device in reach, or LocalSend installed; FP-20). Tags: the colour tags of the selection,
                // and Tags… for named ones (FP-21, FP-63).
                ToolbarGroup {
                    id: tagsGroup
                    objectName: "tagsGroup"
                    visible: browserWin.toolbarTagsShown
                    anchors.verticalCenter: parent.verticalCenter

                    // The selection's Share menu (BrowserTab.shareMenu): the paired devices, then LocalSend; dimmed without a
                    // selection, in the Trash and in Applications.
                    ToolButton {
                        id: shareButton
                        visible: browserWin.shareShown
                        capsule: true
                        accessibleName: qsTr("Share")
                        enabled: browserWin.tab !== null && browserWin.folder !== null && browserWin.folder.selectedCount > 0 && !browserWin.folder.isTrash && !browserWin.folder.isApplications
                        onClicked: {
                            const p = shareButton.mapToItem(null, 0, shareButton.height + Tokens.spacingXs);
                            browserWin.menuLayer.open(browserWin.tab.shareMenu(browserWin.folder), p.x, p.y, id => browserWin.tab.runAction(id, browserWin.folder), browserWin.tab.view, false);
                        }

                        ViewGlyph {
                            anchors.centerIn: parent
                            kind: "share"
                            color: shareButton.glyphColor
                        }
                    }

                    ToolButton {
                        id: tagsButton
                        capsule: true
                        accessibleName: qsTr("Tags")
                        enabled: browserWin.tab !== null && browserWin.folder !== null && browserWin.folder.selectedCount > 0 && !browserWin.folder.isTrash && !browserWin.folder.isApplications
                        onClicked: {
                            const p = tagsButton.mapToItem(null, 0, tagsButton.height + Tokens.spacingXs);
                            const items = [browserWin.tab.tagRow(browserWin.folder), {separator: true}, {id: "tagsEditor", text: qsTr("Tags…")}];
                            browserWin.menuLayer.open(items, p.x, p.y, id => {
                                if (id === "tagsEditor")
                                    browserWin.editTags(browserWin.tab.selection());
                                else
                                    browserWin.tab.runAction(id, browserWin.folder);
                            }, browserWin.tab.view, false);
                        }

                        ViewGlyph {
                            anchors.centerIn: parent
                            kind: "tag"
                            size: Tokens.filesTagGlyphSize
                            color: tagsButton.glyphColor
                        }
                    }

                    ToolButton {
                        id: actionButton
                        capsule: true
                        accessibleName: qsTr("Action")
                        onClicked: {
                            const p = actionButton.mapToItem(null, 0, actionButton.height + Tokens.spacingXs);
                            browserWin.menuLayer.open(browserWin.tab.actionMenu(), p.x, p.y, id => browserWin.tab.runAction(id, browserWin.folder), browserWin.tab.view, false);
                        }

                        ViewGlyph {
                            anchors.centerIn: parent
                            kind: "more"
                        }
                    }
                }

                // Search field (ADR-0027): while a search is shown it takes the toolbar's free width, the title keeping its
                // own (Finder-Search, FP-22). Never wider than the room right of back and forward: the title yields, then
                // Tags and Action, down to a floor (U11).
                SearchCapsule {
                    id: searchCapsule
                    anchors.verticalCenter: parent.verticalCenter
                    tab: browserWin.tab
                    expandedWidth: {
                        const room = browserWin.searchRoom(browserWin.toolbarTagsShown);
                        const wanted = browserWin.tab && browserWin.tab.fileSearch ? Math.max(Tokens.filesSearchWidth, room - browserWin.searchTitleRoom) : Tokens.filesSearchWidth;
                        return Math.max(Tokens.filesSearchMinWidth, Math.floor(Math.min(wanted, room)));
                    }
                }
            }
        }

        // Tab bar (from two tabs on, or always with View > Show Tab Bar)
        TabBar {
            id: tabBar
            anchors.top: toolbar.bottom
            width: parent.width
            height: browserWin.tabBarVisible ? implicitHeight : 0
            visible: browserWin.tabBarVisible
            win: browserWin
        }

        Rectangle {
            id: toolbarRule
            anchors.top: tabBar.bottom
            width: parent.width
            height: browserWin.hairline
            // A search's scope bar draws its own hairline below; none between it and the toolbar (Finder-Search).
            opacity: browserWin.tabBarVisible || (browserWin.tab !== null && browserWin.tab.scrolled && !scopeBar.visible) ? 1 : 0
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        // A search location's scope and filter rows (ADR-0027).
        ScopeBar {
            id: scopeBar
            objectName: "scopeBar"
            // Right under the toolbar (Finder-Search: the pills 6 pt below it), the hidden rule's point not added.
            anchors.top: toolbarRule.opacity > 0 ? toolbarRule.bottom : tabBar.bottom
            width: parent.width
            height: implicitHeight
            app: browserWin.app
            tab: browserWin.searchTab
            onSaveRequested: browserWin.openSaveSearch()
        }

        // What the search shown could not look at (R-6.13.3): never in the status bar alone, hidden by default.
        SearchNotice {
            id: searchNotice
            anchors.top: scopeBar.bottom
            width: parent.width
            model: browserWin.searchTab ? browserWin.searchTab.folder : null
        }

        // Error banner
        Rectangle {
            id: banner
            anchors.top: searchNotice.bottom
            anchors.topMargin: visible ? Tokens.spacingSm : 0
            x: Tokens.spacingMd
            width: parent.width - 2 * Tokens.spacingMd
            readonly property string text: browserWin.bannerText !== "" ? browserWin.bannerText : browserWin.folder && browserWin.folder.error !== "" && browserWin.folder.count > 0 ? browserWin.folder.error : ""
            visible: banner.text !== ""
            height: visible ? bannerLabel.implicitHeight + 2 * Tokens.spacingSm : 0
            radius: Tokens.radiusMenu
            // Destructive colour, like the Settings refusal banner.
            color: Appearance.colors.destructive
            Accessible.role: Accessible.AlertMessage
            Accessible.name: banner.text

            Text {
                id: bannerLabel
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.right: bannerUsedBy.visible ? bannerUsedBy.left : bannerMore.visible ? bannerMore.left : bannerRetry.visible ? bannerRetry.left : bannerClose.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Tokens.spacingSm
                text: banner.text
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                color: Appearance.colors.destructiveText
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }

            // The shown items are of a server or a disk that no longer answers.
            ToolButton {
                id: bannerRetry
                visible: browserWin.bannerText === "" && browserWin.folder !== null && browserWin.folder.errorRetries === true
                anchors.right: bannerClose.left
                anchors.verticalCenter: parent.verticalCenter
                iconName: "rotate-left"
                tint: Appearance.colors.destructiveText
                accessibleName: qsTr("Try Again")
                onClicked: browserWin.folder.reload()
            }

            ToolButton {
                id: bannerMore
                visible: browserWin.bannerText !== "" && browserWin.bannerDetails !== ""
                anchors.right: bannerClose.left
                anchors.verticalCenter: parent.verticalCenter
                iconName: "info"
                tint: Appearance.colors.destructiveText
                accessibleName: qsTr("Show Details")
                onClicked: {
                    browserWin.app.tellDetails(browserWin.bannerText, browserWin.bannerDetails);
                    browserWin.bannerText = "";
                }
            }

            Button {
                id: bannerUsedBy
                visible: String(browserWin.bannerItem) !== "" && browserWin.bannerText !== ""
                anchors.right: bannerMore.visible ? bannerMore.left : bannerClose.left
                anchors.verticalCenter: parent.verticalCenter
                push: true
                text: qsTr("Used By…")
                // The banner's own pair, turned round.
                fillColor: Appearance.colors.destructiveText
                labelColor: Appearance.colors.destructive
                focusRingColor: Appearance.colors.destructiveText
                onClicked: {
                    const item = browserWin.bannerItem;
                    browserWin.bannerText = "";
                    usedBySheet.show(item, browserWin.app.itemName(item));
                }
            }

            ToolButton {
                id: bannerClose
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                iconName: "close-glyph"
                tint: Appearance.colors.destructiveText
                accessibleName: qsTr("Dismiss")
                onClicked: browserWin.bannerText = ""
            }
        }

        Item {
            id: tabHostItem
            anchors.top: banner.bottom
            anchors.bottom: pathBar.top
            width: parent.width

            // Only the current tab is shown, and the folder beside it; the others keep their state.
            property var currentTab: browserWin.tab
            property var facingTab: browserWin.facing
            property var panes: browserWin.panes
            // The share of the width the left folder has while the edge moves, 0 when it does not.
            property real draggedShare: 0
            readonly property real leftWidth: TabsLogic.leftWidth(tabHostItem.draggedShare || browserWin.app.leftFolderShare, tabHostItem.width, Tokens.filesTwoFoldersMinWidth)
            onChildrenChanged: tabHostItem.layoutTabs()
            onCurrentTabChanged: tabHostItem.layoutTabs()
            onFacingTabChanged: tabHostItem.layoutTabs()
            onPanesChanged: tabHostItem.layoutTabs()
            function layoutTabs(): void {
                // The window's own tab: `currentTab` follows it after `facingTab`, and the keyboard would go back to the tab it leaves.
                const current = browserWin.tab;
                for (let i = 0; i < tabHostItem.children.length; i++) {
                    const t = tabHostItem.children[i];
                    // The two folders keep their places while a third tab hides them.
                    const pane = tabHostItem.panes.indexOf(t);
                    t.x = pane === 1 ? Qt.binding(() => tabHostItem.leftWidth + browserWin.hairline) : 0;
                    t.width = pane < 0 ? Qt.binding(() => tabHostItem.width) : pane === 0 ? Qt.binding(() => tabHostItem.leftWidth) : Qt.binding(() => tabHostItem.width - tabHostItem.leftWidth - browserWin.hairline);
                    t.height = Qt.binding(() => tabHostItem.height);
                    t.visible = t === current || t === tabHostItem.facingTab;
                    t.focus = t === current;
                }
            }
        }

        // Between two folders: their line, and its edge.
        Rectangle {
            objectName: "twoFoldersLine"
            visible: browserWin.facing !== null
            x: tabHostItem.leftWidth
            y: tabHostItem.y
            width: browserWin.hairline
            height: tabHostItem.height
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        // A press anywhere in the other folder makes it the current one, before the press does what it does there. Under the edge,
        // whose press is its own.
        Item {
            x: browserWin.facing ? browserWin.facing.x : 0
            y: tabHostItem.y
            width: browserWin.facing ? browserWin.facing.width : 0
            height: tabHostItem.height
            visible: browserWin.facing !== null

            PointHandler {
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                onActiveChanged: {
                    if (active)
                        browserWin.goToOtherFolder();
                }
            }
        }

        PaneEdge {
            id: twoFoldersEdge
            objectName: "twoFoldersEdge"
            visible: browserWin.facing !== null
            x: tabHostItem.leftWidth + browserWin.hairline
            y: tabHostItem.y
            height: tabHostItem.height
            name: qsTr("Width of the left folder")
            value: tabHostItem.leftWidth
            from: Tokens.filesTwoFoldersMinWidth
            to: tabHostItem.width - Tokens.filesTwoFoldersMinWidth
            onMoved: width => tabHostItem.draggedShare = width / tabHostItem.width
            onChosen: width => {
                browserWin.app.leftFolderShare = width / tabHostItem.width;
                tabHostItem.draggedShare = 0;
            }
            onReset: browserWin.app.leftFolderShare = 0
            onDismissed: browserWin.tab?.focusView()
        }

        // View > Show Path Bar / Show Status Bar: hidden by default (decision F-11). Until Files has a progress window
        // (FP-68) the status bar also shows while a job runs or a notice is up, so that feedback is never lost.
        PathBar {
            id: pathBar
            anchors.bottom: statusBar.top
            // A search shows the selected result's path (Finder-Search, FP-74) whatever View > Show Path Bar says.
            visible: browserWin.app.pathBarShown || (browserWin.searchTab !== null && browserWin.searchTab.fileSearch)
            width: parent.width
            height: visible ? PixelGrid.snapUp(Tokens.filesPathBarHeight, browserWin.pixelRatio) : 0
            tab: browserWin.tab
        }

        // Status bar
        Item {
            id: statusBar
            anchors.bottom: parent.bottom
            // The copy window takes KIO's jobs (FP-68, decision F-11); Compress and Expand still report here.
            visible: browserWin.app.statusBarShown || browserWin.notice !== "" || (browserWin.app.activity !== "" && browserWin.app.jobs.length === 0)
            width: parent.width
            height: visible ? PixelGrid.snapUp(Tokens.filesStatusBarHeight, browserWin.pixelRatio) : 0
            Accessible.role: Accessible.StatusBar
            Accessible.name: gitText.visible ? qsTr("%1. %2", "the status bar: the items shown, then the Git project").arg(statusText.text).arg(gitText.text) : statusText.text

            Rectangle {
                width: parent.width
                height: browserWin.hairline
                color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
            }

            // The Git project of the folder shown, in the room the count leaves (docs/specs/files.md, "Git").
            ElidedText {
                id: gitText
                objectName: "gitText"
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.leftMargin: Tokens.spacingMd
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, (parent.width - statusText.implicitWidth) / 2 - 2 * Tokens.spacingMd)
                visible: text !== "" && browserWin.notice === "" && browserWin.app.activity === ""
                text: browserWin.folder?.gitSummary ?? ""
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }

            ElidedText {
                id: statusText
                objectName: "statusText"
                textFormat: Text.PlainText
                anchors.centerIn: parent
                width: parent.width - 2 * Tokens.spacingMd
                horizontalAlignment: Text.AlignHCenter
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                text: {
                    if (browserWin.notice !== "")
                        return browserWin.notice;
                    if (browserWin.app.jobs.length > 0 && browserWin.app.jobs.every(job => job.state === "paused"))
                        return qsTr("Paused");
                    if (browserWin.app.activity !== "")
                        return browserWin.app.activityPercent >= 0 ? qsTr("%1 %2%").arg(browserWin.app.activity).arg(browserWin.app.activityPercent) : browserWin.app.activity;
                    const f = browserWin.folder;
                    if (!f)
                        return "";
                    if (f.loading && f.count === 0)
                        return f.isSearch ? qsTr("Searching…") : qsTr("Loading…");
                    const total = f.count === 1 ? qsTr("1 item") : qsTr("%n items", "", f.count);
                    const chosen = f.selectedCount > 0 ? qsTr("%n of %1 selected", "", f.selectedCount).arg(total) : total;
                    // The selection and what it weighs (R-6.13.8).
                    const items = f.selectedCount > 0 && f.selectedSizeText ? qsTr("%1 (%2)", "a selection and its size").arg(chosen).arg(f.selectedSizeText) : chosen;
                    // A search still running; what a finished one lacks is said above the results (SearchNotice).
                    if (f.isSearch && f.loading)
                        return qsTr("%1, searching…").arg(items);
                    return f.freeSpace >= 0 ? qsTr("%1, %2 available").arg(items).arg(browserWin.app.formatSize(f.freeSpace)) : items;
                }
            }
        }
    }

    GoToFolderPanel {
        id: goSheet
        app: browserWin.app
        tab: browserWin.tab
    }

    Sheet {
        id: confirmSheet
        destructive: true
    }

    // A rename that changes the extension of a file (`change`: FilesApp.extensionChange) asks what it is for: the application the file
    // opens with may change. `answer(keep)`: the name typed, with the extension the file had or as it is. Esc and Return keep it.
    function askExtension(change: var, answer: var): void {
        extensionSheet.ask(change, answer, browserWin.tab ? browserWin.tab.view : null);
    }

    // Quick Actions > Convert or Resize….
    function convertPictures(urls: var, model: var): void {
        pictureSheet.ask(urls, model, browserWin.tab ? browserWin.tab.view : null);
    }

    PictureCopySheet {
        id: pictureSheet
        objectName: "pictureSheet"
        app: browserWin.app
    }

    // Compress As….
    function compressAs(urls: var, model: var): void {
        compressSheet.ask(urls, model, browserWin.tab ? browserWin.tab.view : null);
    }

    CompressSheet {
        id: compressSheet
        objectName: "compressSheet"
        app: browserWin.app
    }

    ExtensionSheet {
        id: extensionSheet
        objectName: "extensionSheet"
    }

    // Tags… (FP-63): the named tags of the selection, each removable, and a field that adds one (a colour's name gives
    // the colour tag, FilesApp.addTypedTag); the colour dots stay in the menus.
    property var tagUrls: []
    function editTags(urls: var): void {
        if (urls.length === 0)
            return;
        browserWin.tagUrls = urls;
        tagField.text = "";
        tagsSheet.open();
        tagField.forceActiveFocus();
    }

    Sheet {
        id: tagsSheet
        title: browserWin.tagUrls.length === 1 ? qsTr("Tags of “%1”").arg(DisplayName.text(browserWin.app.pathSegments(browserWin.tagUrls[0]).pop()?.label ?? "")) : qsTr("Tags of %n Items", "", browserWin.tagUrls.length)
        message: browserWin.tagUrls.length > 0 ? browserWin.app.tagsUnavailable(browserWin.tagUrls) : ""
        confirmText: qsTr("Done")
        showCancel: false
        focusBack: browserWin.tab ? browserWin.tab.view : null
        confirmHandler: () => {
            if (tagField.text.trim() !== "")
                browserWin.app.addTypedTag(browserWin.tagUrls, tagField.text);
            return "";
        }

        Column {
            width: parent.width
            spacing: Tokens.spacingSm

            TextField {
                id: tagField
                width: parent.width
                placeholderText: qsTr("Add Tags…")
                accessibleName: qsTr("Add Tags")
                enabled: browserWin.tagUrls.length > 0 && browserWin.app.tagsUnavailable(browserWin.tagUrls) === ""
                onAccepted: {
                    if (tagField.text.trim() === "")
                        return;
                    browserWin.app.addTypedTag(browserWin.tagUrls, tagField.text);
                    tagField.text = "";
                }
            }

            // The tags the items carry (every item's, once each): a click on × removes one from all of them.
            Flow {
                width: tagField.width
                spacing: Tokens.spacingXs

                Repeater {
                    model: {
                        void browserWin.app.tagRevision;
                        const all = [];
                        for (let i = 0; i < browserWin.tagUrls.length; i++) {
                            const names = browserWin.app.tagNamesOf(browserWin.tagUrls[i]);
                            for (let j = 0; j < names.length; j++) {
                                if (all.indexOf(names[j]) < 0)
                                    all.push(names[j]);
                            }
                        }
                        return all;
                    }

                    delegate: Rectangle {
                        id: chip
                        required property string modelData
                        width: chipRow.implicitWidth + 2 * Tokens.spacingSm
                        height: Tokens.controlButtonHeight
                        radius: height / 2
                        color: Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity)
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("Remove the tag %1").arg(chip.modelData)
                        Accessible.onPressAction: browserWin.app.removeTag(browserWin.tagUrls, chip.modelData)

                        Row {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: Tokens.spacingXs

                            Rectangle {
                                visible: browserWin.app.tagColor(chip.modelData) >= 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: Tokens.filesTagDotSize
                                height: width
                                radius: width / 2
                                color: visible ? TagColors.at(Tokens, browserWin.app.tagColor(chip.modelData)) : "transparent"
                            }

                            Text {
                                textFormat: Text.PlainText
                                anchors.verticalCenter: parent.verticalCenter
                                text: browserWin.app.tagName(chip.modelData)
                                color: Appearance.colors.text
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyCaptionSize
                            }

                            CloseGlyph {
                                anchors.verticalCenter: parent.verticalCenter
                                variant: "field"
                                ink: Appearance.windowSecondary

                                // The click target reaches density.minHit around the symbol (R-5.4.3).
                                MouseArea {
                                    anchors.centerIn: parent
                                    width: Tokens.densityMinHit
                                    height: Tokens.densityMinHit
                                    onClicked: browserWin.app.removeTag(browserWin.tagUrls, chip.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Rename N Items… (RenameSheet.qml).
    function renameItems(urls: var, model: var): void {
        if (urls.length > 0)
            renameSheet.start(urls, model);
    }

    RenameSheet {
        id: renameSheet
        app: browserWin.app
        focusBack: browserWin.tab ? browserWin.tab.view : null
    }

    UsedBySheet {
        id: usedBySheet
        app: browserWin.app
        focusBack: browserWin.tab ? browserWin.tab.view : null
    }

    // Save (the scope bar): a name and Add To Sidebar (the Finder's Save sheet; its Where pop-up has one place here, the
    // saved searches folder, so it is not shown). A name in use asks once; saving it again replaces that search.
    function openSaveSearch(): void {
        if (!browserWin.tab || !browserWin.tab.fileSearch)
            return;
        saveSheet.replacing = "";
        saveSheet.setField(browserWin.tab.savedSearch ? browserWin.tab.savedSearch.name : (browserWin.tab.searchText.trim() !== "" ? browserWin.tab.searchText.trim() : qsTr("Untitled Search")));
        sidebarCheck.checked = browserWin.tab.savedSearch ? browserWin.tab.savedSearch.sidebar : true;
        saveSheet.open();
    }

    Sheet {
        id: saveSheet
        property string replacing: ""
        title: qsTr("Save Search")
        withField: true
        placeholder: qsTr("Name")
        confirmText: qsTr("Save")
        focusBack: browserWin.tab ? browserWin.tab.view : null
        confirmHandler: text => {
            const name = text.trim();
            if (name === "")
                return qsTr("A saved search needs a name.");
            const own = browserWin.tab.savedSearch && browserWin.tab.savedSearch.name === name;
            if (!own && browserWin.app.hasSavedSearch(name) && saveSheet.replacing !== name) {
                saveSheet.replacing = name;
                return qsTr("A saved search named “%1” already exists. Save again to replace it.").arg(name);
            }
            return browserWin.app.saveSearch(name, browserWin.tab.url, sidebarCheck.checked);
        }

        CheckBox {
            id: sidebarCheck
            text: qsTr("Add To Sidebar")
            accessibleName: text
        }
    }

    // KIO's questions (a name that exists, a certificate…), in the window Main.qml places them in. One sheet at a time, as
    // AppKit queues a window's sheets and holds them while a menu is open: a question waits while Go to Folder, a
    // confirmation or a menu is open, and comes after.
    KioSheets {
        id: kioSheets
        // The wrapper stacks with the window's other sheets (Sheet's own 900), above the sidebar (1) and the lights' toolbar (2):
        // inside it the sheet's z only orders it among its own children.
        z: 900
        prompts: browserWin.app.prompts ?? null
        shown: browserWin.manager.promptWindow === browserWin && !goSheet.shown && !confirmSheet.shown && !extensionSheet.shown && !pictureSheet.shown && !compressSheet.shown && !saveSheet.shown && !renameSheet.shown && !usedBySheet.shown && !tagsSheet.shown && !menuLayer.visible
        focusBack: browserWin.tab ? browserWin.tab.view : null
    }

    // View Options (ViewOptions.qml), under the view switcher.
    property bool viewOptionsShown: false

    // `reason`: the keyboard's (its ring shows on the first control) or the menu's.
    function toggleViewOptions(reason: int): void {
        if (browserWin.viewOptionsShown) {
            browserWin.closeViewOptions(true);
            return;
        }
        viewOptionsLoader.look();
        browserWin.viewOptionsShown = true;
        (viewOptionsLoader.item as ViewOptions).takeKeys(reason);
    }

    // `back`: the keyboard goes back to the files (not when a press outside chose another place for it).
    function closeViewOptions(back: bool): void {
        if (!browserWin.viewOptionsShown)
            return;
        browserWin.viewOptionsShown = false;
        if (back && browserWin.tab)
            browserWin.tab.focusView();
    }

    // A press outside closes it and does what it does anyway. The toolbar stays out of it: the panel follows the view chosen there.
    MouseArea {
        z: 2
        visible: browserWin.viewOptionsShown
        y: main.y + toolbar.height
        width: parent.width
        height: parent.height - y
        acceptedButtons: Qt.AllButtons
        onPressed: mouse => {
            browserWin.closeViewOptions(false);
            mouse.accepted = false;
        }
    }

    Loader {
        id: viewOptionsLoader
        z: 3
        active: browserWin.viewOptionsShown
        // The view switcher in the window, read when the panel opens and, while it is open, once the toolbar has laid itself out again.
        property rect switcher
        readonly property list<real> moved: [browserWin.width, main.x, viewSwitcher.width, tools.width]
        onMovedChanged: if (browserWin.viewOptionsShown)
            Qt.callLater(viewOptionsLoader.look)
        function look(): void {
            viewOptionsLoader.switcher = viewSwitcher.mapToItem(browserWin.contentItem, 0, 0, viewSwitcher.width, viewSwitcher.height);
        }
        readonly property real panelWidth: Tokens.filesViewOptionsWidth
        x: Math.round(Math.max(Tokens.spacingMd, Math.min(browserWin.width - panelWidth - Tokens.spacingMd, switcher.x + switcher.width / 2 - panelWidth / 2)))
        y: main.y + toolbar.height + Tokens.popoverTailHeight
        sourceComponent: ViewOptions {
            tab: browserWin.tab
            app: browserWin.app
            room: browserWin.height - viewOptionsLoader.y - Tokens.spacingMd
            source: ({x: viewOptionsLoader.switcher.x - viewOptionsLoader.x, y: viewOptionsLoader.switcher.y - viewOptionsLoader.y,
                      w: viewOptionsLoader.switcher.width, h: viewOptionsLoader.switcher.height})
            onClosed: browserWin.closeViewOptions(true)
        }
    }

    MenuLayer {
        id: menuLayer
    }
}
