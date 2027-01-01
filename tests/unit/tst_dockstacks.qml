import QtQuick
import QtTest
import "../../shell/dock/Stacks.js" as Stacks
import "../../shell/dock/DockModel.js" as DockModel

// Dock folder stacks (REQ-DOCK-PAR-d7; cahier des charges R-4.2.3): pure logic of shell/dock/Stacks.js and the folder tiles of
// DockModel; the stack opens in a Highland Mist panel, as a Grid or a List, with no fan and no pile (the popup and its menu need
// Quickshell: their sources are read).
TestCase {
    name: "DockStacks"

    readonly property string us: "\x1f"

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    function test_folderListIsCleanAbsoluteAndDistinct() {
        const list = Stacks.folderList(["~/Downloads", "/home/u/Downloads/", "relative", "/a/../etc", 5, "", "/", "/srv//x/./y", "~"], "/home/u", 12);
        compare(list.join(","), "/home/u/Downloads,/srv/x/y,/home/u");
        compare(Stacks.folderList(null, "/home/u", 12).length, 0);
        compare(Stacks.folderList(["/a", "/b", "/c"], "/h", 2).join(","), "/a,/b");
    }

    function test_optionsDefaultsAndValidation() {
        const d = Stacks.optionsFor({}, "/a");
        compare(d.sort, "dateAdded");
        compare(d.view, "automatic");
        compare(Object.keys(d).sort().join(), "sort,view");
        const o = Stacks.optionsFor({"/a": {sort: "bogus", view: "list"}}, "/a");
        compare(o.sort, "dateAdded");
        compare(o.view, "list");
        compare(Stacks.optionsFor(null, "/a").view, "automatic");
    }

    function test_withOptionKeepsOnlyNonDefaults() {
        let all = Stacks.withOption({}, "/a", "view", "grid");
        compare(all["/a"].view, "grid");
        all = Stacks.withOption(all, "/b", "sort", "name");
        compare(Object.keys(all).sort().join(","), "/a,/b");
        all = Stacks.withOption(all, "/a", "view", "automatic");
        compare(Object.keys(all).join(","), "/b");
        // junk: relative keys and unknown values never get stored
        all = Stacks.withOption({"rel": {view: "fan"}}, "/c", "sort", "nonsense");
        compare(Object.keys(all).length, 0);
    }

    // ---- the helper's window line (apps/stack-helper) ----

    function test_unescapeNameUndoesTheHelpersEscapes() {
        compare(Stacks.unescapeName("plain"), "plain");
        compare(Stacks.unescapeName("a\\\\b"), "a\\b");
        compare(Stacks.unescapeName("x\\ny"), "x\ny");
        compare(Stacks.unescapeName("x\\ry\\uz"), "x\ry\x1fz");
    }

    function test_parseWindow() {
        const line = ["W", "7", "120", "2", "one.txt", "0", "10.5", "20.5", "5", "Sub", "1", "1", "2", "3"].join(us);
        const w = Stacks.parseWindow(line, "/home/u/Docs/");
        verify(w !== null);
        compare(w.sequence, 7);
        compare(w.total, 120);
        compare(w.entries.length, 2);
        compare(w.entries[0].path, "/home/u/Docs/one.txt");
        compare(w.entries[0].isDir, false);
        compare(w.entries[0].modified, 10.5);
        compare(w.entries[0].added, 20.5);
        compare(w.entries[0].created, 5);
        compare(w.entries[1].name, "Sub");
        compare(w.entries[1].isDir, true);
    }

    function test_parseWindowRefusesWhatIsNotAWindow() {
        verify(Stacks.parseWindow("A", "/d") === null);
        verify(Stacks.parseWindow("G", "/d") === null);
        verify(Stacks.parseWindow("", "/d") === null);
        verify(Stacks.parseWindow(["W", "1", "5", "2", "only", "0", "1", "1", "1"].join(us), "/d") === null, "fewer fields than announced");
        verify(Stacks.parseWindow(["W", "1", "5", "-1"].join(us), "/d") === null);
        compare(Stacks.parseWindow(["W", "1", "0", "0"].join(us), "/d").entries.length, 0);
    }

    function test_escapesAreReadLeftToRight() {
        // \\n is a backslash and an n, \\\n a backslash and a line break, \n a line break
        compare(Stacks.unescapeName("a\\\\nb"), "a\\nb");
        compare(Stacks.unescapeName("a\\\\\\nb"), "a\\\nb");
        compare(Stacks.unescapeName("\\n\\\\\\r"), "\n\\\r");
        compare(Stacks.unescapeName("\\\\\\\\"), "\\\\");
        compare(Stacks.unescapeName("\\\\u"), "\\u");
        compare(Stacks.unescapeName("\\u"), "\x1f");
    }

    // 300 names of 255 backslashes (510 characters each once escaped) cost about 100 ms to read: the parser works in slices, and
    // no single call of it holds the thread for long
    function test_aHostileWindowIsReadInSlices() {
        const name = "\\\\".repeat(255);
        const fields = ["W", "1", "300", "300"];
        for (let i = 0; i < 300; i++)
            fields.push(name + i, "0", "1", "1", "1");
        const parser = Stacks.windowParser(fields.join(us), "/d");
        verify(parser.valid);
        let longest = 0;
        let calls = 0;
        for (;;) {
            const t0 = Date.now();
            const done = parser.step(6);
            longest = Math.max(longest, Date.now() - t0);
            calls++;
            if (done)
                break;
        }
        compare(parser.result.entries.length, 300);
        compare(parser.result.entries[7].name, "\\".repeat(255) + "7");
        compare(parser.result.total, 300);
        verify(longest < 50, "the longest slice took " + longest + " ms in " + calls + " calls (limit 50; LOAD-SENSITIVE: wall clock)");
    }

    // F22: a byte that is not UTF-8 comes as \xHH: shown as U+FFFD, opened byte for byte through the entry's file: URI.
    function test_aNameThatIsNotUtf8OpensByItsUri() {
        const w = Stacks.parseWindow(["W", "1", "3", "3", "old\\xe9.txt", "0", "0", "0", "0", "a\\\\xe9", "0", "0", "0", "0",
                                      "My File #1.txt", "0", "0", "0", "0"].join(us), "/home/u/Stack");
        compare(w.entries[0].name, "old�.txt");
        compare(w.entries[0].uri, "file:///home/u/Stack/old%E9.txt");
        compare(w.entries[1].name, "a\\xe9", "a real backslash then xe9");
        compare(w.entries[1].uri, "file:///home/u/Stack/a%5Cxe9");
        compare(w.entries[2].uri, "file:///home/u/Stack/My%20File%20%231.txt");
        compare(Stacks.unescapeName("\\xff\\xfe"), "��");
        compare(Stacks.nameUriSegment("a\\nb\\xC3"), "a%0Ab\\xC3".replace("\\xC3", "%5CxC3"), "upper-case hex is no escape of the helper");
        // A stack folder that is itself a URI (a folder entered by its URI) keeps it as it is.
        const nested = Stacks.parseWindow(["W", "1", "1", "1", "x\\xe9", "0", "0", "0", "0"].join(us), "file:///home/u/%E9dir");
        compare(nested.entries[0].uri, "file:///home/u/%E9dir/x%E9");
    }

    function test_aNameWithEscapesKeepsItsBytes() {
        const w = Stacks.parseWindow(["W", "1", "1", "1", "a\\nW\\u1", "0", "0", "0", "0"].join(us), "/d");
        compare(w.entries[0].name, "a\nW\x1f1");
        compare(w.entries[0].path, "/d/a\nW\x1f1");
    }

    // R-4.2.3: the stack opens as a Grid or a List; "automatic" is the Grid, whatever the number of items.
    function test_automaticIsTheGrid() {
        compare(Stacks.resolveView("automatic"), "grid");
        compare(Stacks.resolveView(undefined), "grid");
        compare(Stacks.resolveView(""), "grid");
        compare(Stacks.resolveView("grid"), "grid");
        compare(Stacks.resolveView("list"), "list");
        compare(Stacks.VIEWS.join(), "automatic,grid,list");
    }

    // A value stored before the fan was retired opens as the Grid, and is dropped at the next write of the options.
    function test_aStoredFanReadsAsAutomatic() {
        compare(Stacks.normalizeView("fan"), "automatic");
        compare(Stacks.optionsFor({"/a": {view: "fan"}}, "/a").view, "automatic");
        compare(Stacks.resolveView("fan"), "grid");
        compare(Stacks.resolveView(Stacks.optionsFor({"/a": {view: "fan", sort: "name"}}, "/a").view), "grid");
        compare(Object.keys(Stacks.withOption({"/a": {view: "fan"}}, "/b", "sort", "name")).join(), "/b", "the fan entry equals the defaults now");
        compare(Object.keys(Stacks.withOption({}, "/a", "view", "fan")).length, 0, "a fan is never stored");
    }

    // The pile on the tile is retired with "Display as" (R-4.2.3): a stored `display` is ignored, never written back, and the
    // menu cannot set it.
    function test_aStoredDisplayIsIgnored() {
        const o = Stacks.optionsFor({"/a": {display: "folder", sort: "name"}}, "/a");
        compare(Object.keys(o).sort().join(), "sort,view");
        compare(o.sort, "name");
        const all = Stacks.withOption({"/a": {display: "folder", sort: "name"}, "/c": {display: "stack"}}, "/b", "view", "list");
        compare(Object.keys(all).sort().join(), "/a,/b", "an entry that only held a display goes");
        compare(Object.keys(all["/a"]).sort().join(), "sort,view");
        compare(all["/b"].view, "list");
        compare(Object.keys(Stacks.withOption({}, "/a", "display", "folder")).length, 0, "a display is never stored");
        verify(Stacks.DEFAULTS.display === undefined);
    }

    // The fan and the pile left with their code.
    function test_theFanAndThePileAreGone() {
        verify(Stacks.fanLayout === undefined && Stacks.fanItems === undefined && Stacks.pileSheets === undefined);
        const popup = source("shell/overlay/StackPopup.qml");
        verify(!/\bfan\b/i.test(popup), "no fan in the stack popup");
        verify(popup.indexOf("dockStackFan") < 0 && popup.indexOf("dockStackPile") < 0);
        const menu = source("shell/overlay/DockMenu.qml");
        verify(menu.indexOf('qsTr("Display as")') < 0, "no Display as in the folder menu");
        verify(menu.indexOf('qsTr("Fan")') < 0, "no Fan choice in the folder menu");
        for (const choice of ['qsTr("Automatic")', 'qsTr("Grid")', 'qsTr("List")', 'qsTr("Sort by")', 'qsTr("Remove from Dock")', 'qsTr("Open in Files")'])
            verify(menu.indexOf(choice) >= 0, choice);
        verify(source("shell/dock/qmldir").search(/^Stack(Pile|Watch)\b/m) < 0, "no pile types in the Dock's module");
    }

    // R-4.2.3, R-5.2.1: the stack opens in a Highland Mist panel (panel class), with a panel's corner (R-4.5.1); its grain is laid
    // in window coordinates, measured again when the host moves the popup; the Overlay blurs behind it in every view.
    function test_theStackOpensInAMistPanel() {
        const popup = source("shell/overlay/StackPopup.qml");
        const start = popup.indexOf("Popover {");
        verify(start >= 0, "the panel and its tail in one shape");
        const block = popup.slice(start, popup.indexOf("}", start));
        verify(block.indexOf('mistClass: "panel"') >= 0, "Mist, panel class: " + block);
        verify(block.indexOf("radius: Tokens.radiusPanel") >= 0, "a panel's corner: " + block);
        verify(block.indexOf("glassClass") < 0, "no glass class: " + block);
        compare(popup.split("Popover {").length - 1, 1, "one surface");
        verify(popup.indexOf("Material {") < 0 && popup.indexOf("Shape {") < 0, "nothing drawn beside it");
        verify(popup.indexOf("Qt.callLater(panel.body.measureRect)") >= 0, "the grain follows the host's placement");
        verify(block.indexOf('tailEdge: root.align === "above" ? "bottom" : "none"') >= 0, "the tail points at the tile: " + block);
        const overlay = source("shell/overlay/Overlay.qml");
        const line = overlay.slice(overlay.indexOf("BackgroundEffect.blurRegion:"), overlay.indexOf("\n", overlay.indexOf("BackgroundEffect.blurRegion:")));
        verify(line.indexOf("dockstack") < 0 && line.indexOf("StackPopup") < 0, "no view of the stack goes without blur: " + line);
    }

    function test_gridColumns() {
        compare(Stacks.gridColumns(1, 5), 1);
        compare(Stacks.gridColumns(10, 5), 4);
        compare(Stacks.gridColumns(100, 5), 5);
        compare(Stacks.gridColumns(0, 5), 1);
    }

    function test_keyStep() {
        compare(Stacks.step(-1, 5, 3, "down"), 0);
        compare(Stacks.step(0, 5, 3, "down"), 3);
        compare(Stacks.step(3, 5, 3, "down"), 3);
        compare(Stacks.step(4, 5, 3, "up"), 1);
        compare(Stacks.step(1, 5, 3, "up"), 1);
        compare(Stacks.step(0, 5, 3, "left"), 0);
        compare(Stacks.step(2, 5, 3, "right"), 3);
        compare(Stacks.step(4, 5, 3, "right"), 4);
        compare(Stacks.step(2, 5, 1, "left"), 2, "a list has no sideways move");
        compare(Stacks.step(2, 5, 1, "end"), 4);
        compare(Stacks.step(2, 5, 1, "home"), 0);
        compare(Stacks.step(0, 0, 1, "down"), -1);
    }

    function test_iconCandidates() {
        compare(Stacks.iconCandidates("image/png", false)[0], "image-png");
        compare(Stacks.iconCandidates("image/png", false)[1], "image-x-generic");
        compare(Stacks.iconCandidates("application/pdf", false)[0], "application-pdf");
        compare(Stacks.iconCandidates("", false)[0], "text-x-generic");
        compare(Stacks.iconCandidates("image/png", true).join(), "folder");
        verify(Stacks.hasPreview("image/jpeg"));
        verify(!Stacks.hasPreview("application/pdf"));
    }

    function test_folderIconAndFileUrl() {
        compare(Stacks.folderIconName("/home/u/Downloads", "/home/u"), "folder-download");
        compare(Stacks.folderIconName("/home/u/work", "/home/u"), "folder");
        compare(Stacks.folderIconName("/srv/Downloads", "/home/u"), "folder");
        compare(Stacks.fileUrl("/a b/c#d.png"), "file:///a%20b/c%23d.png");
        compare(Stacks.baseName("/home/u/Downloads/"), "Downloads");
    }

    // One folder, one name (A5-41): the tile, its tooltip, its menu and its stack say what Files says.
    function test_theOwnFoldersHaveTheNameFilesShows() {
        const words = {"Downloads": "Téléchargements"};
        const shown = path => Stacks.ownFolderName(path, "/home/u", words);
        compare(shown("/home/u/Downloads"), "Téléchargements");
        compare(shown("/home/u/Downloads/"), "Téléchargements");
        compare(shown("/home/u/work/Downloads"), "");
        compare(shown("/srv/Downloads"), "");
        compare(shown("/home/u/constructor"), "");
        compare(DockModel.folderItems(["/home/u/Downloads", "/home/u/work"], shown).map(i => i.name), ["Téléchargements", "work"]);
    }

    function test_folderTilesSitBetweenTheSeparatorAndTheTrash() {
        const folders = DockModel.folderItems(["/home/u/Downloads", "/srv/docs"]);
        compare(folders[0].kind, "folder");
        compare(folders[0].name, "Downloads");
        compare(folders[1].key, "/srv/docs");
        const items = DockModel.withTail([{kind: "app", key: "foot"}], [{kind: "minimized", key: "min:1"}], folders);
        compare(items.map(i => i.kind).join(), "app,separator,folder,folder,minimized,trash");
        compare(DockModel.tileKey(items[2]), "folder:/home/u/Downloads");
        compare(DockModel.withTail([]).map(i => i.kind).join(), "separator,trash");
    }

    function test_keyOfAFolderIsUniqueAmongTiles() {
        const items = DockModel.withTail([], [], DockModel.folderItems(["/a/x", "/b/x"]));
        const keys = items.map(DockModel.tileKey);
        compare(keys.length, new Set(keys).size);
    }

    // ---- adding a folder by dropping it on the Dock ----

    function test_insertFoldersAtASlot() {
        const list = ["/a", "/b", "/c"];
        compare(Stacks.insertFolders(list, ["/x"], 0, "/h", 12).join(), "/x,/a,/b,/c");
        compare(Stacks.insertFolders(list, ["/x"], 2, "/h", 12).join(), "/a,/b,/x,/c");
        compare(Stacks.insertFolders(list, ["/x"], 3, "/h", 12).join(), "/a,/b,/c,/x");
        compare(Stacks.insertFolders(list, ["/x"], 99, "/h", 12).join(), "/a,/b,/c,/x");
        compare(Stacks.insertFolders(list, ["/x"], -4, "/h", 12).join(), "/x,/a,/b,/c");
        compare(Stacks.insertFolders([], ["/x", "/y"], 0, "/h", 12).join(), "/x,/y");
    }

    function test_insertFoldersMovesAnExistingOneAndExpandsHome() {
        compare(Stacks.insertFolders(["/a", "/b", "/c"], ["/a"], 3, "/h", 12).join(), "/b,/c,/a", "moved to the end, not doubled");
        compare(Stacks.insertFolders(["/a", "/b", "/c"], ["/c"], 0, "/h", 12).join(), "/c,/a,/b");
        compare(Stacks.insertFolders(["/a", "/b"], ["/b"], 1, "/h", 12).join(), "/a,/b", "dropped on itself: unchanged");
        compare(Stacks.insertFolders(["~/Downloads"], ["/h/Music"], 1, "/h", 12).join(), "/h/Downloads,/h/Music");
    }

    function test_insertFoldersRefusesJunkAndCaps() {
        compare(Stacks.insertFolders(["/a"], ["rel", "/x/../y", "", 4], 1, "/h", 12).join(), "/a");
        compare(Stacks.insertFolders(["/a", "/b"], ["/x"], 1, "/h", 2).join(), "/a,/x");
        compare(Stacks.insertFolders(null, ["/x"], 0, "/h", 12).join(), "/x");
        compare(Stacks.insertFolders(["/a"], ["/x"], undefined, "/h", 12).join(), "/a,/x");
    }

    function test_folderVerdict() {
        const dir = "inode/directory";
        compare(Stacks.folderVerdict(["/a"], {"/a": dir}), "yes");
        compare(Stacks.folderVerdict(["/a", "/b"], {"/a": dir, "/b": dir}), "yes");
        compare(Stacks.folderVerdict(["/a"], {}), "pending");
        compare(Stacks.folderVerdict(["/a", "/b"], {"/a": dir}), "pending");
        compare(Stacks.folderVerdict(["/a", "/b"], {"/a": "text/plain"}), "no", "a known file is refused at once");
        compare(Stacks.folderVerdict(["/a"], {"/a": "-"}), "no");
        compare(Stacks.folderVerdict([], {}), "no");
        compare(Stacks.folderVerdict(null, null), "no");
    }

    function test_folderSlot() {
        // tiles: 0 files, 1 apps, 2 foot, 3 separator, 4 folder A, 5 folder B, 6 trash
        const centers = [20, 80, 140, 200, 260, 320, 380];
        compare(Stacks.folderSlot(150, centers, 3, 2), -1, "left of the divider: refused");
        compare(Stacks.folderSlot(199, centers, 3, 2), -1);
        compare(Stacks.folderSlot(210, centers, 3, 2), 0, "right of the divider, before folder A");
        compare(Stacks.folderSlot(300, centers, 3, 2), 1, "between A and B");
        compare(Stacks.folderSlot(340, centers, 3, 2), 2, "after B");
        compare(Stacks.folderSlot(900, centers, 3, 2), 2, "over the Trash: last folder slot");
        compare(Stacks.folderSlot(250, centers, 3, 0), 0, "no folder yet");
        compare(Stacks.folderSlot(250, centers, -1, 2), -1, "no divider");
    }

    // Files dropped on a folder tile (UI audit 2026-12-09 10.6): the home a drop writes under is the isolated one in a
    // development session, never the owner's.
    function test_dropHome() {
        compare(Stacks.dropHome(false, "/x/.dev/apps-home", "/home/u"), "/home/u");
        compare(Stacks.dropHome(true, "/x/.dev/apps-home", "/home/u"), "/x/.dev/apps-home/home");
        compare(Stacks.dropHome(true, "/x/.dev/apps-home/", "/home/u"), "/x/.dev/apps-home/home");
    }

    function test_dropFolder() {
        const stored = ["~/Downloads", "/srv/share", "~"];
        compare(Stacks.dropFolder("/home/u/Downloads", stored, "/home/u", "/home/u"), "/home/u/Downloads", "a session: the folder itself");
        compare(Stacks.dropFolder("/srv/share", stored, "/home/u", "/home/u"), "/srv/share", "an absolute folder stays");
        // A development session: ~ goes through the isolated home, and nothing outside it is written.
        const dev = "/x/.dev/apps-home/home";
        compare(Stacks.dropFolder("/home/u/Downloads", stored, "/home/u", dev), dev + "/Downloads");
        compare(Stacks.dropFolder("/home/u", stored, "/home/u", dev), dev, "the home itself");
        compare(Stacks.dropFolder("/srv/share", stored, "/home/u", dev), "", "never the owner's folders");
        compare(Stacks.dropFolder("/home/u/Music", stored, "/home/u", dev), "", "a folder no longer kept: nothing");
        compare(Stacks.dropFolder("/", ["/"], "/home/u", "/home/u"), "", "never the root");
    }

    // The copies: what copy-into.py is given (tests/shell/dock_copy_into.sh runs it), and what it says back.
    function test_copySources() {
        compare(Stacks.copySources("/home/u/Downloads", ["/tmp/a.txt", "/tmp/b dir/"]), ["/tmp/a.txt", "/tmp/b dir"]);
        compare(Stacks.copySources("/home/u/Downloads", ["relative.txt", "/tmp/../etc/passwd", "/tmp/./x", 5, null]), [], "only clean absolute paths");
        compare(Stacks.copySources("/home/u/Downloads", ["/home/u/Downloads"]), [], "not the folder itself");
        compare(Stacks.copySources("/home/u/Downloads", ["/home/u"]), [], "not a folder that holds it");
        compare(Stacks.copySources("/home/u/Downloads", ["/home/u/Downloads/a.txt"]), [], "not a file already in it");
        compare(Stacks.copySources("/home/u/Downloads", ["-rf"]), [], "an option is never a path");
        compare(Stacks.copyLine('{"progress": 0.42}'), {progress: 0.42});
        compare(Stacks.copyLine('{"progress": 7}'), {progress: 1});
        compare(Stacks.copyLine('{"done": ["a"], "failed": ["b", 3], "why": "No space left"}'), {failed: ["b"], why: "No space left"});
        for (const bad of ["", "cp: x", "null", "[]", '{"progress": "x"}', '{"done": []}'])
            compare(Stacks.copyLine(bad), null, bad);
    }

    // The folder tile's drop area copies, shows the drop ring or the refusal mark, and opens the stack after drop.springDelay.
    function test_theFolderTileTakesDroppedFiles() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/dock/Dock.qml"), false);
        xhr.send();
        const src = xhr.responseText;
        verify(src.indexOf("tile.isFolder ? folderDropComponent") >= 0, "the folder tile has a drop area");
        verify(src.indexOf("const dropped = Icons.draggedPaths(drop);") >= 0 && src.indexOf("folderCopies.copy(target, dropped)") >= 0, "the drop copies");
        verify(src.indexOf("execDetached(argv)") < 0, "nothing is copied without an answer (S1-03)");
        verify(src.indexOf("Stacks.dropHome(Apps.devSession, Apps.appsHome") >= 0, "with the isolated home in a development session");
        verify(src.indexOf("interval: Tokens.dropSpringDelay") >= 0, "the spring delay");
        verify(src.indexOf("win.openStack(tile.index)") >= 0, "the stack opens under a resting drag");
    }
}
