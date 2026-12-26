pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../../apps/files/qml"

// Files' settings window (apps/files/qml/FilesSettings.qml; files.md, "Settings"): what it offers, what each choice does, that it follows what
// is changed elsewhere, and that every control answers to the keyboard and has a name. FilesApp is a stand-in; its own settings are in
// tst_folderchooser.cpp.
TestCase {
    id: test
    name: "FilesSettings"
    when: windowShown
    visible: true
    width: 100
    height: 100

    Component {
        id: appComponent
        QtObject {
            id: app
            property string homePath: "/home/u"
            property var focusWindow: null
            property string titlebarDoubleClick: "zoom"
            property bool canMinimize: true
            property bool restoresWindows: true
            property bool warnsExtension: true
            property bool archivesAsFolders: false
            property bool showsGit: true
            property bool hasGit: true
            property bool searchesFolder: false
            property bool devSession: false
            property bool removesOldTrash: false
            property int counts: 0
            signal oldTrashCounted(int count)
            function countOldTrash(): void {
                app.counts++;
            }
            property url newWindowUrl: "file:///home/u"
            property var hidden: []
            property var places: ({standardPlaces: app.list.map(p => Object.assign({shown: app.hidden.indexOf(p.url) < 0}, p))})
            readonly property var list: [
                {url: "grassfield-recents:/", name: "Recents", kind: "recents"},
                {url: "file:///home/u", name: "Home", kind: "folder"},
                {url: "grassfield-apps:/", name: "Applications", kind: "applications"},
                {url: "file:///home/u/Documents", name: "Documents", kind: "folder"},
                {url: "file:///", name: "Computer", kind: "volume"}
            ]
            function setPlaceShown(target: url, shown: bool): void {
                app.hidden = shown ? app.hidden.filter(u => u !== String(target)) : app.hidden.concat([String(target)]);
            }
            function sameUrl(a: url, b: url): bool {
                return String(a) === String(b);
            }
            function sidebarCandidate(target: url): bool {
                return String(target).startsWith("file:");
            }
            function pathSegments(target: url): var {
                return String(target).split("/").map(part => ({label: decodeURIComponent(part)}));
            }
        }
    }

    Component {
        id: browserComponent
        QtObject {
            property var tab: ({url: "file:///home/u"})
        }
    }

    Component {
        id: windowComponent
        FilesSettings {}
    }

    property var app: null
    property var browser: null

    function init(): void {
        test.app = appComponent.createObject(test); // it outlives the window
        test.browser = browserComponent.createObject(test);
    }

    function open(): var {
        const win = windowComponent.createObject(test, {app: test.app, browser: test.browser});
        verify(win !== null);
        win.requestActivate();
        tryVerify(() => win.active, 2000);
        test.app.focusWindow = win;
        return win;
    }

    function close(win: var): void {
        win.close();
        wait(0);
    }

    function texts(box: var): var {
        return box.model.map(m => m.text);
    }

    function test_whatOpensAndWhere() {
        const win = test.open();
        const start = findChild(win, "settingsStart");
        compare(start.value, "last");
        start.picked("new");
        compare(test.app.restoresWindows, false);
        compare(start.value, "new");

        const place = findChild(win, "settingsPlace");
        compare(test.texts(place), ["Home", "Recents", "Documents"], "the places of one's own, not the applications nor the computer");
        compare(place.value, "0");
        place.picked("2");
        compare(String(test.app.newWindowUrl), "file:///home/u/Documents");
        compare(place.value, "2");
        test.close(win);
    }

    // The folder shown can be chosen, and stays in the list once it is.
    function test_theFolderShownCanBeTheOne() {
        test.browser.tab = {url: "file:///home/u/Work"};
        const win = test.open();
        const place = findChild(win, "settingsPlace");
        compare(test.texts(place), ["Home", "Recents", "Documents", "“Work”, the Folder Shown"]);
        place.picked("3");
        compare(String(test.app.newWindowUrl), "file:///home/u/Work");
        compare(test.texts(place), ["Home", "Recents", "Documents", "Work"], "named, once");
        compare(place.value, "3");
        test.browser.tab = {url: "file:///home/u/Documents"};
        compare(test.texts(place), ["Home", "Recents", "Documents", "Work"]);
        test.browser.tab = {url: "grassfield-search:/?q=x"};
        compare(test.texts(place).length, 4, "a search is no place to open");
        place.picked("0");
        compare(test.texts(place).length, 3);
        test.close(win);
    }

    function test_theOthersFollow() {
        const win = test.open();
        const search = findChild(win, "settingsSearch");
        const extension = findChild(win, "settingsExtension");
        compare(search.value, "home");
        search.picked("folder");
        compare(test.app.searchesFolder, true);
        verify(extension.checked);
        mouseClick(extension);
        compare(test.app.warnsExtension, false);
        verify(!extension.checked);
        test.app.warnsExtension = true;
        verify(extension.checked, "it follows what is changed elsewhere");
        const archives = findChild(win, "settingsArchives");
        compare(archives.value, "expand");
        archives.picked("folder");
        compare(test.app.archivesAsFolders, true);
        test.app.archivesAsFolders = false;
        const git = findChild(win, "settingsGit");
        verify(git.checked);
        mouseClick(git);
        compare(test.app.showsGit, false);
        test.app.showsGit = true;
        test.app.hasGit = false;
        verify(!git.visible, "no Git, nothing to choose");
        test.app.hasGit = true;
        test.close(win);
    }

    function test_thePlacesOfTheSidebar() {
        const win = test.open();
        const recents = findChild(win.contentItem, "settingsPlace0");
        const applications = findChild(win.contentItem, "settingsPlace2");
        compare(recents.text, "Recents");
        verify(recents.checked);
        recents.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        compare(test.app.hidden, ["grassfield-recents:/"]);
        verify(!recents.checked);
        mouseClick(applications);
        compare(test.app.hidden, ["grassfield-recents:/", "grassfield-apps:/"]);
        test.app.hidden = []; // the menu of the sidebar, another Files
        verify(recents.checked);
        verify(applications.checked);
        test.close(win);
    }

    // The Trash after 30 days: what would go at once is counted, and asked about, before the choice is kept.
    function test_theOldTrashIsAskedAbout_data() {
        return [
            {tag: "nothing old", count: 0, asks: false, key: Qt.Key_unknown, on: true},
            {tag: "kept", count: 3, asks: true, key: Qt.Key_Return, on: false},
            {tag: "closed", count: 1, asks: true, key: Qt.Key_Escape, on: false},
            {tag: "deleted", count: 3, asks: true, key: Qt.Key_Tab, on: true},
            {tag: "the Trash cannot be read", count: -1, asks: false, key: Qt.Key_unknown, on: false}
        ];
    }

    function test_theOldTrashIsAskedAbout(data) {
        const win = test.open();
        const old = findChild(win, "settingsOldTrash");
        const sheet = findChild(win, "oldTrashSheet");
        verify(!old.checked);
        mouseClick(old);
        compare(test.app.counts, 1);
        verify(!old.checked, "not before the answer");
        verify(!test.app.removesOldTrash);
        test.app.oldTrashCounted(data.count);
        compare(sheet.shown, data.asks);
        if (data.asks) {
            compare(sheet.title.indexOf(String(data.count)) >= 0, true, sheet.title);
            wait(50);
            if (data.key === Qt.Key_Tab) { // Cancel, then Delete
                keyClick(Qt.Key_Tab);
                keyClick(Qt.Key_Tab);
                keyClick(Qt.Key_Space);
            } else {
                keyClick(data.key);
            }
            verify(!sheet.shown);
        }
        compare(test.app.removesOldTrash, data.on);
        compare(old.checked, data.on);
        verify(win.visible, "the settings stay");
        test.app.oldTrashCounted(5); // another count than the one asked for
        verify(!sheet.shown);
        if (data.on) {
            mouseClick(old);
            compare(test.app.removesOldTrash, false, "off without a question");
            compare(test.app.counts, 1);
        }
        test.close(win);
    }

    // A dev session has no Trash (ADR-0011), so nothing to choose about it.
    function test_aDevSessionHasNoTrash() {
        test.app.devSession = true;
        const win = test.open();
        verify(!findChild(win, "settingsOldTrash").visible);
        test.close(win);
    }

    // Tab goes through every control; each has a name; Esc closes the window.
    function test_theKeyboardReachesEverything() {
        const win = test.open();
        const seen = [];
        tryVerify(() => win.activeFocusItem !== null && win.activeFocusItem.objectName === "settingsStart", 2000, "the first control has the keyboard");
        for (let i = 0; i < 12; i++) {
            const item = win.activeFocusItem;
            verify(item.Accessible.name !== "", item.objectName);
            seen.push(item.objectName);
            keyClick(Qt.Key_Tab);
        }
        compare(seen, ["settingsStart", "settingsPlace", "settingsSearch", "settingsExtension", "settingsArchives", "settingsGit", "settingsOldTrash", "settingsPlace0", "settingsPlace1", "settingsPlace2", "settingsPlace3", "settingsPlace4"]);
        const closed = createTemporaryObject(spyComponent, test, {target: win, signalName: "closing"});
        keyClick(Qt.Key_Escape);
        compare(closed.count, 1);
        wait(0);
    }

    Component {
        id: spyComponent
        SignalSpy {}
    }
}
