pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/preview/qml"
import "../../apps/preview/qml/Crop.js" as Crop

// What is done with the picture shown in the Viewer (docs/specs/preview.md P20 and P21; audit of 2026-12-26, A5-46, A11-48, A8-29,
// S2-09): the crop's rectangle and its keys, the copy's sheet, the Trash and the next file, the turn, the menu with the keyboard, the
// displays kept on; and a PDF protected by a password, its search and its arrows (A5-47, A5-45). The files themselves are the
// backend's (tests/unit/preview/tst_previewapp.cpp).
TestCase {
    id: testCase
    name: "PreviewEdit"
    width: 900
    height: 700
    visible: true
    when: windowShown

    Component {
        id: backendComponent
        QtObject {
            property var files: []
            property var errors: []
            property bool glance: false
            property bool browsing: true
            property bool listing: false
            property int startIndex: 0
            property bool dark: false
            property bool reduceMotion: true
            property bool increaseContrast: false
            property real textScale: 1
            property string accentColor: "multicolor"
            property string accentHighlight: "automatic"
            property string shortcutStyle: "pc"
            property string titlebarDoubleClick: "zoom"
            property bool canMinimize: true
            property var calls: []
            property bool rotatable: true
            property bool trashResult: true
            signal copied
            signal rotated(string path, string error)
            signal saved(string name, int index)
            signal actionFailed(string what, string name)
            function record(call) {
                calls = calls.concat([call]);
            }
            function inspect(i) {
                const f = files[i];
                return Object.assign({ok: true, kind: f.kind, name: f.name, url: f.url, token: i, width: 1000, height: 500, frames: 1, animated: false, size: "1 MB", type: "", modified: "", folder: "/x"}, f.info ?? {});
            }
            function trashFile(i) {
                record(["trash", files[i].name]);
                if (trashResult)
                    files = files.filter((f, n) => n !== i);
                return trashResult;
            }
            function canRotateFile(i) {
                return rotatable;
            }
            function rotateFile(i, clockwise) {
                record(["rotate", clockwise]);
            }
            function copyImage(i, turns) {
                record(["copy", i, turns]);
            }
            function copyText(text, concealed) {
                record(["copyText", text]);
            }
            function imageFormats() {
                return ["jpeg", "png"];
            }
            function saveCopy(i, options) {
                record(["save", i, options]);
            }
            function joseReads(i) {
                return files[i].name.endsWith(".txt");
            }
            function askJose(i, selected) {
                record(["José", files[i].name, selected]);
            }
            function localSendAvailable() {
                return false;
            }
            function keepAwake(window, on) {
                record(["awake", on]);
            }
        }
    }
    Component {
        id: viewerComponent
        Viewer {
            globalMenu: false
        }
    }

    function open(files) {
        // Not a temporary object: the window reads it until it is gone itself.
        const backend = backendComponent.createObject(testCase, {files: files});
        const win = createTemporaryObject(viewerComponent, testCase, {backend: backend});
        verify(win);
        win.requestActivate();
        tryVerify(() => win.view !== null, 3000);
        tryVerify(() => win.active, 2000);
        return {backend: backend, win: win};
    }
    function pictures(n) {
        const out = [];
        for (let i = 0; i < n; i++)
            out.push({name: "p" + i + ".jpg", path: "/x/p" + i + ".jpg", url: "file:///x/p" + i + ".jpg", kind: "image", token: i});
        return out;
    }
    function find(item, name) {
        if (!item)
            return null;
        if (item.objectName === name)
            return item;
        for (const kid of item.children || []) {
            const found = find(kid, name);
            if (found)
                return found;
        }
        return item.contentItem && item.contentItem !== item ? find(item.contentItem, name) : null;
    }

    // Ask José… (docs/specs/jose.md section 7): about the text that is selected, else about the file when she can read it.
    function test_askJose() {
        const picture = open(pictures(1));
        verify(!picture.win.canAskJose, "a picture holds no text of its own");
        const text = open([{name: "a.txt", path: "/x/a.txt", url: "file:///x/a.txt", kind: "text", token: 0, info: {text: "one two", length: 7, truncated: false}}]);
        tryVerify(() => text.win.canAskJose);
        text.win.askJose();
        text.win.view.selectAll();
        text.win.askJose();
        compare(text.backend.calls.filter(c => c[0] === "José"), [["José", "a.txt", ""], ["José", "a.txt", "one two"]]);
    }

    function test_cropRectangle() {
        compare(Crop.start(1000, 500), {x: 100, y: 50, w: 800, h: 400});
        const r = {x: 100, y: 100, w: 200, h: 100};
        compare(Crop.partAt(r, 200, 150, 10), "in");
        compare(Crop.partAt(r, 100, 100, 10), "tl");
        compare(Crop.partAt(r, 305, 150, 10), "r");
        compare(Crop.partAt(r, 400, 150, 10), "", "outside: another one starts");
        compare(Crop.pulled(r, "in", 5000, -5000, 1000, 500), {x: 800, y: 0, w: 200, h: 100}, "it stays inside the picture");
        compare(Crop.pulled(r, "br", 50, 20, 1000, 500), {x: 100, y: 100, w: 250, h: 120});
        compare(Crop.pulled(r, "l", 5000, 0, 1000, 500), {x: 299, y: 100, w: 1, h: 100}, "never inside out");
        compare(Crop.between(50.4, 60.2, 10, 20, 1000, 500), {x: 10, y: 20, w: 41, h: 41});
        compare(Crop.between(-5, -5, 5000, 5000, 1000, 500), {x: 0, y: 0, w: 1000, h: 500});
        compare(Crop.keyed(r, 1, 0, false, 1000, 500), {x: 101, y: 100, w: 200, h: 100});
        compare(Crop.keyed(r, 0, 10, true, 1000, 500), {x: 100, y: 100, w: 200, h: 110});
        compare(Crop.heightFor(500, 1000, 500), 250);
        compare(Crop.formatOf("a.JPG", ["jpeg", "png"]), "jpeg");
        compare(Crop.formatOf("a.tiff", ["jpeg", "png"]), "png");
    }

    // With the keyboard from beginning to end: Ctrl+K, the arrows, Return, the sheet.
    function test_cropAndSaveACopyWithTheKeyboard() {
        const t = open(pictures(2));
        keyClick(Qt.Key_K, Qt.ControlModifier);
        tryVerify(() => t.win.view.cropping && t.win.view.cropPart !== null, 1000);
        compare(t.win.view.cropPart, {x: 100, y: 50, w: 800, h: 400});
        verify(find(t.win.contentItem, "cropBar").visible, "its two answers for the pointer");
        keyClick(Qt.Key_Right, Qt.ControlModifier);
        keyClick(Qt.Key_Left, Qt.ShiftModifier);
        compare(t.win.view.cropPart, {x: 110, y: 50, w: 799, h: 400});
        compare(t.win.current, 0, "the arrows are the crop's, not the next picture");
        keyClick(Qt.Key_Return);
        const sheet = find(t.win.contentItem, "saveCopySheet");
        verify(sheet.shown);
        verify(sheet.title.indexOf("this part of “p0.jpg”") >= 0, sheet.title);
        compare(sheet.format, "jpeg", "the picture's own format");
        const width = find(sheet, "copyWidth");
        compare(width.value, 799);
        compare(width.to, 799, "never more pixels than there are");
        width.value = 400;
        compare(find(sheet, "copyHeight").text, "× 200 pixels");
        sheet.accepted();
        sheet.close();
        compare(t.backend.calls[t.backend.calls.length - 1], ["save", 0, {turns: 0, x: 110, y: 50, w: 799, h: 400, width: 400, format: "jpeg"}]);
        verify(!t.win.view.cropping);
        // The copy is in the list, after the picture: it is shown, and said.
        t.backend.files = pictures(3);
        t.backend.saved("p1.jpg", 1);
        compare(t.win.current, 1);
        verify(find(t.win.contentItem, "said").visible);
        // Escape goes back one step at a time: the sheet, then the crop.
        keyClick(Qt.Key_K, Qt.ControlModifier);
        tryVerify(() => t.win.view.cropping, 1000);
        keyClick(Qt.Key_Return);
        tryVerify(() => sheet.shown, 1000);
        keyClick(Qt.Key_Escape);
        tryVerify(() => !sheet.shown, 1000);
        verify(t.win.view.cropping);
        keyClick(Qt.Key_Right);
        compare(t.win.view.cropPart.x, 101, "the arrows are the crop's again");
        keyClick(Qt.Key_Escape);
        verify(!t.win.view.cropping);
        // Escape gives a crop up.
        keyClick(Qt.Key_K, Qt.ControlModifier);
        tryVerify(() => t.win.view.cropping, 1000);
        keyClick(Qt.Key_Escape);
        verify(!t.win.view.cropping);
    }

    function test_saveTheWholePictureInAnotherFormat() {
        const t = open(pictures(1));
        keyClick(Qt.Key_E, Qt.ControlModifier | Qt.ShiftModifier);
        const sheet = find(t.win.contentItem, "saveCopySheet");
        verify(sheet.shown);
        verify(sheet.message.indexOf("stays as it is") >= 0);
        find(sheet, "copyFormat").picked("png");
        sheet.accepted();
        compare(t.backend.calls[t.backend.calls.length - 1], ["save", 0, {turns: 0, width: 1000, format: "png"}]);
        sheet.close();
        // A failure keeps the picture, and says so.
        t.backend.actionFailed("save", "p0.jpg");
        const alert = find(t.win.contentItem, "failAlert");
        verify(alert.shown && alert.message.indexOf("unchanged") >= 0);
    }

    // The way one sorts photos: Delete, the next one is there.
    function test_deleteGoesOnToTheNext() {
        const t = open(pictures(3));
        t.win.current = 1;
        tryVerify(() => t.win.title === "p1.jpg", 1000);
        keyClick(Qt.Key_Delete);
        compare(t.backend.calls[t.backend.calls.length - 1], ["trash", "p1.jpg"]);
        compare(t.win.current, 1);
        tryVerify(() => t.win.title === "p2.jpg", 1000, "the view follows the list");
        keyClick(Qt.Key_Delete);
        compare(t.win.current, 0, "after the last one, the one before");
        tryVerify(() => t.win.title === "p0.jpg", 1000);
        t.backend.trashResult = false;
        keyClick(Qt.Key_Delete);
        compare(t.win.fileCount, 1, "kept when the Trash refuses it");
        t.backend.trashResult = true;
        keyClick(Qt.Key_Delete);
        tryVerify(() => !t.win.visible, 1000, "none left: the window closes");
    }

    // Rotate means what it means in Files: the file. Where it cannot, the view alone turns, and says so.
    function test_aTurnIsTheFiles() {
        const t = open(pictures(1));
        keyClick(Qt.Key_R, Qt.ControlModifier);
        compare(t.backend.calls[t.backend.calls.length - 1], ["rotate", true]);
        compare(t.win.view.turns, 1, "at once on the screen");
        compare(t.win.view.ownTurns, 0);
        const note = find(t.win.contentItem, "contentNote");
        verify(!note.visible);
        keyClick(Qt.Key_C, Qt.ControlModifier);
        compare(t.backend.calls[t.backend.calls.length - 1], ["copy", 0, 0], "the file has the turn: nothing to add");
        t.backend.rotatable = false;
        keyClick(Qt.Key_L, Qt.ControlModifier);
        compare(t.win.view.ownTurns, 3);
        tryVerify(() => note.visible, 1000);
        keyClick(Qt.Key_C, Qt.ControlModifier);
        compare(t.backend.calls[t.backend.calls.length - 1], ["copy", 0, 3], "copied as it is seen");
    }

    function test_theMenuWithTheKeyboard() {
        const t = open(pictures(1));
        keyClick(Qt.Key_F10, Qt.ShiftModifier);
        const menu = findChild(t.win.view, "textMenu");
        tryVerify(() => menu.opened, 1000);
        compare(menu.items.map(i => i.id ?? "-"), ["copyImage", "-", "crop", "saveCopy", "-", "wallpaper"]);
        menu.close();
    }

    // The displays stay on for a slideshow that runs, and for nothing else.
    function test_aSlideshowKeepsTheDisplaysOn() {
        const t = open(pictures(3));
        const awake = () => t.backend.calls.filter(c => c[0] === "awake").map(c => c[1]);
        compare(awake(), []);
        t.win.toggleSlideshow();
        compare(awake(), [true]);
        t.win.slideshowPaused = true;
        compare(awake(), [true, false]);
        t.win.slideshowPaused = false;
        t.win.endSlideshow();
        compare(awake(), [true, false, true, false]);
    }

    function pdf(name) {
        return [{name: name, path: "/x/" + name, url: Qt.resolvedUrl("../fixtures/print/" + name), kind: "pdf"}];
    }

    // A protected document asks for its password, says when it is not the one, and opens; it is not sent to the print sheet, which has
    // no password to open it with.
    function test_aProtectedPdfAsksForItsPassword() {
        const t = open(pdf("protected.pdf"));
        const form = find(t.win.view, "passwordForm");
        tryVerify(() => form.visible, 5000);
        const field = find(form, "passwordField");
        tryVerify(() => field.activeFocus, 1000);
        for (const c of ["n", "o"])
            keyClick(c);
        keyClick(Qt.Key_Return);
        const refused = find(form, "passwordRefused");
        tryVerify(() => form.visible && refused.visible, 5000);
        for (const c of "sesame")
            keyClick(c);
        mouseClick(find(form, "passwordOpen"));
        tryVerify(() => !form.visible && t.win.view.pageCount === 2, 5000, "it opens");
        verify(!t.win.canPrint);
    }

    function test_searchInAPdf() {
        const t = open(pdf("three-pages-of-text.pdf"));
        const view = t.win.view;
        tryVerify(() => view.canSearch && view.fitted, 5000);
        verify(view.pagesView !== null && view.marks !== null, "the parts of the page view this Qt has");
        verify(Qt.colorEqual(view.marks.currentSearchResultStrokeColor, Appearance.colors.accent), "no cyan of Qt's own");
        view.searchText = "meadow";
        tryCompare(view, "matches", 3, 5000);
        view.nextMatch();
        const first = view.matchIndex;
        verify(first >= 0);
        for (const step of [1, 2, 0]) {
            view.nextMatch();
            compare(view.matchIndex, (first + step) % 3, "round to the first");
        }
        view.previousMatch();
        compare(view.matchIndex, (first + 2) % 3);
        // The word stands with what is around it: neither on the first line nor on the last.
        compare(view.currentPage, view.matchIndex);
        tryVerify(() => view.pagesView.itemAtCell(Qt.point(0, view.matchIndex)) !== null, 2000);
        const at = () => {
            const page = view.pagesView.itemAtCell(Qt.point(0, view.matchIndex));
            return page ? page.y + (25 * 24 + 42) / 842 * page.height - view.pagesView.contentY : -1;
        };
        tryVerify(() => at() > view.height / 5 && at() < view.height * 4 / 5, 15000, "the word at " + at() + " of " + view.height);
        view.searchText = "zebra";
        tryCompare(view, "matches", 0, 5000);
        compare(view.matchIndex, -1);
    }

    // Down scrolls while something is left; Page Down turns the page.
    function test_theArrowsScrollAPdf() {
        const t = open(pdf("three-pages-of-text.pdf"));
        const view = t.win.view;
        tryVerify(() => view.canZoom && view.pagesView !== null, 5000);
        tryVerify(() => view.pagesView.contentHeight > view.height, 5000, "fitted to the width: taller than the view");
        view.forceActiveFocus();
        const y = view.pagesView.contentY;
        keyClick(Qt.Key_Down);
        const step = view.pagesView.contentY - y;
        verify(step > 0 && step < view.height / 2, "a few lines, not a page: " + step);
        compare(view.currentPage, 0);
        keyClick(Qt.Key_Up);
        compare(view.pagesView.contentY, y);
        keyClick(Qt.Key_PageDown);
        tryVerify(() => view.currentPage === 1, 2000);
    }
}
