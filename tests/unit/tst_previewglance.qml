import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/preview/qml"

// Owner report on 1.0.0-rc9: "the Preview window cannot be moved". The Glance (the quick look panel) had no title bar of its
// own that moved it: the window rule gf-glance draws no compositor titlebar on it, and its header started no move. Its header
// is now the apps' toolbar: a drag on its empty space starts the compositor's move (a stand-in window records it), a drag
// from a control does not, and a double-click does nothing (a panel: no zoom, no minimize). Nested: tests/visual/preview-move.sh.
TestCase {
    id: tc
    name: "PreviewGlance"
    when: glance.visible

    QtObject {
        id: backendItem
        property var files: [
            {name: "a.png", path: "/x/a.png", url: "file:///x/a.png", kind: "image"},
            {name: "b.png", path: "/x/b.png", url: "file:///x/b.png", kind: "image"}
        ]
        property var errors: []
        property bool glance: true
        property bool browsing: false
        property int startIndex: 0
        // Files asks for an item of the list (ADR-0084), and what this Glance said it shows.
        signal asked(int index)
        property var looks: []
        function look(i) {
            looks = looks.concat([i]);
        }
        property bool dark: false
        property bool reduceMotion: true
        property bool increaseContrast: false
        property real textScale: 1
        property string accentColor: "multicolor"
        property string accentHighlight: "blue"
        property string shortcutStyle: "pc"
        property string titlebarDoubleClick: "zoom"
        property bool canMinimize: true
        property bool textInImages: false
        // Items whose content cannot show (R-6.13.5): the backend's words for a document, a folder and a program.
        property var cards: ({})
        property var calls: []
        property bool started: true
        signal weighed(int request, string text, bool complete)
        function applicationFor(type) {
            return type === "application/vnd.ms-excel" ? "Calc" : "";
        }
        function folderStyle(token) {
            return {color: "", glyph: ""};
        }
        function requestWeight(i) {
            calls.push("weigh");
            return 7;
        }
        function cancelWeigh() {
            calls.push("cancel");
        }
        function openItem(i, action) {
            calls.push(action + " " + i);
            return started;
        }
        function inspect(i) {
            if (cards[files[i].name])
                return Object.assign({ok: false, name: files[i].name, token: i, icon: ""}, cards[files[i].name]);
            return {ok: true, kind: "image", name: files[i].name, url: files[i].url, width: 1200, height: 800, frames: 1, animated: false};
        }
        function inspectFirst() {
            return inspect(0);
        }
        function openInPreview(i) {
            calls.push("viewer " + i);
        }
        // The pages of an office document (ADR-0085).
        property int pagesAsked: 0
        signal pagesReady(int request, string pages, string error)
        function requestPages(i) {
            calls.push("pages " + i);
            return ++pagesAsked;
        }
        function cancelPages() {
            calls.push("no pages");
        }
        // An item that is not on this computer: its copy is asked for, and what is new of it is said (ADR-0084).
        signal awayChanged(int index)
        signal firstArrived()
        function fetch(i) {
            calls.push("get " + i);
        }
        // What an archive holds (ADR-0089).
        property int contentsAsked: 0
        signal contentsReady(int request, var contents, string error)
        function requestContents(i) {
            calls.push("contents " + i);
            return ++contentsAsked;
        }
        function cancelContents() {
            calls.push("no contents");
        }
    }

    // Stand-in for the window the header acts on: the calls a drag or a double-click makes.
    QtObject {
        id: standIn
        property int visibility: 2
        property bool active: true
        property var calls: []
        function startSystemMove() {
            calls.push("move");
        }
        function showMaximized() {
            calls.push("maximize");
        }
        function showNormal() {
            calls.push("normal");
        }
        function showMinimized() {
            calls.push("minimize");
        }
        function showFullScreen() {
            calls.push("fullscreen");
        }
        function close() {
            calls.push("close");
        }
    }

    Glance {
        id: glance
        backend: backendItem
    }

    function header(): var {
        const h = findChild(glance.contentItem, "glanceHeader");
        verify(h !== null, "the Glance header");
        return h;
    }

    function test_theHeaderIsTheWindowsTitleBar() {
        const h = header();
        compare(h.window, glance, "the header moves its own window");
        compare(h.height, Tokens.previewGlanceHeaderHeight);
        compare(h.width, glance.width);
        verify(!h.controls.visible, "no lights on the panel: its close glyph is its own");
    }

    function test_aDragOnTheHeaderMovesTheWindow() {
        const h = header();
        h.window = standIn;
        standIn.calls = [];
        // The middle of the header, on the file name (text takes no press).
        mouseDrag(h, h.width / 2, h.height / 2, 200, 100);
        verify(standIn.calls.indexOf("move") >= 0, "a drag on the header moves the window: " + standIn.calls.join(","));
        h.window = glance;
    }

    function test_aDragFromAControlDoesNotMoveTheWindow() {
        const h = header();
        h.window = standIn;
        standIn.calls = [];
        // The "Open with Preview" button at the right end of the header.
        const button = findChild(h, "glanceOpenButton");
        verify(button !== null && button.visible);
        const p = h.mapFromItem(button, button.width / 2, button.height / 2);
        mouseDrag(h, p.x, p.y, -200, 100);
        compare(standIn.calls.indexOf("move"), -1, "a drag from the button: " + standIn.calls.join(","));
        h.window = glance;
    }

    function show(name: string, card: var): void {
        const cards = {};
        if (card)
            cards[name] = card;
        backendItem.cards = cards;
        backendItem.calls = [];
        backendItem.started = true;
        backendItem.files = [{name: "a.png", path: "/x/a.png", url: "file:///x/a.png", kind: "image"}, {name: name, path: "/x/" + name, url: "file:///x/" + name, kind: card ? card.kind : "image"}];
        glance.current = 0;
        glance.current = 1;
        // The keys go to this window, not to the test's own.
        glance.requestActivate();
        tryVerify(() => glance.contentItem.activeFocus);
    }

    function cardOf(): var {
        return findChild(glance.contentItem, "contentCard").item;
    }

    // R-6.13.5: no dead end. A document Glance cannot show says what it is, and the button carries the name of what opens it.
    function test_aDocumentWithoutAPreviewNamesItsApplication() {
        show("budget.xls", {kind: "unsupported", type: "Excel spreadsheet", weight: "24 KB", changed: "Today", action: "open", mimeType: "application/vnd.ms-excel", error: "There is no preview for this kind of file."});
        const button = findChild(header(), "glanceOpenButton");
        const card = cardOf();
        verify(card !== null);
        compare(button.text, "Open with Calc");
        compare(findChild(card, "cardName").text, "budget.xls");
        compare(findChild(card, "cardKind").text, "Excel spreadsheet · 24 KB");
        compare(findChild(card, "cardNote").text, "There is no preview for this kind of file.");
        verify(!findChild(card, "cardOpenButton").visible, "the header has the button");
        compare(card.Accessible.name, "budget.xls, Excel spreadsheet, 24 KB, Modified: Today, There is no preview for this kind of file.");
        // Files does not start: said, and the Glance stays.
        backendItem.started = false;
        verify(!card.open());
        compare(backendItem.calls, ["open 1"]);
        compare(findChild(card, "cardNote").text, "Files could not be started.");
    }

    function test_whatNoApplicationOpensIsShownInFiles_data() {
        return [
            {tag: "no application", card: {kind: "unsupported", action: "open", mimeType: "application/x-odd"}, text: "Show in Files", call: "show 1"},
            {tag: "program", card: {kind: "unsupported", action: "show", mimeType: ""}, text: "Show in Files", call: "show 1"},
            {tag: "archive", card: {kind: "unsupported", action: "open", mimeType: ""}, text: "Open with Files", call: "open 1"},
            {tag: "folder", card: {kind: "folder", action: "folder", mimeType: "", items: 0, first: []}, text: "Open in Files", call: "folder 1"},
            {tag: "in the Trash", card: {kind: "unsupported", action: "", mimeType: ""}, text: "", call: ""}
        ];
    }

    function test_whatNoApplicationOpensIsShownInFiles(data) {
        show("item", data.card);
        const button = findChild(header(), "glanceOpenButton");
        compare(button.text, data.text);
        compare(button.visible, data.text !== "");
        backendItem.calls = [];
        compare(cardOf().open(), data.call !== "");
        compare(backendItem.calls, data.call === "" ? [] : [data.call]);
    }

    readonly property var workbook: ({kind: "office", office: true, mostPages: 50, action: "open", mimeType: "application/vnd.ms-excel", type: "Workbook", size: 2048})

    // ADR-0085: the card at once, with a line and its words, then the pages in its place; it still opens with its own application.
    function test_anOfficeDocumentGetsItsPages() {
        show("budget.xls", workbook);
        const button = findChild(header(), "glanceOpenButton");
        tryVerify(() => findChild(glance.contentItem, "cardProgress") !== null);
        const line = findChild(glance.contentItem, "cardProgress");
        verify(line.visible && line.indeterminate, "a line while the pages are made");
        verify(line.accessibleName !== "", "and its words");
        compare(findChild(cardOf(), "cardNote").text, "Preparing the pages…");
        compare(button.text, "Open with Calc");
        compare(backendItem.calls.filter(c => c === "pages 1").length, 1, backendItem.calls.join(","));

        // The answer to an earlier item changes nothing.
        backendItem.pagesReady(backendItem.pagesAsked - 1, "file:///x/other.pdf", "");
        verify(line.visible);

        backendItem.pagesReady(backendItem.pagesAsked, "file:///x/none.pdf", "");
        tryVerify(() => cardOf() === null);
        verify(String(findChild(glance.contentItem, "contentLoader").source).endsWith("PdfView.qml"));
        compare(button.text, "Open with Calc", "its pages are a look: it is written with its application");
        backendItem.calls = [];
        button.clicked();
        compare(backendItem.calls.join(","), "open 1");
    }

    function test_anOfficeDocumentWithoutPagesSaysWhy() {
        show("budget.xls", workbook);
        tryVerify(() => findChild(glance.contentItem, "cardProgress") !== null);
        backendItem.pagesReady(backendItem.pagesAsked, "", "This document takes too long to show.");
        compare(findChild(cardOf(), "cardNote").text, "This document takes too long to show.");
        verify(!findChild(glance.contentItem, "cardProgress").visible, "nothing is on its way");
        compare(findChild(header(), "glanceOpenButton").text, "Open with Calc");
        compare(backendItem.calls.filter(c => c === "pages 1").length, 1, "asked once");
    }

    function test_anOfficeDocumentThatCannotShowAsksForNothing() {
        show("budget.xls", {kind: "office", action: "open", mimeType: "application/vnd.ms-excel", type: "Workbook", size: 2048, error: "LibreOffice is not installed."});
        tryVerify(() => cardOf() !== null);
        compare(findChild(cardOf(), "cardNote").text, "LibreOffice is not installed.");
        compare(backendItem.calls.filter(c => c.startsWith("pages")).length, 0);
    }

    // Leaving stops the reading: a document nobody looks at is not read.
    function test_leavingAnOfficeDocumentStopsIt() {
        show("budget.xls", workbook);
        tryVerify(() => findChild(glance.contentItem, "cardProgress") !== null);
        backendItem.calls = [];
        glance.current = 0;
        tryVerify(() => backendItem.calls.includes("no pages"));
    }

    readonly property var archive: ({kind: "archive", archive: true, action: "open", mimeType: "", type: "Zip archive", weight: "4 MB"})

    // ADR-0089: the card with a line, then what the archive holds in its place; Files opens it.
    function test_anArchiveShowsWhatItHolds() {
        show("Trip.zip", archive);
        const button = findChild(header(), "glanceOpenButton");
        tryVerify(() => findChild(glance.contentItem, "cardProgress") !== null);
        verify(findChild(glance.contentItem, "cardProgress").visible);
        compare(findChild(cardOf(), "cardNote").text, "Reading the archive…");
        compare(button.text, "Open with Files");
        backendItem.contentsReady(backendItem.contentsAsked - 1, {rows: []}, "");
        verify(cardOf() !== null, "the answer to an earlier item changes nothing");

        const rows = [{name: "Trip", depth: 0, folder: true, size: "", icon: ""}, {name: "a.jpg", depth: 1, folder: false, size: "2 KB", icon: ""}];
        backendItem.contentsReady(backendItem.contentsAsked, {rows: rows, files: 1, folders: 1, weight: "2 KB", more: 0, left: ""}, "");
        tryVerify(() => cardOf() === null);
        tryVerify(() => findChild(glance.contentItem, "archiveItems") !== null);
        const list = findChild(glance.contentItem, "archiveItems");
        tryCompare(list, "count", 2);
        compare(findChild(list, "archiveSummary").text, "1 file · 1 folder · 2 KB when expanded");
        tryVerify(() => list.itemAtIndex(1) !== null);
        compare(list.itemAtIndex(0).Accessible.name, "Trip, folder");
        compare(list.itemAtIndex(1).Accessible.name, "a.jpg, 2 KB");
        compare(findChild(list, "archiveRest").text, "");
        compare(button.text, "Open with Files");
        backendItem.calls = [];
        button.clicked();
        compare(backendItem.calls.join(","), "open 1");
    }

    function test_whatIsMissingFromAnArchiveIsSaid_data() {
        return [
            {tag: "one row more", more: 1, left: "", text: "And 1 more item"},
            {tag: "rows more", more: 12, left: "", text: "And 12 more items"},
            {tag: "too long to read", more: 3, left: "more", text: "This archive holds more: only its beginning was read."},
            {tag: "damaged", more: 0, left: "broken", text: "The rest of this archive can’t be read: it may be damaged."}
        ];
    }

    // The keys go through a long list, to its end and back.
    function test_whatIsMissingFromAnArchiveIsSaid(data) {
        show("Trip.zip", archive);
        tryVerify(() => findChild(glance.contentItem, "cardProgress") !== null);
        const rows = [];
        for (let i = 0; i < 100; i++)
            rows.push({name: "f" + i, depth: 0, folder: false, size: "1 KB", icon: ""});
        backendItem.contentsReady(backendItem.contentsAsked, {rows: rows, files: 100, folders: 0, weight: "100 KB", more: data.more, left: data.left}, "");
        tryVerify(() => findChild(glance.contentItem, "archiveItems") !== null);
        const list = findChild(glance.contentItem, "archiveItems");
        tryCompare(list, "count", 100);
        compare(findChild(list, "archiveSummary").text, "100 files · 100 KB when expanded");
        compare(findChild(list, "archiveRest").text, data.text);
        verify(list.activeFocus, "it has the keyboard as soon as it shows");
        const top = list.contentY;
        keyClick(Qt.Key_Down);
        verify(list.contentY > top);
        for (let i = 0; i < 40; i++)
            keyClick(Qt.Key_PageDown);
        verify(list.atYEnd);
        for (let i = 0; i < 40; i++)
            keyClick(Qt.Key_PageUp);
        compare(list.contentY, top);
    }

    function test_anArchiveThatCannotBeReadSaysWhy() {
        show("Trip.zip", archive);
        tryVerify(() => findChild(glance.contentItem, "cardProgress") !== null);
        backendItem.contentsReady(backendItem.contentsAsked, {}, "This archive is empty.");
        compare(findChild(cardOf(), "cardNote").text, "This archive is empty.");
        verify(!findChild(glance.contentItem, "cardProgress").visible);
        backendItem.calls = [];
        show("Trip.zip", archive);
        tryVerify(() => backendItem.calls.includes("contents 1"));
        glance.current = 0;
        tryVerify(() => backendItem.calls.includes("no contents"), 2000, "leaving stops the reading");
    }

    function test_aFolderSaysWhatItHolds() {
        show("Holidays", {kind: "folder", type: "Folder", action: "folder", items: 34, first: [{name: "One.png", kind: "image", token: 3, icon: ""}, {name: "Two", kind: "folder", token: 4, icon: ""}]});
        const card = cardOf();
        const size = findChild(card, "cardFolderSize");
        compare(size.text, "34 items · Calculating…");
        backendItem.weighed(3, "1 KB", true);
        compare(size.text, "34 items · Calculating…", "another folder's sum");
        backendItem.weighed(7, "1.2 GB", true);
        compare(size.text, "34 items · 1.2 GB");
        // Left before the end: the worker is told.
        show("Holidays", {kind: "folder", type: "Folder", action: "folder", items: 1, first: []});
        backendItem.weighed(7, "9 GB", false);
        compare(findChild(cardOf(), "cardFolderSize").text, "1 item · more than 9 GB");
        glance.current = 0;
        glance.current = 1;
        backendItem.calls = [];
        glance.current = 0;
        verify(backendItem.calls.indexOf("cancel") >= 0);
        compare(findChild(header(), "glanceOpenButton").text, "Open with Viewer");
    }

    function cleanup() {
        backendItem.cards = {};
        if (glance.sheetShown)
            glance.toggleSheet();
        glance.visibility = Window.Windowed;
        glance.idle = false;
    }

    function pictures(count: int): void {
        const files = [];
        for (let i = 0; i < count; i++)
            files.push({name: "p" + i + ".png", path: "/x/p" + i + ".png", url: "file:///x/p" + i + ".png", kind: i === 1 ? "folder" : "image", token: i, icon: ""});
        backendItem.files = files;
        glance.current = 0;
        glance.requestActivate();
        tryCompare(glance, "active", true);
    }

    // ADR-0084: Files' list takes the place of the one there is, and the item it asks for shows.
    function test_filesGivesTheItems() {
        pictures(3);
        backendItem.looks = [];
        glance.go(1);
        compare(backendItem.looks, [1], "its own arrows are said");
        backendItem.asked(2);
        compare(glance.current, 2);
        // The same place, another file: read again.
        backendItem.startIndex = 2;
        backendItem.files = [{name: "a.png", url: "file:///x/a.png", kind: "image"}, {name: "b.png", url: "file:///x/b.png", kind: "image"}, {name: "c.png", url: "file:///x/c.png", kind: "image"}];
        tryCompare(glance, "title", "c.png");
        backendItem.startIndex = 0;
    }

    // ADR-0084: an item that is not on this computer has its card at once; its copy is asked for, and shows once it is there.
    function test_anItemOfAnotherPlaceIsGot() {
        const known = {kind: "", away: true, type: "PNG image", weight: "2 MB", changed: "Yesterday", action: "open", mimeType: "application/vnd.ms-excel"};
        show("far.png", Object.assign({wanted: true, coming: false, progress: -1}, known));
        const card = cardOf();
        verify(card !== null);
        compare(backendItem.calls, ["get 1"]);
        compare(findChild(card, "cardKind").text, "PNG image · 2 MB");
        verify(!findChild(card, "cardProgress").visible);

        const say = more => {
            backendItem.cards = {"far.png": Object.assign({wanted: false, progress: -1}, known, more)};
            backendItem.awayChanged(1);
        };
        say({coming: true});
        compare(cardOf(), card, "the same card says what is new");
        compare(findChild(card, "cardNote").text, "Getting a copy to show…");
        const line = findChild(card, "cardProgress");
        verify(line.visible && line.indeterminate);
        say({coming: true, progress: 0.4});
        verify(!line.indeterminate);
        compare(line.value, 0.4);
        verify(card.Accessible.name.includes("Getting a copy to show…"));
        backendItem.awayChanged(0);
        compare(backendItem.calls, ["get 1"], "asked once");

        // It can't be: the reason, no line, and the button still opens the item.
        say({coming: false, error: "The server went away."});
        compare(findChild(card, "cardNote").text, "The server went away.");
        verify(!line.visible);
        verify(card.open());
        compare(backendItem.calls, ["get 1", "open 1"]);

        // It is there: its place in the list has another address.
        backendItem.cards = {};
        backendItem.startIndex = 1;
        backendItem.files = [backendItem.files[0], {name: "far.png", path: "/copies/far.png", url: "file:///copies/far.png", kind: "image"}];
        tryVerify(() => findChild(glance.contentItem, "contentLoader").active && String(findChild(glance.contentItem, "contentLoader").source).endsWith("ImageView.qml"));
        verify(cardOf() === null);
        backendItem.startIndex = 0;
    }

    function test_aFolderOfAnotherPlaceSaysWhatItHolds() {
        const known = {kind: "folder", away: true, type: "Folder", action: "folder", mimeType: ""};
        show("Photos", Object.assign({wanted: true, coming: false}, known));
        compare(backendItem.calls, ["get 1"]);
        const card = cardOf();
        backendItem.cards = {"Photos": Object.assign({wanted: false, coming: true, progress: -1}, known)};
        backendItem.awayChanged(1);
        compare(findChild(card, "cardNote").text, "Reading the folder…");
        backendItem.cards = {"Photos": Object.assign({wanted: false, coming: false, items: 3, first: [{name: "a.png", kind: "", token: -1, icon: ""}]}, known)};
        backendItem.awayChanged(1);
        compare(findChild(card, "cardFolderSize").text, "3 items", "what it weighs is not summed up there");
        compare(card.info.first.length, 1);
        verify(!backendItem.calls.includes("weigh"));
        compare(findChild(header(), "glanceOpenButton").text, "Open in Files");
    }

    // A window made for a card takes the size of what comes.
    function test_theWindowFitsWhatComes() {
        const before = Qt.size(glance.width, glance.height);
        glance.fitted = {ok: false, kind: ""};
        glance.request(Tokens.previewGlanceMinWidth, Tokens.previewGlanceMinHeight);
        backendItem.cards = {};
        backendItem.firstArrived();
        compare(glance.fitted.width, 1200);
        const fit = glance.sizeFor(glance.screen.width, glance.screen.height, glance.fitted);
        verify(fit.width > Tokens.previewGlanceMinWidth);
        tryCompare(glance, "width", fit.width);
        tryCompare(glance, "height", fit.height);
        glance.request(before.width, before.height);
    }

    // The contact sheet: every item, walked with the keys, one of them shown.
    function test_theContactSheet() {
        pictures(9);
        const button = findChild(header(), "glanceSheetButton");
        verify(button.visible);
        compare(button.Accessible.name, "Contact Sheet");
        keyClick(Qt.Key_G);
        verify(glance.sheetShown && button.checked);
        const grid = findChild(glance.contentItem, "contactSheet");
        verify(grid.activeFocus);
        compare(grid.count, 9);
        compare(grid.currentIndex, 0);
        const columns = grid.columns;
        verify(columns > 1 && columns < 9);
        keyClick(Qt.Key_Right);
        compare(grid.currentIndex, 1);
        compare(glance.current, 0, "the item behind stays until one is chosen");
        keyClick(Qt.Key_Down);
        compare(grid.currentIndex, 1 + columns);
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_Up);
        compare(grid.currentIndex, 0);
        keyClick(Qt.Key_End);
        keyClick(Qt.Key_Down);
        compare(grid.currentIndex, 8);
        compare(grid.currentItem.Accessible.name, "p8.png");
        keyClick(Qt.Key_Return);
        verify(!glance.sheetShown);
        compare(glance.current, 8);
        // A click shows the item; Esc goes back to the one that was shown.
        glance.toggleSheet();
        const sheet = findChild(glance.contentItem, "contactSheet");
        tryVerify(() => sheet.itemAtIndex(8) !== null);
        mouseClick(sheet.itemAtIndex(7));
        compare(glance.current, 7);
        glance.toggleSheet();
        keyClick(Qt.Key_Left);
        keyClick(Qt.Key_Escape);
        verify(!glance.sheetShown);
        compare(glance.current, 7);
        // One item has no sheet.
        pictures(1);
        verify(!button.visible);
        keyClick(Qt.Key_G);
        verify(!glance.sheetShown);
    }

    // Up and Down walk the items too, where the content does not scroll with them.
    function test_upAndDownWalkTheItems() {
        pictures(3);
        keyClick(Qt.Key_Down);
        compare(glance.current, 1);
        keyClick(Qt.Key_Up);
        compare(glance.current, 0);
        tryVerify(() => findChild(glance.contentItem, "contentLoader").item !== null);
        findChild(glance.contentItem, "contentLoader").item.actualSize();
        verify(!glance.upDownFree, "a picture larger than its window scrolls");
        keyClick(Qt.Key_Down);
        compare(glance.current, 0);
    }

    // A long text scrolls with the keys at once, and again after the contact sheet (R-6.13.9): it never had the keyboard.
    function test_aLongTextScrollsWithTheKeys() {
        const lines = [];
        for (let i = 0; i < 400; i++)
            lines.push("line " + i);
        show("long.txt", {ok: true, kind: "text", text: lines.join("\n")});
        const loader = findChild(glance.contentItem, "contentLoader");
        tryVerify(() => loader.item !== null && loader.item.edit !== undefined);
        tryVerify(() => loader.item.edit.height > 2 * glance.height);
        const scrolled = () => loader.item.scrolled;
        verify(!scrolled());
        keyClick(Qt.Key_Down);
        verify(scrolled());
        keyClick(Qt.Key_Up);
        verify(!scrolled());
        keyClick(Qt.Key_PageDown);
        verify(scrolled());
        keyClick(Qt.Key_PageUp);
        keyClick(Qt.Key_G);
        verify(glance.sheetShown);
        keyClick(Qt.Key_Escape);
        verify(!glance.sheetShown);
        keyClick(Qt.Key_Down);
        verify(scrolled());
        compare(glance.current, 1);
    }

    // Full screen: the content takes the screen, the header leaves once the pointer rests and comes back with it.
    function test_fullScreen() {
        pictures(2);
        const button = findChild(header(), "glanceFullScreenButton");
        compare(button.Accessible.name, "Full Screen");
        keyClick(Qt.Key_F);
        tryCompare(glance, "fullScreen", true);
        compare(button.Accessible.name, "Leave Full Screen");
        const content = findChild(glance.contentItem, "contentLoader").parent;
        tryCompare(content, "height", glance.height);
        mouseMove(glance.contentItem, glance.width / 2, glance.height / 2);
        verify(!glance.idle);
        glance.idle = true;
        tryCompare(header(), "visible", false);
        glance.wake();
        tryCompare(header(), "opacity", 1);
        verify(header().visible);
        // Esc goes back one step at a time.
        glance.toggleSheet();
        keyClick(Qt.Key_Escape);
        verify(!glance.sheetShown && glance.fullScreen);
        keyClick(Qt.Key_Escape);
        tryCompare(glance, "fullScreen", false);
        tryCompare(content, "height", glance.height - Tokens.previewGlanceHeaderHeight - Tokens.previewGlanceContentInset);
    }

    function test_aDoubleClickDoesNothing() {
        const h = header();
        h.window = standIn;
        standIn.calls = [];
        // Qt's synthetic events carry no real timestamps (TapHandler never counts two taps here, tst_windowcontrols.qml):
        // the toolbar's double-click itself, with the Glance's setting.
        h.doubleClicked();
        compare(standIn.calls.length, 0, "a panel neither zooms nor minimizes: " + standIn.calls.join(","));
        compare(h.lastDoubleClick, "none");
        h.window = glance;
    }
}
