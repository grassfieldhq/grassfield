pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Nav.js" as Nav
import "ShareLogic.js" as ShareLogic
import "TagColors.js" as TagColors

// One tab of a browser window: location, history, view mode, search and every action on the selection.
// The views (IconView, FileList, ColumnView, GalleryView) only draw and forward input here.
FocusScope {
    id: root

    required property var app
    // The BrowserWindow (menus, sheets, Get Info windows, tabs). Changes when the tab moves to another window.
    required property var win
    required property url startUrl
    // Unique in this process; a dragged tab is named by it (TabBar, Main.qml).
    property int tabId: 0
    // A closed tab's snapshot() to reopen (File > Reopen Closed Tab): its location, history, view and arrangement.
    property var restore: null
    // The Open or Save panel this tab browses for (grassfield-portal, FilePanel.qml); null in Files. Then a double-click on
    // a file, Return and Esc are the panel's, items the panel cannot take are dimmed (FolderModel.chooser), the menus have
    // no file operation, a drop shows the item instead of moving it, and the view is the panel's own for its application.
    property var chooser: null

    property url url
    // A tab of last time that nobody has looked at yet: it has its place and its title, and lists nothing (BrowserWindow.openTabs).
    property bool asleep: false
    // Where it comes back at the next start: a search is not run again by itself, its folder is shown (ADR-0086 B 5).
    readonly property url place: {
        if (!root.fileSearch)
            return root.url;
        if (String(root.searchOrigin) !== "")
            return root.searchOrigin;
        const folder = root.searchQuery.folder ?? "";
        return String(folder) !== "" ? folder : root.app.newWindowUrl;
    }
    property var history: []
    property int historyIndex: -1
    // The view and the arrangement of the shown folder (its own when chosen for it, else the defaults: Nav.viewFor,
    // Nav.sortFor, FilesApp.folderView). Keep Folders on Top and Show Hidden Files stay global.
    property string viewMode: root.restore ? Nav.normalizeViewMode(root.restore.viewMode) : root.chooser ? Nav.normalizeViewMode(root.chooser.viewMode || root.app.viewMode) : Nav.viewFor("", root.app.folderView(root.startUrl).mode, root.app.viewMode)
    property int sortKey: root.app.sortKey
    property bool sortDescending: root.app.sortDescending
    // View > Group By of the shown folder (FileLogic::GroupBy, 0: no groups; its own when chosen for it). Groups show in
    // the icon and list views; Use Groups (Ctrl+Cmd+0) brings back the last grouping (Kind at first).
    property int groupBy: 0
    property int lastGroupBy: 2
    readonly property bool groupsShown: viewLoader.kind === "icons" || viewLoader.kind === "list"
    onGroupsShownChanged: root.applyGroups()
    // FolderModel listing `url` (icon and list views; the column view keeps one per column).
    property var folder: null
    // The search field's text: a search location's text (ADR-0027) in Files; the shown folder's filter in a panel.
    property string searchText: ""
    // The folder a search typed in the field started from: its "folder" scope, and where clearing the field goes back to
    // ("" for a search opened otherwise: a saved search, New Smart Folder, history).
    property url searchOrigin
    // Inline rename target: an item of `renameModel` (a url survives re-sorting). Kept in a url-typed
    // property so it stringifies like the delegates' url roles (percent-encoded).
    property url renameTarget
    property bool renamesFolder: false
    property var renameModel: null
    // The refused name the rename field opens again on ("": none; renameRefused).
    property string renameDraft: ""
    property string typeBuffer: ""
    property real typeTime: 0

    readonly property var view: viewLoader.item
    // The view's content is scrolled (icons and list; columns and gallery never report it).
    readonly property bool scrolled: root.view !== null && root.view !== undefined && root.view.scrolled === true
    // The listing the selection actions apply to: the focused column in the column view.
    readonly property var activeFolder: root.viewMode === "columns" && root.view && root.view.activeModel ? root.view.activeModel : root.folder
    // One of two folders shown face to face (BrowserWindow.panes), and the one of them without the keyboard: its selection looks as in a
    // window that is not the key one.
    readonly property bool halfWindow: root.win?.panes?.includes(root) === true
    readonly property bool besideKeyboard: root.halfWindow && root.win.facing === root
    // Where Paste, Move Item Here and New Folder put items: the folder the title shows (the Finder's rule, audit F11). In the
    // column view that is the last column, not the focused one: with folder F selected the title reads F, and Paste goes into F.
    readonly property var targetFolder: root.viewMode === "columns" && root.view && root.view.titleModel ? root.view.titleModel : root.folder
    readonly property bool canBack: root.historyIndex > 0
    readonly property bool canForward: root.historyIndex >= 0 && root.historyIndex < root.history.length - 1
    readonly property var segments: root.app.pathSegments(root.url)
    // A search location (ADR-0027) and what it asks for ({valid, text, folder, criteria}).
    readonly property bool fileSearch: root.app.isFileSearch(root.url)
    readonly property var searchQuery: root.fileSearch ? root.app.searchQuery(root.url) : ({valid: false})
    // The saved search shown (its entry in FilesApp.savedSearches), or null.
    readonly property var savedSearch: {
        if (!root.fileSearch)
            return null;
        const saved = root.app.savedSearches;
        for (let i = 0; i < saved.length; i++) {
            if (root.app.sameUrl(saved[i].url, root.url))
                return saved[i];
        }
        return null;
    }
    readonly property string title: root.savedSearch ? root.savedSearch.name : root.segments.length > 0 ? DisplayName.text(root.segments[root.segments.length - 1].label) : ""
    readonly property bool isTrash: String(root.url).startsWith("trash:")
    // The Applications location: read-only, opening starts the application.
    readonly property bool isApplications: root.isApplicationsUrl(root.url)

    function isApplicationsUrl(target: url): bool {
        return String(target).startsWith("grassfield-apps:");
    }

    // Which applications of that location the Store may uninstall (ADR-0046; the Store's `--removable`, read when the
    // location opens): "Move to Trash" on one of them hands it to the Store, whose alert is the confirmation.
    readonly property var removableApps: UninstallLogic.parse(root.app.removableText)
    onIsApplicationsChanged: {
        if (root.isApplications)
            root.app.loadRemovableApplications();
    }

    // The id of the one application selected in the Applications location, "" for anything else.
    function selectedApplicationId(): string {
        const f = root.activeFolder;
        if (!f || !f.isApplications || f.selectedCount !== 1)
            return "";
        return root.app.applicationId(f.urlAt(f.selectedRows()[0]));
    }

    function applicationRemovable(): bool {
        return UninstallLogic.removable(root.removableApps, root.selectedApplicationId());
    }

    Accessible.role: Accessible.Pane
    Accessible.name: root.title

    function createModel(owner: QtObject): var {
        const m = root.app.createFolderModel(owner);
        root.applyPrefs(m);
        return m;
    }

    function applyPrefs(m: var): void {
        m.sortKey = root.sortKey;
        m.sortDescending = root.sortDescending;
        m.foldersFirst = root.app.foldersFirst;
        m.showHidden = root.app.showHidden;
        m.previewSize = (root.iconsShown ? root.iconSize : Tokens.filesIconSize) * Tokens.filesThumbnailOversample;
        m.largePreviewSize = Tokens.filesGalleryPreviewSize * Tokens.filesThumbnailOversample;
        if (root.chooser)
            m.chooser = root.chooser.filter;
    }

    // Folders expand in place in the list view only (files.md F4); leaving it, they close.
    Binding {
        target: root.folder
        when: root.folder !== null
        property: "expandable"
        value: root.listShown
        restoreMode: Binding.RestoreNone
    }

    // The panel's filter changed (its Format pop-up): every listing of the tab dims again.
    function applyChooser(): void {
        if (root.folder)
            root.applyPrefs(root.folder);
        if (root.view && root.view.applyPrefs)
            root.view.applyPrefs();
    }

    Connections {
        target: root.app
        function onPrefsChanged(): void {
            root.applyPrefs(root.folder);
            if (root.view && root.view.applyPrefs)
                root.view.applyPrefs();
        }
    }

    Connections {
        target: root.app
        ignoreUnknownSignals: true
        function onRenameRefused(target: url, name: string, folder: var): void {
            root.renameRefused(target, name, folder);
        }
    }

    Connections {
        target: root.folder
        ignoreUnknownSignals: true
        function onRedirected(url: url): void {
            root.navigate(url, false);
        }
        function onVolumeGone(volume: url): void {
            root.leaveVolume(volume);
        }
        // The same folder under the address it answers with: the tab, its history and the sidebar have that one.
        function onSentTo(from: url, to: url): void {
            const history = root.history.slice();
            history[root.historyIndex] = to;
            root.history = history;
            root.url = to;
        }
    }

    Component.onCompleted: {
        if (root.isApplications)
            root.app.loadRemovableApplications();
        if (root.restore) {
            root.sortKey = root.restore.sortKey;
            root.sortDescending = root.restore.sortDescending;
            root.groupBy = root.restore.groupBy !== undefined ? root.restore.groupBy : 0;
        }
        root.folder = root.createModel(root);
        root.applyGroups();
        if (root.restore && root.restore.history.length > 0) {
            root.history = root.restore.history;
            root.historyIndex = Math.max(0, Math.min(root.restore.historyIndex, root.history.length - 1));
            root.navigate(root.history[root.historyIndex], false);
        } else {
            root.navigate(root.startUrl, true);
        }
    }

    // What File > Reopen Closed Tab needs to bring this tab back.
    function snapshot(): var {
        return {url: root.url, history: root.history.slice(), historyIndex: root.historyIndex, viewMode: root.viewMode, sortKey: root.sortKey,
                sortDescending: root.sortDescending, groupBy: root.groupBy};
    }

    // Shown for the first time since the last start: its folder is listed now.
    function wake(): void {
        if (!root.asleep)
            return;
        root.asleep = false;
        root.navigate(root.url, false);
    }

    // View Options keeps the keyboard while the view changes under it.
    // Not into the folder beside the current one: its listing may end while the person works in the other.
    function focusView(): void {
        if (root.view && !root.besideKeyboard && !(root.win && root.win.viewOptionsShown === true))
            root.view.focusView();
    }

    // Navigation -------------------------------------------------------------------------------

    function navigate(asked: url, record: bool): void {
        if (String(asked) === "")
            return;
        // The address the folder is listed under (trash:/// is trash:/): the tab, its history and the sidebar see that one.
        const target = root.app.canonicalUrl(asked);
        // A navigation of the user's own ends a spring-loaded excursion: a later cancelled drag does not undo it.
        if (!root.springing)
            root.springOrigin = "";
        root.renameModel = null;
        searchTimer.stop();
        if (root.chooser) {
            if (root.searchText !== "")
                root.setSearch("");
        } else if (root.app.isFileSearch(target)) {
            // The field shows the search's own text (back and forward through searches, a saved search).
            root.searchText = root.app.searchQuery(target).text || "";
        } else {
            root.searchText = "";
            root.searchOrigin = "";
        }
        root.applyFolderView(target);
        root.url = target;
        if (!root.asleep)
            root.folder.url = target;
        // Go > Recent Folders (FilesApp keeps folders and servers only).
        if (!root.chooser && !root.asleep)
            root.app.noteFolder(target);
        if (record && !(root.historyIndex >= 0 && root.app.sameUrl(root.history[root.historyIndex], target))) {
            const h = Nav.pushHistory(root.history, root.historyIndex, target);
            root.history = h.entries;
            root.historyIndex = h.index;
        }
    }

    // The view and the arrangement of `target` (F-3). Column view sticks while browsing (the column view itself navigates
    // the tab), so a folder's own settings apply from the other views and when the tab opens.
    function applyFolderView(target: url): void {
        if (root.viewMode === "columns" && root.folder !== null && String(root.url) !== "")
            return;
        const stored = root.app.folderView(target);
        // A panel keeps its application's view in every folder; the arrangement is the folder's own, as in Files.
        if (!root.chooser)
            root.viewMode = Nav.viewFor(String(root.url) === "" && !root.restore ? "" : root.viewMode, stored.mode, root.app.viewMode);
        // Recents opens sorted by Date Last Opened, newest first, until arranged otherwise.
        // So does the Trash by the date of deletion (its Date column): what was thrown away a moment ago is first.
        const recents = root.app.isRecents(target);
        const trash = String(target) === "trash:/";
        const sort = Nav.sortFor(stored, recents ? root.app.recentsSortKey : trash ? 2 : root.app.sortKey, recents ? root.app.defaultDescending(root.app.recentsSortKey) : trash ? true : root.app.sortDescending, key => root.app.defaultDescending(key));
        root.setArrangement(sort.key, sort.descending);
        root.groupBy = Nav.groupFor(stored, recents, root.app.defaultView);
        root.listColumns = root.columnsFor(target, stored);
        root.iconSize = Nav.iconSizeFor(stored, root.app.defaultView, Tokens.filesIconSizes, Tokens.filesIconSize);
        root.applyGroups();
    }

    // The icon view's size (files.md F3): the shown folder's own, kept for it (F-3).
    property int iconSize: Tokens.filesIconSize
    readonly property bool iconsShown: viewLoader.kind === "icons"
    onIconSizeChanged: root.applyIconSize()
    onIconsShownChanged: root.applyIconSize()

    function applyIconSize(): void {
        if (root.folder)
            root.applyPrefs(root.folder);
    }

    function setIconSize(size: int): void {
        if (size === root.iconSize)
            return;
        if (root.view && root.view.resize)
            root.view.resize(() => root.iconSize = size);
        else
            root.iconSize = size;
        root.app.setFolderView(root.url, {iconSize: size});
    }

    // The icons `steps` sizes larger (smaller below 0): a notch of the wheel with Ctrl, Ctrl++ and Ctrl+-.
    function zoomIcons(steps: int): void {
        if (root.iconsShown)
            root.setIconSize(Nav.nextIconSize(Tokens.filesIconSizes, root.iconSize, steps));
    }

    // Ctrl+0: the size a folder without its own has.
    function resetIconSize(): void {
        if (root.iconsShown)
            root.setIconSize(Nav.iconSizeFor(null, root.app.defaultView, Tokens.filesIconSizes, Tokens.filesIconSize));
    }

    readonly property bool canEnlargeIcons: root.iconsShown && root.iconSize < Tokens.filesIconSizes[Tokens.filesIconSizes.length - 1]
    readonly property bool canReduceIcons: root.iconsShown && root.iconSize > Tokens.filesIconSizes[0]

    // View Options (ViewOptions.qml). A list that is not a folder (a search, Recents, Applications) opens in a way of its own: it is no
    // model for the folders.
    readonly property bool canBeDefault: root.folder !== null && !root.folder.isSearch && !root.folder.isApplications && !root.app.isRecents(root.url)

    // It looks as the folders without options of their own already do.
    readonly property bool isDefault: {
        const usual = root.app.defaultView;
        return root.viewMode === root.app.viewMode && root.sortKey === root.app.sortKey && root.sortDescending === root.app.sortDescending
            && root.groupBy === Nav.groupFor(null, false, usual) && root.iconSize === Nav.iconSizeFor(null, usual, Tokens.filesIconSizes, Tokens.filesIconSize)
            && Nav.sameColumns(root.listColumns, Nav.listColumnsFor(null, false, usual))
            && root.columnWidth === Nav.columnWidthFor(null, usual, Tokens.filesColumnWidth, Tokens.filesColumnMinWidth);
    }

    // The folders without options of their own open as this one from now on (FP-86).
    function useAsDefault(): void {
        root.app.setDefaultView({mode: root.viewMode, sortKey: root.sortKey, sortDescending: root.sortDescending, groupBy: root.groupBy,
                                 iconSize: root.iconSize, columns: root.listColumns, columnWidth: root.columnWidth});
    }

    // This folder has no options of its own any more: it shows the default ones.
    function followDefault(): void {
        root.app.forgetFolderView(root.url);
        root.viewMode = Nav.normalizeViewMode(root.app.viewMode);
        const recents = root.app.isRecents(root.url);
        root.setArrangement(recents ? root.app.recentsSortKey : root.app.sortKey, recents ? root.app.defaultDescending(root.app.recentsSortKey) : root.app.sortDescending);
        root.groupBy = Nav.groupFor(null, recents, root.app.defaultView);
        root.listColumns = root.columnsFor(root.url, null);
        root.iconSize = Nav.iconSizeFor(null, root.app.defaultView, Tokens.filesIconSizes, Tokens.filesIconSize);
        root.applyGroups();
    }

    // The widths (files.md, "Widths"). The preview pane has one, in every view and window; a column of the column view has its folder's
    // own, kept for it (F-3).
    property real draggedPaneWidth: 0
    readonly property real paneRoom: root.width - Tokens.filesViewMinWidth
    readonly property real paneWidth: Nav.paneWidth(root.draggedPaneWidth || root.app.previewWidth, Tokens.filesPreviewPaneWidth, Tokens.filesPreviewPaneMinWidth, root.paneRoom)

    function keepPaneWidth(width: real): void {
        root.app.previewWidth = width;
        root.draggedPaneWidth = 0;
    }

    // What a folder keeps of its view has changed, here or in another window.
    property int viewsRevision: 0
    readonly property real columnWidth: root.viewsRevision >= 0 ? root.columnWidthOf(root.url) : 0

    Connections {
        target: root.app
        ignoreUnknownSignals: true
        function onFolderViewChanged(): void {
            root.viewsRevision++;
        }
    }

    function columnWidthOf(url: url): real {
        return Nav.columnWidthFor(root.app.folderView(url), root.app.defaultView, Tokens.filesColumnWidth, Tokens.filesColumnMinWidth);
    }

    // The list view's columns beside Name, in order (files.md F4): the shown folder's own, kept for it (F-3).
    property var listColumns: Nav.defaultListColumns(false)
    readonly property bool listShown: viewLoader.kind === "list"

    function columnsFor(target: url, stored: var): var {
        return Nav.listColumnsFor(stored, root.app.isRecents(target), root.app.defaultView, root.isApplicationsUrl(target));
    }

    function setListColumns(columns: var): void {
        root.listColumns = columns;
        root.app.setFolderView(root.url, {columns: columns});
    }

    function toggleListColumn(id: string): void {
        const before = root.listColumns.length;
        root.setListColumns(Nav.toggleListColumn(root.listColumns, id));
        // An added column is the last one: a window too narrow for it scrolls to it.
        if (root.listColumns.length > before && root.view && root.view.showColumn)
            Qt.callLater(root.view.showColumn, root.listColumns.length);
    }

    function resetListColumns(): void {
        root.setListColumns(root.columnsFor(root.url, null));
    }

    function hasListColumn(id: string): bool {
        return root.listColumns.some(c => c.id === id);
    }

    // The columns one can show, in the order of their menu, with the words of Sort By.
    readonly property var listColumnChoices: [
        {id: "modified", text: root.isTrash ? qsTr("Deleted") : qsTr("Date Modified")}, {id: "size", text: qsTr("Size")}, {id: "kind", text: root.isTrash ? qsTr("Was in") : qsTr("Kind")},
        {id: "created", text: qsTr("Date Created")}, {id: "opened", text: qsTr("Date Last Opened")}, {id: "tags", text: qsTr("Tags")},
        {id: "application", text: qsTr("App")}, {id: "comment", text: qsTr("Comment")}
    ]

    function listColumnItems(): var {
        return root.listColumnChoices.map(c => ({id: "column:" + c.id, text: c.text, checked: root.hasListColumn(c.id)}))
            .concat([{separator: true}, {id: "defaultColumns", text: qsTr("Default Columns")}]);
    }

    // The menu of the list's header, at window coordinates; the keyboard goes back to `from`.
    function listColumnMenu(x: real, y: real, from: Item, keyboard: bool): void {
        root.win.menuLayer.open(root.listColumnItems(), x, y, id => root.runAction(id, root.folder), from, keyboard);
    }

    // The listing groups as the tab says, in the views that show groups (never the column view's own listings).
    function applyGroups(): void {
        if (root.folder)
            root.folder.groupBy = root.groupsShown ? root.groupBy : 0;
    }

    // View > Group By: kept for the shown folder (F-3).
    function setGroupBy(by: int): void {
        root.groupBy = by;
        if (by > 0)
            root.lastGroupBy = by;
        root.applyGroups();
        root.app.setFolderView(root.url, {groupBy: by});
    }

    function toggleGroups(): void {
        root.setGroupBy(root.groupBy > 0 ? 0 : root.lastGroupBy);
    }

    function setArrangement(key: int, descending: bool): void {
        if (key === root.sortKey && descending === root.sortDescending)
            return;
        root.sortKey = key;
        root.sortDescending = descending;
        if (root.folder)
            root.applyPrefs(root.folder);
        if (root.view && root.view.applyPrefs)
            root.view.applyPrefs();
    }

    // After going up or back, select the folder we came from, so the keyboard carries on from there.
    function selectChild(previous: url): void {
        const item = root.app.itemOf(previous);
        if (root.app.isDirectChild(root.url, item))
            root.folder.expect(item, false);
    }

    function back(): void {
        if (!root.canBack)
            return;
        const previous = root.url;
        root.historyIndex -= 1;
        root.navigate(root.history[root.historyIndex], false);
        root.selectChild(previous);
    }

    function forward(): void {
        if (!root.canForward)
            return;
        root.historyIndex += 1;
        root.navigate(root.history[root.historyIndex], false);
    }

    function up(): void {
        if (root.segments.length < 2)
            return;
        const previous = root.url;
        root.navigate(root.segments[root.segments.length - 2].url, true);
        root.selectChild(previous);
    }

    // A view chosen for the shown folder: it opens in that view from now on (F-3).
    function setViewMode(mode: string): void {
        const m = Nav.normalizeViewMode(mode);
        const leavingColumns = root.viewMode === "columns" && m !== "columns";
        root.viewMode = m;
        if (root.chooser)
            root.chooser.viewChosen(m);
        else
            root.app.setFolderView(root.url, {mode: m});
        // Column view kept one arrangement for all its columns: the folder now shown alone takes its own.
        if (leavingColumns) {
            const sort = Nav.sortFor(root.app.folderView(root.url), root.app.sortKey, root.app.sortDescending, key => root.app.defaultDescending(key));
            root.setArrangement(sort.key, sort.descending);
            root.listColumns = root.columnsFor(root.url, root.app.folderView(root.url));
            root.iconSize = Nav.iconSizeFor(root.app.folderView(root.url), root.app.defaultView, Tokens.filesIconSizes, Tokens.filesIconSize);
        }
        Qt.callLater(root.focusView);
    }

    // Ctrl+1 .. Ctrl+4.
    function setViewModeByNumber(number: int): void {
        const m = Nav.viewModeForShortcut(number);
        if (m !== "")
            root.setViewMode(m);
    }

    // View > Show Preview (Shift+Cmd+P): the gallery's pane, the column view's preview column, or the pane beside the icon
    // and list views (three settings, as each view keeps its own in the Finder).
    readonly property bool previewShown: root.halfWindow && viewLoader.kind !== "columns" ? false : viewLoader.kind === "gallery" ? root.app.galleryInfo : viewLoader.kind === "columns" ? root.app.columnPreview : root.app.previewPane

    function togglePreview(): void {
        if (root.halfWindow && viewLoader.kind !== "columns")
            root.win.showNotice(qsTr("With two folders the preview has no room. The selection card shows the same (Ctrl+Alt+I)."));
        else if (viewLoader.kind === "gallery")
            root.app.galleryInfo = !root.app.galleryInfo;
        else if (viewLoader.kind === "columns")
            root.app.columnPreview = !root.app.columnPreview;
        else
            root.app.previewPane = !root.app.previewPane;
    }

    // The search field (SearchCapsule). A panel filters the shown folder by name. Files searches (ADR-0027, Finder-Search):
    // typing shows a search location, the home folder by default, once typing rests (Tokens.filesSearchDelay); each new
    // text replaces the search in the history rather than adding to it. Emptying the field goes back to the folder the
    // search started from, unless the search has rows of its own (or is a saved search, a smart folder).
    function setSearch(text: string): void {
        root.searchText = text;
        if (root.chooser) {
            root.folder.filterText = text;
            return;
        }
        if (text === "") {
            searchTimer.stop();
            root.applySearch();
        } else {
            searchTimer.restart();
        }
    }

    // Return in the field: the search typed so far starts now.
    function flushSearch(): void {
        if (searchTimer.running) {
            searchTimer.stop();
            root.applySearch();
        }
    }

    Timer {
        id: searchTimer
        interval: Tokens.filesSearchDelay
        onTriggered: root.applySearch()
    }

    function applySearch(): void {
        const q = root.searchQuery.valid ? root.searchQuery : null;
        const criteria = q ? q.criteria : [];
        if (root.searchText.trim() === "" && criteria.length === 0 && String(root.searchOrigin) !== "") {
            root.endSearch();
            return;
        }
        if (!q && root.searchText.trim() === "")
            return;
        root.showSearch({text: root.searchText, folder: q ? q.folder : root.startScope(), criteria: criteria});
    }

    // Where a search typed in this folder looks first: the home folder, or the folder when Files' settings say so and it can be looked
    // in. The scope bar changes it for the search shown.
    function startScope(): url {
        const here = String(root.url).startsWith("file:") && !root.app.sameUrl(root.url, "file://" + encodeURI(root.app.homePath));
        return root.app.searchesFolder && here ? root.url : "";
    }

    // Shows `query` ({text, folder, criteria}): in place of the shown search, or as a new location after a folder.
    function showSearch(query: var): void {
        const target = root.app.searchUrl(query);
        if (root.fileSearch) {
            root.replaceLocation(target);
            return;
        }
        const origin = root.url;
        root.navigate(target, true);
        root.searchOrigin = origin;
    }

    // Shows `target` in place of the current history entry (a search refined as one types).
    function replaceLocation(target: url): void {
        const origin = root.searchOrigin;
        const text = root.searchText;
        root.navigate(target, false);
        root.searchOrigin = origin;
        root.searchText = text;
        if (root.historyIndex >= 0) {
            const h = root.history.slice();
            h[root.historyIndex] = target;
            root.history = h;
        }
    }

    // Leaves a typed search for the folder it started from (Esc, the field emptied): back in the history when the search
    // came right after it, so the forward list stays as it was.
    function endSearch(): void {
        const origin = root.searchOrigin;
        if (String(origin) === "")
            return;
        if (root.canBack && root.app.sameUrl(root.history[root.historyIndex - 1], origin)) {
            root.historyIndex -= 1;
            root.history = root.history.slice(0, root.historyIndex + 1);
            root.navigate(origin, false);
        } else {
            root.replaceLocation(origin);
        }
    }

    // The scope bar: "" searches the home folder, a folder URL searches that folder and below.
    function setSearchScope(folder: var): void {
        const q = root.searchQuery;
        if (!q.valid)
            return;
        root.showSearch({text: root.searchText, folder: folder, criteria: q.criteria});
    }

    // The folder the scope bar offers beside the home folder: the search's own, else the folder it started from; none when that is
    // the home folder.
    readonly property url searchScopeFolder: {
        if (!root.searchQuery.valid)
            return "";
        if (String(root.searchQuery.folder) !== "")
            return root.searchQuery.folder;
        const origin = String(root.searchOrigin);
        return origin.startsWith("file:") && decodeURIComponent(origin) !== "file://" + root.app.homePath ? root.searchOrigin : "";
    }

    // The + and - of the filter rows: a row added below `index` (-1: first), a row removed, a row changed.
    function addCriterion(index: int): void {
        const q = root.searchQuery;
        if (!q.valid)
            return;
        const rows = q.criteria.slice();
        rows.splice(index + 1, 0, root.app.searchCriterion("kind"));
        root.showSearch({text: root.searchText, folder: q.folder, criteria: rows});
    }

    function removeCriterion(index: int): void {
        const q = root.searchQuery;
        if (!q.valid)
            return;
        const rows = q.criteria.slice();
        rows.splice(index, 1);
        if (rows.length === 0 && root.searchText.trim() === "" && String(root.searchOrigin) !== "") {
            root.endSearch();
            return;
        }
        root.showSearch({text: root.searchText, folder: q.folder, criteria: rows});
    }

    function setCriterion(index: int, row: var): void {
        const q = root.searchQuery;
        if (!q.valid || index < 0 || index >= q.criteria.length)
            return;
        const rows = q.criteria.slice();
        rows[index] = row;
        root.showSearch({text: root.searchText, folder: q.folder, criteria: rows});
    }

    // Header click in the list view, or a Sort By menu choice.
    // The shown folder keeps the arrangement chosen for it (F-3).
    function sortBy(key: int, toggle: bool): void {
        const next = toggle ? Nav.sortClick(root.sortKey, root.sortDescending, key, root.app.defaultDescending(key))
                            : {key: key, descending: root.app.defaultDescending(key)};
        root.setArrangement(next.key, next.descending);
        root.app.setFolderView(root.url, {sortKey: next.key, sortDescending: next.descending});
    }

    function setSortDescending(on: bool): void {
        root.setArrangement(root.sortKey, on);
        root.app.setFolderView(root.url, {sortKey: root.sortKey, sortDescending: on});
    }

    // Opening ------------------------------------------------------------------------------------

    // A double-click. Cmd-double-click on a folder opens it in a new tab (Finder).
    // What a row opens as a folder: a folder, or an archive when the settings ask for it (ADR-0089); "" for a file.
    function folderAt(model: var, row: int): string {
        const url = model.urlAt(row);
        return model.isDirAt(row) ? String(url) : !root.chooser && root.app.archivesAsFolders ? String(root.app.archiveFolder(url)) : "";
    }

    function activate(row: int, model: var, modifiers: int): void {
        if (row < 0)
            return;
        // A panel: a folder opens in it, a file is chosen (when the panel can take it); an application is never started
        // from a panel: Choose Application chooses it (FilePanel.fileActivated), any other panel leaves it alone (a Save
        // panel would take its name).
        if (root.chooser) {
            if (model.isApplications) {
                if (root.chooser.choosingApp === true)
                    root.chooser.fileActivated(model, row);
                return;
            }
            if (model.isDirAt(row))
                root.navigate(model.urlAt(row), true);
            else
                root.chooser.fileActivated(model, row);
            return;
        }
        if (model.isApplications) {
            root.app.launchApplication(model.urlAt(row));
            return;
        }
        const folder = root.folderAt(model, row);
        if (folder !== "" && (modifiers & Qt.ControlModifier))
            root.win.newTab(folder, null);
        else if (folder !== "")
            root.navigate(folder, true);
        else
            root.app.open([model.urlAt(row)]);
    }

    function openSelection(): void {
        const m = root.activeFolder;
        const rows = m.selectedRows();
        if (root.chooser) {
            // Cmd+Down: one folder opens in the panel; anything else is the panel's default button.
            if (rows.length === 1 && m.isDirAt(rows[0]))
                root.navigate(m.urlAt(rows[0]), true);
            else
                root.chooser.pressDefault();
            return;
        }
        if (rows.length === 0)
            return;
        if (m.isApplications) {
            // Finder opens every selected application (bounded here).
            for (let i = 0; i < Math.min(rows.length, 10); i++)
                root.app.launchApplication(m.urlAt(rows[i]));
            return;
        }
        const files = [];
        let firstDir = null;
        for (let i = 0; i < rows.length; i++) {
            const folder = root.folderAt(m, rows[i]);
            if (folder !== "") {
                if (firstDir === null)
                    firstDir = folder;
                else
                    root.win.newTab(folder, null);
            } else {
                files.push(m.urlAt(rows[i]));
            }
        }
        if (files.length > 0)
            root.app.open(files);
        if (firstDir !== null)
            root.navigate(firstDir, true);
    }

    // The stick or the disk of the shown folder is gone: back to the last folder that is not on it, else home, with a word for it. Its
    // folders leave the history: there is nothing to go back to.
    function leaveVolume(volume: url): void {
        const kept = root.history.filter((url, i) => i <= root.historyIndex && !root.app.isInside(url, volume));
        root.history = kept.length > 0 ? kept : [root.app.standardFolder("home")];
        root.historyIndex = root.history.length - 1;
        root.navigate(root.history[root.historyIndex], false);
        root.win.showNotice(qsTr("“%1” isn’t connected any more.").arg(DisplayName.text(root.win.folderName(volume))));
    }

    // Selection actions --------------------------------------------------------------------------

    // A folder that can't be written says so when a key asks for a change there, instead of nothing at all.
    readonly property bool readOnly: {
        const m = root.folder;
        return root.chooser === null && m !== null && m.writable === false && !m.isTrash && !m.isSearch && !m.isApplications && !root.app.isRecents(m.url) && !m.loading && (m.error ?? "") === "";
    }
    function sayReadOnly(): void {
        root.win.showNotice(qsTr("This folder is read-only: you can open and copy its items, not change them."));
    }
    // The selected items are on a server or a phone, which have no Trash.
    readonly property bool withoutTrash: {
        const m = root.activeFolder;
        return m !== null && m.selectedCount > 0 && !m.isTrash && !m.isApplications && root.app.hasTrash !== undefined && !root.app.hasTrash(m.selectedUrls());
    }

    function selection(): var {
        return root.activeFolder ? root.activeFolder.selectedUrls() : [];
    }

    function trashSelection(): void {
        const urls = root.selection();
        if (urls.length === 0)
            return;
        if (root.activeFolder.isApplications) {
            // Finder: moving an app out of Applications to the Trash uninstalls it. Here the Store is asked (ADR-0046 D1) and shows
            // its own alert, the only confirmation; anything it may not remove is refused with the permission message (the
            // location is read-only).
            if (root.applicationRemovable()) {
                root.app.uninstallApplication(root.selectedApplicationId());
                return;
            }
            root.app.trash(urls);
            return;
        }
        if (root.activeFolder.isTrash) {
            root.app.restore(urls);
        } else if (!root.activeFolder.isSearch && root.activeFolder.writable === false) {
            root.sayReadOnly();
        } else if (root.withoutTrash) {
            const message = urls.length === 1 ? qsTr("This place has no Trash: “%1” will be deleted at once, and can’t be brought back.").arg(DisplayName.text(root.activeFolder.nameAt(root.activeFolder.selectedRows()[0])))
                                              : qsTr("This place has no Trash: %n items will be deleted at once, and can’t be brought back.", "", urls.length);
            root.win.confirm(qsTr("Delete immediately?"), message, qsTr("Delete"), () => root.app.deletePermanently(urls));
        } else {
            root.app.trash(urls);
        }
    }

    function putBack(): void {
        root.app.restore(root.selection());
    }

    function deleteImmediately(): void {
        const urls = root.selection();
        if (urls.length === 0 || root.activeFolder.isApplications)
            return;
        const message = urls.length === 1 ? qsTr("“%1” will be deleted immediately. You can’t undo this action.").arg(DisplayName.text(root.activeFolder.nameAt(root.activeFolder.selectedRows()[0])))
                                          : qsTr("%n items will be deleted immediately. You can’t undo this action.", "", urls.length);
        root.win.confirm(qsTr("Delete immediately?"), message, qsTr("Delete"), () => root.app.deletePermanently(urls));
    }

    function emptyTrash(): void {
        if (root.app.devSession)
            return;
        root.win.confirm(qsTr("Are you sure you want to permanently erase the items in the Trash?"), qsTr("You can’t undo this action."), qsTr("Empty Trash"), () => root.app.emptyTrash());
    }

    function copySelection(cut: bool): void {
        const urls = root.selection();
        if (urls.length > 0 && root.activeFolder.isApplications) {
            // Copy puts the applications' desktop entries on the clipboard; Cut is refused with the permission message
            // (FilesApp.copyToClipboard), as Finder refuses to move an app of a folder you cannot write.
            root.app.copyToClipboard(urls, cut);
            return;
        }
        if (urls.length > 0 && !(cut && !root.itemsEditable(root.activeFolder)))
            root.app.copyToClipboard(urls, cut);
    }

    // Items can be renamed, cut and moved to the Trash in a writable folder, and in a tag search (each item stays in its
    // own folder; KIO reports a refusal). Nothing can be created in a tag search (FolderModel.writable is false).
    function itemsEditable(m: var): bool {
        return root.chooser === null && m !== null && !m.isTrash && (m.writable || m.isSearch);
    }

    // `into`: a listing a menu was opened on (a column's background); else the title's folder (targetFolder).
    function paste(into: var): void {
        const m = into ? into : root.targetFolder;
        if (m && m.writable && (root.app.canPaste || (!root.chooser && !root.isTrash && (root.app.clipboardContent ?? "") !== "")))
            root.app.paste(m.url, m);
    }

    // Edit > Move Item Here (⌥⌘V, decision F-6): the copied items moved into the shown folder.
    function moveHere(into: var): void {
        const m = into ? into : root.targetFolder;
        if (root.chooser === null && m && m.writable && root.app.canPaste)
            root.app.moveHere(m.url, m);
    }

    // The folder shown beside this one (BrowserWindow.facing), when items can be put in it.
    readonly property var otherFolder: {
        const other = root.win?.facing;
        const into = other && other !== root ? other.targetFolder : null;
        return into && into.writable && !into.isTrash ? into : null;
    }

    // The two folders selected, to compare them; none when it is anything else.
    function pickedFolders(): var {
        const m = root.activeFolder;
        const rows = m && m.selectedCount === 2 ? m.selectedRows() : [];
        return rows.length === 2 && rows.every(r => m.isDirAt(r)) ? m.selectedUrls() : [];
    }

    // Edit > Copy to the Other Folder (Shift+F5), Move to the Other Folder (Shift+F6).
    function sendSelection(move: bool): void {
        const m = root.activeFolder;
        if (!m || m.selectedCount === 0)
            return;
        if (root.otherFolder === null)
            root.win.showNotice(qsTr("Nothing can be put in the other folder."));
        else if (move && !root.itemsEditable(m))
            root.win.showNotice(qsTr("What is in this folder can’t be moved."));
        else
            root.app.transfer(root.selection(), root.otherFolder.url, root.otherFolder, move);
    }

    function newFolder(into: var): void {
        const m = into ? into : root.targetFolder;
        if (m && m.writable)
            root.app.newFolder(m.url, m);
        else if (root.readOnly)
            root.sayReadOnly();
    }

    // New File: an empty text file (`template` empty) or a copy of a template, in the folder shown (docs/specs/files.md, "New files").
    function newFile(template: string, into: var): void {
        const m = into ? into : root.targetFolder;
        if (m && m.writable)
            root.app.newFile(m.url, template, m);
    }

    // The entries of New File, in the background menu and the File menu.
    function newFileItems(): var {
        const items = [{id: "newFile:", text: qsTr("Text File")}];
        const templates = root.app.templates;
        if (templates.length > 0)
            items.push({separator: true});
        for (const one of templates)
            items.push({id: "newFile:" + one.file, text: DisplayName.text(one.name)});
        if (root.app.hasTemplatesFolder)
            items.push({separator: true}, {id: "templatesFolder", text: qsTr("Open Templates Folder")});
        return items;
    }

    function duplicateSelection(): void {
        const urls = root.selection();
        if (urls.length > 0 && root.activeFolder.writable)
            root.app.duplicate(urls, root.activeFolder);
    }

    function canRename(): bool {
        const m = root.activeFolder;
        return m !== null && m.selectedCount === 1 && root.itemsEditable(m);
    }

    // Tags ---------------------------------------------------------------------------------------

    // Colour tag `index` on the selection: removed when every item has it, else added (FilesApp.toggleColorTag).
    function toggleColorTag(index: int): void {
        const urls = root.selection();
        if (urls.length > 0)
            root.app.toggleColorTag(urls, index);
    }

    // A sidebar tag: the items tagged `tag` in the shown folder and below (a tag search keeps its folder).
    function showTag(tag: string): void {
        root.navigate(root.app.tagSearchUrl(tag, root.url), true);
    }

    // The colour row of the item menu: the seven tags with the selection's state, or the reason it can't be tagged.
    function tagRow(model: var): var {
        const urls = model.selectedUrls();
        const reason = root.app.tagsUnavailable(urls);
        return {
            id: "tags",
            swatches: TagColors.swatches(Tokens, root.app.colorTagNames, reason === "" ? root.app.colorTagStates(urls) : []),
            enabled: reason === "",
            caption: reason !== "" ? reason : qsTr("Tags"),
            accessibleName: qsTr("Tags")
        };
    }

    function renameSelection(): void {
        // Several items: their sheet, with the same key.
        if (root.activeFolder && root.activeFolder.selectedCount > 1) {
            if (!root.chooser && root.itemsEditable(root.activeFolder))
                root.win.renameItems(root.selection(), root.activeFolder);
            else if (root.readOnly)
                root.sayReadOnly();
            return;
        }
        if (root.activeFolder && root.activeFolder.isApplications && root.activeFolder.selectedCount === 1) {
            // F2 on an application: the refusal Finder gives for an item you cannot rename, not silence.
            root.app.rename(root.activeFolder.urlAt(root.activeFolder.selectedRows()[0]), "", root.activeFolder);
            return;
        }
        if (!root.canRename()) {
            if (root.readOnly && root.activeFolder && root.activeFolder.selectedCount > 0)
                root.sayReadOnly();
            return;
        }
        root.startRename(root.activeFolder, root.activeFolder.selectedRows()[0]);
    }

    function startRename(model: var, row: int): void {
        if (root.chooser)
            return;
        root.renameDraft = "";
        root.renameModel = model;
        root.renameTarget = model.urlAt(row);
        root.renamesFolder = model.isDirAt(row);
    }

    function isRenaming(model: var, url: url): bool {
        return root.renameModel !== null && root.renameModel === model && root.app.sameUrl(url, root.renameTarget);
    }

    function commitRename(name: string): void {
        const m = root.renameModel;
        const target = root.renameTarget;
        root.renameModel = null;
        const change = m && !root.renamesFolder && root.app.warnsExtension ? root.app.extensionChange(target, name) : {};
        if (change.from !== undefined) {
            root.win.askExtension(change, keep => root.app.rename(target, keep ? change.kept : name, m));
            return;
        }
        // FilesApp.rename ignores an unchanged name; a refused one opens the field again (renameRefused), at once or once the
        // job has failed.
        if (m)
            root.app.rename(target, name, m);
        Qt.callLater(root.renameEnded);
    }

    // The keyboard goes back to the view, unless a field is open (a refused name).
    function renameEnded(): void {
        if (root.renameModel === null)
            root.focusView();
    }

    // The name was refused; the banner says why. The field opens again on what was typed, on the same item, unless the user has
    // gone elsewhere since (another rename, another folder).
    function renameRefused(target: url, name: string, model: var): void {
        if (root.renameModel !== null || !model || (model !== root.folder && model !== root.activeFolder) || model.rowForUrl(target) < 0)
            return;
        root.renameDraft = name;
        root.renameTarget = target;
        root.renameModel = model;
    }

    function cancelRename(): void {
        root.renameModel = null;
        Qt.callLater(root.renameEnded);
    }

    // What a card says of the selection: one item, several in one card (R-6.13.8), or the folder when nothing is selected.
    function cardInfo(): var {
        const m = root.activeFolder;
        const rows = m.selectedRows();
        return rows.length > 1 ? m.sharedInfo() : m.info(rows.length === 1 ? rows[0] : -1);
    }

    function getInfo(): void {
        root.win.showInfo(root.cardInfo(), false);
    }

    // Previous Versions… (ADR-0104): of the one item selected, else of the folder shown. "" where the backups have nothing (not on
    // this computer, outside the home folder, in the Trash) and while no backup is set up.
    function versionsTarget(model: var): var {
        const m = model ?? root.activeFolder;
        if (!m || root.chooser || m.isTrash || m.isApplications || !root.app.versions || !root.app.versions.available())
            return null;
        const rows = m.selectedRows();
        if (rows.length > 1 || (rows.length === 0 && m.isSearch))
            return null;
        const info = m.info(rows.length === 1 ? rows[0] : -1);
        return info && info.url !== undefined && root.app.versions.pathOf(info.url) !== "" ? info : null;
    }

    function showVersions(): void {
        const info = root.versionsTarget(root.activeFolder);
        if (info)
            root.win.showVersions(info);
    }

    // Whether Customize Folder applies to the selection (local folders only).
    function canCustomize(): bool {
        const m = root.activeFolder;
        const rows = m.selectedRows();
        return rows.length > 0 && rows.every(r => m.isDirAt(r)) && root.app.folderStyleUnavailable(m.selectedUrls()) === "";
    }

    function customizeSelection(): void {
        const m = root.activeFolder;
        const rows = m.selectedRows();
        if (rows.length === 0 || !rows.every(r => m.isDirAt(r)))
            return;
        const info = m.info(rows[0]);
        root.win.customizeFolders(m.selectedUrls(), rows.length === 1 ? info.name : qsTr("%n Folders", "", rows.length), info.iconName);
    }

    // The Glance that is open shows this tab's selection (ADR-0084): it follows it, and the selection follows its arrows.
    readonly property bool glancing: (root.app.glanceOwner ?? null) === root

    function glance(): void {
        // An application has no content to look at: its card says what it is (R-6.13.5).
        if (root.activeFolder && root.activeFolder.isApplications) {
            root.getInfo();
            return;
        }
        const list = root.activeFolder ? root.activeFolder.glanceList() : {};
        if ((list.places ?? []).length === 0)
            return;
        if (list.several && list.total > list.places.length && root.win.showNotice)
            root.win.showNotice(qsTr("Glance shows %1 of the %2 items selected.").arg(list.places.length).arg(list.total));
        root.app.glance(list, root);
    }

    // Space and Ctrl+Y: the same key closes what it opened.
    function toggleGlance(): void {
        if (root.glancing)
            root.app.closeGlance();
        else
            root.glance();
    }

    function followGlance(): void {
        if (root.glancing && root.activeFolder && !root.activeFolder.isApplications)
            root.app.followGlance(root.activeFolder.glanceList());
    }

    Connections {
        target: root.activeFolder
        enabled: root.glancing

        // Once for a move that clears a selection and makes another.
        function onSelectionChanged(): void {
            Qt.callLater(root.followGlance);
        }
    }

    Connections {
        target: root.app
        enabled: root.glancing
        ignoreUnknownSignals: true

        // The window may show another folder by now: its selection is left alone.
        function onGlanceMoved(url: url, several: bool): void {
            const model = root.activeFolder;
            if (!model || model.rowForUrl(url) < 0)
                return;
            if (several)
                model.lookAt(url);
            else
                model.selectUrls([url]);
        }

        function onGlanceOpens(url: url): void {
            const row = root.activeFolder ? root.activeFolder.rowForUrl(url) : -1;
            if (row >= 0)
                root.activate(row, root.activeFolder, Qt.NoModifier);
        }
    }

    // File > Show Original (⌘R): the item a selected alias (a symbolic link) points to, selected in its folder.
    function showOriginal(): void {
        const urls = root.selection();
        if (urls.length !== 1)
            return;
        const target = root.app.linkTarget(urls[0]);
        if (String(target) === "") {
            root.win.showNotice(qsTr("The original item can’t be found."));
            return;
        }
        const s = String(target);
        const parent = s.substring(0, s.lastIndexOf("/"));
        root.navigate(Qt.url(parent === "file://" ? "file:///" : parent), true);
        root.folder.expect(target, false);
    }

    // Items this tab was opened to show (Files --select, ADR-0082): selected once their folder is listed. One that is not there,
    // or that is hidden, is said: another application asked for it, the person may wait for it.
    property var wantedItems: []
    function showItems(urls: var): void {
        root.wantedItems = urls;
        for (const url of urls)
            root.folder.expect(url, false);
        root.checkWanted();
    }

    function checkWanted(): void {
        if (root.wantedItems.length === 0 || !root.folder || root.folder.loading)
            return;
        const missing = root.folder.error === "" ? root.wantedItems.filter(url => root.folder.rowForUrl(url) < 0) : [];
        // A folder slower to list than an expectation lasts: asked again, now that its rows are there.
        for (const url of root.wantedItems)
            if (missing.indexOf(url) < 0 && !root.folder.isSelected(root.folder.rowForUrl(url)))
                root.folder.expect(url, false);
        root.wantedItems = [];
        if (missing.length === 0)
            return;
        const name = Nav.fileName(missing[0]);
        // The banner, not the status bar: the window has just opened, and the message must last until it is looked at.
        root.win.showBanner(name.startsWith(".") && !root.app.showHidden ? qsTr("“%1” is hidden: Show Hidden Files shows it.").arg(DisplayName.text(name))
                                                                         : qsTr("“%1” isn’t in this folder.").arg(DisplayName.text(name)));
    }

    Connections {
        target: root.wantedItems.length > 0 ? root.folder : null
        function onLoadingChanged(): void {
            root.checkWanted();
        }
    }

    // File > New Folder with Selection (⌃⌘N): the selected items moved into a new folder, then renamed in place.
    // File > Add to Sidebar (the Finder's ⌃⌘T, Ctrl+Super+T here; FP-27): the selected folders, or the shown folder when
    // nothing is selected, join the sidebar's Favorites (FilesApp keeps the folders and lists a removed standard place again).
    function sidebarCandidates(): var {
        const m = root.activeFolder;
        if (!m || root.chooser || m.isTrash)
            return [];
        // Nothing selected: the shown folder, never a search, a tag search or Recents (FilesApp.sidebarCandidate).
        if (m.selectedCount === 0)
            return root.app.inSidebar(root.url) || !root.app.sidebarCandidate(root.url) ? [] : [root.url];
        const rows = m.selectedRows();
        if (m.isApplications || !rows.every(r => m.isDirAt(r)))
            return [];
        return rows.map(r => m.urlAt(r)).filter(u => !root.app.inSidebar(u));
    }

    // New Terminal at Folder (decision F-7; first-class since the owner report of 2026-11-22: "opening a terminal from a folder
    // takes acrobatics through Services"): the one folder selected in `model` (the focused listing when null), else the folder
    // the title shows; "" when that is no folder on this computer (a server, the Trash, a search, Recents, Applications, several
    // items or a file selected), and the items that open it are dimmed. Opens the default terminal there (FilesApp.openTerminal).
    function terminalTarget(model: var): string {
        const m = model ? model : root.activeFolder;
        if (!m || root.chooser)
            return "";
        if (m.selectedCount > 0) {
            const rows = m.selectedRows();
            if (rows.length !== 1 || !m.isDirAt(rows[0]) || m.isTrash || m.isApplications)
                return "";
            const u = String(m.urlAt(rows[0]));
            return u.startsWith("file:") ? u : "";
        }
        const shown = model ? model : root.targetFolder;
        if (!shown || shown.isTrash || shown.isApplications || shown.isSearch)
            return "";
        const here = String(shown.url);
        return here.startsWith("file:") ? here : "";
    }

    function openTerminal(model: var): void {
        const target = root.terminalTarget(model);
        if (target !== "")
            root.app.openTerminal(target);
    }

    function addToSidebar(): void {
        const urls = root.sidebarCandidates();
        if (urls.length > 0)
            root.app.addToSidebar(urls, -1);
    }

    function newFolderWithSelection(): void {
        const m = root.activeFolder;
        const urls = root.selection();
        if (urls.length === 0 || !m || !m.writable || m.isSearch)
            return;
        root.app.newFolderWithItems(urls, m.url, m);
    }

    function showInEnclosingFolder(): void {
        const urls = root.selection();
        if (urls.length === 0)
            return;
        const target = urls[0];
        // A panel's filter hides the rest of the folder; a search location is left below.
        if (root.chooser && root.searchText !== "")
            root.setSearch("");
        // A tag search lists items of several folders: open the item's own folder, with the item selected.
        if (root.folder.isSearch) {
            const s = String(target);
            root.navigate(Qt.url(s.substring(0, s.lastIndexOf("/"))), true);
        }
        root.folder.expect(target, false);
    }

    function dropUrls(urls: var, destination: url, model: var): void {
        // FilesApp refuses a drop on the Applications location with the permission message.
        springTimer.stop();
        root.springOrigin = "";
        // A panel never moves or copies: an item dropped on it is shown and selected there.
        if (root.chooser) {
            // With the items the documents portal names for a drag from another app, without waiting for it.
            if (root.app.dropInPanel)
                root.app.dropInPanel(urls, root.chooser);
            else
                root.chooser.reveal(urls);
            return;
        }
        root.app.drop(urls, destination, model);
    }

    // Spring-loaded folders (Finder): a drag that rests on a folder (a row of a view or a sidebar place) opens it in this
    // tab after Tokens.filesSpringDelay. When a drag that Files started ends without a drop, the tab goes back to where it
    // was before the first spring (Main.qml dragEnded); a drop, or a navigation of the user's own, keeps it.
    property url springTarget
    property url springOrigin
    property bool springing: false
    // The spring delay runs for `springTarget`: that target shows the wait as the horizon line filling under it (owner decision
    // Q-53, docs/design-system.md section 12.19).
    readonly property bool springWaiting: springTimer.running

    function springHover(target: url): void {
        root.springTarget = target;
        springTimer.restart();
    }

    function springLeave(target: url): void {
        if (String(root.springTarget) === String(target))
            springTimer.stop();
    }

    // The view a system drag started from, while it runs (else ""). Drag.Automatic runs QDrag::exec in a nested event loop,
    // and Qt Quick's drag uses the item that started it after exec returns: destroying that view meanwhile (a spring-loaded
    // folder whose own view is another, a search ending) would free it under the drag. So the tab keeps showing this view
    // until the drag has ended (Nav.shownView); the folder's own view follows then.
    property string dragView: ""

    // A view starts a system drag (just before its Drag.active turns true).
    function dragStarted(): void {
        root.dragView = viewLoader.kind;
    }

    function releaseDragView(): void {
        root.dragView = "";
    }

    // A drag Files started (from any view) ended; `dropAction` is what the target did with it.
    function dragFinished(dropAction: int): void {
        if (root.win)
            root.win.manager.dragEnded(dropAction !== Qt.IgnoreAction);
        // Called from the drag's own dragFinished signal: the view may only change once that call has returned.
        Qt.callLater(root.releaseDragView);
    }

    function springEnd(dropped: bool): void {
        springTimer.stop();
        const origin = root.springOrigin;
        root.springOrigin = "";
        if (!dropped && String(origin) !== "")
            root.navigate(origin, true);
    }

    Timer {
        id: springTimer
        interval: Tokens.filesSpringDelay
        onTriggered: {
            if (String(root.springTarget) === "" || root.app.sameUrl(root.springTarget, root.url))
                return;
            if (String(root.springOrigin) === "") {
                root.springOrigin = root.url;
                root.win.manager.springStarted(root);
            }
            root.springing = true;
            root.navigate(root.springTarget, true);
            root.springing = false;
            // The folder's view now lies under the pointer: it becomes the drop target without the pointer moving.
            Qt.callLater(() => root.app.refreshDrag(root.win));
        }
    }

    // Keyboard -----------------------------------------------------------------------------------

    function keyName(key: int): string {
        switch (key) {
        case Qt.Key_Left:
            return "left";
        case Qt.Key_Right:
            return "right";
        case Qt.Key_Up:
            return "up";
        case Qt.Key_Down:
            return "down";
        case Qt.Key_Home:
            return "home";
        case Qt.Key_End:
            return "end";
        case Qt.Key_PageUp:
            return "pageup";
        case Qt.Key_PageDown:
            return "pagedown";
        }
        return "";
    }

    // Shared key handling of the views. `mover(keyName)` returns the next row for a navigation key.
    function handleViewKey(event: var, model: var, mover: var): void {
        const ctrl = (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) !== 0;
        const name = root.keyName(event.key);
        if (name !== "" && !ctrl) {
            const next = mover(name);
            if (next >= 0)
                model.select(next, (event.modifiers & Qt.ShiftModifier) ? Qt.ShiftModifier : 0);
            event.accepted = true;
            return;
        }
        switch (event.key) {
        // Return renames the selected item (decision F-4); Cmd+O and Cmd+Down open. In a panel, Return is its
        // default button.
        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (!ctrl) {
                if (root.chooser)
                    root.chooser.pressDefault();
                else
                    root.renameSelection();
                event.accepted = true;
            }
            return;
        // Space opens Glance, but belongs to the name while one is being typed ("Photo 7"; TypeAhead.accepts, R-6.13.9).
        case Qt.Key_Space:
            if (!ctrl) {
                if (TypeAhead.accepts(event.text, ctrl, root.typing()))
                    root.typeahead(model, event.text);
                else if (!event.isAutoRepeat) // a key held down would open and close it
                    root.toggleGlance();
                event.accepted = true;
            }
            return;
        case Qt.Key_Escape:
            if (root.searchText !== "" && root.chooser)
                root.setSearch("");
            else if (root.fileSearch && String(root.searchOrigin) !== "")
                root.endSearch();
            else if (root.chooser)
                root.chooser.cancel();
            else if (root.app.cutPending)
                root.app.cancelCut(); // Esc cancels a cut not pasted yet (the items no longer fade)
            else
                model.clearSelection();
            event.accepted = true;
            return;
        case Qt.Key_Menu:
            root.contextMenuForKeyboard(model);
            event.accepted = true;
            return;
        case Qt.Key_F10:
            if (event.modifiers & Qt.ShiftModifier) {
                root.contextMenuForKeyboard(model);
                event.accepted = true;
            }
            return;
        }
        // A panel: "/" or "~" typed in the listing opens Go to Folder with it.
        if (root.chooser && !ctrl && (event.text === "/" || event.text === "~")) {
            root.chooser.goToFolder(event.text);
            event.accepted = true;
            return;
        }
        if (!ctrl && event.text.length === 1 && event.text >= " " && event.key !== Qt.Key_Delete) {
            root.typeahead(model, event.text);
            event.accepted = true;
        }
    }

    // A name is being typed: a letter came less than Tokens.filesTypeaheadResetMs ago.
    function typing(): bool {
        return root.typeBuffer !== "" && Date.now() - root.typeTime <= Tokens.filesTypeaheadResetMs;
    }

    function typeahead(model: var, text: string): void {
        const now = Date.now();
        const fresh = now - root.typeTime > Tokens.filesTypeaheadResetMs;
        root.typeBuffer = TypeAhead.extend(root.typeBuffer, text, now - root.typeTime, Tokens.filesTypeaheadResetMs);
        root.typeTime = now;
        // A new search starts after the current item, and so does a letter typed again quickly ("rr"): the same letter goes from one
        // match to the next, as in the menus and the lists (TypeAhead).
        const current = model.currentRow;
        const from = (fresh || TypeAhead.stepping(root.typeBuffer)) && current >= 0 ? current + 1 : Math.max(0, current);
        const row = model.findPrefix(TypeAhead.needle(root.typeBuffer), from);
        if (row >= 0)
            model.select(row, 0);
    }

    // Context menus ------------------------------------------------------------------------------

    function contextMenuForKeyboard(model: var): void {
        // The menu is about the selection: Select All in a folder just opened has no current item, and one taken out of the selection
        // with Ctrl may still be the current one.
        const rows = model.selectedRows();
        const row = rows.length > 0 && !rows.includes(model.currentRow) ? rows[0] : model.currentRow;
        const p = root.view && root.view.rowPosition ? root.view.rowPosition(model, row) : Qt.point(root.width / 2, root.height / 3);
        root.contextMenu(model, row, p.x, p.y, true);
    }

    // Context menu for `row` of `model` (-1: the folder background) at window coordinates.
    function contextMenu(model: var, row: int, x: real, y: real, keyboard: bool): void {
        // A right-click is a click: on a panel's dimmed item it keeps the selection (review of step 5c's PR, NIT 3).
        if (row >= 0 && !model.isSelected(row))
            model.select(row, 0, !keyboard);
        if (row < 0)
            model.clearSelection();
        const items = root.chooser ? root.chooserMenu(model, row >= 0) : row >= 0 ? root.itemMenu(model) : root.backgroundMenu(model);
        root.menuByKeyboard = keyboard;
        root.win.menuLayer.open(items, x, y, id => root.runAction(id, model), root.view, keyboard);
    }

    // Whether the last item menu was opened from the keyboard (Share… then opens the Share menu with a row selected).
    property bool menuByKeyboard: false

    // What can be done to the selected pictures without opening them (docs/specs/files.md "Quick actions"): the item menu's submenu, the
    // preview pane's strip and the File menu. Empty for anything else, and in an Open or Save panel, which changes no file.
    function quickActions(model: var): var {
        if (root.chooser || !model || model.isTrash || model.isApplications || model.selectedCount === 0)
            return [];
        const urls = model.selectedUrls();
        const actions = [];
        if (model.selectedRows().every(r => model.isDirAt(r)) && root.app.duplicatesRefusal(urls) === "")
            actions.push({id: "findDuplicates", icon: "copy", text: qsTr("Find Duplicates…")});
        if (root.app.rotatableImages(urls).length === urls.length) {
            actions.push({id: "rotateLeft", icon: "rotate-left", text: qsTr("Rotate Left")});
            actions.push({id: "rotateRight", text: qsTr("Rotate Right")});
        }
        if (root.app.canAnnotate(urls))
            actions.push({id: "annotateCopy", icon: "paintbrush", text: qsTr("Annotate a Copy")});
        if (root.app.copiablePictures(urls).length === urls.length) {
            actions.push({id: "convertPictures", icon: "picture-add", text: qsTr("Convert or Resize…")});
            actions.push({id: "createPdf", text: qsTr("Create PDF")});
        }
        // Then the person's own (ADR-0088).
        for (const own of root.app.userActions(urls, model))
            actions.push({id: "action:" + own.file, icon: "gear", text: DisplayName.text(own.name), own: true});
        return actions;
    }

    // The same as the entries of a menu: a line before the person's own, and their folder.
    function quickActionItems(model: var, withFolder: bool): var {
        const actions = root.quickActions(model);
        const first = actions.findIndex(action => action.own === true);
        const items = actions.map(action => ({id: action.id, text: action.text}));
        if (first > 0)
            items.splice(first, 0, {separator: true});
        if (withFolder || first >= 0) {
            if (items.length > 0)
                items.push({separator: true});
            items.push({id: "actionsFolder", text: qsTr("Open Actions Folder")});
        }
        return items;
    }

    function itemMenu(model: var): var {
        const rows = model.selectedRows();
        const count = rows.length;
        const first = count > 0 ? rows[0] : -1;
        const name = first >= 0 ? DisplayName.text(model.nameAt(first)) : "";
        if (model.isTrash) {
            return [
                {id: "putback", text: qsTr("Put Back"), shortcut: qsTr("Ctrl+Backspace")},
                {id: "deleteNow", text: qsTr("Delete Immediately…"), destructive: true},
                {separator: true},
                {id: "info", text: qsTr("Show Card"), shortcut: qsTr("Ctrl+I")},
                {id: "copy", text: count === 1 ? qsTr("Copy “%1”") : qsTr("Copy %n Items", "", count), name: count === 1 ? name : "", shortcut: qsTr("Ctrl+C")}
            ];
        }
        if (model.isApplications) {
            // Finder's menu of an application in a read-only Applications folder: the editing items are there, dimmed.
            return [
                {id: "open", text: qsTr("Open")},
                {separator: true},
                {id: "trash", text: qsTr("Move to Trash"), shortcut: qsTr("Ctrl+Backspace"), enabled: root.applicationRemovable()},
                {separator: true},
                {id: "info", text: qsTr("Show Card"), shortcut: qsTr("Ctrl+I")},
                {id: "copy", text: count === 1 ? qsTr("Copy “%1”") : qsTr("Copy %n Items", "", count), name: count === 1 ? name : "", shortcut: qsTr("Ctrl+C")},
                {id: "rename", text: qsTr("Rename"), shortcut: qsTr("F2"), enabled: false}
            ];
        }
        const items = [];
        items.push({id: "open", text: qsTr("Open")});
        // An archive: what Open does not do (Files Settings > Archives).
        if (count === 1 && String(root.app.archiveFolder(model.selectedUrls()[0])) !== "")
            items.push(root.app.archivesAsFolders ? {id: "expand", text: qsTr("Expand"), enabled: !model.isSearch} : {id: "openAsFolder", text: qsTr("Open as Folder")});
        const allFiles = rows.every(r => !model.isDirAt(r));
        if (allFiles) {
            // Finder's submenu: the default application first, "(default)", then the type's other applications, then Other…, the
            // Choose Application panel (ADR-0035 5c-1). While Alt (Option) is held it is Always Open With: the chosen application
            // becomes the default for the type (Linux has no per-document choice: decision F-19) and opens the items.
            // Terminal (an executable script's last entry) runs it there; it is never a default application.
            const apps = root.app.applicationsFor(model.selectedUrls(), true);
            const sub = [];
            const always = [];
            for (let i = 0; i < apps.length; i++) {
                const text = apps[i].isDefault ? qsTr("%1 (default)").arg(apps[i].name) : apps[i].name;
                sub.push({id: "app:" + apps[i].id, text: text});
                if (!apps[i].terminal)
                    always.push({id: "always:" + apps[i].id, text: text});
                if (apps[i].isDefault && apps.length > 1) {
                    sub.push({separator: true});
                    always.push({separator: true});
                }
            }
            if (sub.length > 0)
                sub.push({separator: true});
            sub.push({id: "openWithOther", text: qsTr("Other…")});
            items.push({id: "openWith", text: qsTr("Open With"), submenu: sub,
                        alternate: apps.length > 0 ? {id: "alwaysOpenWith", text: qsTr("Always Open With"), submenu: always} : undefined});
        } else {
            items.push({id: "openWith", text: qsTr("Open With"), enabled: false});
        }
        if (count === 1 && model.isDirAt(first)) {
            items.push({id: "newTab", text: qsTr("Open in New Tab")});
            items.push({id: "newWindow", text: qsTr("Open in New Window")});
            items.push({id: "beside", text: qsTr("Open Beside")});
            // The Finder's Services item, first-class here (owner report 2026-11-22): dimmed for a folder not on this computer.
            items.push({id: "terminal", text: qsTr("Open Terminal Here"), shortcut: qsTr("Ctrl+Alt+T"), enabled: root.terminalTarget(model) !== ""});
        }
        if (count === 1 && root.app.isPicture(model.selectedUrls()[0]))
            items.push({id: "wallpaper", text: qsTr("Use as Wallpaper")});
        // Folders: Add to Sidebar (File menu, Ctrl+Super+T), dimmed when they are all there already.
        if (rows.every(r => model.isDirAt(r)))
            items.push({id: "addToSidebar", text: qsTr("Add to Sidebar"), shortcut: qsTr("Super+Ctrl+T"), enabled: root.sidebarCandidates().length > 0});
        const editable = root.itemsEditable(model);
        items.push({separator: true});
        items.push({id: "trash", text: root.withoutTrash ? qsTr("Delete…") : qsTr("Move to Trash"), shortcut: qsTr("Ctrl+Backspace"), enabled: editable});
        items.push({separator: true});
        items.push({id: "info", text: qsTr("Show Card"), shortcut: qsTr("Ctrl+I")});
        // Only where backups are set up (Settings > General > Backups): elsewhere it would lead nowhere.
        if (root.versionsTarget(model))
            items.push({id: "versions", text: qsTr("Previous Versions…")});
        if (rows.every(r => model.isDirAt(r)))
            items.push({id: "customize", text: qsTr("Customize Folder…"), enabled: root.app.folderStyleUnavailable(model.selectedUrls()) === ""});
        // Finder's order: Rename (Rename N Items… for several), Compress, Duplicate, Make Alias, Glance.
        if (count > 1)
            items.push({id: "renameItems", text: qsTr("Rename %n Items…", "", count), shortcut: qsTr("F2"), enabled: editable});
        else
            items.push({id: "rename", text: qsTr("Rename"), shortcut: qsTr("F2"), enabled: count === 1 && editable});
        const local = model.selectedUrls().every(u => String(u).startsWith("file:"));
        // An archive that a double-click leaves to another application (a comic, a disc).
        if (count === 1 && root.app.canExpand !== undefined && root.app.canExpand(model.selectedUrls()[0]) && !root.app.isArchive(model.selectedUrls()[0]))
            items.push({id: "expand", text: qsTr("Expand"), enabled: !model.isSearch});
        if (root.chooser === null && count === 2 && rows.every(r => model.isDirAt(r)))
            items.push({id: "compare", text: qsTr("Compare Folders…"), shortcut: qsTr("Shift+F3")});
        items.push({id: "compress", text: count === 1 ? qsTr("Compress “%1”") : qsTr("Compress %n Items", "", count), name: count === 1 ? name : "", enabled: local && !model.isSearch});
        items.push({id: "compressAs", text: qsTr("Compress As…"), enabled: local && !model.isSearch});
        items.push({id: "duplicate", text: qsTr("Duplicate"), shortcut: qsTr("Ctrl+D"), enabled: model.writable});
        items.push({id: "alias", text: qsTr("Make Link"), shortcut: qsTr("Super+Ctrl+A"), enabled: local && model.writable});
        if (count === 1 && String(root.app.linkTarget(model.selectedUrls()[0])) !== "")
            items.push({id: "showOriginal", text: qsTr("Show Original"), shortcut: qsTr("Ctrl+R")});
        items.push({id: "glance", text: count === 1 ? qsTr("Glance at “%1”") : qsTr("Glance at %n Items", "", count), name: count === 1 ? name : "", shortcut: qsTr("Space")});
        if (count === 1 && root.joseTarget(model) !== "")
            items.push({id: "askJose", text: qsTr("Ask José…")});
        const quick = root.quickActionItems(model, false);
        if (quick.length > 0)
            items.push({id: "quickActions", text: qsTr("Quick Actions"), submenu: quick});
        if (count > 1 && model.writable && !model.isSearch)
            items.push({id: "newFolderWithItems", text: qsTr("New Folder with Selection (%n Items)", "", count), shortcut: qsTr("Super+Ctrl+N")});
        items.push({separator: true});
        // Cut (owner request 2026-11-07, which wins over the Finder here): the items fade until Paste moves them; Esc or a new
        // Copy cancels.
        items.push({id: "cut", text: count === 1 ? qsTr("Cut “%1”") : qsTr("Cut %n Items", "", count), name: count === 1 ? name : "", shortcut: qsTr("Ctrl+X"), enabled: editable});
        // Copy as Pathname is Copy's Option alternate, as in the Finder: shown while Alt is held (Edit > Copy as Pathname and
        // Ctrl+Alt+C stay), so that its long label never widens the menu.
        items.push({id: "copy", text: count === 1 ? qsTr("Copy “%1”") : qsTr("Copy %n Items", "", count), name: count === 1 ? name : "", shortcut: qsTr("Ctrl+C"),
                    alternate: {id: "copyPath", text: count === 1 ? qsTr("Copy the Path of “%1”") : qsTr("Copy the Paths of %n Items", "", count), name: count === 1 ? name : "",
                                shortcut: qsTr("Ctrl+Alt+C")}});
        // Two folders: straight into the other one.
        if (root.win?.facing) {
            const into = DisplayName.text(root.win.facing.title);
            items.push({id: "copyToOther", text: qsTr("Copy to “%1”"), name: into, shortcut: qsTr("Shift+F5"), enabled: root.otherFolder !== null});
            items.push({id: "moveToOther", text: qsTr("Move to “%1”"), name: into, shortcut: qsTr("Shift+F6"), enabled: editable && root.otherFolder !== null});
        }
        // Share…, after Copy (ADR-0045 OC-13): it opens the toolbar Share button's
        // menu where this menu was; none when there is nothing to share with (no paired device in reach, LocalSend not installed).
        if (root.shareMenu(model).length > 0)
            items.push({id: "share", text: qsTr("Share…")});
        // Colour tags (a row of colour dots under the edit items).
        items.push({separator: true});
        items.push(root.tagRow(model));
        if ((root.chooser && root.searchText !== "") || model.isSearch) {
            items.push({separator: true});
            items.push({id: "enclosing", text: qsTr("Show in Enclosing Folder")});
        }
        return items;
    }

    function backgroundMenu(model: var): var {
        const items = [];
        if (model.isTrash) {
            // A dev session never empties a trash (ADR-0011): no action rather than a confirmation that does nothing.
            if (!root.app.devSession) {
                items.push({id: "emptyTrash", text: qsTr("Empty Trash…"), destructive: true, enabled: !root.app.places.trashEmpty});
                items.push({separator: true});
            }
        } else {
            items.push({id: "newFolder", text: qsTr("New Folder"), shortcut: qsTr("Ctrl+Shift+N"), enabled: model.writable});
            items.push({id: "newFile", text: qsTr("New File"), enabled: model.writable, submenu: root.newFileItems()});
            // A terminal in the folder shown (owner report 2026-11-22), dimmed where the folder is not on this computer.
            items.push({id: "terminalHere", text: qsTr("Open Terminal Here"), shortcut: qsTr("Ctrl+Alt+T"), enabled: root.terminalTarget(model) !== ""});
            items.push({separator: true});
        }
        items.push({id: "info", text: qsTr("Show Card"), shortcut: qsTr("Ctrl+I")});
        // Of the folder shown: how a file that was deleted from it comes back.
        if (root.versionsTarget(model))
            items.push({id: "versions", text: qsTr("Previous Versions…")});
        items.push({separator: true});
        const n = root.app.clipboardCount;
        const pastable = root.app.canPaste && model.writable;
        // Paste copies what was copied and moves what was cut; while Alt (Option) is held it is Move Item Here, which moves what
        // was copied (the Finder's Edit menu).
        // "Paste" while the clipboard holds no item, as the Finder.
        // A picture or a text copied in an app: a new file of it, as on the desktop.
        const content = n === 0 && !root.chooser && !root.isTrash ? root.app.clipboardContent ?? "" : "";
        items.push({id: "paste", text: n > 1 ? qsTr("Paste %n Items", "", n) : n === 1 ? qsTr("Paste Item") : content === "image" ? qsTr("Paste Picture") : content === "text" ? qsTr("Paste Text") : qsTr("Paste"),
                    shortcut: qsTr("Ctrl+V"), enabled: pastable || (content !== "" && model.writable),
                    alternate: {id: "moveHere", text: n > 1 ? qsTr("Move %n Items Here", "", n) : qsTr("Move Item Here"), shortcut: qsTr("Ctrl+Alt+V"), enabled: pastable}});
        items.push({separator: true});
        items.push(root.viewSubmenu());
        items.push({id: "useGroups", text: qsTr("Use Groups"), shortcut: qsTr("Super+Ctrl+0"), checked: root.groupBy > 0});
        items.push(root.groupSubmenu());
        items.push(root.sortSubmenu());
        if (root.listShown)
            items.push({id: "listColumns", text: qsTr("List Columns"), submenu: root.listColumnItems()});
        items.push({id: "hidden", text: qsTr("Show Hidden Files"), shortcut: qsTr("Ctrl+H"), checked: root.app.showHidden});
        items.push({id: "preview", text: root.previewShown ? qsTr("Hide Preview") : qsTr("Show Preview"), shortcut: qsTr("Ctrl+Shift+P")});
        items.push({id: "selectionCard", text: root.win.selectionCard ? qsTr("Hide Selection Card") : qsTr("Show Selection Card"), shortcut: qsTr("Ctrl+Alt+I")});
        items.push({separator: true});
        items.push({id: "viewOptions", text: qsTr("View Options"), shortcut: qsTr("Ctrl+J")});
        if (root.app.jobs.length + (root.app.reports?.length ?? 0) > 0)
            items.push({id: "transfers", text: qsTr("Show Transfers")});
        items.push({id: "settings", text: qsTr("Files Settings…"), shortcut: qsTr("Ctrl+,")});
        return items;
    }

    function viewSubmenu(): var {
        return {id: "viewAs", text: qsTr("View As"), submenu: [
            {id: "view:icons", text: qsTr("Icons"), shortcut: qsTr("Super+1"), checked: root.viewMode === "icons"},
            {id: "view:list", text: qsTr("List"), shortcut: qsTr("Super+2"), checked: root.viewMode === "list"},
            {id: "view:columns", text: qsTr("Columns"), shortcut: qsTr("Super+3"), checked: root.viewMode === "columns"},
            {id: "view:gallery", text: qsTr("Gallery"), shortcut: qsTr("Super+4"), checked: root.viewMode === "gallery"}
        ]};
    }

    // Group By and Sort By in the Finder's order (FileLogic::GroupBy, FileLogic::SortKey; Date Added has no source here).
    function groupSubmenu(): var {
        const g = root.groupBy;
        return {id: "groupBy", text: qsTr("Group By"), submenu: [
            {id: "group:0", text: qsTr("None"), checked: g === 0},
            {separator: true},
            {id: "group:1", text: qsTr("Name"), checked: g === 1},
            {id: "group:2", text: qsTr("Kind"), checked: g === 2},
            {id: "group:3", text: qsTr("App"), checked: g === 3},
            {id: "group:4", text: qsTr("Date Last Opened"), checked: g === 4},
            {id: "group:5", text: qsTr("Date Modified"), checked: g === 5},
            {id: "group:6", text: qsTr("Date Created"), checked: g === 6},
            {id: "group:7", text: qsTr("Size"), checked: g === 7},
            {id: "group:8", text: qsTr("Tags"), checked: g === 8}
        ]};
    }

    function sortSubmenu(): var {
        const k = root.sortKey;
        return {id: "sortBy", text: qsTr("Sort By"), submenu: [
            {id: "sort:0", text: qsTr("Name"), checked: k === 0},
            {id: "sort:1", text: root.isTrash ? qsTr("Original Location") : qsTr("Kind"), checked: k === 1},
            {id: "sort:7", text: qsTr("App"), checked: k === 7},
            {id: "sort:5", text: qsTr("Date Last Opened"), checked: k === 5},
            {id: "sort:2", text: root.isTrash ? qsTr("Deleted") : qsTr("Date Modified"), checked: k === 2},
            {id: "sort:4", text: qsTr("Date Created"), checked: k === 4},
            {id: "sort:3", text: qsTr("Size"), checked: k === 3},
            {id: "sort:6", text: qsTr("Tags"), checked: k === 6},
            {id: "sort:8", text: qsTr("Comment"), checked: k === 8},
            {separator: true},
            {id: "sortDescending", text: qsTr("Descending"), checked: root.sortDescending},
            {id: "foldersFirst", text: qsTr("Keep Folders on Top"), checked: root.app.foldersFirst}
        ]};
    }

    // The Share menu of the selection (the toolbar's Share button, and the item menu's Share…; ADR-0045 OC-13,
    // ShareLogic.js): the paired devices in reach (Grassfield Connect, ADR-0103), then "Send with LocalSend…" when LocalSend is
    // installed (looked up now: installed or removed while Files runs counts), enabled for local files and folders only.
    function shareMenu(model: var): var {
        const urls = model ? model.selectedUrls() : [];
        const where = model ? {isTrash: model.isTrash, isApplications: model.isApplications} : null;
        return ShareLogic.menuItems(root.app.connectDevices, root.app.localSendAvailable(), ShareLogic.canSend(urls, where),
                                    {device: qsTr("Send to “%1”"), localSend: qsTr("Send with LocalSend…")}, root.app.devSession);
    }

    // Share…: the Share menu opens where the item menu was (the menu layer keeps that anchor: the pointer,
    // or the focused row or the Action button), with a row selected when that menu was opened from the keyboard.
    function openShareMenu(model: var): void {
        const items = root.shareMenu(model);
        if (items.length === 0)
            return;
        const layer = root.win.menuLayer;
        layer.open(items, layer.anchorX, layer.anchorY, id => root.runAction(id, model), root.view, root.menuByKeyboard);
    }

    // The selection to a paired device (FilesApp.sendToDevice reports a failure; how it goes is in the menu bar).
    function sendToDevice(device: string, model: var): void {
        const where = {isTrash: model.isTrash, isApplications: model.isApplications};
        if (ShareLogic.canSend(model.selectedUrls(), where))
            root.app.sendToDevice(device, ShareLogic.localPaths(model.selectedUrls()));
    }

    // The selection to LocalSend (FilesApp.sendWithLocalSend checks the vector again and reports a failure). A development
    // session sends nothing and says so in the window's banner (its menu item is dimmed; FilesApp refuses it too).
    function sendWithLocalSend(model: var): void {
        const where = {isTrash: model.isTrash, isApplications: model.isApplications};
        if (root.app.devSession && ShareLogic.canSend(model.selectedUrls(), where)) {
            root.win.showBanner(qsTr("Not sent: a development session doesn’t start LocalSend (it would open on the real desktop)."));
            return;
        }
        if (!ShareLogic.maySend(model.selectedUrls(), where, root.app.devSession))
            return;
        root.app.sendWithLocalSend(ShareLogic.sendArgv(model.selectedUrls()));
    }

    // The toolbar Action menu: item actions for a selection, folder actions otherwise.
    function actionMenu(): var {
        const m = root.activeFolder;
        root.menuByKeyboard = false;
        if (root.chooser)
            return root.chooserMenu(m, m.selectedCount > 0);
        return m.selectedCount > 0 ? root.itemMenu(m) : root.backgroundMenu(m);
    }

    // The one file selected, when José can read it (docs/specs/jose.md section 7), else "".
    function joseTarget(model: var): var {
        const urls = model.isTrash ? [] : model.selectedUrls();
        return urls.length === 1 && root.app.joseReads !== undefined && root.app.joseReads(urls[0]) ? urls[0] : "";
    }

    // A panel's menus: no file operation (the application does that with what it gets), only looking and arranging; New
    // Folder where the panel makes folders (FilePanel.canMakeFolder).
    function chooserMenu(model: var, onItems: bool): var {
        const items = [];
        if (onItems) {
            const rows = model.selectedRows();
            const name = rows.length > 0 ? DisplayName.text(model.nameAt(rows[0])) : "";
            if (rows.length > 0)
                items.push({id: "glance", text: rows.length === 1 ? qsTr("Glance at “%1”") : qsTr("Glance at %n Items", "", rows.length), name: rows.length === 1 ? name : "", shortcut: qsTr("Space")});
            if ((root.chooser && root.searchText !== "") || model.isSearch)
                items.push({id: "enclosing", text: qsTr("Show in Enclosing Folder")});
            if (items.length > 0)
                items.push({separator: true});
        }
        if (root.chooser.canMakeFolder) {
            items.push({id: "newFolder", text: qsTr("New Folder"), shortcut: qsTr("Ctrl+Shift+N"), enabled: model.writable});
            items.push({separator: true});
        }
        items.push(root.viewSubmenu());
        items.push({id: "useGroups", text: qsTr("Use Groups"), shortcut: qsTr("Super+Ctrl+0"), checked: root.groupBy > 0});
        items.push(root.groupSubmenu());
        items.push(root.sortSubmenu());
        if (root.listShown)
            items.push({id: "listColumns", text: qsTr("List Columns"), submenu: root.listColumnItems()});
        items.push({id: "hidden", text: qsTr("Show Hidden Files"), shortcut: qsTr("Ctrl+H"), checked: root.app.showHidden});
        items.push({id: "preview", text: root.previewShown ? qsTr("Hide Preview") : qsTr("Show Preview"), shortcut: qsTr("Ctrl+Shift+P")});
        return items;
    }

    function runAction(id: string, model: var): void {
        if (id.startsWith("app:")) {
            root.app.openWith(id.substring(4), model.selectedUrls());
            return;
        }
        if (id.startsWith("always:")) {
            root.app.alwaysOpenWith(id.substring(7), model.selectedUrls());
            return;
        }
        if (id === "openWithOther") {
            root.app.chooseApplication(model.selectedUrls());
            return;
        }
        if (id.startsWith("newFile:")) {
            root.newFile(id.substring(8), model);
            return;
        }
        if (id === "templatesFolder") {
            const templates = root.app.openTemplatesFolder();
            if (templates.toString() !== "")
                root.navigate(templates, true);
            return;
        }
        if (id.startsWith("action:")) {
            root.app.runUserAction(id.substring(7), model.selectedUrls(), root.url);
            return;
        }
        if (id === "actionsFolder") {
            const actions = root.app.openActionsFolder();
            if (actions.toString() !== "")
                root.navigate(actions, true);
            return;
        }
        if (id.startsWith("view:")) {
            root.setViewMode(id.substring(5));
            return;
        }
        if (id.startsWith("tag:")) {
            const urls = model.selectedUrls();
            if (urls.length > 0)
                root.app.toggleColorTag(urls, parseInt(id.substring(4)));
            return;
        }
        if (ShareLogic.deviceOf(id) !== "") {
            root.sendToDevice(ShareLogic.deviceOf(id), model);
            return;
        }
        if (id.startsWith("column:")) {
            root.toggleListColumn(id.substring(7));
            return;
        }
        if (id === "defaultColumns") {
            root.resetListColumns();
            return;
        }
        if (id.startsWith("sort:")) {
            root.sortBy(parseInt(id.substring(5)), false);
            return;
        }
        if (id.startsWith("group:")) {
            root.setGroupBy(parseInt(id.substring(6)));
            return;
        }
        switch (id) {
        case "open":
            root.openSelection();
            break;
        case "newTab":
            root.win.newTab(model.selectedUrls()[0], null);
            break;
        case "newWindow":
            root.win.manager.newWindow(model.selectedUrls()[0], null);
            break;
        case "transfers":
            root.win.manager.showTransfers();
            break;
        case "compare":
            root.win.compareFolders(model.selectedUrls()[0], model.selectedUrls()[1]);
            break;
        case "findDuplicates":
            root.win.findDuplicates();
            break;
        case "beside":
            root.win.openBeside(model.selectedUrls()[0]);
            break;
        case "copyToOther":
            root.sendSelection(false);
            break;
        case "moveToOther":
            root.sendSelection(true);
            break;
        case "addToSidebar":
            root.addToSidebar();
            break;
        case "trash":
            root.trashSelection();
            break;
        case "putback":
            root.putBack();
            break;
        case "deleteNow":
            root.deleteImmediately();
            break;
        case "emptyTrash":
            root.emptyTrash();
            break;
        case "info":
            root.getInfo();
            break;
        case "versions":
            root.showVersions();
            break;
        case "customize":
            root.customizeSelection();
            break;
        case "glance":
            root.glance();
            break;
        case "askJose":
            root.app.askJose(root.joseTarget(model));
            break;
        case "rename":
            root.renameSelection();
            break;
        case "duplicate":
            root.duplicateSelection();
            break;
        case "copy":
            root.copySelection(false);
            break;
        case "cut":
            root.copySelection(true);
            break;
        case "paste":
            root.paste(model);
            break;
        case "moveHere":
            root.moveHere(model);
            break;
        case "newFolder":
            if (root.chooser)
                root.chooser.newFolder();
            else
                root.newFolder(model);
            break;
        case "enclosing":
            root.showInEnclosingFolder();
            break;
        case "renameItems":
            root.win.renameItems(model.selectedUrls(), model);
            break;
        case "compress":
            root.app.compress(model.selectedUrls(), model);
            break;
        case "wallpaper":
            root.app.useAsWallpaper(model.selectedUrls()[0]);
            break;
        case "compressAs":
            root.win.compressAs(model.selectedUrls(), model);
            break;
        case "expand":
            root.app.expand(model.selectedUrls()[0], model);
            break;
        case "openAsFolder":
            root.navigate(root.app.archiveFolder(model.selectedUrls()[0]), true);
            break;
        case "rotateLeft":
        case "rotateRight":
            root.app.rotateImages(model.selectedUrls(), id === "rotateRight");
            break;
        case "annotateCopy":
            root.app.annotateCopy(model.selectedUrls()[0], model);
            break;
        case "convertPictures":
            if (root.win)
                root.win.convertPictures(model.selectedUrls(), model);
            break;
        case "createPdf":
            root.app.createPdf(model.selectedUrls(), model);
            break;
        case "alias":
            root.app.makeAlias(model.selectedUrls(), model);
            break;
        case "showOriginal":
            root.showOriginal();
            break;
        case "newFolderWithItems":
            root.newFolderWithSelection();
            break;
        case "copyPath":
            root.app.copyPaths(model.selectedUrls());
            break;
        case "share":
            root.openShareMenu(model);
            break;
        case "localsend":
            root.sendWithLocalSend(model);
            break;
        case "terminal":
        case "terminalHere":
            root.openTerminal(model);
            break;
        case "hidden":
            root.app.showHidden = !root.app.showHidden;
            break;
        case "preview":
            root.togglePreview();
            break;
        case "selectionCard":
            root.win.toggleSelectionCard();
            break;
        case "settings":
            root.win.manager.openSettings(root.win);
            break;
        case "viewOptions":
            root.win.toggleViewOptions(root.menuByKeyboard ? Qt.ShortcutFocusReason : Qt.PopupFocusReason);
            break;
        case "sortDescending":
            root.setSortDescending(!root.sortDescending);
            break;
        case "useGroups":
            root.toggleGroups();
            break;
        case "foldersFirst":
            root.app.foldersFirst = !root.app.foldersFirst;
            break;
        }
    }

    // Views --------------------------------------------------------------------------------------

    Loader {
        id: viewLoader
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: previewPane.active ? previewPane.left : parent.right
        focus: true
        active: !root.asleep
        readonly property string kind: Nav.shownView(root.dragView, root.viewMode, root.folder !== null && root.folder.isSearch)
        sourceComponent: viewLoader.kind === "list" ? listComponent : viewLoader.kind === "columns" ? columnComponent : viewLoader.kind === "gallery" ? galleryComponent : iconComponent
        onLoaded: Qt.callLater(root.focusView)
    }

    // A folder that takes a while to list says so in its view (ADR-0039 step 23), not only in the status bar, which is hidden by
    // default: the shared spinner (D4) over "Loading…" or "Searching…", once the listing has shown nothing for
    // files.loadingDelay. The column view lists each column in place.
    Item {
        id: loadingNote
        readonly property bool waiting: viewLoader.kind !== "columns" && root.folder !== null && root.folder.loading && root.folder.count === 0
        property bool delayed: false

        anchors.fill: viewLoader
        visible: loadingNote.waiting && loadingNote.delayed
        onWaitingChanged: if (!loadingNote.waiting)
            loadingNote.delayed = false

        Timer {
            interval: Tokens.filesLoadingDelay
            running: loadingNote.waiting && !loadingNote.delayed
            onTriggered: loadingNote.delayed = true
        }

        // The shared StateMessage, busy: the Spinner over its one line (UI audit of 2026-12-12, K8).
        StateMessage {
            objectName: "loadingState"
            anchors.fill: parent
            busy: loadingNote.visible
            text: root.folder && root.folder.isSearch ? qsTr("Searching…") : qsTr("Loading…")
        }
    }

    // The preview pane beside the icon and list views (the gallery and the column view have their own), made while shown.
    Loader {
        id: previewPane
        active: (viewLoader.kind === "icons" || viewLoader.kind === "list") && root.app.previewPane && !root.halfWindow
        anchors.right: parent.right
        height: parent.height
        sourceComponent: PreviewPane {
            topExtension: root.win ? root.win.previewExtension : 0
            tab: root
            model: root.activeFolder
        }
    }

    // The edge of the pane, and of the gallery's, which stands in the same place.
    PaneEdge {
        objectName: "previewPaneEdge"
        z: 1
        visible: previewPane.active || (viewLoader.kind === "gallery" && root.view !== null && root.view.showInfo === true)
        x: parent.width - root.paneWidth
        height: parent.height
        mirrored: true
        name: qsTr("Width of the preview")
        value: root.paneWidth
        from: Tokens.filesPreviewPaneMinWidth
        to: root.paneRoom
        onMoved: width => root.draggedPaneWidth = width
        onChosen: width => root.keepPaneWidth(width)
        onReset: root.keepPaneWidth(0)
        onDismissed: root.focusView()
    }

    Component {
        id: iconComponent
        IconView {
            tab: root
            model: root.folder
        }
    }

    Component {
        id: listComponent
        FileList {
            tab: root
            model: root.folder
        }
    }

    Component {
        id: columnComponent
        ColumnView {
            tab: root
        }
    }

    Component {
        id: galleryComponent
        GalleryView {
            tab: root
            model: root.folder
        }
    }
}
