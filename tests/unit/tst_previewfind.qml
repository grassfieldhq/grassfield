pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../../apps/preview/qml"

// Find in a text (apps/preview/qml/TextView.qml; docs/specs/preview.md P5; audit of 2026-12-24): Ctrl+F opened nothing in a text
// file. The places are found whatever their case, the one shown is selected and on screen, next and previous go round, a long
// text in pieces and a rendered Markdown document are searched too, and nothing typed is read as a pattern. The window's field
// (Viewer.qml) says "2 of 3", and Escape closes it.
TestCase {
    id: test
    name: "PreviewFind"
    width: 500
    height: 300
    visible: true
    when: windowShown

    Component {
        id: viewComponent
        TextView {
            width: 480
            height: 200
        }
    }

    function makeView(info: var): var {
        const view = createTemporaryObject(viewComponent, test, {info: info});
        verify(view !== null);
        waitForRendering(view);
        return view;
    }

    function lines(count: int, special: var): string {
        const out = [];
        for (let i = 0; i < count; i++)
            out.push(special[i] !== undefined ? special[i] : "line " + i);
        return out.join("\n") + "\n";
    }

    function test_findsShowsAndGoesRound(): void {
        const v = test.makeView({ok: true, kind: "text", name: "a.txt", text: test.lines(300, {2: "a Meadow", 200: "the meadow again", 250: "MEADOW"})});
        verify(v.canSearch);
        compare(v.matches, 0);
        v.searchText = "meadow";
        tryCompare(v, "matches", 3, 2000);
        compare(v.matchIndex, 0);
        compare(v.edit.selectedText, "Meadow");
        verify(v.canCopy, "the place shown can be copied");
        const flick = v.edit.parent.parent;
        compare(flick.contentY, 0);
        v.nextMatch();
        compare(v.matchIndex, 1);
        compare(v.edit.selectedText, "meadow");
        const y = v.edit.positionToRectangle(v.edit.selectionStart).y + v.edit.y;
        verify(y >= flick.contentY && y <= flick.contentY + flick.height, "scrolled to it");
        v.nextMatch();
        compare(v.edit.selectedText, "MEADOW");
        v.nextMatch();
        compare(v.matchIndex, 0, "round to the first");
        v.previousMatch();
        compare(v.matchIndex, 2, "and back to the last");
        // Typing on narrows down from the place shown.
        v.searchText = "meadow a";
        tryCompare(v, "matches", 1, 2000);
        compare(v.edit.selectedText, "meadow a");
        v.searchText = "nothing like it";
        tryCompare(v, "matches", 0, 2000);
        compare(v.matchIndex, -1);
        v.nextMatch();
        compare(v.matchIndex, -1);
    }

    function test_whatIsTypedIsNoPattern(): void {
        const v = test.makeView({ok: true, kind: "text", name: "a.c", text: "f(a) = a.b*c [x] \\n $1 a+b\nfab\n"});
        for (const typed of ["f(a)", "a.b*c", "[x]", "\\n", "$1", "a+b", "("]) {
            v.searchText = typed;
            tryVerify(() => v.edit.selectedText === typed, 2000, typed);
        }
        v.searchText = ".";
        tryCompare(v, "matches", 1, 2000);
    }

    function test_aLongTextInPieces(): void {
        const chunks = [];
        for (let i = 0; i < 30; i++)
            chunks.push(test.lines(40, i === 20 ? {5: "Needle"} : {}));
        const v = test.makeView({ok: true, kind: "text", name: "big.log", text: chunks.join(""), chunks: chunks});
        verify(v.chunked);
        v.searchText = "needle";
        tryCompare(v, "matches", 1, 2000);
        compare(v.selectedChunk, 20);
        compare(v.chunkSelection, "Needle", "selected in its piece, for Copy");
        v.searchText = "line 1";
        tryVerify(() => v.matches > 30, 2000);
        const first = v.matchIndex;
        v.nextMatch();
        compare(v.matchIndex, first + 1);
    }

    function test_aRenderedDocument(): void {
        const v = test.makeView({ok: true, kind: "text", name: "a.md", markdown: true, text: "# Title\n\nSome **bold** word\n", html: "<h1>Title</h1><p>Some <b>bold</b> word</p>"});
        verify(v.rendered);
        v.searchText = "bold word";
        tryCompare(v, "matches", 1, 2000);
        compare(v.edit.selectedText, "bold word", "found as it is shown");
        v.showSource = true;
        tryCompare(v, "matches", 0, 2000);
    }

    // In the window: Ctrl+F opens the field, its count names the place, Return and Shift+Return move, Escape closes it.
    QtObject {
        id: backendItem
        property var files: [{name: "notes.txt", path: "/x/notes.txt", url: "file:///x/notes.txt", kind: "text"}]
        property var errors: []
        property bool glance: false
        property bool browsing: false
        property int startIndex: 0
        property bool dark: false
        property bool reduceMotion: true
        property bool increaseContrast: false
        property real textScale: 1
        property string accentColor: "multicolor"
        property string accentHighlight: "pink"
        property string shortcutStyle: "pc"
        property string titlebarDoubleClick: "zoom"
        property bool canMinimize: true
        function inspect(i) {
            return {ok: true, kind: "text", name: "notes.txt", url: "file:///x/notes.txt", text: "one\ntwo\nOne\n", size: "12 bytes", type: "Text", modified: "today", folder: "/x"};
        }
    }

    Component {
        id: viewerComponent
        Viewer {
            backend: backendItem
            globalMenu: false
        }
    }

    function texts(item: var): var {
        let out = item.visible && typeof item.text === "string" ? [item.text] : [];
        for (let i = 0; i < item.children.length; i++) {
            if (item.children[i].visible)
                out = out.concat(test.texts(item.children[i]));
        }
        return out;
    }

    function test_theWindowsField(): void {
        const win = createTemporaryObject(viewerComponent, test);
        verify(win !== null);
        win.requestActivate();
        tryVerify(() => win.active, 2000);
        tryVerify(() => win.view && win.view.canSearch, 2000);
        wait(50);
        keyClick(Qt.Key_F, Qt.ControlModifier);
        verify(win.searchOpen);
        for (const c of "one")
            keyClick(c);
        tryVerify(() => test.texts(win.contentItem).indexOf("1 of 2") >= 0, 2000, "1 of 2");
        keyClick(Qt.Key_Return);
        tryVerify(() => test.texts(win.contentItem).indexOf("2 of 2") >= 0, 2000, "Return: the next one");
        compare(win.view.edit.selectedText, "One");
        keyClick(Qt.Key_Return, Qt.ShiftModifier);
        compare(win.view.matchIndex, 0, "Shift+Return: the one before");
        keyClick(Qt.Key_Escape);
        verify(!win.searchOpen);
        tryCompare(win.view, "matches", 0, 2000);
    }

    // It opens on a passage José cites (docs/specs/jose.md section 10): its first words in the field, found where the passage is.
    Component {
        id: citedComponent
        Viewer {
            id: cited
            property var given: ({})
            globalMenu: false
            backend: QtObject {
                property var files: [cited.given.info]
                property var errors: []
                property bool glance: false
                property bool browsing: false
                property int startIndex: 0
                property int startPage: cited.given.page
                property string passage: cited.given.passage
                property bool dark: false
                property bool reduceMotion: true
                property bool increaseContrast: false
                property real textScale: 1
                property string accentColor: "multicolor"
                property string accentHighlight: "pink"
                property string shortcutStyle: "pc"
                property string titlebarDoubleClick: "zoom"
                property bool canMinimize: true
                function inspect(i) {
                    return cited.given.info;
                }
            }
        }
    }
    function opened(info: var, page: int, passage: string): var {
        const win = createTemporaryObject(citedComponent, test, {given: {info: info, page: page, passage: passage}});
        tryVerify(() => win.view && win.view.canSearch, 5000);
        return win;
    }

    function test_opensOnAPassageOfAText(): void {
        const info = {ok: true, kind: "text", name: "notes.txt", path: "/x/notes.txt", url: "file:///x/notes.txt", text: test.lines(300, {200: "The deposit is given back", 201: "in two months after the keys"}), size: "1 kB", type: "Text", modified: "today", folder: "/x"};
        const win = opened(info, 0, "The deposit is given back\nin two months after the keys");
        tryCompare(win, "searchOpen", true, 2000);
        tryVerify(() => win.passage.length === 0, 5000);
        compare(win.view.edit.selectedText, "The deposit is given", "the words of its first line, however long the passage is");
        verify(win.view.matches === 1);
    }

    function test_opensOnAPassageOfAPdf(): void {
        const url = String(Qt.resolvedUrl("../fixtures/preview/lease.pdf"));
        const info = {ok: true, kind: "pdf", name: "lease.pdf", path: url.slice(7), url: url, size: "18 kB", type: "PDF", modified: "today", folder: "/x"};
        const win = opened(info, 3, "Article 7. The deposit is given back in the two months that follow the return of the keys, without what is still owed");
        tryVerify(() => win.passage.length === 0, 8000);
        verify(win.searchOpen, "found: the field says which words");
        tryVerify(() => win.view.currentPage === 2, 3000, "its page: " + win.view.currentPage);
        compare(win.view.matches, 1);
        compare(win.view.matchIndex, 0);
    }

    // Words that are not in the document (another version of it) leave it as it opens.
    function test_aPassageThatIsNotThere(): void {
        const url = String(Qt.resolvedUrl("../fixtures/preview/lease.pdf"));
        const win = opened({ok: true, kind: "pdf", name: "lease.pdf", path: url.slice(7), url: url, size: "18 kB", type: "PDF", modified: "today", folder: "/x"}, 2, "nothing like this is written anywhere in it");
        tryVerify(() => win.passage.length === 0, 8000);
        verify(!win.searchOpen);
        compare(win.view.matches, 0);
        tryVerify(() => win.view.currentPage === 1, 3000);
    }
}
