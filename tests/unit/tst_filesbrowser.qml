pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// The real Files windows offscreen (Main.qml, BrowserWindow.qml, BrowserTab.qml, CardWindow.qml, CustomizeFolderWindow.qml,
// GlobalMenu.qml) over a stand-in FilesApp.
// - The window the browser opens for itself (Get Info, Customize Folder) is the key window once it opens: Ctrl+W closes it
//   alone and the browser window stays with its tab (Cmd+W closes the key window only), with and without the
//   global menu, whose items carry the same keys. Meanwhile none of the browser's keys is live (BrowserWindow.childIsKey).
//   The other way round, the browser the key window with such a window open: its keys act on the browser only.
// - A tab keeps the view a drag started from until the drag has ended (BrowserTab.dragView): the view chosen meanwhile
//   applies once the drag's own handlers have returned.
TestCase {
    id: test
    name: "FilesBrowser"
    when: windowShown

    // FolderModel as the window, the tab and the icon view read it (an empty listing of `url`).
    Component {
        id: folderComponent
        ListModel {
            id: folder
            property url url
            property bool loading: false
            property string error: ""
            property string errorDetail: ""
            property bool errorRetries: false
            property int reloads: 0
            property real freeSpace: -1
            property bool isTrash: false
            // The Applications location: the rows are applications, opened by launchApplication.
            property bool isApplications: false
            // FolderModel.chooser: what a panel can take (FilePanel's tab sets it).
            property var chooser: ({})
            property var selected: []
            property bool writable: true
            property bool isSearch: false
            property string searchLack: ""
            property bool searchContentsUnavailable: false
            property string filterText: ""
            property int groupBy: 0
            property var groups: []
            property int sortKey: 0
            property bool sortDescending: false
            property bool foldersFirst: true
            property bool showHidden: false
            property int previewSize: 0
            property int largePreviewSize: 0
            property int currentRow: -1
            property int selectedCount: 0
            property string gitSummary: ""
            property string selectedSizeText: ""
            signal redirected(url url)
            signal volumeGone(url root)
            signal sentTo(url from, url to)
            signal selectionChanged
            function selectedRows(): var {
                return folder.selected;
            }
            function glanceList(): var {
                const urls = selectedUrls();
                return urls.length === 0 ? {} : {urls: urls, places: urls, current: 0, several: urls.length > 1, total: urls.length};
            }
            function selectedUrls(): var {
                return folder.selected.map(r => folder.urlAt(r));
            }
            function isSelected(row: int): bool {
                return folder.selected.indexOf(row) >= 0;
            }
            function select(row: int, modifiers: int): void {
            }
            function selectAll(): void {
            }
            function clearSelection(): void {
            }
            // What Glance's moves did here.
            property var moves: []
            function selectUrls(urls: var): void {
                folder.moves = folder.moves.concat(["select " + urls.join(" ")]);
            }
            function lookAt(target: url): void {
                folder.moves = folder.moves.concat(["look at " + target]);
            }
            function findPrefix(prefix: string, from: int): int {
                return -1;
            }
            // Rows of the listing by address (the refused rename looks its item up).
            property var rows: ({})
            function rowForUrl(target: url): int {
                if (folder.rows[String(target)] !== undefined)
                    return folder.rows[String(target)];
                for (let i = 0; i < folder.count; i++)
                    if (folder.get(i).url === String(target))
                        return i;
                return -1;
            }
            // The rows that are folders.
            property var dirRows: []
            function isDirAt(row: int): bool {
                return folder.dirRows.indexOf(row) >= 0;
            }
            function nameAt(row: int): string {
                return folder.isApplications ? "App " + row : "";
            }
            function urlAt(row: int): url {
                return folder.isApplications ? "grassfield-app:/app" + row : folder.get(row)?.url ?? folder.url;
            }
            // The items asked to be selected once listed.
            property var expected: []
            function expect(target: url, rename: bool): void {
                folder.expected = folder.expected.concat([target]);
            }
            function expectAlone(target: url): void {
            }
            function reload(): void {
                folder.reloads++;
                folder.error = "";
            }
            function requestPreview(row: int, large: bool): void {
            }
            function cancelPreview(target: url, large: bool): void {
            }
            // The card of several items, as FolderModel.sharedInfo() gives it.
            function sharedInfo(): var {
                return {count: folder.selected.length, urls: folder.selectedUrls(), measure: [], files: folder.selected.length, folders: 0, bytes: 0, kind: "",
                        contents: "", where: "/", applications: false, created: "", modified: ""};
            }
            // Get Info of the listed folder itself (row -1), as FolderModel.info() gives it.
            function info(row: int): var {
                return {
                    name: "sandbox", url: folder.url, isDir: true, kind: "Folder", sizeText: "", bytes: 0, where: "/", created: "",
                    modified: "", accessed: "", linkDest: "", owner: "", group: "", permissions: "", writable: true, readable: true,
                    iconName: "folder", thumbnail: ""
                };
            }
        }
    }

    ListModel {
        id: places
        property var standardPlaces: []
        property bool trashEmpty: true
        signal mounted(url url)
        function rowForUrl(target: url): int {
            return -1;
        }
        function eject(row: int): void {
        }
        function mount(row: int): void {
        }
    }

    // What Main.qml and the windows read of FilesApp.
    // The backups (FilesApp.versions, src/itemversions.h).
    QtObject {
        id: fakeVersions
        property bool set: false
        property real pictureBytes: 0
        property var asked: []
        signal answered(int id, var answer)
        function available(): bool { return set; }
        function pathOf(url: url): string { return String(url).startsWith("file:") ? String(url).substring(7) : ""; }
        function versions(path: string): int { asked = asked.concat([path]); return asked.length; }
        function present(path: string): bool { return true; }
        function cancel(id: int): void {}
    }

    // A FolderCompare that has nothing to say.
    Component {
        id: duplicatesComponent
        ListModel {
            property string name: "a"
            property string phase: "done"
            property string error: ""
            property int found: 0
            property int percent: -1
            property string keep: "every"
            property int copies: 0
            property string copiesSize: ""
            property int marked: 0
            property string markedSize: ""
            property int leftOut: 0
            property bool busy: false
            property int spared: 0
            function again(): void {}
            function stop(): void {}
        }
    }

    Component {
        id: comparisonComponent
        ListModel {
            property string leftName: "a"
            property string rightName: "b"
            property string phase: "done"
            property string error: ""
            property int found: 0
            property int percent: -1
            property bool contents: false
            property bool canReadContents: true
            property string shown: "differences"
            property var counts: ({onlyLeft: 0, onlyRight: 0, newerLeft: 0, newerRight: 0, other: 0, same: 0, all: 0, differences: 0})
            property string aim: "compare"
            property bool removes: false
            property bool busy: false
            property var plan: ({left: {added: 0, replaced: 0, removed: 0, newer: 0, server: false}, right: {added: 0, replaced: 0, removed: 0, newer: 0, server: false}, bytes: 0, size: "", items: 0})
            function again(): void {}
            function stop(): void {}
        }
    }

    QtObject {
        id: fakeApp
        property var versions: fakeVersions
        // Ask José: the files her panel was opened over.
        property var askedJose: []
        property string joseCan: ""
        function joseReads(target: url): bool {
            return String(target) === fakeApp.joseCan;
        }
        function askJose(target: url): void {
            fakeApp.askedJose = fakeApp.askedJose.concat([String(target)]);
        }
        // New Terminal at Folder: the folders a terminal was opened in.
        property var terminals: []
        // Use as Wallpaper on one picture (Settings > Wallpaper takes the same kinds).
        function isPicture(target: url): bool {
            return /\.(jpg|png)$/.test(String(target));
        }
        function openTerminal(target: url): void {
            fakeApp.terminals = fakeApp.terminals.concat([String(target)]);
        }
        // Add to Sidebar (FP-27): what was added, and what the sidebar lists.
        property var sidebarAdded: []
        property var inSidebarUrls: []
        function addToSidebar(urls: var, position: int, fallback: url, token: string): void {
            fakeApp.sidebarAdded = fakeApp.sidebarAdded.concat([{urls: urls.map(u => String(u)), position: position}]);
        }
        function sidebarCandidate(target: url): bool {
            return !String(target).startsWith("grassfield-");
        }
        function inSidebar(target: url): bool {
            return fakeApp.inSidebarUrls.indexOf(String(target)) >= 0;
        }
        // Glance: what Space asked to show, whose Glance is open, and what it was told since (GlanceLink).
        property var glanced: []
        property var glanceOwner: null
        property int followed: 0
        signal glanceMoved(url url, bool several)
        signal glanceOpens(url url)
        function glance(list: var, owner: var): void {
            fakeApp.glanced = fakeApp.glanced.concat([list.urls.map(u => String(u))]);
        }
        function followGlance(list: var): void {
            fakeApp.followed++;
        }
        function closeGlance(): void {
            fakeApp.glanceOwner = null;
        }
        property bool dark: false
        property bool reduceMotion: false
        property string accentColor: "multicolor"
        property string shortcutStyle: "pc"
        property string iconMode: "default"
        property string iconTint: "accent"
        property string folderColor: "theme"
        property int windowWidth: 0
        property int windowHeight: 0
        property url newWindowUrl: "file:///sandbox"
        // Files' settings (FilesSettings.qml), and the renames asked.
        property bool restoresWindows: true
        property bool warnsExtension: true
        property bool searchesFolder: false
        property bool removesOldTrash: false
        property var renamed: []
        property var batches: []
        // The names of RenameSheet (src/renamebatch.h), where a test looks at what is asked of them.
        property var batch: null
        function renameBatch(urls: var, folder: var): var {
            fakeApp.batches = fakeApp.batches.concat([urls.length]);
            if (fakeApp.batch)
                fakeApp.batch.urls = urls;
            return fakeApp.batch;
        }
        function rename(target: url, newName: string, folder: var): void {
            fakeApp.renamed = fakeApp.renamed.concat([newName]);
            // "taken.txt": refused at once, as FilesApp does for a name already there.
            if (newName === "taken.txt")
                fakeApp.renameRefused(target, newName, folder);
        }
        function extensionChange(target: url, newName: string): var {
            return newName.endsWith(".md") ? {from: "txt", to: "md", kept: newName.slice(0, -2) + "txt"} : newName.endsWith(".txt") ? {} : {from: "txt", to: "", kept: newName + ".txt"};
        }
        property string searchedFolder: ""
        property var initialUrls: []
        property var startWindows: []
        property int processId: 4242
        property string viewMode: "icons"
        property int sortKey: 0
        property bool sortDescending: false
        property int recentsSortKey: 5
        property bool foldersFirst: true
        property bool showHidden: false
        property bool sidebarShown: true
        property bool tabBarShown: false
        property bool pathBarShown: false
        property bool statusBarShown: false
        property bool previewPane: false
        property bool galleryInfo: false
        property bool columnPreview: false
        property string titlebarDoubleClick: "zoom"
        property bool canMinimize: true
        property string activity: ""
        property int activityPercent: -1
        property bool canUndo: false
        property bool canRedo: false
        property bool canPaste: false
        // Cut (decision F-18): what reached the clipboard, whether a cut waits for its paste, and Esc's cancels.
        property var clipboardWrites: []
        property bool cutPending: false
        property int cutsCancelled: 0
        function copyToClipboard(urls: var, cut: bool): void {
            fakeApp.clipboardWrites = fakeApp.clipboardWrites.concat([{urls: urls.map(u => String(u)), cut: cut}]);
        }
        function cancelCut(): void {
            fakeApp.cutsCancelled += 1;
            fakeApp.cutPending = false;
        }
        property int clipboardCount: 0
        // Move Item Here and Empty Trash (decision F-6, FP-51): what was asked.
        property var movedHere: []
        property int emptied: 0
        function moveHere(destination: url, folder: var): void {
            fakeApp.movedHere = fakeApp.movedHere.concat([String(destination)]);
        }
        function emptyTrash(): void {
            fakeApp.emptied++;
        }
        // Delete Immediately (FP-52): what was really deleted.
        property var deleted: []
        function deletePermanently(urls: var): void {
            fakeApp.deleted = fakeApp.deleted.concat([urls.map(u => String(u))]);
        }
        property bool devSession: true
        property var templates: []
        property bool hasTemplatesFolder: true
        property var newFiles: []
        function newFile(directory, file, folder): void {
            fakeApp.newFiles = fakeApp.newFiles.concat([[String(directory), file]]);
        }
        function openTemplatesFolder(): url {
            return "file:///sandbox/Templates";
        }
        property int tagRevision: 0
        property int folderStyleRevision: 0
        property var colorTagNames: []
        property var hiddenTags: []
        property string homePath: "/sandbox"
        property var places: places
        property var prompts: fakePrompts
        // FilesApp.focusWindow is QGuiApplication::focusWindow(), which QML cannot read: the test sets it wherever it moves
        // the keyboard (test.giveKeys), as the compositor and Qt do in the app.
        property var focusWindow: null
        property var compared: []
        property string compareAnswer: ""
        function compareRefusal(left: url, right: url): string {
            return fakeApp.compareAnswer;
        }
        function compareFolders(left: url, right: url): var {
            fakeApp.compared = [String(left), String(right)];
            return comparisonComponent.createObject(test);
        }
        property var searched: []
        function duplicatesRefusal(folders: var): string {
            return folders.length === 0 ? "Select a folder." : String(folders[0]).startsWith("file:") ? "" : "On this computer only.";
        }
        function findDuplicates(folders: var): var {
            fakeApp.searched = folders.map(String);
            return duplicatesComponent.createObject(test);
        }
        // The views each folder was given (FilesApp.setFolderView), by url.
        property var folderViews: ({})
        signal prefsChanged
        signal operationFailed(string message, string detail)
        signal undone(string what, var folders)
        property var details: []
        function tellDetails(message: string, detail: string): void {
            fakeApp.details = fakeApp.details.concat([[message, detail]]);
        }
        // The Trash takes files of this computer only.
        function hasTrash(urls: var): bool {
            return urls.every(url => String(url).startsWith("file:"));
        }
        // Used By… after an eject or a removal that failed (FilesApp.inUse, readUsedBy, itemName).
        signal inUse(string message, url item)
        signal usedByRead(url url, var holders)
        property var usedByAsked: []
        function readUsedBy(target: url): void {
            fakeApp.usedByAsked = fakeApp.usedByAsked.concat([String(target)]);
        }
        function openStopAnApp(): string {
            return "";
        }
        function itemName(target: url): string {
            return "USB";
        }
        signal noticed(string message)
        // FilesApp's: a drag from another application left a window (Main.qml outsideDrags).
        signal outsideDragEnded(var window, bool dropped)
        function createFolderModel(owner: var): var {
            return folderComponent.createObject(owner);
        }
        function folderView(target: url): var {
            const stored = fakeApp.folderViews[String(target)];
            return stored ? stored : {};
        }
        function setFolderView(target: url, view: var): void {
            const all = Object.assign({}, fakeApp.folderViews);
            all[String(target)] = Object.assign({}, all[String(target)] || {}, view);
            fakeApp.folderViews = all;
            fakeApp.folderViewChanged();
        }
        signal folderViewChanged
        function forgetFolderView(target: url): void {
            const all = Object.assign({}, fakeApp.folderViews);
            delete all[String(target)];
            fakeApp.folderViews = all;
            fakeApp.folderViewChanged();
        }
        property int sidebarWidth: 0
        property int previewWidth: 0
        property real leftFolderShare: 0
        // Copy and Move to the other folder.
        property var sent: []
        function transfer(urls: var, destination: url, folder: var, move: bool): void {
            fakeApp.sent = fakeApp.sent.concat([{urls: urls, into: folder, move: move}]);
        }
        // The default options (View Options > Use as Default).
        property var defaultView: ({})
        function setDefaultView(view: var): void {
            fakeApp.viewMode = view.mode;
            fakeApp.sortKey = view.sortKey;
            fakeApp.sortDescending = view.sortDescending;
            fakeApp.defaultView = {groupBy: view.groupBy, iconSize: view.iconSize, columns: view.columns, columnWidth: view.columnWidth};
        }
        function pathSegments(target: url): var {
            const path = decodeURI(String(target));
            return [{label: path.startsWith("file:///run/media/") ? path.substring(path.lastIndexOf("/") + 1) : "sandbox", url: target}];
        }
        function sameUrl(a: url, b: url): bool {
            return String(a) === String(b);
        }
        function isInside(target: url, folder: url): bool {
            const path = url => decodeURI(String(url)).replace(/\/+$/, "");
            return path(target) === path(folder) || path(target).startsWith(path(folder) + "/");
        }
        function canonicalUrl(target: url): url {
            return target;
        }
        // Search, the Go menu and the file commands (ADR-0027, FP-75..FP-79): nothing searched or remembered here.
        property var savedSearches: []
        property var recentFolders: []
        signal folderCompletions(string text, var matches)
        function isFileSearch(target: url): bool {
            return String(target).startsWith("grassfield-search:");
        }
        function searchQuery(target: url): var {
            const t = String(target);
            if (!t.startsWith("grassfield-search:"))
                return {valid: false};
            return {valid: true, text: decodeURIComponent(t.substring(t.indexOf("q=") + 2)), folder: "", criteria: []};
        }
        function searchUrl(query: var): url {
            fakeApp.searchedFolder = String(query.folder);
            return "grassfield-search:/?q=" + encodeURIComponent(query.text || "");
        }
        function noteFolder(target: url): void {
        }
        function completeFolder(text: string, base: url): void {
        }
        function completedText(text: string, base: url, match: string): string {
            return text;
        }
        function standardFolder(which: string): url {
            return which === "home" ? "file:///home/awa" : "";
        }
        function placeShortcut(kind: string, target: url): string {
            return "";
        }
        property string linkGoesTo: ""
        function linkTarget(target: url): url {
            return fakeApp.linkGoesTo;
        }
        signal renameRefused(url target, string name, var folder)
        function isRecents(target: url): bool {
            return false;
        }
        function defaultDescending(key: int): bool {
            return key === 2 || key === 3;
        }
        function isDirectChild(parent: url, child: url): bool {
            return false;
        }
        function formatSize(bytes: real): string {
            return String(bytes);
        }
        // What the session says of the window: the person gave it its size (true), or it is zoomed, tiled or full screen.
        property bool sizeIsThePersons: true
        function rememberWindowSize(width: int, height: int, own: var): void {
            if (own && fakeApp.sizeIsThePersons)
                own();
        }
        property string renameMode_: "2"
        function renameMode(): string {
            return fakeApp.renameMode_;
        }
        function keepRenameMode(mode: string): void {
            fakeApp.renameMode_ = mode;
        }
        property var renamedWith: null
        function renameTo(urls: var, names: var, folder: var): string {
            fakeApp.renamedWith = fakeApp.batch.options;
            return "";
        }
        function searchCriterion(attribute: string): var {
            return {attribute: attribute, op: "is", value: "any", unit: ""};
        }
        function reparent(object: var, parent: var): void {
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
        function commentOf(target: url): string {
            return "";
        }
        function commentUnavailable(target: url): string {
            return "";
        }
        function tagNamesOf(target: url): var {
            return [];
        }
        function folderStyleOf(target: url): var {
            return {color: "", glyph: ""};
        }
        function folderStyleUnavailable(urls: var): string {
            return "";
        }
        function applyFolderStyle(urls: var, color: string, glyph: string): void {
        }
        // Get Info's Sharing & Permissions (ADR-0028): nothing to edit here.
        signal permissionsChanged(url url)
        signal othersFound(url url, bool found)
        function lookForOthers(target: url): void {
        }
        function takeOwnership(target: url): var {
            return null;
        }
        function permissionsOf(target: url): var {
            return {valid: false};
        }
        property var jobs: []
        property var reports: []
        property var startsAsked: []
        function windowsFor(urls: var, select: bool): var {
            fakeApp.startsAsked = [String(urls[0]), select];
            return [];
        }
        function dismissReport(id: int): void {
            fakeApp.reports = fakeApp.reports.filter(report => report.id !== id);
        }
        function dismissReports(): void {
            fakeApp.reports = [];
        }
        property bool oneTransferAtATime: false
        property int resumed: 0
        function resumeJobs(): void {
            fakeApp.resumed++;
        }
        function mimeTypeOf(target: url): string {
            return "text/plain";
        }
        function defaultApplication(mimeType: string): string {
            return "";
        }
        function setDefaultApplication(mimeType: string, storageId: string): bool {
            return true;
        }
        function directorySize(target: url, done: var): int {
            return 0;
        }
        function stopMeasuring(request: int): void {
        }
        signal itemsMoved(var from, var to)
        function infoAfterMove(info: var, from: var, to: var): var {
            return {};
        }
        function renameUnavailable(target: url): string {
            return "";
        }
        signal sharedRead(int request, var result)
        function readShared(urls: var): int {
            return 0;
        }
        // Applications that open the selection (Open With's list).
        property var openWithApps: []
        // The pictures of the selection Files can turn, and what was turned.
        property var rotatable: []
        property var turned: []
        // The person's own actions, and those that were run.
        property int expanded: 0
        function expand(url: url, folder: var): void {
            fakeApp.expanded++;
        }
        property var ownActions: []
        property var ranActions: []
        function userActions(urls: var, folder: var): var {
            return fakeApp.ownActions;
        }
        function runUserAction(file: string, urls: var, shown: url): void {
            fakeApp.ranActions = fakeApp.ranActions.concat([[file, urls.length]]);
        }
        function openActionsFolder(): url {
            return "file:///actions";
        }
        function rotatableImages(urls: var): var {
            return urls.filter(url => fakeApp.rotatable.includes(String(url)));
        }
        function rotateImages(urls: var, clockwise: bool): void {
            fakeApp.turned = fakeApp.turned.concat([[urls.map(String), clockwise]]);
        }
        // The pictures copies can be made of, and what was made.
        property var copiable: []
        property var copied: []
        function copiablePictures(urls: var): var {
            return urls.filter(url => fakeApp.copiable.includes(String(url)));
        }
        property bool editor: false
        function canAnnotate(urls: var): bool {
            return fakeApp.editor && urls.length === 1 && fakeApp.copiable.includes(String(urls[0]));
        }
        function annotateCopy(url: url, folder: var): void {
            fakeApp.copied = fakeApp.copied.concat([[[String(url)], "annotate", 0]]);
        }
        function pictureCopyName(url: url, format: string): string {
            return "copy." + format;
        }
        function copyPictures(urls: var, format: string, longest: int, folder: var): void {
            fakeApp.copied = fakeApp.copied.concat([[urls.map(String), format, longest]]);
        }
        function createPdf(urls: var, folder: var): void {
            fakeApp.copied = fakeApp.copied.concat([[urls.map(String), "pdf", 0]]);
        }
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
            return fakeApp.openWithApps;
        }
        // Always Open With (decision F-19): the application and the items.
        property var alwaysOpened: []
        function alwaysOpenWith(storageId: string, urls: var): void {
            fakeApp.alwaysOpened = fakeApp.alwaysOpened.concat([{id: storageId, urls: urls.map(u => String(u))}]);
        }
        // What opened what (BrowserTab.activate and openSelection): applications start, files open.
        property var launched: []
        property var opened: []
        function launchApplication(target: url): void {
            fakeApp.launched = fakeApp.launched.concat([String(target)]);
        }
        // The Store's answer to `--removable` (JSON text) and what Files asked it to uninstall (ADR-0046).
        // FilesApp.trash: the Applications location refuses it with the permission message (nothing is trashed).
        property var trashRefused: []
        function trash(urls: var): void {
            fakeApp.trashRefused = fakeApp.trashRefused.concat(urls.map(u => String(u)));
        }
        property string removableText: ""
        property int removableLoads: 0
        property var uninstalled: []
        function loadRemovableApplications(): void {
            fakeApp.removableLoads++;
        }
        function uninstallApplication(id: string): void {
            fakeApp.uninstalled = fakeApp.uninstalled.concat([id]);
        }
        function open(urls: var): void {
            fakeApp.opened = fakeApp.opened.concat(urls.map(u => String(u)));
        }
        // Open With > Other… (FilesApp.chooseApplication) and the panels it asks for (FilesApp.applicationChooser, as
        // ApplicationChooser: closed once answered).
        property var chosen: []
        function chooseApplication(urls: var): void {
            fakeApp.chosen = fakeApp.chosen.concat([urls.map(u => String(u))]);
        }
        // Share > Send with LocalSend… (ADR-0045 OC-13): whether LocalSend is installed, and the vectors sent.
        property bool localSendInstalled: true
        property var localSent: []
        function localSendAvailable(): bool {
            return fakeApp.localSendInstalled;
        }
        function sendWithLocalSend(argv: var): void {
            fakeApp.localSent = fakeApp.localSent.concat([argv]);
        }
        // Share > Send to a paired device (ADR-0103): those in reach, and what was sent.
        property var connectDevices: []
        property var deviceSent: []
        function sendToDevice(id: string, paths: var): void {
            fakeApp.deviceSent = fakeApp.deviceSent.concat([[id, paths]]);
        }
        property QtObject applicationChooser: QtObject {
            id: fakeChooser
            signal opened(int id, var request)
            signal closed(int id)
            property var answers: []
            function answer(id: int, response: int, answer: var): void {
                fakeChooser.answers = fakeChooser.answers.concat([[id, response, answer.choice ?? ""]]);
                fakeChooser.closed(id);
            }
        }
        function applicationsUrl(): url {
            return "grassfield-apps:/";
        }
        function applicationUrl(id: string): url {
            return "grassfield-app:/" + id;
        }
        function applicationId(target: url): string {
            const s = String(target);
            return s.startsWith("grassfield-app:/") ? s.substring(16) : "";
        }
        function baseNameLength(name: string, isDir: bool): int {
            return name.length;
        }
        function dragData(urls: var): var {
            return {"text/uri-list": urls.join("\r\n")};
        }
        function uriList(urls: var): string {
            return "";
        }
    }

    // FilesApp.prompts (src/kioprompts.h): KIO's question on screen, and the replies.
    QtObject {
        id: fakePrompts
        property var current: ({})
        property var replies: []
        function reply(id: int, answer: var): void {
            fakePrompts.replies = fakePrompts.replies.concat([{
                    id: id,
                    button: answer.button
                }]);
            fakePrompts.current = ({});
        }
    }

    Component {
        id: filesComponent
        Main {
            app: fakeApp
        }
    }

    Component {
        id: signalSpy
        SignalSpy {}
    }

    // The one browser window Main opens at start, shown and active.
    function openFiles(globalMenu: bool): var {
        const files = createTemporaryObject(filesComponent, test, {globalMenu: globalMenu});
        verify(files !== null, "Main.qml");
        tryCompare(files.windows, "length", 1);
        const browser = files.windows[0];
        test.giveKeys(browser);
        compare(browser.tabs.length, 1);
        return files;
    }

    // Gives `w` the keyboard (offscreen Qt moves the focus window on requestActivate) and tells the stand-in FilesApp.
    // `active` alone proves nothing: Qt reports a window and its transient children active together.
    function giveKeys(w: var): void {
        w.requestActivate();
        tryVerify(() => w.active, 2000, "the window is active");
        wait(50);
        fakeApp.focusWindow = w;
    }

    // A key as a user types it, into the window that has the keyboard. Not keyClick: QTest sends a click's release to the
    // window its press went to, and a press that closes and deletes that window leaves the release a deleted target.
    function type(key: int, modifiers: int): void {
        keyPress(key, modifiers);
        keyRelease(key, modifiers);
    }

    // The window the browser opened last (Get Info, Customize Folder), once it is the key window.
    function newOwnWindow(browser: var, before: int): var {
        tryVerify(() => browser.ownWindows.length === before + 1, 2000, "the browser opened a window of its own");
        const w = browser.ownWindows[before];
        verify(w.transientParent === browser, "a transient child of the browser");
        // A new window takes the keyboard (the compositor gives it the focus).
        test.giveKeys(w);
        return w;
    }

    // The browser window's own Shortcuts.
    function browserShortcuts(browser: var): var {
        const list = [];
        for (let i = 0; i < browser.data.length; i++) {
            if (browser.data[i] instanceof Shortcut)
                list.push(browser.data[i]);
        }
        return list;
    }

    // The items of the browser's global menu (GlobalMenu.qml) that carry a key; [] without the global menu.
    function menuKeyItems(browser: var): var {
        const list = [];
        const walk = menu => {
            for (let i = 0; i < menu.items.length; i++) {
                const item = menu.items[i];
                if (item.subMenu)
                    walk(item.subMenu);
                else if (item.shortcut !== undefined && String(item.shortcut) !== "")
                    list.push(item);
            }
        };
        for (let i = 0; i < browser.data.length; i++) {
            const loader = browser.data[i];
            if (loader instanceof Loader && loader.item instanceof GlobalMenu) {
                for (let m = 0; m < loader.item.menus.length; m++)
                    walk(loader.item.menus[m]);
            }
        }
        return list;
    }

    // `on`: the browser's keys that depend on nothing else (Ctrl+N, Ctrl+T, Ctrl+W, Ctrl+F: Shortcuts and menu items) are
    // live; otherwise none of its keys is.
    function verifyBrowserKeys(browser: var, globalMenu: bool, on: bool, what: string): void {
        const shortcuts = test.browserShortcuts(browser);
        verify(shortcuts.length >= 40, what + ": the browser's Shortcuts are found (" + shortcuts.length + ")");
        const items = test.menuKeyItems(browser);
        if (globalMenu)
            verify(items.length >= 30, what + ": the global menu's keyed items are found (" + items.length + ")");
        else
            compare(items.length, 0, what + ": no global menu");
        if (on) {
            for (const key of ["Ctrl+N", "Ctrl+T", "Ctrl+W", "Ctrl+F"]) {
                const own = shortcuts.filter(s => s.sequence === key);
                compare(own.length, 1, what + ": the browser's " + key);
                verify(own[0].enabled, what + ": the browser's " + key + " is live");
                const item = items.filter(i => String(i.shortcut) === key);
                compare(item.length, globalMenu ? 1 : 0, what + ": the menu item of " + key);
                verify(item.every(i => i.enabled), what + ": the menu item of " + key + " is live");
            }
            return;
        }
        const live = shortcuts.filter(s => s.enabled).map(s => s.sequence !== "" ? s.sequence : String(s.sequences));
        compare(live, [], what + ": no Shortcut of the browser is live");
        const liveItems = items.filter(i => i.enabled).map(i => String(i.shortcut));
        compare(liveItems, [], what + ": no keyed item of the global menu is live");
    }

    // Opening in the Applications location starts the application (double-click, File > Open, Ctrl+Down) and never hands the
    // virtual url to FilesApp.open; in a folder of files nothing is launched.
    // Search as you type (ADR-0027): the search location comes once typing rests, a refinement replaces it in the history,
    // and emptying the field goes back to the folder the search started from.
    function test_searchAsYouType() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const start = String(tab.url);
        const depth = tab.history.length;
        tab.setSearch("aq");
        compare(String(tab.url), start, "nothing until typing rests");
        tryCompare(tab, "fileSearch", true, 2000);
        compare(tab.searchText, "aq");
        compare(String(tab.searchOrigin), start, "the folder it started from");
        compare(tab.history.length, depth + 1, "one entry for the search");
        tab.setSearch("aqua");
        tryVerify(() => String(tab.url).endsWith("q=aqua"), 2000, "refined in place");
        compare(tab.history.length, depth + 1, "no new entry per refinement");
        compare(tab.searchText, "aqua", "the field keeps what was typed");
        tab.setSearch("");
        compare(String(tab.url), start, "emptied: back to the folder");
        verify(!tab.fileSearch);
        compare(tab.history.length, depth, "the search left the history");
        compare(tab.searchText, "");
    }

    // A phone answers under its own name (FolderModel.sentTo): the tab, its history and the sidebar have that address, and going back does
    // not open the one before it again (docs/specs/files.md, Phones).
    function test_aPhoneAnswersUnderItsName() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const start = String(tab.url);
        const depth = tab.history.length;
        tab.navigate("mtp:udi=/org/kde/solid/udev/usb/1-2", true);
        compare(tab.history.length, depth + 1);
        tab.folder.sentTo(tab.url, "mtp:/Pixel 7");
        compare(decodeURI(String(tab.url)), "mtp:/Pixel 7");
        compare(tab.history.length, depth + 1, "the same step of the history");
        compare(decodeURI(String(tab.history[tab.historyIndex])), "mtp:/Pixel 7");
        tab.back();
        compare(String(tab.url), start);
        tab.forward();
        compare(decodeURI(String(tab.url)), "mtp:/Pixel 7");
    }

    // A phone that is locked, a server whose question was closed: Try Again asks once more, and the keyboard goes to the view, not with
    // the button (R-6.13.3, R-6.13.9).
    function test_aFolderThatMayAnswerTheNextTime() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        tab.folder.error = "This folder can’t be found.";
        const state = findChild(browser.contentItem, "folderState");
        verify(state !== null && state.visible);
        compare(state.text, "This folder can’t be found.");
        compare(state.actionText, "", "asking again changes nothing");
        tab.folder.error = "The connection was cancelled.";
        tab.folder.errorRetries = true;
        compare(state.actionText, "Try Again");
        const button = findButton(state, "Try Again");
        verify(button !== null);
        tryVerify(() => button.visible && button.width > 0);
        waitForRendering(state);
        button.forceActiveFocus(Qt.TabFocusReason);
        verify(button.activeFocus);
        test.type(Qt.Key_Space, Qt.NoModifier);
        compare(tab.folder.reloads, 1);
        compare(state.actionText, "");
        verify(!button.activeFocus);
        verify(tab.activeFocus, "the keyboard is in the tab");
        const view = state.parent;
        verify(view.activeFocus, "in its view");
    }

    function findButton(parent: Item, text: string): var {
        for (const child of parent.children) {
            if (child instanceof Button && child.text === text)
                return child;
            const found = test.findButton(child, text);
            if (found)
                return found;
        }
        return null;
    }

    // Another application shows files in their folder (Files --select, ADR-0082): each window at its folder, the items selected as
    // soon as they are listed, and what is not there, or hidden, said.
    function test_showInFolder() {
        const files = test.openFiles(false);
        const win = files.windows[0];
        const tab = win.tab;
        const folder = tab.folder;
        const item = name => ({name: name, url: "file:///tmp/" + name, iconName: "text-plain", thumbnail: "", emblem: "", selected: false, isDir: false, folderColor: "",
                               folderGlyph: "", canPreview: false, isPicture: false, hidden: false, cut: false, dimmed: false, tagColors: []});
        folder.append(item("a"));
        folder.append(item("b"));
        folder.expected = [];
        folder.selected = [folder.rowForUrl("file:///tmp/b")];
        tab.showItems([Qt.url("file:///tmp/b")]);
        compare(folder.expected.map(String).join(), "file:///tmp/b");
        // A folder slower to list than an expectation lasts: asked again once its rows are there.
        folder.selected = [];
        folder.expected = [];
        tab.showItems([Qt.url("file:///tmp/b")]);
        compare(folder.expected.map(String).join(), "file:///tmp/b,file:///tmp/b");
        compare(win.bannerText, "");
        // Not listed yet: nothing is said before the listing ends.
        folder.loading = true;
        tab.showItems([Qt.url("file:///tmp/gone%20file")]);
        compare(win.bannerText, "");
        folder.loading = false;
        compare(win.bannerText, "“gone file” isn’t in this folder.");
        win.bannerText = "";
        tab.showItems([Qt.url("file:///tmp/.config")]);
        compare(win.bannerText, "“.config” is hidden: Show Hidden Files shows it.");
        win.bannerText = "";
        folder.clear();
    }

    // What a search could not look at is said where one looks, with the status bar hidden as it is by default (R-6.13.3; audit of
    // 2026-12-25, E1.1): in the middle of an empty view, above the results otherwise, and not while it still runs.
    function test_aSearchSaysWhatItLacks() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        const folder = tab.folder;
        tab.setSearch("aqua");
        tryCompare(tab, "fileSearch", true, 2000);
        folder.isSearch = true;
        const notice = findChild(browser.contentItem, "searchNotice");
        const state = findChild(tab, "folderState");
        verify(notice && state);
        verify(!fakeApp.statusBarShown, "the status bar is hidden");
        verify(state.visible);
        compare(state.text, "No results");
        compare(state.detail, "");
        verify(!notice.visible);

        folder.searchLack = "The search stopped.";
        compare(state.detail, "The search stopped.", "under No results");
        folder.searchContentsUnavailable = true;
        compare(state.text, "Words inside documents can’t be searched yet.", "nothing was searched: never No results");
        folder.searchContentsUnavailable = false;

        folder.append({name: "f", url: "file:///tmp/f", iconName: "text-plain", thumbnail: "", emblem: "", selected: false, isDir: false, folderColor: "",
                       folderGlyph: "", canPreview: false, isPicture: false, hidden: false, cut: false, dimmed: false, tagColors: []});
        verify(notice.visible && notice.height > 0, "above the results");
        compare(notice.text, "The search stopped.");
        folder.loading = true;
        verify(!notice.visible, "still running");
        const word = findChild(browser.contentItem, "searchingText");
        verify(word !== null);
        tryCompare(word, "visible", true, Tokens.filesLoadingDelay + 1000);
        verify(findChild(browser.contentItem, "searchProgress").visible);
        folder.loading = false;
        verify(!word.visible);
        folder.searchLack = "";
        verify(!notice.visible);
        folder.clear();
    }

    // The scope bar offers the folder the search started from, but not the home folder twice.
    function test_searchScopesAreTwoPlaces() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        tab.setSearch("aqua");
        tryCompare(tab, "fileSearch", true, 2000);
        tab.searchOrigin = "file:///tmp/Some%20folder";
        compare(tab.searchScopeFolder, Qt.url("file:///tmp/Some%20folder"));
        tab.searchOrigin = "file://" + fakeApp.homePath;
        compare(String(tab.searchScopeFolder), "");
        // The first place has the name of what is searched, the home folder: never "This Computer" (R-6.13.4, audit S2-04).
        const said = [];
        const walk = item => {
            if (item.visible && item.label !== undefined && item.selected !== undefined && item.maximumWidth !== undefined)
                said.push(item.label);
            for (const child of item.children)
                walk(child);
        };
        walk(files.windows[0].contentItem);
        verify(said.indexOf("Home") >= 0, said.join());
        verify(said.indexOf("This Computer") < 0, said.join());
    }

    // Typing a name with a space in it (audit of 2026-12-25, E1.5): while a name is being typed the space belongs to it and
    // Glance stays shut; alone, and once the typing has rested, Space opens Glance.
    function test_spaceInATypedName() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        folder.selected = [0];
        folder.selectedCount = 1;
        tab.focusView();
        fakeApp.glanced = [];
        keyClick(Qt.Key_Space);
        compare(fakeApp.glanced.length, 1, "Space alone opens Glance");
        for (const letter of ["P", "h", "o", "t", "o", " ", "7"])
            keyClick(letter);
        compare(tab.typeBuffer, "Photo 7", "the space is part of the name");
        compare(fakeApp.glanced.length, 1, "and opens nothing in the middle of it");
        tab.typeTime = Date.now() - Tokens.filesTypeaheadResetMs - 1;
        keyClick(Qt.Key_Space);
        compare(fakeApp.glanced.length, 2, "the typing has rested: Space is Glance again");
    }

    // ADR-0084: the Glance a tab opened follows its selection, the selection follows its arrows, and the same key closes it.
    function test_theSelectionAndItsGlanceFollowEachOther() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        folder.append({url: "file:///sandbox/a.png"});
        folder.append({url: "file:///sandbox/b.png"});
        folder.selected = [0];
        folder.selectedCount = 1;
        tab.focusView();
        fakeApp.glanced = [];
        fakeApp.followed = 0;
        folder.selectionChanged();
        wait(0);
        compare(fakeApp.followed, 0, "no Glance is open: nothing to tell");
        keyClick(Qt.Key_Space);
        compare(fakeApp.glanced.length, 1);
        fakeApp.glanceOwner = tab;
        folder.selectionChanged();
        folder.selectionChanged();
        tryCompare(fakeApp, "followed", 1, 1000, "once for a selection that is cleared, then made");
        fakeApp.glanceMoved("file:///sandbox/b.png", false);
        fakeApp.glanceMoved("file:///sandbox/a.png", true);
        fakeApp.glanceMoved("file:///elsewhere/c.png", false);
        compare(folder.moves, ["select file:///sandbox/b.png", "look at file:///sandbox/a.png"], "an item of another folder leaves the selection alone");
        // Its button, on an item that is not on this computer: opened as with Return.
        fakeApp.opened = [];
        fakeApp.glanceOpens("file:///sandbox/b.png");
        fakeApp.glanceOpens("file:///elsewhere/c.png");
        compare(fakeApp.opened, ["file:///sandbox/b.png"]);
        // Another tab's Glance is not this one's.
        fakeApp.glanceOwner = files;
        fakeApp.glanceMoved("file:///sandbox/a.png", false);
        compare(folder.moves.length, 2);
        fakeApp.glanceOwner = tab;
        keyClick(Qt.Key_Space);
        compare(fakeApp.glanceOwner, null, "Space closes what Space opened");
        compare(fakeApp.glanced.length, 1);
        // The menu's words are "Glance at": it shows, whatever is open.
        fakeApp.glanceOwner = tab;
        tab.glance();
        compare(fakeApp.glanced.length, 2);
        fakeApp.glanceOwner = null;
    }

    // R-6.13.5: an application has no content to look at; Space shows its card, not nothing.
    function test_spaceOnAnApplicationShowsItsCard() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        folder.isApplications = true;
        folder.selected = [0];
        folder.selectedCount = 1;
        fakeApp.glanced = [];
        tab.focusView();
        keyClick(Qt.Key_Space);
        compare(fakeApp.glanced.length, 0, "Glance is not asked");
        const card = test.newOwnWindow(files.windows[0], 0);
        verify(card instanceof CardWindow, "its card is open");
        card.close();
        folder.isApplications = false;
    }

    // files.md F4: the list's columns are chosen from its menus, kept for the folder, and one added out of sight is scrolled to.
    function test_listColumnsAreTheFoldersOwn() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        verify(!tab.backgroundMenu(tab.folder).some(i => i.id === "listColumns"), "no such choice in another view");
        tab.setViewMode("list");
        tryVerify(() => tab.listShown && tab.view !== null);
        const menu = () => tab.backgroundMenu(tab.folder).find(i => i.id === "listColumns").submenu;
        compare(menu().filter(i => i.checked).map(i => i.id), ["column:modified", "column:size", "column:kind"]);
        tab.runAction("column:tags", tab.folder);
        compare(fakeApp.folderView(tab.url).columns.map(c => c.id), ["modified", "size", "kind", "tags"]);
        const list = tab.view.children.find(i => i.itemAtIndex !== undefined);
        tryVerify(() => list.contentX + list.width >= list.contentWidth - 1, 1000, "the added column is in view");
        tab.runAction("column:size", tab.folder);
        compare(tab.listColumns.map(c => c.id), ["modified", "kind", "tags"]);
        tab.runAction("defaultColumns", tab.folder);
        compare(tab.listColumns.map(c => c.id), ["modified", "size", "kind"]);
        tab.setViewMode("icons");
    }

    // The keys of the icons' size (files.md F3), in the icon view only, kept for the folder.
    function test_iconSizeKeys() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        tab.setViewMode("icons");
        tryVerify(() => tab.iconsShown && tab.view !== null);
        const usual = Tokens.filesIconSize;
        compare(tab.iconSize, usual);
        test.type(Qt.Key_Plus, Qt.ControlModifier);
        const larger = tab.iconSize;
        verify(larger > usual);
        compare(fakeApp.folderView(tab.url).iconSize, larger);
        verify(tab.view.cellWidth >= larger);
        test.type(Qt.Key_Equal, Qt.ControlModifier);
        verify(tab.iconSize > larger, "the plus sign's key without Shift");
        test.type(Qt.Key_0, Qt.ControlModifier);
        compare(tab.iconSize, usual);
        for (let i = 0; i < 9; i++)
            test.type(Qt.Key_Minus, Qt.ControlModifier);
        compare(tab.iconSize, Tokens.filesIconSizes[0]);
        verify(!tab.canReduceIcons && tab.canEnlargeIcons);
        tab.setViewMode("list");
        tryVerify(() => tab.listShown);
        test.type(Qt.Key_Plus, Qt.ControlModifier);
        compare(tab.iconSize, Tokens.filesIconSizes[0], "another view has no such size");
        verify(!tab.canEnlargeIcons);
        fakeApp.forgetFolderView(tab.url);
    }

    // View Options (Ctrl+J): what the shown folder has, changed there and kept for it.
    function test_viewOptions() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        fakeApp.forgetFolderView(tab.url);
        tab.setViewMode("icons");
        tryVerify(() => tab.iconsShown && tab.view !== null);
        fakeApp.forgetFolderView(tab.url);
        test.type(Qt.Key_J, Qt.ControlModifier);
        verify(browser.viewOptionsShown);
        const find = name => test.findIn(browser.contentItem, name);
        verify(find("optionsSort").activeFocus, "the keyboard starts on the first control");
        verify(!find("optionsFollow").enabled, "nothing of its own yet");
        compare(find("optionsSort").value, "0");
        find("optionsSort").picked("3");
        compare(fakeApp.folderView(tab.url).sortKey, 3);
        verify(find("optionsDescending").checked, "Size starts with the largest");
        verify(find("optionsFollow").enabled);
        find("optionsGroup").picked("2");
        compare(tab.groupBy, 2);
        find("optionsSize").moved(4);
        compare(tab.iconSize, Tokens.filesIconSizes[4]);
        verify(!find("optionsColumn-size") || !find("optionsColumn-size").visible, "columns are the list's");

        // It follows the view, chosen while it is open.
        test.type(Qt.Key_2, Qt.ControlModifier);
        tryVerify(() => tab.listShown);
        wait(50);
        verify(browser.viewOptionsShown);
        verify(find("optionsSort").activeFocus, "the new view does not take the keyboard");
        verify(!find("optionsSize").visible);
        find("optionsColumn-tags").click();
        verify(tab.hasListColumn("tags"));
        fakeApp.setFolderView(tab.url, {columnWidth: Tokens.filesColumnWidth + 40});

        // Use as Default: a folder without its own opens this way. The button has nothing left to do then.
        const make = find("optionsDefault");
        verify(make.enabled);
        make.clicked();
        compare(fakeApp.viewMode, "list");
        compare(fakeApp.sortKey, 3);
        compare(fakeApp.defaultView.groupBy, 2);
        compare(fakeApp.defaultView.iconSize, Tokens.filesIconSizes[4]);
        compare(fakeApp.defaultView.columns.map(c => c.id), ["modified", "size", "kind", "tags"]);
        compare(fakeApp.defaultView.columnWidth, Tokens.filesColumnWidth + 40);
        verify(!make.enabled);
        tab.navigate("file:///sandbox/other");
        tryVerify(() => String(tab.url) === "file:///sandbox/other");
        compare([tab.sortKey, tab.groupBy, tab.iconSize, tab.columnWidth], [3, 2, Tokens.filesIconSizes[4], Tokens.filesColumnWidth + 40]);
        verify(tab.hasListColumn("tags"));

        // Follow the Default drops what this folder had of its own.
        tab.setGroupBy(0);
        tab.toggleListColumn("size");
        verify(find("optionsFollow").enabled);
        find("optionsFollow").clicked();
        compare(tab.groupBy, 2);
        verify(tab.hasListColumn("size"));
        compare(fakeApp.folderView(tab.url), {});
        verify(!find("optionsFollow").enabled);

        // Esc closes it and the files have the keyboard again.
        find("optionsSort").forceActiveFocus();
        test.type(Qt.Key_Escape, Qt.NoModifier);
        verify(!browser.viewOptionsShown);
        verify(tab.view.activeFocus);
        fakeApp.setDefaultView({mode: "icons", sortKey: 0, sortDescending: false, groupBy: 0, iconSize: Tokens.filesIconSize, columns: undefined});
        fakeApp.defaultView = {};
        fakeApp.folderViews = {};
    }

    // E2.9 (files.md, "Widths"): the edges of the sidebar and of the preview, with the pointer and with the keyboard; what is chosen is
    // for every window and stays the choice in a window too narrow for it.
    // Two folders (docs/specs/files.md, "Two folders"; R-6.13.13): two tabs face to face; the bars and the keys are those of the one that has
    // the keyboard.
    function test_twoFolders() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const first = browser.tab;
        const line = findChild(browser.contentItem, "twoFoldersLine");
        verify(first.previewShown === fakeApp.previewPane && !line.visible && browser.facing === null);
        compare(findChild(browser.contentItem, "scopeBar").tab, first);

        test.type(Qt.Key_F3, Qt.NoModifier);
        compare(browser.tabs.length, 2);
        const second = browser.tab;
        verify(second !== first && browser.facing === first, "the new one has the keyboard");
        compare(browser.tabs.indexOf(second), 1, "at the right");
        compare(String(second.place), String(first.place), "the same folder");
        verify(first.visible && second.visible && line.visible);
        const room = first.parent.width;
        compare(first.x, 0);
        compare(first.width, Math.round(room / 2));
        verify(second.x >= first.width && second.x + second.width <= room);
        verify(first.besideKeyboard && !second.besideKeyboard);
        tryVerify(() => second.view.activeFocus);

        // F6, Tab's focus and a click go to the other one.
        test.type(Qt.Key_F6, Qt.NoModifier);
        compare(browser.tab, first);
        verify(second.visible && second.besideKeyboard);
        tryVerify(() => first.view.activeFocus);
        // A listing that ends beside takes no keyboard (BrowserTab's onLoaded).
        second.focusView();
        wait(50);
        compare(browser.tab, first);
        second.view.forceActiveFocus();
        tryCompare(browser, "tab", second);
        mouseClick(first, 30, first.height - 30);
        tryCompare(browser, "tab", first);
        tryVerify(() => first.view.activeFocus);

        // The preview has no room; its choice is kept.
        fakeApp.previewPane = true;
        verify(!first.previewShown && !second.previewShown);
        first.togglePreview();
        verify(fakeApp.previewPane && String(browser.notice).length > 0, "said: " + browser.notice);

        // The edge between them: the share is kept, a double-click gives two halves.
        const edge = findChild(browser.contentItem, "twoFoldersEdge");
        mousePress(edge, 2, 200);
        mouseMove(edge, -78, 200);
        mouseRelease(edge, 2, 200);
        compare(first.width, Math.round(room / 2) - 80);
        verify(Math.abs(fakeApp.leftFolderShare * room - first.width) < 1);
        edge.forceActiveFocus();
        test.type(Qt.Key_Return, Qt.NoModifier);
        compare(fakeApp.leftFolderShare, 0);
        compare(first.width, Math.round(room / 2));
        test.type(Qt.Key_Escape, Qt.NoModifier);
        tryVerify(() => first.view.activeFocus);

        // A third tab hides them both, and one of them shown brings both back.
        browser.newTab(first.place, null);
        const third = browser.tab;
        verify(browser.facing === null && !first.visible && !second.visible && !line.visible);
        compare(third.width, room);
        browser.selectTab(browser.tabs.indexOf(second));
        verify(first.visible && second.visible && browser.facing === first);
        // Another tab beside: F3 made none of the two, so it closes none.
        browser.showBeside(third);
        verify(browser.facing === third && !first.visible);
        test.type(Qt.Key_F3, Qt.NoModifier);
        compare(browser.tabs.length, 3);
        verify(browser.facing === null && browser.tab === second && !third.visible);
        compare(second.width, room);
        verify(second.previewShown, "the preview is back");
        fakeApp.previewPane = false;

        // F3 closes the one it had made, or the first one: the folder with the keyboard stays.
        test.type(Qt.Key_F3, Qt.NoModifier);
        compare(browser.tabs.length, 4);
        test.type(Qt.Key_F3, Qt.NoModifier);
        compare(browser.tabs.length, 3);
        // One of the two closed: the other one stays shown, whatever follows it in the bar.
        browser.selectTab(0);
        const kept = browser.tab;
        browser.showBeside(browser.tabs[2]);
        const beside = browser.facing;
        browser.closeTab(0);
        compare(browser.tab, beside);
        verify(browser.facing === null && beside.visible);
        compare(kept === beside, false);
    }

    // Compare Folders (docs/specs/files.md, "Comparing two folders"): the two folders shown or the two selected; what an item is shown in.
    function test_compareFolders() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const first = browser.tab;
        fakeApp.compared = [];
        fakeApp.compareAnswer = "";
        test.type(Qt.Key_F3, Qt.ShiftModifier);
        verify(browser.notice !== "" && fakeApp.compared.length === 0, "one folder: said");
        test.type(Qt.Key_F3, Qt.NoModifier);
        const second = browser.tab;
        second.navigate("file:///sandbox/other", true);
        fakeApp.compareAnswer = "One of these folders is inside the other.";
        test.type(Qt.Key_F3, Qt.ShiftModifier);
        compare(browser.notice, fakeApp.compareAnswer);
        compare(browser.ownWindows.length, 0);
        fakeApp.compareAnswer = "";
        test.type(Qt.Key_F3, Qt.ShiftModifier);
        compare(fakeApp.compared, [String(first.targetFolder.url), "file:///sandbox/other"], "in the order they are shown");
        const w = test.newOwnWindow(browser, 0);
        verify(w instanceof CompareWindow);
        test.giveKeys(browser);
        // An item both have: each in its folder, the keyboard on the left one.
        browser.showCompared("file:///sandbox/a/2024/x.jpg", "file:///sandbox/b/2024/x.jpg");
        compare([String(first.folder.url), String(second.folder.url)], ["file:///sandbox/a/2024", "file:///sandbox/b/2024"]);
        compare(browser.tab, first);
        browser.showCompared("", "file:///sandbox/b/y.jpg");
        compare([String(first.folder.url), String(second.folder.url)], ["file:///sandbox/a/2024", "file:///sandbox/b"]);
        compare(browser.tab, second);
        // One folder again: an item only one has is shown there, one both have makes two folders.
        test.type(Qt.Key_F3, Qt.NoModifier);
        compare(browser.facing, null);
        browser.showCompared("file:///sandbox/a/z.jpg", "");
        verify(browser.facing === null && String(browser.tab.folder.url) === "file:///sandbox/a");
        browser.showCompared("file:///sandbox/a/x.jpg", "file:///sandbox/b/x.jpg");
        verify(browser.facing !== null);
        compare(browser.panes.map(tab => String(tab.folder.url)), ["file:///sandbox/a", "file:///sandbox/b"]);
        w.close();
        tryCompare(browser.ownWindows, "length", 0);
    }

    // Find Duplicates (docs/specs/files.md, "Finding duplicates"): in the folders selected, or in the one shown.
    function test_findDuplicates() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        browser.findDuplicates();
        compare(fakeApp.searched, [String(browser.tab.targetFolder.url)]);
        const w = test.newOwnWindow(browser, 0);
        verify(w instanceof DuplicatesWindow);
        test.giveKeys(browser);
        const model = browser.tab.activeFolder;
        model.dirRows = [0, 1];
        model.selected = [0, 1];
        model.selectedCount = 2;
        verify(browser.tab.quickActions(model).some(action => action.id === "findDuplicates"));
        browser.tab.runAction("findDuplicates", model);
        compare(fakeApp.searched, model.selectedUrls().map(String));
        compare(fakeApp.searched.length, 2);
        model.selected = [0, 2];
        verify(!browser.tab.quickActions(model).some(action => action.id === "findDuplicates"));
        browser.findDuplicates();
        compare(fakeApp.searched, [String(browser.tab.targetFolder.url)]);
        browser.tab.navigate("sftp://host/home", true);
        const windows = browser.ownWindows.length;
        browser.findDuplicates();
        compare(browser.notice, "On this computer only.");
        compare(browser.ownWindows.length, windows);
    }

    // Transfers (docs/specs/files.md): the window comes back when it was closed, a paused one is shown, and goes on when no window is left.
    function test_aPausedTransferIsSeen() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const row = state => ({id: 1, title: "Copying", detail: "", percent: 10, transfer: true, state: state});
        verify(!browser.tab.backgroundMenu(browser.tab.folder).some(i => i.id === "transfers"));
        fakeApp.resumed = 0;
        fakeApp.jobs = [row("running")];
        tryVerify(() => files.progressWindow !== null && files.progressWindow.visible, 3000);
        files.progressWindow.close();
        verify(!files.progressWindow.visible);
        verify(browser.tab.backgroundMenu(browser.tab.folder).some(i => i.id === "transfers"));
        browser.tab.runAction("transfers", browser.tab.folder);
        verify(files.progressWindow.visible);
        files.progressWindow.close();
        fakeApp.jobs = [row("paused")]; // from the menu bar
        verify(files.progressWindow.visible);
        files.progressWindow.close();
        compare(fakeApp.resumed, 0, "the browser window is there");
        browser.close();
        tryCompare(fakeApp, "resumed", 1);
        fakeApp.jobs = [];
    }

    // A report that comes while another transfer asks something waits for the answer, then shows, even when nothing runs any more.
    function test_aReportThatCameDuringAQuestionShowsAfterTheAnswer() {
        const files = test.openFiles(false);
        const job = id => ({id: id, title: "Copying " + id, detail: "", percent: 10, transfer: true, state: "running"});
        const shown = () => files.progressWindow !== null && files.progressWindow.visible;
        fakeApp.jobs = [job(4), job(5)];
        fakePrompts.current = ({id: 77, kind: "skip", text: "?"});
        verify(files.promptWindow !== null, "the question is on screen");
        fakeApp.reports = [{id: 4, title: "1 item wasn’t copied", detail: "", left: 1, items: [{name: "a.txt", url: Qt.url("file:///from/a.txt"), reason: ""}]}];
        fakeApp.jobs = [job(5)];
        verify(!shown(), "not over the question");
        fakePrompts.current = ({});
        fakeApp.jobs = [];
        tryVerify(shown, 3000, "the report shows after the answer");
        fakeApp.reports = [];
    }

    // A copy that left items where they were: its window opens for it, stays when the copies are over, and shows an item in its folder.
    function test_theReportOpensItsWindow() {
        const files = test.openFiles(false);
        const report = {id: 4, title: "1 item wasn’t copied", detail: "“a” to “b”", left: 1, items: [{name: "a.txt", url: Qt.url("file:///from/a.txt"), reason: ""}]};
        fakeApp.jobs = [{id: 4, title: "Copying", detail: "", percent: 10, transfer: true, state: "running"}];
        fakeApp.reports = [report];
        fakeApp.jobs = [];
        verify(files.progressWindow !== null && files.progressWindow.visible);
        compare(files.windows[0].notice, report.title);
        fakeApp.startsAsked = [];
        files.progressWindow.showRequested(Qt.url("file:///from/a.txt"));
        compare(fakeApp.startsAsked, ["file:///from/a.txt", true]);
        fakeApp.dismissReport(4);
        verify(!files.progressWindow.visible);
        // Closed: seen.
        fakeApp.reports = [report];
        verify(files.progressWindow.visible);
        files.progressWindow.close();
        compare(fakeApp.reports.length, 0);
    }

    // Copy and Move to the other folder, with the keys and from the menu; Open Beside.
    function test_betweenTwoFolders() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const first = browser.tab;
        first.folder.selected = [0];
        first.folder.selectedCount = 1;
        const menu = () => first.itemMenu(first.folder).map(i => i.id);
        verify(!menu().includes("copyToOther"), "one folder");
        fakeApp.sent = [];
        test.type(Qt.Key_F5, Qt.ShiftModifier);
        compare(fakeApp.sent, []);

        // Beside, and the keyboard stays.
        browser.openBeside("file:///sandbox/Folder");
        const second = browser.facing;
        verify(second !== null && browser.tab === first && browser.tabs.indexOf(second) === 1);
        compare(String(second.place), "file:///sandbox/Folder");
        const row = first.itemMenu(first.folder).find(i => i.id === "moveToOther");
        verify(row.enabled);
        compare(row.name, second.title);
        tryVerify(() => first.view.activeFocus);
        test.type(Qt.Key_F5, Qt.ShiftModifier);
        test.type(Qt.Key_F6, Qt.ShiftModifier);
        compare(fakeApp.sent.length, 2);
        compare(fakeApp.sent[0].move, false);
        compare(fakeApp.sent[1].move, true);
        verify(fakeApp.sent[0].into === second.targetFolder && fakeApp.sent[0].urls.length === 1);
        compare(browser.tab, first, "the keyboard stays");
        // Again: the same second folder goes there.
        browser.openBeside("file:///sandbox/Other");
        verify(browser.facing === second && browser.tabs.length === 2);
        compare(String(second.place), "file:///sandbox/Other");

        // Nothing can be put there: said, dimmed in the menu.
        second.folder.writable = false;
        verify(first.otherFolder === null && !first.itemMenu(first.folder).find(i => i.id === "copyToOther").enabled);
        browser.notice = "";
        test.type(Qt.Key_F5, Qt.ShiftModifier);
        compare(fakeApp.sent.length, 2);
        verify(browser.notice.length > 0);
        second.folder.writable = true;
    }

    // They come back at the next start.
    function test_twoFoldersOfLastTime() {
        const files = test.openFiles(false);
        const kept = {url: "file:///sandbox", view: "icons"};
        const browser = files.restoreWindow({width: 0, height: 0, current: 2, facing: 0, tabs: [kept, kept, kept]});
        verify(browser.facing === browser.tabs[0] && browser.tab === browser.tabs[2]);
        verify(browser.tabs[0].visible && !browser.tabs[1].visible && browser.tabs[2].visible);
        compare(browser.kept.facing, 0);
        compare(browser.tabs[0].x, 0, "in the order of the bar");
        browser.showBeside(browser.tabs[1]);
        compare(browser.kept.facing, 1);
        const one = files.restoreWindow({width: 0, height: 0, current: 0, tabs: [kept, kept]});
        verify(one.facing === null, "a file of before");
        compare(one.kept.facing, -1);
    }

    function test_widths() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        const edge = findChild(browser.contentItem, "sidebarEdge");
        // What the places' names ask for (Sidebar.fittedWidth); wider ones are the business of tst_filessidebar.
        const usual = findChild(browser.contentItem, "sidebar").fittedWidth;
        verify(usual >= Tokens.filesSidebarWidth);
        compare(edge.x, usual);
        mousePress(edge, 2, 200);
        mouseMove(edge, 52, 200);
        compare(edge.x, usual + 50, "it follows the pointer");
        compare(fakeApp.sidebarWidth, 0, "nothing is kept while it moves");
        mouseRelease(edge, 2, 200);
        compare(fakeApp.sidebarWidth, usual + 50);
        compare(edge.x, usual + 50);
        browser.width = Tokens.filesWindowMinWidth;
        tryCompare(edge, "x", usual, 2000, "the files keep their room");
        compare(fakeApp.sidebarWidth, usual + 50);
        browser.width = Tokens.filesWindowWidth;
        tryCompare(edge, "x", usual + 50);

        edge.forceActiveFocus();
        test.type(Qt.Key_Left, Qt.NoModifier);
        compare(fakeApp.sidebarWidth, usual + 50 - Tokens.filesPaneEdgeStep);
        for (let i = 0; i < 40; i++)
            test.type(Qt.Key_Left, Qt.NoModifier);
        compare(fakeApp.sidebarWidth, Tokens.filesSidebarMinWidth);
        test.type(Qt.Key_Return, Qt.NoModifier);
        compare(fakeApp.sidebarWidth, 0);
        compare(edge.x, usual);
        test.type(Qt.Key_Escape, Qt.NoModifier);
        tryVerify(() => tab.view.activeFocus, 2000, "back to the files");

        const paneEdge = findChild(browser.contentItem, "previewPaneEdge");
        verify(!paneEdge.visible);
        fakeApp.previewPane = true;
        tryVerify(() => paneEdge.visible);
        const x = paneEdge.x;
        compare(x, tab.width - Tokens.filesPreviewPaneWidth);
        mousePress(paneEdge, 2, 200);
        mouseMove(paneEdge, -58, 200);
        mouseRelease(paneEdge, 2, 200);
        compare(fakeApp.previewWidth, Tokens.filesPreviewPaneWidth + 60, "it grows to the left");
        compare(tab.view.width, tab.width - fakeApp.previewWidth, "the view gives the room");
        paneEdge.forceActiveFocus();
        test.type(Qt.Key_Left, Qt.NoModifier);
        compare(fakeApp.previewWidth, Tokens.filesPreviewPaneWidth + 60 + Tokens.filesPaneEdgeStep);
        mouseDoubleClickSequence(paneEdge, 2, 200);
        compare(fakeApp.previewWidth, 0);
        fakeApp.previewPane = false;
    }

    // A press outside closes it; one on the panel does not reach the files under it.
    function test_viewOptionsPress() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        browser.toggleViewOptions(Qt.PopupFocusReason);
        const panel = test.findIn(browser.contentItem, "viewOptionsPopover");
        // The tail points at the view switcher, wherever the panel had to stand, and follows it.
        const popover = test.findIn(browser.contentItem, "viewOptionsPopover");
        const middle = () => test.findIn(browser.contentItem, "viewSwitcher").mapToItem(popover, test.findIn(browser.contentItem, "viewSwitcher").width / 2, 0).x;
        fuzzyCompare(popover.tailAt, middle(), 1);
        browser.width += 60;
        tryVerify(() => Math.abs(popover.tailAt - middle()) <= 1);
        // A window as short as it can be: the panel stays inside it, and the keyboard brings its last control into view.
        const height = browser.height;
        browser.height = browser.minimumHeight;
        browser.tab.setViewMode("list");
        tryVerify(() => browser.tab.listShown && popover.height < 400);
        const seen = item => item.mapToItem(popover, 0, 0).y >= 0 && item.mapToItem(popover, 0, item.height).y <= popover.height;
        const last = test.findIn(browser.contentItem, "optionsDefault");
        last.forceActiveFocus(Qt.TabFocusReason);
        verify(seen(last));
        test.findIn(browser.contentItem, "optionsSort").forceActiveFocus(Qt.TabFocusReason);
        verify(seen(test.findIn(browser.contentItem, "optionsSort")));
        browser.height = height;
        browser.tab.setViewMode("icons");
        mouseClick(panel, panel.width / 2, 1);
        verify(browser.viewOptionsShown);
        mouseClick(browser.contentItem, browser.width / 2, browser.height - 60);
        verify(!browser.viewOptionsShown);
    }

    function findIn(item: Item, name: string): var {
        if (item.objectName === name)
            return item;
        for (const child of item.children) {
            const found = test.findIn(child, name);
            if (found)
                return found;
        }
        return null;
    }

    // UI audit 2026-11-05 U11: in a narrow window an open search never covers back and forward; Tags and Action yield first.
    function test_narrowSearchKeepsBackAndForward() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        const find = (item, pred) => {
            if (pred(item))
                return item;
            for (const c of item.children) {
                const r = find(c, pred);
                if (r)
                    return r;
            }
            return null;
        };
        const field = find(browser.contentItem, i => i.expandedWidth !== undefined && i.tab !== undefined);
        const nav = find(browser.contentItem, i => i.Accessible.name === "Navigation" && i.tab !== undefined);
        verify(field && nav);
        browser.width = Tokens.filesWindowMinWidth;
        tab.setSearch("aq");
        tryCompare(tab, "fileSearch", true, 2000);
        tryVerify(() => field.expanded);
        verify(!browser.toolbarTagsShown, "Tags and Action yield first");
        verify(field.width >= Tokens.filesSearchMinWidth);
        const navRight = nav.mapToItem(browser.contentItem, nav.width, 0).x;
        verify(field.mapToItem(browser.contentItem, 0, 0).x >= navRight, "the field starts right of back and forward");
        verify(field.mapToItem(browser.contentItem, field.width, 0).x <= browser.width, "and ends inside the window");
        browser.width = Tokens.filesWindowWidth;
        tryVerify(() => browser.toolbarTagsShown, 1000, "wide: Tags and Action back");
        tab.setSearch("");
    }

    // VQ-097: a search folds the view switcher only where the title, the switcher and the open field have no room together.
    function test_aSearchKeepsTheViewSwitcherWhole() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const field = test.findItem(browser.contentItem, i => i.expandedWidth !== undefined && i.tab !== undefined);
        const views = test.findItem(browser.contentItem, i => i.fullWidth !== undefined && i.viewModes !== undefined);
        verify(field && views);
        browser.width = Tokens.filesWindowWidth * 1.5;
        tryVerify(() => !browser.compactViews, 1000);
        browser.tab.setSearch("aq");
        tryCompare(browser.tab, "fileSearch", true, 2000);
        tryVerify(() => field.expanded && browser.toolbarTagsShown);
        verify(!browser.compactViews, "there is room for it");
        compare(views.width, views.fullWidth);
        tryVerify(() => field.width >= Tokens.filesSearchWidth, 1000);
        tryVerify(() => field.mapToItem(browser.contentItem, field.width, 0).x <= browser.width, 1000, "and the field ends inside the window");
        // Narrower, it folds before Tags and Action yield.
        let folded = false;
        for (let w = browser.width; w >= Tokens.filesWindowMinWidth; w -= 20) {
            browser.width = w;
            tryVerify(() => browser.contentItem.width === w, 1000);
            folded = folded || browser.compactViews;
            verify(browser.toolbarTagsShown || browser.compactViews, "at " + w);
        }
        verify(folded, "it folds somewhere");
        browser.tab.setSearch("");
        browser.width = Tokens.filesWindowWidth;
    }

    function findItem(root: Item, pred: var): Item {
        if (pred(root))
            return root;
        for (const c of root.children) {
            const found = test.findItem(c, pred);
            if (found)
                return found;
        }
        return null;
    }

    // Used By… is offered in the banner of an eject or a removal that failed over an item in use (R-6.14.6), until it is answered;
    // any other failure has no such button.
    function test_usedByIsOfferedAfterAFailure() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const offer = () => test.findItem(browser.contentItem, i => i.visible && i.Accessible.name === "Used By…");
        fakeApp.usedByAsked = [];
        fakeApp.operationFailed("“USB” is in use, so it couldn’t be ejected.", "udisks2 said it");
        verify(!offer());
        fakeApp.inUse("“USB” is in use, so it couldn’t be ejected.", "file:///run/media/me/USB");
        compare(browser.bannerText, "“USB” is in use, so it couldn’t be ejected.");
        compare(browser.bannerDetails, "udisks2 said it", "Show Details stays beside it");
        const button = offer();
        verify(button);
        mouseClick(button);
        compare(fakeApp.usedByAsked, ["file:///run/media/me/USB"]);
        compare(browser.bannerText, "", "the banner was answered");
        verify(browser.sheetUp);
        fakeApp.usedByRead("file:///run/media/me/USB", [{pid: 41, name: "Foot (bash)"}]);
        verify(test.findItem(browser.contentItem, i => i.visible && i.Accessible.name === "Foot (bash), Process 41"));
        type(Qt.Key_Return, Qt.NoModifier);
        verify(!browser.sheetUp);
        // Another failure takes the offer away.
        fakeApp.inUse("In use.", "file:///run/media/me/USB");
        fakeApp.operationFailed("Something else.", "");
        verify(!offer());
        browser.bannerText = "";
    }

    // New File, in the background menu: an empty text file, the person's templates, their folder (docs/specs/files.md, "New files").
    function test_newFile() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        const entry = () => tab.backgroundMenu(folder).find(i => i.id === "newFile");
        fakeApp.newFiles = [];
        compare(entry().submenu.map(i => i.text ?? "-"), ["Text File", "-", "Open Templates Folder"]);
        fakeApp.templates = [{file: "Letter.odt", name: "Letter"}, {file: "Notes: a.md", name: "Notes: a"}];
        compare(entry().submenu.map(i => i.text ?? "-"), ["Text File", "-", "Letter", "Notes: a", "-", "Open Templates Folder"]);
        for (const item of entry().submenu.filter(i => i.id !== undefined && i.id !== "templatesFolder"))
            tab.runAction(item.id, folder);
        const here = String(folder.url);
        compare(fakeApp.newFiles, [[here, ""], [here, "Letter.odt"], [here, "Notes: a.md"]]);
        // A session without a folder for them.
        fakeApp.hasTemplatesFolder = false;
        fakeApp.templates = [];
        compare(entry().submenu.map(i => i.text ?? "-"), ["Text File"]);
        fakeApp.hasTemplatesFolder = true;
        // Nothing is made where nothing can be written, nor in the Trash.
        folder.writable = false;
        verify(!entry().enabled);
        tab.newFile("", folder);
        compare(fakeApp.newFiles.length, 3);
        folder.writable = true;
        folder.isTrash = true;
        compare(entry(), undefined);
        folder.isTrash = false;
        tab.runAction("templatesFolder", folder);
        tryCompare(tab.folder, "url", "file:///sandbox/Templates");
        // Open in New Window: a window of its own on the selected folder.
        folder.dirRows = [0];
        folder.selected = [0];
        folder.selectedCount = 1;
        tab.runAction("newWindow", folder);
        compare(files.windows.length, 2);
    }

    // New Terminal at Folder (owner report 2026-11-22: "opening a terminal from a folder takes acrobatics through Services"): a
    // first-class item of a folder's menu and of the folder background's menu, with Ctrl+Alt+T, never under Services; it opens the
    // selected folder, else the folder shown; dimmed in the Trash, a search, Applications or a folder not on this computer.
    function test_newTerminalAtFolder() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        const here = String(folder.url);
        verify(here.startsWith("file:"), here);
        fakeApp.terminals = [];
        // The folder background.
        folder.selected = [];
        folder.selectedCount = 0;
        const background = tab.backgroundMenu(folder);
        verify(!background.some(i => i.id === "services"), "no Services submenu");
        const bgItem = background.find(i => i.id === "terminalHere");
        verify(bgItem !== undefined, "the background menu has New Terminal at Folder");
        compare(bgItem.text, "Open Terminal Here");
        compare(bgItem.shortcut, "Ctrl+Alt+T");
        verify(bgItem.enabled);
        tab.runAction("terminalHere", folder);
        compare(fakeApp.terminals, [here]);
        // A selected folder.
        folder.dirRows = [0];
        folder.selected = [0];
        folder.selectedCount = 1;
        const items = tab.itemMenu(folder);
        verify(!items.some(i => i.id === "services"), "no Services submenu");
        const item = items.find(i => i.id === "terminal");
        verify(item !== undefined, "a folder's menu has New Terminal at Folder");
        verify(item.enabled);
        const from = items.findIndex(i => i.id === "newWindow");
        compare(items.slice(from, from + 3).map(i => i.id), ["newWindow", "beside", "terminal"], "right after the other ways to open it");
        tab.runAction("terminal", folder);
        compare(fakeApp.terminals.length, 2);
        // The keyboard: the selected folder.
        tab.focusView();
        keyClick(Qt.Key_T, Qt.ControlModifier | Qt.AltModifier);
        compare(fakeApp.terminals.length, 3, "Ctrl+Alt+T opens a terminal");
        // A file selected: nothing to open a terminal in.
        folder.dirRows = [];
        compare(tab.terminalTarget(folder), "", "a file is no folder");
        folder.selected = [];
        folder.selectedCount = 0;
        // Not a folder on this computer: dimmed, and nothing opens.
        folder.isTrash = true;
        compare(tab.terminalTarget(folder), "", "not in the Trash");
        verify(!tab.backgroundMenu(folder).some(i => i.id === "terminalHere"), "the Trash's menu has no terminal item");
        folder.isTrash = false;
        folder.isSearch = true;
        compare(tab.terminalTarget(folder), "", "not in a search");
        folder.isSearch = false;
        const before = folder.url;
        folder.url = "sftp://host/home/u";
        const remote = tab.backgroundMenu(folder).find(i => i.id === "terminalHere");
        verify(remote !== undefined && !remote.enabled, "dimmed on a server");
        tab.runAction("terminalHere", folder);
        compare(fakeApp.terminals.length, 3, "nothing opens on a server");
        folder.url = before;
    }

    // grassfield-files --select (ADR-0053's report, and any app): a file that is not there, or that is hidden, is said by its name.
    function test_aFileToShowThatIsNotThere() {
        const files = test.openFiles(false);
        const win = files.windows[0];
        const tab = win.tab;
        const here = String(tab.folder.url).replace(/\/$/, "");
        tab.showItems([here + "/caf%C3%A9.txt"]);
        compare(win.bannerText, "“café.txt” isn’t in this folder.");
        tab.showItems([here + "/.secret"]);
        compare(win.bannerText, "“.secret” is hidden: Show Hidden Files shows it.");
        compare(tab.wantedItems, []);
    }

    // Previous Versions… (ADR-0104): one item of this computer, or the folder shown; in the menus only once a backup is set up; its
    // window is one of the browser's own.
    function test_previousVersions() {
        const files = test.openFiles(false);
        const win = files.windows[0];
        const tab = win.tab;
        const folder = tab.folder;
        const has = menu => menu.some(i => i.id === "versions");
        folder.selected = [];
        folder.selectedCount = 0;
        fakeVersions.set = false;
        verify(!has(tab.backgroundMenu(folder)), "no backup, no item");
        fakeVersions.set = true;
        verify(has(tab.backgroundMenu(folder)));
        folder.selected = [0];
        folder.selectedCount = 1;
        verify(has(tab.itemMenu(folder)));
        const before = win.ownWindows.length;
        fakeVersions.asked = [];
        tab.runAction("versions", folder);
        compare(win.ownWindows.length, before + 1);
        compare(fakeVersions.asked, [fakeVersions.pathOf(folder.info(0).url)]);
        win.ownWindows[before].close();
        compare(win.ownWindows.length, before);
        folder.selected = [0, 1];
        folder.selectedCount = 2;
        verify(!has(tab.itemMenu(folder)), "one item at a time");
        folder.selected = [];
        folder.selectedCount = 0;
        folder.isTrash = true;
        verify(!has(tab.backgroundMenu(folder)), "not in the Trash");
        folder.isTrash = false;
        const here = folder.url;
        folder.url = "sftp://host/home/u";
        verify(!has(tab.backgroundMenu(folder)), "not on a server");
        folder.url = here;
        fakeVersions.set = false;
    }

    // Ask José… (docs/specs/jose.md section 7): one file that she can read, never a folder's worth, never from the Trash.
    function test_askJose() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        for (const name of ["beach.jpg", "lease.pdf"])
            folder.append({name: name, url: "file:///home/u/" + name, iconName: "", thumbnail: "", largeThumbnail: "", emblem: "", isDir: false,
                           folderGlyph: "", canPreview: false, isPicture: false, hidden: false, cut: false, dimmed: false, tagColors: []});
        fakeApp.joseCan = "file:///home/u/lease.pdf";
        const at = folder.count - 1, other = at - 1;
        const has = () => tab.itemMenu(folder).some(i => i.id === "askJose");
        folder.selected = [at];
        folder.selectedCount = 1;
        verify(has());
        fakeApp.askedJose = [];
        tab.runAction("askJose", folder);
        compare(fakeApp.askedJose, [fakeApp.joseCan]);
        folder.selected = [other];
        verify(!has(), "not what she cannot read");
        folder.selected = [other, at];
        folder.selectedCount = 2;
        verify(!has(), "one file at a time");
        folder.remove(other, 2);
    }

    // Cut (owner request 2026-11-07, decision F-18, over the Finder's F-6): Cut before Copy in the item menu, Ctrl+X, and Esc
    // cancels a cut not pasted yet before it clears the selection. The Finder's way stays: in the folder's menu Paste turns
    // into Move Item Here while Alt is held (its Option alternate). Empty Trash is never offered in a dev session (ADR-0011),
    // whatever asks for it.
    function test_cutAndMoveItemHere() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        folder.selected = [0];
        folder.selectedCount = 1;
        const items = tab.itemMenu(folder);
        const ids = items.map(i => i.id ?? "-");
        const cut = items.find(i => i.id === "cut");
        verify(cut !== undefined, "Cut for files");
        compare(cut.shortcut, "Ctrl+X");
        verify(cut.enabled, "in a writable folder");
        compare(ids.indexOf("copy"), ids.indexOf("cut") + 1, "right before Copy");
        fakeApp.clipboardWrites = [];
        tab.runAction("cut", folder);
        compare(fakeApp.clipboardWrites, [{urls: [String(folder.urlAt(0))], cut: true}]);
        keyClick(Qt.Key_X, Qt.ControlModifier);
        compare(fakeApp.clipboardWrites.length, 2, "Ctrl+X cuts");
        verify(fakeApp.clipboardWrites[1].cut);
        // Esc cancels the cut first.
        fakeApp.cutPending = true;
        fakeApp.cutsCancelled = 0;
        tab.focusView();
        keyClick(Qt.Key_Escape);
        compare(fakeApp.cutsCancelled, 1, "Esc cancels the cut");
        const copy = items.find(i => i.id === "copy");
        compare(copy.alternate.id, "copyPath", "Copy as Pathname is Copy's Alt alternate (the Finder's Option item)");
        verify(!items.some(i => i.id === "copyPath"), "not a row of its own");
        fakeApp.canPaste = true;
        fakeApp.clipboardCount = 2;
        const background = tab.backgroundMenu(folder);
        verify(!background.some(i => i.id === "moveHere"), "Move Item Here is no row of its own");
        const paste = background.find(i => i.id === "paste");
        compare(paste.text, "Paste 2 Items");
        const move = paste.alternate;
        verify(move !== undefined, "Move Item Here is Paste's Alt alternate (the Finder's Option item)");
        compare(move.id, "moveHere");
        compare(move.text, "Move 2 Items Here");
        compare(move.shortcut, "Ctrl+Alt+V");
        fakeApp.movedHere = [];
        tab.runAction("moveHere", folder);
        compare(fakeApp.movedHere, [String(folder.url)]);
        fakeApp.canPaste = false;
        fakeApp.clipboardCount = 0;
        folder.selected = [];

        verify(fakeApp.devSession);
        fakeApp.emptied = 0;
        tab.emptyTrash();
        compare(fakeApp.emptied, 0, "a dev session never empties a trash");
    }

    // Delete Immediately (⌥⌘⌫, FP-52) asks first, in a destructive sheet that says it can't be undone, and deletes only on the
    // answer (review of PR #98, mutant M7: the deletion without the question).
    function test_deleteImmediatelyAsksBeforeDeleting() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        const folder = tab.folder;
        fakeApp.deleted = [];
        folder.selected = [0, 1];
        tab.deleteImmediately();
        compare(fakeApp.deleted, [], "nothing is deleted before the answer");
        const sheet = test.shownSheet(browser.contentItem);
        verify(sheet !== null, "a sheet asks");
        verify(sheet.destructive, "a destructive sheet");
        verify(sheet.message.indexOf("immediately") >= 0, sheet.message);
        verify(sheet.message.indexOf("can’t undo") >= 0, "it says it cannot be undone: " + sheet.message);
        sheet.cancel();
        compare(fakeApp.deleted, [], "Cancel deletes nothing");
        tab.deleteImmediately();
        const again = test.shownSheet(browser.contentItem);
        verify(again !== null);
        compare(fakeApp.deleted, []);
        again.confirm();
        compare(fakeApp.deleted.length, 1, "the answer deletes");
        compare(fakeApp.deleted[0].length, 2, "the selection, once");
        // Nothing selected: nothing asked, nothing deleted.
        folder.selected = [];
        tab.deleteImmediately();
        compare(test.shownSheet(browser.contentItem), null);
        compare(fakeApp.deleted.length, 1);
    }

    // Rename N Items opens on what people want most, a name and a number, its field ready to be typed in (A13-18), then on the kind used
    // last; numbers alone are refused, so Return on the sheet as it opens renames nothing. Its texts stay inside the sheet, as the Tags
    // sheet's field (A5-10).
    function test_renameItemsOpensOnANameAndANumber() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        fakeApp.renameMode_ = "2";
        fakeApp.renamedWith = null;
        const batch = createTemporaryObject(batchComponent, test);
        fakeApp.batch = batch;
        browser.renameItems(["file:///a.jpg", "file:///b.jpg", "file:///c.jpg"], browser.tab.folder);
        const sheet = test.shownSheet(browser.contentItem);
        verify(sheet !== null);
        compare(sheet.confirmEnabled, false);
        for (const c of "village")
            keyClick(c);
        compare(batch.options.customFormat, "village");
        compare(sheet.confirmEnabled, true);
        sheet.confirm();
        compare(fakeApp.renamedWith.mode, 2);
        compare(fakeApp.renamedWith.format, 0, "a number");
        browser.renameItems(["file:///a.jpg", "file:///b.jpg"], browser.tab.folder);
        fakeApp.renameMode_ = "0";
        test.shownSheet(browser.contentItem).cancel();
        browser.renameItems(["file:///a.jpg", "file:///b.jpg"], browser.tab.folder);
        compare(batch.options.mode, 0, "the kind used last");
        test.shownSheet(browser.contentItem).cancel();
        fakeApp.batch = null;
    }

    Component {
        id: batchComponent
        ListModel {
            property var options: ({})
            property var urls: []
            property var names: []
            property int changes: 1
            property int extensions: 0
            property int modified: 0
            property string problem: ""
            property bool ready: true
        }
    }

    function test_theTagsFieldStaysInItsSheet() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        browser.editTags(["file:///a.jpg"]);
        const sheet = test.shownSheet(browser.contentItem);
        verify(sheet !== null);
        const field = test.fieldNamed(sheet, "Add Tags");
        verify(field !== null);
        const left = field.mapToItem(sheet.body[0].parent, 0, 0).x;
        verify(left >= 0 && left + field.width <= sheet.body[0].parent.width, "inside: " + (left + field.width) + " of " + sheet.body[0].parent.width);
        sheet.cancel();
    }

    function fieldNamed(item: var, name: string): var {
        if (item.accessibleName === name && item.cursorPosition !== undefined)
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const found = test.fieldNamed(item.children[i], name);
            if (found)
                return found;
        }
        return null;
    }

    // New Smart Folder: a window on a search that asks nothing yet, with a first rule and the field that takes the keyboard (A5-37).
    function test_newSmartFolderIsReadyToBeTypedIn() {
        const files = test.openFiles(false);
        files.windows[0].newSmartFolder();
        compare(files.windows.length, 2);
        const w = files.windows[1];
        tryVerify(() => w.activeFocusItem !== null && w.activeFocusItem.placeholderText === "Search", 2000, "the search field");
        w.close();
    }

    function shownSheet(item: var): var {
        if (item instanceof Sheet && item.shown)
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const found = test.shownSheet(item.children[i]);
            if (found)
                return found;
        }
        return null;
    }

    function test_applicationsLaunchAndFilesOpen() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        fakeApp.launched = [];
        fakeApp.opened = [];
        folder.isApplications = true;
        tab.activate(2, folder, 0);
        compare(fakeApp.launched, ["grassfield-app:/app2"], "a double-click starts the application");
        compare(fakeApp.opened, [], "never opened as a file");
        folder.selected = [0, 1];
        tab.openSelection();
        compare(fakeApp.launched, ["grassfield-app:/app2", "grassfield-app:/app0", "grassfield-app:/app1"], "File > Open starts each");
        compare(fakeApp.opened, []);
        folder.selected = [];
        for (let i = 0; i < 12; i++)
            folder.selected = folder.selected.concat([i]);
        fakeApp.launched = [];
        tab.openSelection();
        compare(fakeApp.launched.length, 10, "at most ten at once");
        folder.isApplications = false;
        folder.selected = [3];
        fakeApp.launched = [];
        tab.openSelection();
        compare(fakeApp.launched, [], "a folder of files launches nothing");
        compare(fakeApp.opened, [String(folder.url)], "the file is opened");
    }

    // Move to Trash on an application (ADR-0046; Finder: moving an app out of Applications uninstalls it): dimmed until the
    // Store says it may remove that app, then Files only hands the app to the Store (its own alert is the one confirmation:
    // Files shows none and removes nothing itself).
    function test_applicationsMoveToTrashUninstalls() {
        const files = test.openFiles(false);
        const win = files.windows[0];
        const tab = win.tab;
        const folder = tab.folder;
        folder.isApplications = true;
        folder.selected = [0];
        folder.selectedCount = 1;
        fakeApp.removableText = "";
        fakeApp.uninstalled = [];
        const trash = () => tab.itemMenu(folder).find(i => i.id === "trash");
        compare(trash().enabled, false, "the Store has not answered: nothing is offered");
        tab.trashSelection();
        compare(fakeApp.uninstalled, [], "nothing is handed over while the Store has not said so");
        fakeApp.removableText = JSON.stringify({version: 1, entries: {"app0.desktop": {app: "x", name: "App 0", block: ""},
                                                                     "app1.desktop": {app: "y", name: "App 1", block: "omarchy"}}});
        compare(trash().enabled, true, "the Store may remove it");
        tab.trashSelection();
        compare(test.shownSheet(win.contentItem), null, "Files shows no alert of its own");
        compare(fakeApp.uninstalled, ["app0"], "the Store is asked for that application, and only asked");
        // An app the Store refuses (Omarchy's own), several, or none selected: dimmed and nothing handed over.
        folder.selected = [1];
        compare(trash().enabled, false, "part of Omarchy");
        tab.trashSelection();
        compare(fakeApp.uninstalled, ["app0"]);
        folder.selected = [0, 1];
        folder.selectedCount = 2;
        compare(trash().enabled, false, "several apps at once are not offered");
        folder.selected = [];
        folder.selectedCount = 0;
        folder.isApplications = false;
    }

    // The status bar says the Git project of the folder shown, in the room the count leaves; a notice has the bar to itself.
    function test_statusBarSaysTheGitProject() {
        const files = test.openFiles(false);
        const win = files.windows[0];
        const git = findChild(win.contentItem, "gitText");
        const status = findChild(win.contentItem, "statusText");
        fakeApp.statusBarShown = true;
        verify(!git.visible, "a folder of no project");
        win.tab.folder.gitSummary = "Branch main, 3 changes";
        compare(git.text, "Branch main, 3 changes");
        verify(git.visible);
        verify(git.x + git.width < status.x + (status.width - status.implicitWidth) / 2, "it stops before the count");
        compare(git.parent.Accessible.name, status.text + ". Branch main, 3 changes");
        win.showNotice("Copied");
        verify(!git.visible);
        compare(git.parent.Accessible.name, "Copied");
        win.tab.folder.gitSummary = "";
        fakeApp.statusBarShown = false;
    }

    // Files audit E1.7 (R-6.13.8): the status bar says how much the selection weighs; without a known size (folders), it says
    // the number alone.
    function test_statusBarGivesTheSelectionsSize() {
        const files = test.openFiles(false);
        const win = files.windows[0];
        const folder = win.tab.folder;
        for (let i = 0; i < 3; i++)
            folder.append({name: "f" + i, url: "file:///tmp/f" + i, iconName: "text-plain", thumbnail: "", emblem: "", selected: false, isDir: false, folderColor: "",
                           folderGlyph: "", canPreview: false, isPicture: false, hidden: false, cut: false, dimmed: false, tagColors: []});
        const status = findChild(win.contentItem, "statusText");
        verify(status !== null, "the status bar's text");
        folder.selectedCount = 2;
        compare(status.text, "2 of 3 items selected", "no size known");
        folder.selectedSizeText = "4.2 MB";
        compare(status.text, "2 of 3 items selected (4.2 MB)");
        folder.freeSpace = 1000;
        compare(status.text, "2 of 3 items selected (4.2 MB), " + fakeApp.formatSize(1000) + " available");
        folder.selectedCount = 0;
        folder.selectedSizeText = "";
        folder.freeSpace = -1;
        compare(status.text, "3 items");
        folder.clear();
    }

    // The Menu key is about the selection (R-6.13.9): after Select All in a folder just opened, or with the current item taken out of the
    // selection, it opened the folder's menu, or another item's, and the selection was lost.
    function test_theMenuKeyIsAboutTheSelection() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        const folder = tab.folder;
        const about = () => {
            tab.contextMenuForKeyboard(folder);
            verify(browser.menuLayer.visible);
            const ids = Array.from(browser.menuLayer.children).find(c => c.model !== undefined && c.currentIndex !== undefined).model.map(i => i.id ?? "-");
            browser.menuLayer.close();
            return ids.includes("trash") ? "items" : "folder";
        };
        folder.isApplications = false;
        folder.currentRow = -1;
        compare(about(), "folder");
        folder.selected = [0, 1];
        folder.selectedCount = 2;
        compare(about(), "items");
        folder.selected = [];
        folder.selectedCount = 0;
        compare(about(), "folder");
    }

    // Quick Actions, in the item menu of pictures Files can turn: all of the selection, or none.
    // An archive opens as a folder from its menu, or when it is opened if the settings say so; its menu then has Expand (ADR-0089).
    function test_anArchiveOpensAsAFolder() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        const own = () => tab.itemMenu(folder).filter(i => i.id === "openAsFolder" || i.id === "expand").map(i => i.text);
        const start = String(tab.url);
        folder.selected = [0];
        folder.selectedCount = 1;
        compare(own(), [], "no archive");
        fakeApp.archive = "zip:/docs/Trip.zip";
        compare(own(), ["Open as Folder"]);
        tab.runAction("openAsFolder", folder);
        compare(String(tab.url), "zip:/docs/Trip.zip");
        tab.back();
        fakeApp.opened = [];
        tab.activate(0, folder, 0);
        compare(fakeApp.opened.length, 1, "opened: Files expands it");
        fakeApp.archivesAsFolders = true;
        compare(own(), ["Expand"]);
        tab.activate(0, folder, 0);
        compare(String(tab.url), "zip:/docs/Trip.zip");
        tab.back();
        compare(String(tab.url), start);
        folder.selected = [0];
        folder.selectedCount = 1;
        tab.openSelection();
        compare(String(tab.url), "zip:/docs/Trip.zip");
        compare(fakeApp.opened.length, 1);
        tab.runAction("expand", folder);
        compare(fakeApp.expanded, 1);
        fakeApp.archivesAsFolders = false;
        fakeApp.archive = "";
    }

    // The person's own actions come after Files' own, with their folder; they run with the whole selection (ADR-0088).
    function test_theActionsOfThePerson() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        folder.selected = [0, 1];
        folder.selectedCount = 2;
        const quick = () => tab.itemMenu(folder).find(i => i.id === "quickActions");
        verify(!quick(), "none: nothing to show");
        compare(tab.quickActionItems(folder, true).map(i => i.id), ["actionsFolder"]);
        fakeApp.ownActions = [{file: "small.sh", name: "Make Smaller"}];
        compare(quick().submenu.map(i => i.separator ? "-" : i.id), ["action:small.sh", "-", "actionsFolder"]);
        fakeApp.rotatable = folder.selectedUrls().map(String);
        compare(quick().submenu.map(i => i.separator ? "-" : i.id), ["rotateLeft", "rotateRight", "-", "action:small.sh", "-", "actionsFolder"]);
        fakeApp.ranActions = [];
        tab.runAction("action:small.sh", folder);
        compare(fakeApp.ranActions, [["small.sh", 2]]);
        tab.runAction("actionsFolder", folder);
        compare(String(tab.url), "file:///actions");
        fakeApp.rotatable = [];
        fakeApp.ownActions = [];
    }

    function test_quickActionsOfPictures() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        folder.isApplications = false;
        folder.selected = [0];
        folder.selectedCount = 1;
        const quick = () => tab.itemMenu(folder).find(i => i.id === "quickActions");
        verify(quick() === undefined, "not a picture");
        fakeApp.rotatable = folder.selectedUrls().map(String);
        compare(quick().submenu.map(i => i.text), ["Rotate Left", "Rotate Right"]);
        fakeApp.turned = [];
        tab.runAction("rotateLeft", folder);
        tab.runAction("rotateRight", folder);
        compare(fakeApp.turned, [[fakeApp.rotatable, false], [fakeApp.rotatable, true]]);
        folder.isTrash = true;
        compare(tab.quickActions(folder), [], "not in the Trash");
        folder.isTrash = false;
        folder.selected = [];
        folder.selectedCount = 0;
        compare(tab.quickActions(folder), []);
        fakeApp.rotatable = [];
    }

    // Copies of pictures: a sheet asks for the format and the size, and says what does not change; a PDF is made at once.
    function test_copiesOfPictures() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        const folder = tab.folder;
        folder.isApplications = false;
        folder.selected = [0];
        folder.selectedCount = 1;
        const pictures = folder.selectedUrls().map(String);
        fakeApp.copiable = pictures;
        fakeApp.copied = [];
        compare(tab.quickActions(folder).map(a => a.text), ["Convert or Resize…", "Create PDF"], "a kind that can't be turned");
        verify(tab.quickActions(folder)[0].icon !== undefined, "the pane's strip shows the first one with its icon");
        fakeApp.rotatable = pictures;
        compare(tab.quickActions(folder).map(a => a.text), ["Rotate Left", "Rotate Right", "Convert or Resize…", "Create PDF"]);

        fakeApp.editor = true;
        compare(tab.quickActions(folder).map(a => a.text), ["Rotate Left", "Rotate Right", "Annotate a Copy", "Convert or Resize…", "Create PDF"]);
        tab.runAction("annotateCopy", folder);
        compare(fakeApp.copied, [[pictures, "annotate", 0]]);
        fakeApp.editor = false;
        fakeApp.copied = [];

        tab.runAction("createPdf", folder);
        compare(fakeApp.copied, [[pictures, "pdf", 0]]);
        const sheet = findChild(browser.contentItem, "pictureSheet");
        verify(!sheet.shown);
        tab.runAction("convertPictures", folder);
        verify(sheet.shown);
        verify(browser.sheetUp);
        const format = findChild(sheet, "copyFormat");
        const size = findChild(sheet, "copySize");
        keyClick(Qt.Key_Tab);
        tryVerify(() => format.activeFocus);
        compare(findChild(sheet, "copyExample").text, "Example: copy.jpeg");
        format.picked("webp");
        compare(findChild(sheet, "copyExample").text, "Example: copy.webp");
        size.picked("1600");
        keyClick(Qt.Key_Escape);
        verify(!sheet.shown);
        compare(fakeApp.copied.length, 1, "Esc makes nothing");
        tab.runAction("convertPictures", folder);
        compare(size.value, "1600", "the last choice stays");
        keyClick(Qt.Key_Return);
        verify(!sheet.shown);
        compare(fakeApp.copied[1], [pictures, "webp", 1600]);
        fakeApp.rotatable = [];
        fakeApp.copiable = [];
        folder.selected = [];
        folder.selectedCount = 0;
    }

    // Open With (ADR-0035 5c-1): Finder's submenu, the type's applications then Other…, which asks for the Choose Application
    // panel; with no application for the type, Other… alone. Not for a folder.
    function test_openWithOther() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        folder.isApplications = false;
        folder.selected = [0];
        const openWith = tab.itemMenu(folder).find(i => i.id === "openWith");
        verify(openWith.enabled !== false, "Open With for a file");
        compare(openWith.submenu.map(i => i.id ?? (i.separator ? "-" : "")), ["openWithOther"], "no application for the type: Other… alone");
        compare(openWith.submenu[0].text, "Other…");
        fakeApp.chosen = [];
        tab.runAction("openWithOther", folder);
        compare(fakeApp.chosen, [[String(folder.url)]], "the selection's Choose Application");
        fakeApp.openWithApps = [{id: "org.example.Editor.desktop", name: "Editor"}];
        const listed = tab.itemMenu(folder).find(i => i.id === "openWith");
        compare(listed.submenu.map(i => i.id ?? (i.separator ? "-" : "")), ["app:org.example.Editor.desktop", "-", "openWithOther"], "the type's applications, then Other…");
        fakeApp.openWithApps = [];
        folder.selected = [];
    }

    // Share > Send with LocalSend… (ADR-0045 OC-13): with LocalSend installed the item menu has Share… (after Copy, where
    // Finder 13 and later puts it), which opens the toolbar Share button's menu where the item menu was; its first item sends
    // the local selection with Omarchy's invocation; the Applications location sends nothing; without LocalSend there is no
    // Share at all.
    function test_shareSendsWithLocalSend() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        const folder = tab.folder;
        folder.isApplications = false;
        folder.selected = [0];
        fakeApp.localSendInstalled = true;
        // A real session first: the stand-in is a development session by default.
        fakeApp.devSession = false;
        const items = tab.itemMenu(folder);
        const ids = items.map(i => i.id ?? "-");
        const share = items.find(i => i.id === "share");
        verify(share !== undefined, "Share…");
        verify(ids.indexOf("share") === ids.indexOf("copy") + 1, "right after Copy (and its Alt alternate, Copy as Pathname)");
        compare(share.text, "Share…");
        compare(share.submenu, undefined, "no submenu: it opens the Share menu");
        const menu = tab.shareMenu(folder);
        compare(menu[0].id, "localsend", "LocalSend first");
        compare(menu[0].text, "Send with LocalSend…");
        verify(menu[0].enabled, "enabled for a local file");
        // The item menu at a point, then Share… from it: the Share menu opens at the same point, its choice sends.
        tab.contextMenu(folder, 0, 120, 90, false);
        verify(browser.menuLayer.visible, "the item menu is open");
        const handler = browser.menuLayer.handler;
        browser.menuLayer.close();
        handler("share");
        verify(browser.menuLayer.visible, "Share… opens the Share menu");
        compare(browser.menuLayer.anchorX, 120, "where the item menu was");
        compare(browser.menuLayer.anchorY, 90);
        fakeApp.localSent = [];
        const shareHandler = browser.menuLayer.handler;
        browser.menuLayer.close();
        shareHandler("localsend");
        compare(fakeApp.localSent.length, 1, "one send");
        compare(fakeApp.localSent[0], ["systemd-run", "--user", "--quiet", "--collect", "--expand-environment=no", "localsend", "--headless", "send", "/sandbox"]);
        verify(browser.shareShown, "the toolbar's Share button shows");
        folder.isApplications = true;
        compare(tab.shareMenu(folder)[0].enabled, false, "dimmed in Applications");
        fakeApp.localSent = [];
        tab.runAction("localsend", folder);
        compare(fakeApp.localSent, [], "nothing sent from Applications");
        folder.isApplications = false;
        // A development session (security review LOW 2): the item is there, dimmed; a send is refused in the banner and
        // FilesApp is never asked (systemd-run --user would open LocalSend on the owner's real desktop).
        fakeApp.devSession = true;
        compare(tab.shareMenu(folder)[0].enabled, false, "dimmed in a development session");
        verify(tab.itemMenu(folder).find(i => i.id === "share") !== undefined, "Share… still shown");
        browser.bannerText = "";
        tab.runAction("localsend", folder);
        compare(fakeApp.localSent, [], "nothing sent from a development session");
        verify(browser.bannerText.indexOf("development session") >= 0, browser.bannerText);
        fakeApp.localSendInstalled = false;
        verify(tab.itemMenu(folder).find(i => i.id === "share") === undefined, "nothing to share with: no Share");
        compare(tab.shareMenu(folder), [], "and an empty Share menu");
        fakeApp.localSendInstalled = true;
        folder.selected = [];
    }

    // Share > Send to “Pixel 9” (ADR-0103): the paired devices in reach come first, the toolbar's Share button follows them while the
    // window is open, a click sends the selection, and nothing leaves the Trash.
    function test_shareSendsToAPairedDevice() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        const folder = tab.folder;
        folder.isApplications = false;
        folder.selected = [0];
        fakeApp.devSession = false;
        browser.localSendShown = false;
        verify(!browser.shareShown, "nothing to share with");
        fakeApp.connectDevices = [{id: "a".repeat(32), name: "Pixel 9"}];
        verify(browser.shareShown, "a device came in reach");
        const menu = tab.shareMenu(folder);
        compare(menu[0].name, "Pixel 9");
        compare(menu[1].id, "localsend", "LocalSend after the paired devices");
        fakeApp.deviceSent = [];
        tab.runAction(menu[0].id, folder);
        compare(fakeApp.deviceSent, [["a".repeat(32), ["/sandbox"]]]);
        folder.isTrash = true;
        tab.runAction(menu[0].id, folder);
        compare(fakeApp.deviceSent.length, 1, "nothing from the Trash");
        folder.isTrash = false;
        fakeApp.connectDevices = [];
        verify(!browser.shareShown, "it went away");
        browser.localSendShown = true;
        fakeApp.devSession = true;
        folder.selected = [];
    }

    // Files' own Choose Application panel (ADR-0035 5c-1, 5c-2): modal over the window the user worked in, never answered
    // by itself; Cancel answers 1 and the panel goes, and the window it was over gets back what follows (errors, KIO's
    // questions). A request that ends (its job went) takes its panel away.
    function test_chooseApplicationPanel() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        fakeChooser.answers = [];
        const request = {
            kind: "application",
            appId: "",
            title: "",
            acceptLabel: "",
            modal: true,
            parented: true,
            multiple: false,
            directory: false,
            filters: [],
            currentFilter: -1,
            choices: [],
            currentName: "",
            files: [],
            currentFolder: "",
            applications: ["app1"],
            lastChoice: "",
            filename: "notes.txt",
            uri: "",
            count: 1
        };
        fakeChooser.opened(7, request);
        const entry = files.applicationPanels[7];
        verify(entry !== undefined, "a panel for the request");
        const panel = entry.panel;
        compare(entry.over, browser);
        verify(panel.transientParent === browser, "over the browser window");
        compare(panel.modality, Qt.WindowModal);
        compare(panel.title, "Choose an App");
        compare(panel.message, "Choose an app to open the document “notes.txt”.");
        tryVerify(() => panel.visible, 1000);
        verify(waitForRendering(panel.contentItem, 2000));
        wait(100);
        compare(fakeChooser.answers, [], "Files' panels have no test answer: nothing answered by itself");
        test.giveKeys(panel);
        compare(files.lastActiveWindow, panel);
        panel.cancel();
        compare(fakeChooser.answers, [[7, 1, ""]]);
        compare(files.applicationPanels[7], undefined, "the panel went");
        compare(files.lastActiveWindow, browser, "errors show in the window it was over");

        // While a panel is the window worked in, an error shows in the window under it (review of step 5c, MINOR 1).
        fakeChooser.opened(9, request);
        const over = files.applicationPanels[9].panel;
        tryVerify(() => over.visible, 1000);
        test.giveKeys(over);
        compare(files.lastActiveWindow, over);
        // The keyboard given back to the browser window goes on to the panel over it (integrator nested pass of step 5c, NIT).
        test.giveKeys(browser);
        tryCompare(files, "lastActiveWindow", over, 2000, "the panel has the keyboard again");
        browser.bannerText = "";
        fakeApp.operationFailed("The app is no longer installed.", "");
        compare(browser.bannerText, "The app is no longer installed.");
        // The same with another application's window in front: the browser window is no longer active (while the panel
        // was, Qt counted it active as the panel's transient parent), and the panel stays the window worked in.
        const elsewhere = createTemporaryQmlObject("import QtQuick; Window { width: 120; height: 80; visible: true }", test);
        test.giveKeys(elsewhere);
        verify(!browser.active, "the browser window is not active");
        compare(files.lastActiveWindow, over);
        browser.bannerText = "";
        fakeApp.operationFailed("The document could not be opened.", "");
        compare(browser.bannerText, "The document could not be opened.");
        elsewhere.visible = false;
        // A panel asked for while a panel is the window worked in opens over the browser window under it.
        fakeChooser.opened(12, request);
        compare(files.applicationPanels[12].over, browser);
        fakeChooser.closed(12);
        test.giveKeys(over);
        // KIO's question asked meanwhile shows in the panel; when the panel goes, it moves to the window under it.
        fakePrompts.current = {
            id: 21,
            kind: "notice",
            title: "A notice",
            text: "Shown in the panel"
        };
        compare(files.promptWindow, over);
        fakeChooser.closed(9);
        compare(files.promptWindow, browser, "the question moves to the window under the panel");
        fakePrompts.current = ({});
        files.placePrompt();

        fakeChooser.opened(8, Object.assign({}, request, {
            filename: "",
            count: 3
        }));
        compare(files.applicationPanels[8].panel.message, "Choose an app to open the 3 selected documents.");
        fakeChooser.closed(8);
        compare(files.applicationPanels[8], undefined, "its request ended: the panel went");
        compare(fakeChooser.answers.length, 1);

        // A window that closes cancels the panels over it (Close All); with no browser window, nothing is asked.
        fakeChooser.opened(10, request);
        verify(files.applicationPanels[10] !== undefined);
        browser.close();
        tryCompare(files.windows, "length", 0);
        compare(fakeChooser.answers[fakeChooser.answers.length - 1], [10, 1, ""], "cancelled with its window");
        compare(files.applicationPanels[10], undefined);
        fakeChooser.opened(11, request);
        compare(fakeChooser.answers[fakeChooser.answers.length - 1], [11, 1, ""], "no window: Cancel");
        compare(files.applicationPanels[11], undefined);
    }

    function test_closeInfoKeepsTheBrowser_data() {
        return [
            {tag: "without the global menu, Ctrl+W", globalMenu: false, key: Qt.Key_W, modifiers: Qt.ControlModifier},
            {tag: "without the global menu, Escape", globalMenu: false, key: Qt.Key_Escape, modifiers: Qt.NoModifier},
            {tag: "with the global menu, Ctrl+W", globalMenu: true, key: Qt.Key_W, modifiers: Qt.ControlModifier},
            {tag: "with the global menu, Escape", globalMenu: true, key: Qt.Key_Escape, modifiers: Qt.NoModifier}
        ];
    }

    // Get Info opened with Ctrl+I (BrowserTab.getInfo -> BrowserWindow.showInfo) is the key window: Ctrl+W (or Escape)
    // closes it alone; the browser window stays open with its tab, and its keys are live again.
    function test_closeInfoKeepsTheBrowser(data) {
        const files = test.openFiles(data.globalMenu);
        const browser = files.windows[0];
        test.verifyBrowserKeys(browser, data.globalMenu, true, "the browser is the key window");
        test.type(Qt.Key_I, Qt.ControlModifier);
        const info = test.newOwnWindow(browser, 0);
        verify(info instanceof CardWindow);
        verify(browser.childIsKey);
        test.verifyBrowserKeys(browser, data.globalMenu, false, "Get Info is the key window");
        const closed = signalSpy.createObject(test, {target: info, signalName: "closing"});
        test.type(data.key, data.modifiers);
        compare(closed.count, 1, "the key closes Get Info");
        tryCompare(browser.ownWindows, "length", 0);
        wait(50);
        compare(files.windows.length, 1, "the browser window is still open");
        verify(files.windows[0] === browser);
        verify(browser.visible, "and shown");
        compare(browser.tabs.length, 1, "with its tab");
        compare(files.closedTabs.length, 0, "no tab was closed");
        verify(!browser.childIsKey);
        test.verifyBrowserKeys(browser, data.globalMenu, true, "Get Info closed");
        // The browser's own Ctrl+W, once it has the keyboard again: its only tab closes the window. (Not with the global
        // menu: a Qt.labs.platform item with a key, destroyed with its window, can leave a dangling entry in Qt's shortcut
        // map that a later press of that key in this process reaches.)
        if (data.globalMenu)
            return;
        test.giveKeys(browser);
        test.type(Qt.Key_W, Qt.ControlModifier);
        tryCompare(files.windows, "length", 0, 2000, "the browser's Ctrl+W closes the browser");
    }

    // Ctrl+I with several items opens one card for all of them (R-6.13.8), however many: it used to open a window for each of
    // the first ten and left the others out without a word.
    function test_severalItemsHaveOneCard() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        browser.tab.folder.selected = Array.from({length: 12}, (_, i) => i);
        test.type(Qt.Key_I, Qt.ControlModifier);
        const card = test.newOwnWindow(browser, 0);
        verify(card.card instanceof SharedInfoCard);
        compare(card.info.count, 12);
        wait(50);
        compare(browser.ownWindows.length, 1, "one window");
        test.type(Qt.Key_Escape, Qt.NoModifier);
        tryCompare(browser, "ownWindows", []);
        // One item keeps its own card.
        test.giveKeys(browser);
        browser.tab.folder.selected = [0];
        test.type(Qt.Key_I, Qt.ControlModifier);
        const one = test.newOwnWindow(browser, 0);
        verify(one.card instanceof InfoCard);
    }

    // Ctrl+Alt+I: one card for the window, turned to what is selected there; the keyboard stays with the list (E2.6).
    function test_theSelectionCardOfAWindow() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const second = {id: "selectionCard"};
        const words = () => browser.tab.backgroundMenu(browser.tab.folder).find(i => i.id === second.id).text;
        browser.tab.folder.selected = [0];
        const shown = words();
        test.type(Qt.Key_I, Qt.ControlModifier | Qt.AltModifier);
        tryVerify(() => browser.selectionCard !== null);
        const win = browser.selectionCard;
        verify(win.follows && win.card instanceof InfoCard);
        verify(words() !== shown, "the menu says what it does now");
        browser.tab.folder.selected = [0, 1, 2];
        browser.tab.folder.selectionChanged();
        tryVerify(() => win.card instanceof SharedInfoCard);
        // The cards of Show Card stay on their items.
        test.giveKeys(browser);
        browser.tab.runAction("info", browser.tab.folder);
        compare(browser.ownWindows.length, 2);
        verify(!browser.ownWindows[1].follows);
        test.giveKeys(browser);
        test.type(Qt.Key_I, Qt.ControlModifier | Qt.AltModifier);
        tryVerify(() => browser.selectionCard === null);
        compare(browser.ownWindows.length, 1, "the other card stays");
    }

    // Ctrl+, opens Files' settings: one window for all of Files, over the browser that asked for it last. Its keys close it alone.
    function test_theSettingsAreOneWindow() {
        const files = test.openFiles(false);
        const first = files.windows[0];
        test.type(Qt.Key_Comma, Qt.ControlModifier);
        const settings = test.newOwnWindow(first, 0);
        verify(settings instanceof FilesSettings);
        verify(files.settings === settings);
        test.verifyBrowserKeys(first, false, false, "the settings are the key window");
        files.openSettings(first);
        compare(first.ownWindows.length, 1, "the one that is there");
        const second = files.newWindow("file:///other", null);
        files.openSettings(second);
        tryCompare(first.ownWindows, "length", 0);
        const moved = test.newOwnWindow(second, 0);
        verify(files.settings === moved, "over the window that asked last");
        test.type(Qt.Key_Escape, Qt.NoModifier);
        tryCompare(second.ownWindows, "length", 0);
        compare(files.settings, null);
        compare(files.windows.length, 2, "the browsers stay");
    }

    // Something Files did by itself (the Trash after 30 days) is said in the status bar of the window used last, and there only.
    function test_whatFilesDidByItselfIsSaid() {
        const files = test.openFiles(false);
        const first = files.windows[0];
        const second = files.newWindow("file:///other", null);
        test.giveKeys(second);
        tryVerify(() => files.lastActiveWindow === second);
        fakeApp.noticed("3 items deleted");
        compare(second.notice, "3 items deleted");
        compare(first.notice, "");
    }

    // Several items: F2 and Return open their sheet, as one item gets its field.
    function test_severalItemsAreRenamedInTheirSheet() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        tab.folder.selected = [0, 1];
        tab.folder.selectedCount = 2;
        fakeApp.batches = [];
        test.type(Qt.Key_F2, Qt.NoModifier);
        tryCompare(fakeApp, "batches", [2]);
        verify(browser.sheetUp);
        test.type(Qt.Key_Escape, Qt.NoModifier);
        tryVerify(() => !browser.sheetUp);
        tab.renameSelection();
        compare(fakeApp.batches, [2, 2]);
    }

    // A rename that changes a file's extension asks first; the name typed stays either way.
    function test_anExtensionThatChangesAsksFirst() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        const sheet = findChild(browser, "extensionSheet");
        const rename = (row, name) => {
            fakeApp.renamed = [];
            tab.startRename(tab.folder, row);
            tab.commitRename(name);
        };
        rename(0, "note.txt");
        compare(fakeApp.renamed, ["note.txt"], "the extension stays: no question");
        // Return keeps the extension.
        rename(0, "note.md");
        verify(sheet.shown);
        verify(browser.sheetUp);
        compare(fakeApp.renamed, []);
        verify(sheet.title.indexOf(".txt") > 0 && sheet.title.indexOf(".md") > 0, sheet.title);
        wait(50);
        test.type(Qt.Key_Return, Qt.NoModifier);
        verify(!sheet.shown);
        compare(fakeApp.renamed, ["note.txt"]);
        rename(0, "note.md");
        sheet.confirm();
        compare(fakeApp.renamed, ["note.md"]);
        rename(0, "note");
        verify(sheet.gone);
        test.type(Qt.Key_Escape, Qt.NoModifier);
        compare(fakeApp.renamed, ["note.txt"]);
        // A folder has no extension; without the question, the name is taken as it is.
        tab.folder.dirRows = [0];
        rename(0, "note.md");
        compare(fakeApp.renamed, ["note.md"]);
        tab.folder.dirRows = [];
        fakeApp.warnsExtension = false;
        rename(0, "note.md");
        compare(fakeApp.renamed, ["note.md"]);
        verify(!sheet.shown);
        fakeApp.warnsExtension = true;
    }

    // Where a search starts: the home folder, or the folder shown when the settings say so and it can be looked in.
    function test_whereASearchStarts_data() {
        return [
            {tag: "home", shown: "file:///sandbox/work", inFolder: false, folder: ""},
            {tag: "the folder shown", shown: "file:///sandbox/work", inFolder: true, folder: "file:///sandbox/work"},
            {tag: "the home folder shown", shown: "file:///sandbox", inFolder: true, folder: ""},
            {tag: "a server", shown: "sftp://host/work", inFolder: true, folder: ""}
        ];
    }

    function test_whereASearchStarts(data) {
        fakeApp.searchesFolder = data.inFolder;
        fakeApp.searchedFolder = "none";
        const tab = test.openFiles(false).windows[0].tab;
        tab.navigate(data.shown, true);
        tab.searchText = "report";
        tab.applySearch();
        compare(fakeApp.searchedFolder, data.folder);
        fakeApp.searchesFolder = false;
    }

    // A sheet of the browser is up: none of its keys is live, and they are again once it closed. A text field with the
    // keyboard holds the keys of the selection and of text editing only (Ctrl+Backspace deletes a word there, it does not
    // trash the selection); the window's own keys stay live.
    function test_browserKeysWaitForSheetsAndTextFields() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const trash = test.browserShortcuts(browser).filter(s => s.sequence === "Ctrl+Backspace");
        compare(trash.length, 1, "the browser's Ctrl+Backspace");
        verify(trash[0].enabled, "Move to Trash is live in the view");
        browser.confirm("Title", "Message", "OK", () => {});
        tryVerify(() => browser.sheetUp, 2000, "the confirmation is up");
        test.verifyBrowserKeys(browser, false, false, "a sheet is up");
        test.type(Qt.Key_Escape, Qt.NoModifier);
        tryVerify(() => !browser.sheetUp, 2000, "the confirmation closed");
        test.verifyBrowserKeys(browser, false, true, "the sheet closed");
        browser.focusSearch();
        tryVerify(() => browser.typing, 2000, "the search field has the keyboard");
        verify(!trash[0].enabled, "Ctrl+Backspace is the field's");
        test.verifyBrowserKeys(browser, false, true, "typing in the search field");
    }

    function test_browserKeysWhileGetInfoIsOpen_data() {
        return [
            {tag: "without the global menu", globalMenu: false},
            {tag: "with the global menu", globalMenu: true}
        ];
    }

    // Get Info open, the browser the key window again: the browser's keys are its own (Qt reports Get Info active too, as a
    // transient child of the key window). Escape leaves Get Info open, Ctrl+T opens tabs, every Ctrl+W closes a browser
    // tab (none goes to Get Info), the menu items are live; back in Get Info, Ctrl+W closes it alone.
    function test_browserKeysWhileGetInfoIsOpen(data) {
        const files = test.openFiles(data.globalMenu);
        const browser = files.windows[0];
        test.type(Qt.Key_I, Qt.ControlModifier);
        const info = test.newOwnWindow(browser, 0);
        const closed = signalSpy.createObject(test, {target: info, signalName: "closing"});
        test.giveKeys(browser);
        verify(info.active, "Qt still reports Get Info active (its transient parent has the keyboard)");
        verify(!browser.childIsKey, "the browser is the key window");
        test.verifyBrowserKeys(browser, data.globalMenu, true, "the browser is the key window, Get Info open");
        test.type(Qt.Key_Escape, Qt.NoModifier);
        compare(closed.count, 0, "Escape typed in the browser leaves Get Info open");
        test.type(Qt.Key_T, Qt.ControlModifier);
        test.type(Qt.Key_T, Qt.ControlModifier);
        tryCompare(browser.tabs, "length", 3, 2000, "Ctrl+T opens a tab each time");
        test.type(Qt.Key_W, Qt.ControlModifier);
        test.type(Qt.Key_W, Qt.ControlModifier);
        tryCompare(browser.tabs, "length", 1, 2000, "each Ctrl+W closes a tab of the browser");
        compare(closed.count, 0, "Get Info is still open");
        compare(browser.ownWindows.length, 1);
        compare(files.windows.length, 1);
        // Back in Get Info: Ctrl+W closes it alone.
        test.giveKeys(info);
        verify(browser.childIsKey);
        test.type(Qt.Key_W, Qt.ControlModifier);
        compare(closed.count, 1, "Ctrl+W typed in Get Info closes it");
        compare(browser.tabs.length, 1, "the browser keeps its tab");
        compare(files.windows.length, 1);
    }

    // The same for Customize Folder: Ctrl+W typed in the browser closes a browser tab, typed in Customize Folder that window.
    function test_browserKeysWhileCustomizeIsOpen() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        browser.customizeFolders(["file:///sandbox/Folder"], "Folder", "folder");
        const customize = test.newOwnWindow(browser, 0);
        const closed = signalSpy.createObject(test, {target: customize, signalName: "closing"});
        test.giveKeys(browser);
        test.verifyBrowserKeys(browser, false, true, "the browser is the key window, Customize Folder open");
        test.type(Qt.Key_T, Qt.ControlModifier);
        test.type(Qt.Key_T, Qt.ControlModifier);
        tryCompare(browser.tabs, "length", 3, 2000, "Ctrl+T opens a tab each time");
        // Two presses: Qt hands an ambiguous key to each matching Shortcut in turn, so one live Shortcut of Customize Folder
        // would take every second press.
        test.type(Qt.Key_W, Qt.ControlModifier);
        test.type(Qt.Key_W, Qt.ControlModifier);
        tryCompare(browser.tabs, "length", 1, 2000, "each Ctrl+W closes a tab of the browser");
        compare(closed.count, 0, "Customize Folder is still open");
        test.giveKeys(customize);
        test.type(Qt.Key_W, Qt.ControlModifier);
        compare(closed.count, 1, "Ctrl+W typed in Customize Folder closes it");
        compare(browser.tabs.length, 1);
        compare(files.windows.length, 1);
    }

    // Customize Folder (a window of the browser too): Ctrl+W closes it alone.
    function test_closeCustomizeKeepsTheBrowser() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        browser.customizeFolders(["file:///sandbox/Folder"], "Folder", "folder");
        const customize = test.newOwnWindow(browser, 0);
        verify(customize instanceof CustomizeFolderWindow);
        test.verifyBrowserKeys(browser, false, false, "Customize Folder is the key window");
        const closed = signalSpy.createObject(test, {target: customize, signalName: "closing"});
        test.type(Qt.Key_W, Qt.ControlModifier);
        compare(closed.count, 1, "Ctrl+W closes Customize Folder");
        tryCompare(browser.ownWindows, "length", 0);
        wait(50);
        compare(files.windows.length, 1, "the browser window is still open");
        compare(browser.tabs.length, 1, "with its tab");
        test.verifyBrowserKeys(browser, false, true, "Customize Folder closed");
    }

    // Every overlay of the window stacks above the floating sidebar (z 1) and the lights' toolbar (z 2), which are siblings of
    // theirs: the KIO sheet's wrapper (its sheet and blocker only order inside it), the window's own sheets with their
    // blockers, Go to Folder and the menu layer. What lives inside the content item (views, banners, rename editors, the
    // preview pane) is below the sidebar by design: it never reaches the panel. Drags are the system's (no QML ghost).
    function test_overlaysStackAboveTheFloatingSidebar() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const root = browser.contentItem;
        let sidebar = null, toolbar = null;
        const overlays = [];
        for (let i = 0; i < root.children.length; i++) {
            const c = root.children[i];
            if (c instanceof Sidebar)
                sidebar = c;
            else if (c.contentStart !== undefined && c.controls !== undefined && c.holdsControls === true && c.showTitle === false)
                toolbar = c;
            else if (c instanceof KioSheets || c instanceof Sheet || c instanceof GoToFolderPanel || c instanceof MenuLayer)
                overlays.push(c);
        }
        verify(sidebar !== null, "the sidebar");
        verify(toolbar !== null, "the lights' toolbar");
        verify(overlays.some(o => o instanceof KioSheets), "the KIO sheets' wrapper is a child of the window");
        verify(overlays.filter(o => o instanceof Sheet).length >= 4, "the window's sheets");
        verify(toolbar.z > sidebar.z, "the lights over the panel");
        for (const o of overlays)
            verify(o.z > toolbar.z, String(o) + " z " + o.z + " must be above the toolbar " + toolbar.z + " and the sidebar " + sidebar.z);
        // The KIO sheet's own modal blocker is inside its wrapper, so the wrapper's z decides.
        const kio = overlays.find(o => o instanceof KioSheets);
        verify(kio.z > sidebar.z && kio.z >= overlays.filter(o => o instanceof Sheet)[0].z, "the KIO sheet stacks with the other sheets");
    }

    // The sheet of `browser`'s KioSheets (KIO's questions).
    function kioSheet(browser: var): var {
        const walk = item => {
            if (item instanceof KioSheets) {
                for (let i = 0; i < item.children.length; i++) {
                    if (item.children[i] instanceof Sheet)
                        return item.children[i];
                }
            }
            for (let i = 0; i < item.children.length; i++) {
                const found = walk(item.children[i]);
                if (found)
                    return found;
            }
            return null;
        };
        return walk(browser.contentItem);
    }

    // KIO's question (Main.qml placePrompt, KioSheets.qml) shows in the window the user last worked in, stays there when
    // another window becomes the key window, and moves to another window when its own closes; Return answers it there.
    function test_kioQuestionWindow() {
        fakePrompts.current = ({});
        fakePrompts.replies = [];
        const files = test.openFiles(false);
        const first = files.windows[0];
        const second = files.newWindow("file:///sandbox", null);
        tryCompare(files.windows, "length", 2);
        test.giveKeys(second);
        compare(files.lastActiveWindow, second);

        fakePrompts.current = {
            id: 5,
            kind: "notice",
            title: "“Tool” wasn’t opened.",
            text: "Files doesn’t run programs."
        };
        compare(files.promptWindow, second, "the window last worked in");
        tryVerify(() => test.kioSheet(second).visible, 1000, "its sheet shows the question");
        verify(!test.kioSheet(first).visible, "the other window shows nothing");
        compare(test.kioSheet(second).title, "“Tool” wasn’t opened.");

        test.giveKeys(first);
        compare(files.promptWindow, second, "the question stays where it is");
        verify(!test.kioSheet(first).visible);

        second.close();
        tryCompare(files.windows, "length", 1);
        compare(files.promptWindow, first, "its window closed: the question moves");
        tryVerify(() => test.kioSheet(first).visible, 1000);
        tryVerify(() => !test.kioSheet(first).holdInput, 2000);
        test.giveKeys(first);
        verify(waitForPolish(first, 1000));
        test.type(Qt.Key_Return, Qt.NoModifier);
        compare(fakePrompts.replies, [{id: 5, button: "ok"}]);
        verify(!test.kioSheet(first).visible);
        compare(files.promptWindow, null);
    }

    // A question that comes while the progress window is up: that window stood right over the question's buttons and kept the
    // keyboard. It hides, the question is in front, and it comes back after the answer.
    function test_aQuestionComesBeforeTheProgressWindow() {
        fakePrompts.current = ({});
        fakePrompts.replies = [];
        const files = test.openFiles(false);
        fakeApp.jobs = [{id: 3, title: "Copying 22 items", detail: "", percent: 10}];
        tryVerify(() => files.progressWindow !== null && files.progressWindow.visible, Tokens.filesProgressShowDelay + 2000);
        fakePrompts.current = {id: 6, kind: "notice", title: "A question", text: "Text."};
        compare(files.promptWindow, files.windows[0]);
        verify(!files.progressWindow.visible, "nothing over the question");
        fakePrompts.current = ({});
        tryVerify(() => files.progressWindow.visible, Tokens.filesProgressShowDelay + 2000, "back after the answer");
        fakeApp.jobs = [];
        tryVerify(() => !files.progressWindow.visible, 2000);
    }

    // A server has no Trash: the command asks, then deletes; it no longer fails on "trash:/".
    function test_moveToTrashOnAServerAsksToDelete() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        fakeApp.deleted = [];
        fakeApp.trashRefused = [];
        tab.folder.url = "smb://nas/photos/a.jpg";
        tab.folder.selected = [0];
        tab.folder.selectedCount = 1;
        verify(tab.withoutTrash);
        tab.trashSelection();
        compare(fakeApp.trashRefused, []);
        const sheet = test.shownSheet(browser.contentItem);
        verify(sheet !== null && sheet.destructive);
        verify(sheet.message.indexOf("no Trash") > 0, sheet.message);
        sheet.confirm();
        compare(fakeApp.deleted.length, 1);
        tab.folder.url = "file:///sandbox/a.jpg";
        verify(!tab.withoutTrash);
        tab.trashSelection();
        compare(fakeApp.trashRefused.length, 1);
    }

    // The stick of the shown folder is gone: back to where the person was before it, and said; never to the folder above it.
    function test_aVolumeThatGoesTakesTheTabBack() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        tab.navigate("file:///home/awa/Documents", true);
        tab.navigate("file:///run/media/awa/CLE%20AWA", true);
        tab.navigate("file:///run/media/awa/CLE%20AWA/photos", true);
        // As FilesApp gives them back (an address of C++ is not written as one of QML).
        tab.history = tab.history.map(url => decodeURI(String(url)));
        tab.folder.volumeGone("file:///run/media/awa/CLE%20AWA");
        compare(String(tab.url), "file:///home/awa/Documents");
        compare(browser.notice, "“CLE AWA” isn’t connected any more.");
        verify(tab.history.every(url => String(url).indexOf("/run/media") < 0), "nothing of it to go back to");
        tab.back();
        compare(String(tab.url).indexOf("/run/media"), -1);
    }

    // A window opened on the stick itself has no folder before it: the home folder, never the folder that is gone.
    function test_aWindowOpenedOnAVolumeThatGoesShowsHome() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        tab.navigate("file:///run/media/awa/CLE%20AWA", true);
        tab.history = ["file:///run/media/awa/CLE AWA"];
        tab.historyIndex = 0;
        tab.folder.volumeGone("file:///run/media/awa/CLE%20AWA");
        compare(String(tab.url), "file:///home/awa");
        compare(tab.history.length, 1);
        compare(browser.notice, "“CLE AWA” isn’t connected any more.");
    }

    // A folder that can't be written says so when a key asks for a change there.
    function test_aReadOnlyFolderSaysSo() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        fakeApp.trashRefused = [];
        tab.folder.writable = false;
        tab.folder.selected = [0];
        tab.folder.selectedCount = 1;
        verify(tab.readOnly);
        for (const ask of [() => tab.newFolder(null), () => tab.renameSelection(), () => tab.trashSelection()]) {
            browser.notice = "";
            ask();
            verify(browser.notice.indexOf("read-only") > 0, browser.notice);
        }
        // Several items too: their sheet does not open.
        tab.folder.selected = [0, 1];
        tab.folder.selectedCount = 2;
        browser.notice = "";
        tab.renameSelection();
        verify(browser.notice.indexOf("read-only") > 0, browser.notice);
        compare(fakeApp.trashRefused, []);
        tab.folder.writable = true;
        verify(!tab.readOnly);
    }

    // An undo that changed a folder no window shows says what it did and where; the words of the system are behind Show Details.
    function test_whatAnUndoDidElsewhere() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        test.giveKeys(browser);
        browser.notice = "";
        fakeApp.undone("Copy of “LISEZMOI.md”", [browser.tab.url]);
        compare(browser.notice, "", "the shown folder: seen");
        fakeApp.undone("Copy of “LISEZMOI.md”", ["file:///run/media/awa/CLE"]);
        verify(browser.notice.indexOf("Copy of “LISEZMOI.md”") > 0, browser.notice);
        fakeApp.operationFailed("There is no room left on “CLE”.", "kio: 125");
        compare(browser.bannerText, "There is no room left on “CLE”.");
        compare(browser.bannerDetails, "kio: 125");
    }

    // The progress window never opens over a question (seen on screen: it took the keyboard, and Return went to it instead of Keep
    // Both); it waits its delay again once the question is answered.
    function test_noProgressWindowOverAQuestion() {
        fakePrompts.current = ({});
        fakePrompts.replies = [];
        const files = test.openFiles(false);
        fakeApp.jobs = [{id: 3, title: "Copying “a.txt”", detail: "", percent: 10}];
        fakePrompts.current = {id: 6, kind: "notice", title: "A question", text: "Text."};
        verify(files.promptWindow === files.windows[0]);
        wait(Tokens.filesProgressShowDelay + 400);
        verify(files.progressWindow === null || !files.progressWindow.visible, "nothing over the question");
        fakePrompts.current = ({});
        tryVerify(() => files.progressWindow !== null && files.progressWindow.visible, Tokens.filesProgressShowDelay + 2000, "the work goes on: its progress shows");
        fakeApp.jobs = [];
        tryVerify(() => !files.progressWindow.visible, 2000);
    }

    // With no browser window left, a question gets its safe answer at once ("stop": Stop, Cancel, Don't Delete).
    function test_kioQuestionWithNoWindow() {
        fakePrompts.current = ({});
        fakePrompts.replies = [];
        const files = test.openFiles(false);
        files.windows[0].close();
        tryCompare(files.windows, "length", 0);
        fakePrompts.current = {
            id: 9,
            kind: "conflict",
            name: "a.txt",
            folder: "dest",
            mode: "copy",
            merge: false,
            replace: true,
            keepBoth: true,
            skip: false,
            applyToAll: false
        };
        compare(fakePrompts.replies, [{id: 9, button: "stop"}]);
        compare(files.promptWindow, null);
    }

    // A refused name is not lost: the field opens again on it, on the same item; the view gets the keyboard only once a name is
    // taken (audit of 2026-12-24, U13).
    function test_aRefusedRenameKeepsTheTypedName() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const item = "file:///sandbox/a.txt";
        tab.folder.rows = {[item]: 0};
        fakeApp.renamed = [];
        tab.renameModel = tab.folder;
        tab.renameTarget = item;
        tab.commitRename("taken.txt");
        verify(tab.renameModel === tab.folder, "the field is open again");
        compare(String(tab.renameTarget), item);
        compare(tab.renameDraft, "taken.txt");
        wait(20);
        verify(tab.renameModel === tab.folder, "and stays");
        tab.commitRename("free.txt");
        verify(tab.renameModel === null, "accepted: the field is gone");
        compare(fakeApp.renamed, ["taken.txt", "free.txt"]);
        // A refusal that comes later (the job failed) for an item no longer listed opens nothing.
        fakeApp.renameRefused("file:///sandbox/gone.txt", "taken.txt", tab.folder);
        verify(tab.renameModel === null);
    }

    // F5 reads the folder again and stays in it, also with a link selected; Ctrl+R shows the link's original.
    function test_f5StaysInTheFolder() {
        const files = test.openFiles(false);
        const browser = files.windows[0];
        const tab = browser.tab;
        fakeApp.linkGoesTo = "file:///elsewhere/original";
        tab.folder.selected = [0];
        const before = tab.folder.reloads;
        test.type(Qt.Key_F5, Qt.NoModifier);
        compare(tab.folder.reloads, before + 1);
        compare(String(tab.url), "file:///sandbox");
        fakeApp.linkGoesTo = "";
    }

    // The last window closes while a copy runs (audit of 2026-12-24, T7): the progress window shows at once and takes over. KIO's
    // question and an error that comes later show there; it goes when the work has ended and nothing is left to answer.
    function test_progressTakesOverAfterTheLastWindow() {
        fakePrompts.current = ({});
        fakePrompts.replies = [];
        const files = test.openFiles(false);
        verify(files.progressWindow === null, "nothing runs");
        fakeApp.activity = "Copying…";
        files.windows[0].close();
        tryCompare(files.windows, "length", 0);
        const progress = files.progressWindow;
        verify(progress !== null && progress.visible, "shown without the delay");
        fakeApp.jobs = [{id: 3, title: "Copying “a.txt”", detail: "", percent: 10}];
        const low = progress.height;
        fakePrompts.current = {
            id: 21,
            kind: "conflict",
            name: "a.txt",
            folder: "dest",
            mode: "copy",
            merge: false,
            replace: true,
            keepBoth: true,
            skip: false,
            applyToAll: false
        };
        verify(files.promptWindow === progress, "the question comes to the progress window");
        compare(fakePrompts.replies, [], "not answered for the user");
        tryVerify(() => test.kioSheet(progress).visible, 1000);
        verify(progress.height > low, "the window grows to hold the sheet");
        test.kioSheet(progress).confirm();
        compare(fakePrompts.replies, [{id: 21, button: "keepBoth"}]);
        verify(progress.visible, "the copy still runs");
        // An error of the job that ends: it stays until it is read.
        fakeApp.operationFailed("The disk is full.", "");
        fakeApp.activity = "";
        fakeApp.jobs = [];
        wait(50);
        verify(progress.visible, "the error is still to be read");
        compare(files.failures, ["The disk is full."]);
        const alert = test.failureSheet(progress.contentItem);
        verify(alert !== null && alert.visible);
        compare(alert.message, "The disk is full.");
        alert.confirm();
        tryVerify(() => !progress.visible, 1000, "read: the window goes, and Files with it");
        compare(files.failures, []);
    }

    // Closing the progress window with a question up gives the question its safe answer (Esc's).
    function test_closingTheProgressWindowStopsItsQuestion() {
        fakePrompts.current = ({});
        fakePrompts.replies = [];
        const files = test.openFiles(false);
        fakeApp.activity = "Copying…";
        files.windows[0].close();
        tryCompare(files.windows, "length", 0);
        const progress = files.progressWindow;
        fakePrompts.current = {id: 22, kind: "conflict", name: "a.txt", folder: "dest", mode: "copy", merge: false, replace: true, keepBoth: true, skip: false, applyToAll: false};
        tryVerify(() => test.kioSheet(progress).visible, 1000);
        progress.close();
        tryCompare(fakePrompts, "replies", [{id: 22, button: "stop"}]);
        verify(!progress.visible);
        fakeApp.activity = "";
    }

    // The sheet of the progress window that shows an error (not KIO's questions).
    function failureSheet(item: var): var {
        for (let i = 0; i < item.children.length; i++) {
            const child = item.children[i];
            if (child instanceof Sheet)
                return child;
            const found = child instanceof KioSheets ? null : test.failureSheet(child);
            if (found)
                return found;
        }
        return null;
    }

    // One sheet at a time in a window (AppKit queues them): KIO's question waits while Go to Folder is open, out of sight and
    // out of the keyboard's reach, and shows once it closes.
    function test_kioQuestionWaitsForTheWindowsSheet() {
        fakePrompts.current = ({});
        fakePrompts.replies = [];
        const files = test.openFiles(false);
        const browser = files.windows[0];
        browser.goToFolder();
        verify(waitForPolish(browser, 1000));
        fakePrompts.current = {
            id: 6,
            kind: "notice",
            title: "“Tool” wasn’t opened.",
            text: "Files doesn’t run programs."
        };
        compare(files.promptWindow, browser);
        wait(50);
        verify(!test.kioSheet(browser).visible, "behind Go to Folder: not shown");
        compare(fakePrompts.replies, []);
        // Esc closes Go to Folder (the keyboard is still its own), then the question shows.
        test.type(Qt.Key_Escape, Qt.NoModifier);
        tryVerify(() => test.kioSheet(browser).visible, 1000, "Go to Folder closed: the question shows");
        tryVerify(() => !test.kioSheet(browser).holdInput, 2000);
        verify(waitForPolish(browser, 1000));
        test.type(Qt.Key_Return, Qt.NoModifier);
        compare(fakePrompts.replies, [{id: 6, button: "ok"}]);
    }

    // A menu open by the keyboard holds the question too (AppKit holds sheets during menu tracking): Return and Esc stay
    // the menu's. Once the question shows, a view that takes the keyboard a moment later gives it back to the sheet.
    // ADR-0086 B: a window of last time, with its tabs. Only the one shown lists its folder; the others when they are looked at.
    function test_aWindowOfLastTimeListsTheTabShownOnly() {
        const files = openFiles(false);
        fakeApp.sizeIsThePersons = false;
        const browser = files.restoreWindow({width: 1000, height: 700, current: 1, tabs: [{url: "file:///sandbox/one", view: "columns"}, {url: "file:///sandbox/two", view: "list"},
            {url: "file:///sandbox/three", view: "no such view"}]});
        verify(browser !== null);
        compare(browser.width, 1000);
        compare(browser.height, 700);
        compare(browser.tabs.map(t => String(t.url)), ["file:///sandbox/one", "file:///sandbox/two", "file:///sandbox/three"]);
        compare(browser.currentIndex, 1);
        compare(browser.tabs.map(t => t.viewMode), ["columns", "list", "icons"]);
        compare(browser.tabs.map(t => String(t.folder.url)), ["", "file:///sandbox/two", ""], "a server is not asked for a tab nobody looks at");
        verify(browser.tabs[0].view === null);
        // What it gives for the next start, the tabs that sleep included.
        compare(browser.kept.current, 1);
        compare(browser.kept.tabs.map(t => t.url), ["file:///sandbox/one", "file:///sandbox/two", "file:///sandbox/three"]);
        // Its size, once the session says that the person gave it: a zoomed or tiled window's never is.
        browser.keepSize();
        compare(browser.kept.width, 0);
        fakeApp.sizeIsThePersons = true;
        browser.keepSize();
        compare([browser.kept.width, browser.kept.height], [1000, 700]);
        browser.selectTab(2);
        compare(String(browser.tabs[2].folder.url), "file:///sandbox/three");
        verify(browser.tabs[2].view !== null);
        verify(!browser.tabs[2].canBack);
        compare(String(browser.tabs[0].folder.url), "", "the first one still waits");
        browser.close();
    }

    // A search is not run again at the next start: its tab comes back where the search was made.
    function test_aSearchComesBackAsItsFolder() {
        const files = openFiles(false);
        const browser = files.windows[0];
        const start = browser.kept.tabs[0].url;
        browser.tab.setSearch("letter");
        tryVerify(() => browser.tab.fileSearch, 3000);
        compare(browser.kept.tabs[0].url, start);
    }

    function test_kioQuestionWaitsForTheMenu() {
        fakePrompts.current = ({});
        fakePrompts.replies = [];
        const files = test.openFiles(false);
        const browser = files.windows[0];
        let chosen = "";
        browser.menuLayer.open([{id: "one", text: "One"}, {id: "two", text: "Two"}], 20, 20, id => chosen = id, browser.tab.view, true);
        verify(browser.menuLayer.visible);
        fakePrompts.current = {
            id: 7,
            kind: "notice",
            title: "“Tool” wasn’t opened.",
            text: "Files doesn’t run programs."
        };
        wait(50);
        verify(!test.kioSheet(browser).visible, "behind the menu: not shown");
        test.type(Qt.Key_Escape, Qt.NoModifier);
        verify(!browser.menuLayer.visible, "Esc closed the menu");
        compare(fakePrompts.replies, [], "Esc was the menu's");
        tryVerify(() => test.kioSheet(browser).visible, 1000, "the menu closed: the question shows");
        tryVerify(() => !test.kioSheet(browser).holdInput, 2000);
        // The view takes the keyboard after the sheet opened (BrowserTab.focusView, queued by a navigation): the sheet
        // takes it back.
        browser.tab.focusView();
        wait(50);
        verify(waitForPolish(browser, 1000));
        test.type(Qt.Key_Return, Qt.NoModifier);
        compare(fakePrompts.replies, [{id: 7, button: "ok"}]);
        compare(chosen, "");
    }

    // BrowserTab.dragView: while a system drag started from the tab's view runs, that view stays (Qt Quick uses the item
    // that started the drag after QDrag::exec returns); a view chosen meanwhile applies once the drag has ended and its
    // own handlers have returned (Qt.callLater from dragFinished).
    function test_dragKeepsItsView() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        compare(tab.viewMode, "icons");
        tryVerify(() => tab.view !== null && String(tab.view).startsWith("IconView"), 2000, "the icon view");
        const started = tab.view;
        tab.dragStarted();
        tab.setViewMode("list");
        compare(tab.viewMode, "list", "the tab's mode follows the choice");
        verify(tab.view === started, "the icon view stays while the drag runs");
        wait(50);
        verify(tab.view === started, "and after the event loop ran");
        tab.dragFinished(Qt.CopyAction);
        verify(tab.view === started, "the drag's own handler returns before the view goes");
        tryVerify(() => tab.view !== started && String(tab.view).startsWith("FileList"), 2000, "then the list view applies");
        // Without a drag, a choice applies at once.
        tab.setViewMode("icons");
        verify(String(tab.view).startsWith("IconView"), "no drag: the view follows at once");
    }

    // Add to Sidebar (FP-27; owner report 2026-11-07, "there is no way to pin a folder in the sidebar"): the item menu of
    // folders and File > Add to Sidebar (Super+Ctrl+T) add the selected folders, or the shown folder when nothing is selected;
    // the item is dimmed when they are all in the sidebar already, and a file has none.
    function test_addToSidebar() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        fakeApp.sidebarAdded = [];
        fakeApp.inSidebarUrls = [];
        folder.dirRows = [0];
        folder.selected = [0];
        folder.selectedCount = 1;
        let items = tab.itemMenu(folder);
        const add = items.find(i => i.id === "addToSidebar");
        verify(add !== undefined, "Add to Sidebar in a folder's menu");
        verify(add.enabled);
        compare(add.shortcut, "Super+Ctrl+T");
        tab.runAction("addToSidebar", folder);
        compare(fakeApp.sidebarAdded, [{urls: [String(folder.urlAt(0))], position: -1}]);
        fakeApp.inSidebarUrls = [String(folder.urlAt(0))];
        items = tab.itemMenu(folder);
        verify(!items.find(i => i.id === "addToSidebar").enabled, "dimmed: already in the sidebar");
        folder.dirRows = [];
        items = tab.itemMenu(folder);
        verify(!items.some(i => i.id === "addToSidebar"), "a file has no Add to Sidebar");
        // Nothing selected: the shown folder, from the keyboard.
        folder.selected = [];
        folder.selectedCount = 0;
        fakeApp.inSidebarUrls = [];
        fakeApp.sidebarAdded = [];
        keyClick(Qt.Key_T, Qt.ControlModifier | Qt.MetaModifier);
        compare(fakeApp.sidebarAdded, [{urls: [String(tab.url)], position: -1}]);
    }

    // Open With (owner report 2026-11-07, decision F-19): the default application first, marked "(default)" and set apart,
    // then the others and Other…; while Alt is held the row is Always Open With, whose applications become the default and
    // open the items.
    function test_openWithListsTheDefaultFirst() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        folder.dirRows = [];
        folder.selected = [0];
        folder.selectedCount = 1;
        fakeApp.openWithApps = [{id: "org.grassfield.Preview.desktop", name: "Preview", isDefault: true}, {id: "imv.desktop", name: "imv", isDefault: false}];
        const items = tab.itemMenu(folder);
        const openWith = items.find(i => i.id === "openWith");
        verify(openWith !== undefined);
        compare(openWith.submenu.map(i => i.separator ? "-" : i.text), ["Preview (default)", "-", "imv", "-", "Other…"]);
        compare(openWith.submenu[0].id, "app:org.grassfield.Preview.desktop");
        const always = openWith.alternate;
        verify(always !== undefined, "Always Open With is the Alt alternate");
        compare(always.text, "Always Open With");
        compare(always.submenu.filter(i => !i.separator).map(i => i.id), ["always:org.grassfield.Preview.desktop", "always:imv.desktop"]);
        fakeApp.alwaysOpened = [];
        tab.runAction("always:imv.desktop", folder);
        compare(fakeApp.alwaysOpened, [{id: "imv.desktop", urls: [String(folder.urlAt(0))]}]);
        fakeApp.openWithApps = [];
        folder.selected = [];
        folder.selectedCount = 0;
    }

    // Nits of the integrator review: the folder menu says "Paste" while the clipboard holds no item (the Finder), "Paste Item"
    // for one; Add to Sidebar adds nothing for a search location shown with nothing selected.
    function test_pasteLabelAndNoAddToSidebarInASearch() {
        const files = test.openFiles(false);
        const tab = files.windows[0].tab;
        const folder = tab.folder;
        fakeApp.clipboardCount = 0;
        fakeApp.canPaste = false;
        compare(tab.backgroundMenu(folder).find(i => i.id === "paste").text, "Paste");
        fakeApp.clipboardCount = 1;
        fakeApp.canPaste = true;
        compare(tab.backgroundMenu(folder).find(i => i.id === "paste").text, "Paste Item");
        fakeApp.clipboardCount = 0;
        fakeApp.canPaste = false;
        folder.selected = [];
        folder.selectedCount = 0;
        fakeApp.inSidebarUrls = [];
        compare(tab.sidebarCandidates().length, 1, "a plain folder shown: Add to Sidebar adds it");
        tab.navigate("grassfield-search:/?q=report", false);
        compare(tab.sidebarCandidates(), [], "a search location: nothing to add");
    }
}
