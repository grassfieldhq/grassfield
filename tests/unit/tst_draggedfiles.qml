import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/lib/drag"
import "../../shell/lib/drag/DraggedFiles.js" as Dragged

// The files of a drag (shell/lib/drag/DraggedFiles.js, DragReader.qml, RestSpring.qml; docs/specs/dock.md "Files held over the Dock"): the list our own programs
// give, another app's list, and the portal's key, which is no path and is asked about without holding the shell.
TestCase {
    id: testCase
    name: "DraggedFiles"

    readonly property string key: "aaaa-bbbb_cccc-dddd_22"
    // The questions the portal was asked: {key, done}.
    property var asked: []

    function init(): void {
        testCase.asked = [];
    }

    // What a drag event is to the reader. `data` by format; `reads` notes what was read.
    function drag(data: var): var {
        const reads = [];
        return {reads: reads, formats: Object.keys(data), getDataAsString: f => {
                reads.push(f);
                return data[f] ?? "";
            }};
    }

    Component {
        id: readerComponent
        DragReader {
            portal: (key, done) => testCase.asked.push({key: key, done: done})
        }
    }
    Component {
        id: springComponent
        RestSpring {}
    }
    SignalSpy {
        id: sprung
        signalName: "triggered"
    }

    function test_aUriListGivesTheFilesOfThisComputer() {
        compare(Dragged.parseUriList("# comment\r\nfile:///a/b\r\nhttp://example.com/x\r\nfile://localhost/c/d\r\nfile://remote/e\r\nrelative\r\nfile:///bad%ZZ\r\n\r\n"), ["/a/b", "/c/d"]);
    }

    function test_ourOwnFormatIsReadFirst() {
        const own = testCase.drag({"text/uri-list": testCase.key, [Dragged.PORTAL_KEY]: testCase.key, [Dragged.FILES_LIST]: "file:///home/u/a.txt\r\n"});
        compare(Dragged.read(own), {paths: ["/home/u/a.txt"], key: "", elsewhere: false});
        compare(own.reads, [Dragged.FILES_LIST], "nothing else is read");
        compare(Dragged.read(testCase.drag({"text/uri-list": "file:///b"})).paths, ["/b"], "another app's drag");
        compare(Dragged.read(testCase.drag(Dragged.offer("file:///c\r\n"))).paths, ["/c"], "what the shell offers");
    }

    // Qt gives the key in place of the list when the portal is slower than 10 ms: with a key there, the list is never asked of Qt.
    function test_aDragWithAKeyIsNeverReadAsAList() {
        const theirs = testCase.drag({"text/uri-list": testCase.key, [Dragged.PORTAL_KEY]: testCase.key + "\0"});
        compare(Dragged.read(theirs), {paths: [], key: testCase.key, elsewhere: false});
        compare(theirs.reads, [Dragged.PORTAL_KEY]);
        for (const bad of ["", "a b", "$(id)", "a;b", "x".repeat(200), "é"])
            compare(Dragged.read(testCase.drag({[Dragged.PORTAL_KEY]: bad})).key, "", bad);
        compare(Dragged.read(testCase.drag({"text/uri-list": testCase.key})), {paths: [], key: "", elsewhere: false}, "a key under the list's name is no path, and no address");
    }

    function test_whatIsNoFileOfThisComputerIsSaid() {
        verify(Dragged.read(testCase.drag({"text/uri-list": "https://example.com/a\r\n"})).elsewhere);
        verify(Dragged.read(testCase.drag({"text/uri-list": "sftp://host/a"})).elsewhere);
        verify(!Dragged.read(testCase.drag({"text/uri-list": "https://example.com/a\r\nfile:///a"})).elsewhere, "one of them is");
        verify(!Dragged.read(testCase.drag({"text/uri-list": ""})).elsewhere, "nothing was read: not known");
    }

    function test_thePortalsAnswer() {
        const command = Dragged.portalCommand("-abc");
        compare(command.slice(-3), ["sa{sv}", "-abc", "0"]);
        verify(command.indexOf("--") < command.indexOf("call"), "a key that starts with a dash is no option");
        compare(Dragged.portalPaths('{"type":"as","data":[["/a b","/c"]]}\n'), ["/a b", "/c"]);
        compare(Dragged.portalPaths('{"type":"as","data":[["/a","relative",3]]}'), ["/a"]);
        for (const bad of ["", "null", "[]", "{}", '{"type":"s","data":["/a"]}', '{"type":"as","data":[]}', "Call failed"])
            compare(Dragged.portalPaths(bad), [], bad);
    }

    function test_aDragIsReadOnceOverTheWholeSurface() {
        const r = createTemporaryObject(readerComponent, testCase);
        const edge = {}, tile = {}, next = {};
        const one = testCase.drag(Dragged.offer("file:///a\r\n"));
        verify(!r.over);
        r.enter(edge, one);
        verify(r.over);
        compare(r.paths, ["/a"]);
        // Qt tells the area entered before the one left; either order is the same drag.
        r.enter(tile, one);
        r.leave(edge);
        verify(r.over);
        r.leave(tile);
        r.enter(next, one);
        compare(r.paths, ["/a"]);
        compare(one.reads.length, 1, "read once");
        r.leave(next);
        verify(!r.over);
        tryCompare(r, "paths", []);
        const two = testCase.drag(Dragged.offer("file:///b\r\n"));
        r.enter(tile, two);
        compare(r.paths, ["/b"], "another drag is read anew");
    }

    function test_thePortalAnswersWhileTheDragIsThere() {
        const r = createTemporaryObject(readerComponent, testCase);
        const tile = {}, next = {};
        const theirs = testCase.drag({"text/uri-list": "", [Dragged.PORTAL_KEY]: testCase.key});
        r.enter(tile, theirs);
        verify(r.waiting);
        r.enter(next, theirs);
        compare(testCase.asked.length, 1, "asked once, whatever part of the surface it is over");
        testCase.asked[0].done(["/a"]);
        verify(!r.waiting);
        compare(r.paths, ["/a"]);
        let got = null;
        verify(r.drop(theirs, (paths, elsewhere) => got = {paths: paths, elsewhere: elsewhere}), "known: at once");
        compare(got, {paths: ["/a"], elsewhere: false});
        verify(!r.over && r.paths.length === 0);
        compare(testCase.asked.length, 1, "the key is not read again");
    }

    function test_aDropBeforeTheAnswerIsNotLost() {
        const r = createTemporaryObject(readerComponent, testCase);
        const tile = {};
        r.enter(tile, testCase.drag({[Dragged.PORTAL_KEY]: testCase.key}));
        let got = null;
        verify(!r.drop(testCase.drag({[Dragged.PORTAL_KEY]: testCase.key}), paths => got = paths), "not known yet");
        compare(got, null);
        // Another drag comes meanwhile.
        r.enter(tile, testCase.drag(Dragged.offer("file:///b\r\n")));
        testCase.asked[0].done(["/a"]);
        compare(got, ["/a"], "the drop gets its own files");
        compare(r.paths, ["/b"], "and the drag over the surface keeps its own");
        compare(testCase.asked.length, 1);
    }

    function test_aDropThatWasNeverOverIsReadThen() {
        const r = createTemporaryObject(readerComponent, testCase);
        let got = null;
        const keep = (paths, elsewhere) => got = {paths: paths, elsewhere: elsewhere};
        verify(r.drop(testCase.drag({"text/uri-list": "https://example.com"}), keep));
        compare(got, {paths: [], elsewhere: true});
        verify(!r.drop(testCase.drag({[Dragged.PORTAL_KEY]: testCase.key}), keep));
        testCase.asked[0].done([]);
        compare(got, {paths: [], elsewhere: false}, "the portal said nothing: the drop says so");
    }

    function test_anAnswerForADragThatLeftIsForNobody() {
        const r = createTemporaryObject(readerComponent, testCase);
        const tile = {};
        r.enter(tile, testCase.drag({[Dragged.PORTAL_KEY]: testCase.key}));
        r.leave(tile);
        tryCompare(r, "waiting", false);
        testCase.asked[0].done(["/a"]);
        compare(r.paths, []);
    }

    // A hand that holds a file still trembles: the spring runs out all the same.
    function test_aTremblingHandRests() {
        const s = createTemporaryObject(springComponent, testCase);
        compare(s.interval, Tokens.dropSpringDelay);
        sprung.target = s;
        sprung.clear();
        s.interval = 200;
        s.move(100, 100);
        for (let i = 0; i < 6; i++) {
            wait(50);
            s.move(100 + i % 3, 100 - i % 2);
        }
        compare(sprung.count, 1, "trembling");
        s.move(100 + Tokens.dropSpringSlack + 1, 100);
        verify(s.running, "it moved on: once more where it rests next");
        s.leave();
        verify(!s.running);
        s.move(100, 100);
        verify(s.running, "a new drag");
    }

    // Every drop area of the shell that takes files reads them by the reader: getDataAsString("text/uri-list") may be the portal's key.
    function test_theShellReadsNoDropByItself() {
        const text = path => {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl("../../shell/" + path), false);
            xhr.send();
            return xhr.responseText;
        };
        for (const path of ["dock/Dock.qml", "desktop/IconsView.qml", "menubar/MenuBar.qml", "jose/JoseDrop.qml"]) {
            const src = text(path);
            verify(src.indexOf("DragReader {") >= 0, path);
            verify(src.indexOf("getDataAs") < 0 && src.indexOf(".urls") < 0, path);
            verify(src.indexOf('"dropUnread"') >= 0, path + ": a drop that names no file is said");
        }
        const dock = text("dock/Dock.qml");
        // A hidden Dock comes out for a file held at the edge, and stays while it is over any part of it.
        verify(dock.indexOf("readonly property bool pointerActive: areaHover.hovered || drags.over") >= 0);
        for (const area of ["edgeDrop", "folderDrop", "trashDrop", "tileFolderDrop", "appDrop"])
            verify(dock.indexOf("win.drags.enter(" + area + ", drag)") >= 0 && dock.indexOf("win.drags.leave(" + area + ")") >= 0, area);
    }
}
