import QtQuick
import QtTest
import "../../shell/desktop/IconsLogic.js" as Logic
import "../../shell/desktop/DesktopSurfaces.js" as Surfaces
import "../../ui/Grassfield/Ui/DisplayName.js" as DisplayName
import "../../shell/services/DesktopHolders.js" as Holders

// Desktop icons logic: grid placement (top-right, column-first), moves, navigation, rename
// validation, positions persistence and pruning, URI lists, launcher parsing, folder resolution.
TestCase {
    id: testCase
    name: "DesktopIcons"

    // GF-106: Tab and Shift+Tab walk through the icons in their visual order and wrap around.
    function test_tabCyclesThroughTheIcons() {
        const lay = {a: {col: 0, row: 0}, b: {col: 0, row: 1}, c: {col: 1, row: 0}};
        compare(Logic.cycle(lay, "", false), "a");
        compare(Logic.cycle(lay, "", true), "c");
        compare(Logic.cycle(lay, "a", false), "b");
        compare(Logic.cycle(lay, "b", false), "c");
        compare(Logic.cycle(lay, "c", false), "a");
        compare(Logic.cycle(lay, "a", true), "c");
        compare(Logic.cycle(lay, "gone", false), "a");
        compare(Logic.cycle({}, "", false), "");
    }

    // UI audit 2026-11-05 (LOW): two lines at most, wrapped at words, a long name cut in the middle of the second line so the
    // extension stays; a first word wider than the label breaks anywhere. A 12-character label and a middle cut keeping 5 + 6.
    function test_labelLinesKeepTheExtension() {
        const fits = t => t.length <= 12;
        const elide = t => t.length <= 12 ? t : t.slice(0, 5) + "…" + t.slice(t.length - 6);
        compare(Logic.labelLines("short.txt", fits, elide), "short.txt");
        compare(Logic.labelLines("Project plan.odt", fits, elide), "Project\nplan.odt");
        compare(Logic.labelLines("My Holiday Photos 2026 final version.jpeg", fits, elide), "My Holiday\nPhoto…n.jpeg");
        compare(Logic.labelLines("AVeryLongFileNameWithoutSpaces.pdf", fits, elide), "AVeryLongFil\neName…es.pdf");
        compare(Logic.labelLines("", fits, elide), "");
    }

    // T2 (audit of 2026-12-24), second half: a file that goes to a window that is open already. The window is found by its title.
    // A name of one word a little too wide breaks before its extension, not in it.
    function test_labelLinesNeverBreakAnExtension() {
        const lines = (name, width) => Logic.labelLines(name, t => t.length <= width, t => t.slice(0, width));
        compare(lines("Économies.csv", 12), "Économies\n.csv");
        compare(lines("Économies.csv", 13), "Économies.csv");
        compare(lines("unnomtrèslongsansfin.pdf", 10), "unnomtrèsl\nongsansfin", "the break is far from the extension: as before");
        compare(lines("archive.sauvegarde", 12), "archive.sauv\negarde", "what follows the last dot is no extension");
    }

    function test_theWindowThatShowsTheFile() {
        const titles = ["builder", "Notes de réunion.txt (~/Documents) - Éditeur de texte", "Budget.ods — LibreOffice Calc"];
        compare(Logic.titleIndexFor(titles, "Budget.ods"), 2);
        compare(Logic.titleIndexFor(titles, "Notes de réunion.txt".normalize("NFD")), 1, "either Unicode form");
        compare(Logic.titleIndexFor(titles, "À lire.txt"), -1);
        compare(Logic.titleIndexFor(titles, "builder"), -1, "a name without an extension matches too much");
        compare(Logic.titleIndexFor(titles.concat(["App.desktop"]), "App.desktop"), -1, "a launcher is no document");
        compare(Logic.titleIndexFor([undefined, null], "a.txt"), -1);
    }

    function test_anOpenWindowGetsTheKeyboardAfterTheDesktopLetItGo() {
        const start = {name: "a.txt", steps: 0, lost: 0, found: false};
        let r = Logic.followStep(start, true, -1);
        compare(r.action, "wait");
        r = Logic.followStep(r.state, true, 1);
        compare(r.action, "letGo", "the desktop asks for no keyboard first: the pointer still rests on its icon");
        r = Logic.followStep(r.state, false, 1);
        compare(r.action, "show");
        compare(Logic.followStep(Object.assign({}, start, {found: true}), false, -1).action, "stop", "the window closed meanwhile");
    }

    function test_followingEndsWithTheKeyboardOrItsTime() {
        const start = {name: "a.txt", steps: 0, lost: 0, found: false};
        let r = Logic.followStep(start, false, 0);
        compare(r.action, "wait", "the menu that opened the file gives the keyboard back in between");
        r = Logic.followStep(r.state, false, 0);
        compare(r.action, "stop", "a new window, or the person, took the keyboard: nothing is taken from them");
        let state = start, steps = 0;
        for (; steps < 1000; steps++) {
            r = Logic.followStep(state, true, -1);
            if (r.action !== "wait")
                break;
            state = r.state;
        }
        compare(r.action, "stop");
        compare(steps, Logic.FOLLOW_STEPS);
    }

    // GF-105: a drop never creates an NFC/NFD twin on the desktop.
    function test_uniqueNameTreatsATwinAsTaken() {
        const nfc = "R\u00e9sum\u00e9.txt";
        const nfd = "Re\u0301sume\u0301.txt";
        compare(Logic.uniqueName(nfd, [nfc]), "Re\u0301sume\u0301 2.txt");
        compare(Logic.uniqueName(nfc, [nfd, "R\u00e9sum\u00e9 2.txt"]), "R\u00e9sum\u00e9 3.txt");
        compare(Logic.uniqueName("other.txt", [nfc]), "other.txt");
        compare(Logic.copyName(nfd, [nfc.replace(".txt", " copy.txt")], false, "copy"), "Re\u0301sume\u0301 copy 2.txt");
    }

    // Desktop icons always snap to the grid (Snap to Grid, on at first start with no way to turn it
    // off): a drop at any pixel lands on a whole cell, and an occupied cell gives the nearest free one.
    function test_dropSnapsToTheNearestFreeCell() {
        const w = 1000, cw = 100, ch = 100, cols = 10, rows = 5;
        for (const [x, y] of [[3, 3], [431, 277], [999, 499], [512.5, 150.2]]) {
            const s = Logic.slotAt(x, y, w, cw, ch, cols, rows);
            verify(Number.isInteger(s.col) && Number.isInteger(s.row), "whole cell for " + x + "," + y);
            verify(s.col >= 0 && s.col < cols && s.row >= 0 && s.row < rows);
        }
        // Dropped a little off the cell: the same cell wins.
        compare(Logic.slotAt(620, 110, w, cw, ch, cols, rows), Logic.slotAt(650, 140, w, cw, ch, cols, rows));
        // The wanted cell is taken: the nearest free cell, never the same one.
        const taken = {};
        taken[Logic.key(4, 2)] = true;
        const spot = Logic.nearestFree(taken, {col: 4, row: 2}, cols, rows);
        verify(spot !== null && !(spot.col === 4 && spot.row === 2));
        compare(Math.abs(spot.col - 4) + Math.abs(spot.row - 2), 1);
    }

    // Which screens carry what: every screen has the desktop surface, the icons are on one (the named one, else the first).
    function test_iconsAreOnOneScreen() {
        compare(Surfaces.iconsScreen("", ["A", "B"]), "A");
        compare(Surfaces.iconsScreen("B", ["A", "B"]), "B");
        compare(Surfaces.iconsScreen("", []), "");
        compare(Surfaces.iconsScreen("", null), "");
        // A screen the shell cannot name yet is never the one, whatever is asked.
        compare(Surfaces.iconsHere("", Surfaces.iconsScreen("", [""]), true), false);
        const names = ["A", "B", "C"];
        const main = Surfaces.iconsScreen("", names);
        compare(names.filter(n => Surfaces.iconsHere(n, main, true)), ["A"]);
        // Show Desktop Items off: the surface stays (the menu), no screen shows icons.
        compare(names.filter(n => Surfaces.iconsHere(n, main, false)), []);
        compare(Surfaces.iconsHere("A", main, undefined), false);
        // A display plugged in later is not the icons' screen, and the first one going away moves the choice.
        compare(Surfaces.iconsHere("D", main, true), false);
        compare(Surfaces.iconsScreen("", ["B", "C"]), "B");
    }

    // Several desktop surfaces report the keyboard: a focus-out on A does not clear B whose menu is open.
    function test_holdsKeyboardIsPerSurface() {
        let h = {};
        compare(Holders.any(h), false);
        h = Holders.updated(h, "A", true);
        h = Holders.updated(h, "B", true); // B: menuOpened
        compare(Holders.any(h), true);
        h = Holders.updated(h, "A", false); // A: focus out
        compare(Holders.any(h), true, "B still holds it");
        h = Holders.updated(h, "A", false);
        compare(Holders.any(h), true, "a second release of A changes nothing");
        h = Holders.updated(h, "B", false);
        compare(Holders.any(h), false);
        // An output removed while holding gives its share back.
        h = Holders.updated(Holders.updated({}, "A", true), "A", false);
        compare(Holders.any(h), false);
        compare(Holders.any(null), false);
        compare(Holders.any(Holders.updated(undefined, "A", true)), true);
    }

    function test_gridSize() {
        compare(Logic.gridSize(1000, 500, 100, 100).cols, 10);
        compare(Logic.gridSize(1000, 500, 100, 100).rows, 5);
        compare(Logic.gridSize(10, 10, 100, 100).cols, 1);
    }

    function test_layoutFillsTopRightColumnFirst() {
        const lay = Logic.layout(["c", "a", "b", "d"], {}, 3, 2);
        compare(lay.a, {col: 0, row: 0});
        compare(lay.b, {col: 0, row: 1});
        compare(lay.c, {col: 1, row: 0});
        compare(lay.d, {col: 1, row: 1});
    }

    function test_layoutSortIsCaseInsensitive() {
        const lay = Logic.layout(["b", "A", "c"], {}, 3, 3);
        compare(lay.A, {col: 0, row: 0});
        compare(lay.b, {col: 0, row: 1});
        compare(lay.c, {col: 0, row: 2});
    }

    function test_layoutKeepsSavedAndFillsAround() {
        const lay = Logic.layout(["a", "b", "c"], {b: {col: 0, row: 0}}, 2, 2);
        compare(lay.b, {col: 0, row: 0});
        compare(lay.a, {col: 0, row: 1});
        compare(lay.c, {col: 1, row: 0});
    }

    function test_layoutRejectsInvalidAndDuplicateSlots() {
        const saved = {a: {col: 9, row: 0}, b: {col: 0, row: 0}, c: {col: 0, row: 0}, d: {col: -1, row: 0}, e: "x"};
        const lay = Logic.layout(["a", "b", "c", "d", "e"], saved, 2, 3);
        compare(lay.b, {col: 0, row: 0});
        const seen = {};
        for (const n of Object.keys(lay)) {
            verify(!seen[lay[n].col + "," + lay[n].row], "slot reused by " + n);
            seen[lay[n].col + "," + lay[n].row] = true;
        }
        compare(Object.keys(lay).length, 5);
    }

    function test_layoutFullGridDropsTheOverflow() {
        const lay = Logic.layout(["a", "b", "c"], {}, 1, 2);
        compare(Object.keys(lay).length, 2);
        verify(lay.c === undefined);
    }

    function test_blockedSlotsFollowWidgetRects() {
        // 2 cols x 2 rows of 100x100 cells, grid origin (10, 20), areaW 200: col 0 is the right column.
        const b = Logic.blockedSlots([{x: 110, y: 20, w: 100, h: 50}], 10, 20, 200, 100, 100, 2, 2);
        compare(Object.keys(b).sort(), ["0,0"]);
        const two = Logic.blockedSlots([{x: 50, y: 60, w: 100, h: 100}], 10, 20, 200, 100, 100, 2, 2);
        compare(Object.keys(two).sort(), ["0,0", "0,1", "1,0", "1,1"]);
        compare(Object.keys(Logic.blockedSlots([], 10, 20, 200, 100, 100, 2, 2)).length, 0);
    }

    function test_layoutAvoidsBlockedSlots() {
        const blocked = {"0,0": true};
        const lay = Logic.layout(["a", "b"], {a: {col: 0, row: 0}}, 2, 2, blocked);
        verify(!(lay.a.col === 0 && lay.a.row === 0));
        verify(!(lay.b.col === 0 && lay.b.row === 0));
        compare(Object.keys(lay).length, 2);
    }

    // A folder's window in Files grows from its icon (Q-54; VQ-089): the icon's own box in its slot, asked before the folder opens.
    function test_aFolderOpensFromItsIcon() {
        compare(Logic.iconBox(Qt.rect(900, 30, 100, 110), 64, 8), {x: 918, y: 38, w: 64, h: 64});
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/desktop/IconsView.qml"), false);
        xhr.send();
        const open = xhr.responseText.slice(xhr.responseText.indexOf("function openNames("), xhr.responseText.indexOf("function announce("));
        verify(open.indexOf("Logic.isVolume(n) || files.isDir(n)") > 0, "a folder or a drive, never a document");
        verify(open.indexOf("announce(first)") < open.indexOf("files.open(n)"), "the compositor knows the icon before the window comes");
        verify(/function openMore\(\): void \{\s*announce\(moreKey\);/.test(xhr.responseText), "the desktop's folder from the tile of what has no slot");
    }

    function test_slotMath() {
        // Area 1000 wide, cells 100x100: col 0 is the right-most.
        compare(Logic.slotPos(0, 0, 1000, 100, 100), {x: 900, y: 0});
        compare(Logic.slotPos(2, 3, 1000, 100, 100), {x: 700, y: 300});
        compare(Logic.slotAt(905, 10, 1000, 100, 100, 10, 5), {col: 0, row: 0});
        compare(Logic.slotAt(690, 290, 1000, 100, 100, 10, 5), {col: 2, row: 3});
        compare(Logic.slotAt(-500, 9999, 1000, 100, 100, 10, 5), {col: 9, row: 4});
    }

    function test_moveGroupShiftsAndAvoidsOthers() {
        const lay = {a: {col: 0, row: 0}, b: {col: 0, row: 1}, c: {col: 2, row: 2}};
        const next = Logic.moveGroup(lay, ["a", "b"], "a", {col: 1, row: 0}, 3, 3);
        compare(next.a, {col: 1, row: 0});
        compare(next.b, {col: 1, row: 1});
        compare(next.c, {col: 2, row: 2});
        // Onto an occupied slot: nearest free one.
        const hit = Logic.moveGroup(lay, ["a"], "a", {col: 2, row: 2}, 3, 3);
        verify(hit.a.col !== 2 || hit.a.row !== 2);
        compare(hit.c, {col: 2, row: 2});
    }

    function test_navigate() {
        const lay = {a: {col: 0, row: 0}, b: {col: 0, row: 1}, c: {col: 1, row: 0}};
        compare(Logic.navigate(lay, "", "down"), "a");
        compare(Logic.navigate(lay, "a", "down"), "b");
        compare(Logic.navigate(lay, "a", "left"), "c");
        compare(Logic.navigate(lay, "c", "right"), "a");
        compare(Logic.navigate(lay, "a", "up"), "a");
        compare(Logic.navigate({}, "", "down"), "");
    }

    function test_rubberBandHits() {
        const rects = {a: {x: 0, y: 0, w: 10, h: 10}, b: {x: 50, y: 50, w: 10, h: 10}};
        compare(Logic.inRect(rects, {x: 5, y: 5, w: 10, h: 10}), ["a"]);
        compare(Logic.inRect(rects, {x: 0, y: 0, w: 100, h: 100}).sort(), ["a", "b"]);
        compare(Logic.inRect(rects, {x: 20, y: 20, w: 5, h: 5}), []);
    }

    function test_renameValidation() {
        const existing = ["a.txt", "b.txt"];
        compare(Logic.validateName("c.txt", "a.txt", existing), "");
        compare(Logic.validateName("", "a.txt", existing), "empty");
        compare(Logic.validateName("   ", "a.txt", existing), "empty");
        compare(Logic.validateName("a/b", "a.txt", existing), "slash");
        compare(Logic.validateName("..", "a.txt", existing), "dots");
        compare(Logic.validateName(".", "a.txt", existing), "dots");
        compare(Logic.validateName("b.txt", "a.txt", existing), "exists");
        compare(Logic.validateName("a.txt", "a.txt", existing), "same");
        compare(Logic.validateName("x\ny", "a.txt", existing), "control");
        compare(Logic.validateName("x".repeat(256), "a.txt", existing), "long");
        compare(Logic.validateName("x".repeat(255), "a.txt", existing), "");
        // 4-byte characters count by bytes.
        compare(Logic.validateName("\u{1F600}".repeat(64), "a.txt", existing), "long");
        compare(Logic.validateName(".hidden", "a.txt", existing), "");
    }

    function test_uniqueName() {
        compare(Logic.uniqueName("a.txt", []), "a.txt");
        compare(Logic.uniqueName("a.txt", ["a.txt"]), "a 2.txt");
        compare(Logic.uniqueName("a.txt", ["a.txt", "a 2.txt"]), "a 3.txt");
        compare(Logic.uniqueName("folder", ["folder"]), "folder 2");
        compare(Logic.uniqueName(".bashrc", [".bashrc"]), ".bashrc 2");
    }

    function test_positionsRoundTripAndPrune() {
        const pos = {"b.txt": {col: 1, row: 2}, "a.txt": {col: 0, row: 0}, "gone.txt": {col: 3, row: 3}};
        const text = Logic.serialize(pos);
        const r = Logic.parse(text);
        verify(r.ok);
        compare(r.positions, pos);
        compare(JSON.parse(text).version, 1);
        compare(Object.keys(JSON.parse(text).positions), ["a.txt", "b.txt", "gone.txt"]);
        compare(Logic.prune(pos, ["a.txt", "b.txt", "new.txt"]), {"a.txt": {col: 0, row: 0}, "b.txt": {col: 1, row: 2}});
        compare(Logic.prune(pos, []), {});
    }

    function test_parseRejectsBadFiles() {
        verify(!Logic.parse("").ok);
        verify(!Logic.parse("not json").ok);
        verify(!Logic.parse("[]").ok);
        verify(!Logic.parse('{"version":2,"positions":{}}').ok);
        verify(!Logic.parse('{"version":1,"positions":[]}').ok);
        const r = Logic.parse('{"version":1,"positions":{"a":{"col":1,"row":1},"b":{"col":-1,"row":0},"c":{"col":1.5,"row":0},"d":null,"e":"x"}}');
        verify(r.ok);
        compare(Object.keys(r.positions), ["a"]);
    }

    // Audit A-18: a file may be called like a member of Object.prototype; it is a key like any other.
    function test_prototypeNamesAreOrdinaryFiles() {
        const names = ["a", "__proto__", "toString", "constructor"];
        const lay = Logic.layout(names, {}, 2, 2);
        compare(Object.keys(lay).sort().join(","), names.slice().sort().join(","));
        verify(Logic.placed(lay, "__proto__"));
        const full = Logic.layout(["a", "b", "toString"], {}, 1, 2);
        verify(!Logic.placed(full, "toString"), "no slot is no slot, whatever the prototype holds");
        verify(Logic.placed(full, "a"));
        const merged = Logic.merged({a: {col: 5, row: 5}, gone: {col: 9, row: 9}}, lay);
        compare(Object.keys(merged).length, 5);
        compare(merged.a.col, lay.a.col);
        compare(Logic.own(merged, "__proto__").col, Logic.own(lay, "__proto__").col);
        verify(Logic.serialize(merged).indexOf('"__proto__": {') >= 0);
        compare(Object.keys(Logic.prune(merged, ["__proto__", "a", "nope"])).sort().join(","), "__proto__,a");
        compare(Object.keys(Logic.renamed({a: {col: 0, row: 0}}, "a", "__proto__")).join(","), "__proto__");
        compare(Object.keys(Logic.moveGroup(lay, ["__proto__"], "__proto__", {col: 1, row: 1}, 2, 3)).length, 4);
        compare(Logic.navigate(full, "toString", "down"), "a");
    }

    function test_renameKeepsPosition() {
        const out = Logic.renamed({a: {col: 1, row: 1}, b: {col: 0, row: 0}}, "a", "z");
        compare(out, {z: {col: 1, row: 1}, b: {col: 0, row: 0}});
        compare(Logic.renamed({b: {col: 0, row: 0}}, "a", "z"), {b: {col: 0, row: 0}});
    }

    function test_uriListRoundTrip() {
        const paths = ["/home/u/Desktop/a b.txt", "/home/u/Desktop/é#?%.png", "/x/(y)!'*"];
        const text = Logic.uriList(paths);
        verify(text.indexOf("a%20b.txt") > 0);
        verify(text.endsWith("\r\n"));
        compare(Logic.parseUriList(text), paths);
    }

    // The list of a drag comes from our own format first: under text/uri-list Qt may give the key of the documents portal (A4-48).
    function test_aDragsPathsComeFromOurOwnFormatFirst() {
        const drag = (formats, data) => ({formats: formats, getDataAsString: f => data[f] ?? ""});
        const own = {"text/uri-list": "nYi5gqEvrae0UWWy7n_ubg", [Logic.FILES_LIST]: "file:///home/u/a.txt\r\n"};
        compare(Logic.draggedPaths(drag(["text/uri-list", Logic.FILES_LIST], own)), ["/home/u/a.txt"]);
        compare(Logic.draggedPaths(drag(["text/uri-list"], {"text/uri-list": "file:///b"})), ["/b"], "another app's drag");
        compare(Logic.draggedPaths(drag(["text/uri-list"], own)), [], "a key is no path");
    }

    function test_parseUriListFilters() {
        const text = "# comment\r\nfile:///a/b\r\nhttp://example.com/x\r\nfile://localhost/c/d\r\nfile://remote/e\r\nrelative\r\nfile:///bad%ZZ\r\n\r\n";
        compare(Logic.parseUriList(text), ["/a/b", "/c/d"]);
    }

    function test_parseClipboardProbe() {
        compare(Logic.parseClipboardProbe("cut=1\nfile:///a/b\r\nfile:///c%20d\r\n"), {cut: true, paths: ["/a/b", "/c d"], uriText: "file:///a/b\r\nfile:///c%20d\r\n", content: ""});
        compare(Logic.parseClipboardProbe("cut=0\nfile:///a/b\r\n"), {cut: false, paths: ["/a/b"], uriText: "file:///a/b\r\n", content: ""});
        // No uri list on the clipboard: the probe prints nothing.
        compare(Logic.parseClipboardProbe(""), {cut: false, paths: [], uriText: "", content: ""});
        // Without the probe's first line nothing is trusted, and a bare uri list is not read as a cut.
        compare(Logic.parseClipboardProbe("file:///a/b\r\n"), {cut: false, paths: [], uriText: "", content: ""});
        compare(Logic.parseClipboardProbe("cut=yes\nfile:///a/b"), {cut: false, paths: [], uriText: "", content: ""});
        compare(Logic.parseClipboardProbe("image\n").content, "image", "a picture and no file");
        compare(Logic.parseClipboardProbe("text\n").content, "text");
        compare(Logic.parseClipboardProbe("anything\n").content, "");
        compare(Logic.parseClipboardProbe("cut=1"), {cut: true, paths: [], uriText: "", content: ""});
    }

    function test_baseAndDirName() {
        compare(Logic.baseName("/a/b/c.txt"), "c.txt");
        compare(Logic.baseName("/a/b/"), "b");
        compare(Logic.dirName("/a/b/c.txt"), "/a/b");
        compare(Logic.dirName("/a"), "/");
    }

    function test_icons() {
        compare(Logic.iconName("x", true), "folder");
        compare(Logic.iconName("a.PNG", false), "image-x-generic");
        compare(Logic.iconName("a.pdf", false), "application-pdf");
        compare(Logic.iconName("noext", false), "text-x-generic");
        verify(Logic.isImage("a.JPG"));
        verify(!Logic.isImage("a.txt"));
        verify(Logic.isLauncher("Foo.desktop"));
        verify(!Logic.isLauncher(".desktop"));
    }

    function test_parseLauncherIsPlainText() {
        const r = Logic.parseLauncher("[Desktop Action x]\nName=Wrong\n[Desktop Entry]\nName=Foo $(rm -rf)\nName[fr]=Truc\nIcon=foo-icon\nExec=evil\n");
        compare(r.name, "Foo $(rm -rf)");
        compare(r.icon, "foo-icon");
        compare(r.exec, "evil", "read to be compared");
        compare(r.command, [], "no Type: nothing starts");
        const none = Logic.parseLauncher("garbage");
        compare([none.name, none.icon, none.exec, none.command.length], ["", "", "", 0]);
    }

    // The folder model spells its rows with single slashes and no "." or "..": the desktop folder must be spelled the same way
    // or the listing is taken for a stale one (HOME=/home/u/ makes xdg-user-dir print /home/u//Desktop).
    function test_desktopDirIsCleaned() {
        compare(Logic.desktopDir("", "/home/u//Desktop", "/home/u/"), "/home/u/Desktop");
        compare(Logic.desktopDir("", "/home/u/./Desktop/", "/home/u"), "/home/u/Desktop");
        compare(Logic.desktopDir("", "/home/u/x/../Desktop", "/home/u"), "/home/u/Desktop");
        compare(Logic.desktopDir("/tmp//sb/./a/../b/", "", "/home/u"), "/tmp/sb/b");
        compare(Logic.desktopDir("", "", "/home/u/"), "/home/u/Desktop");
        compare(Logic.desktopDir("", "/home/u//", "/home/u"), "/home/u/Desktop");
        compare(Logic.desktopDir("", "/home/u/.", "/home/u"), "/home/u/Desktop");
        compare(Logic.desktopDir("", "/../..", "/home/u"), "/home/u/Desktop");
        compare(Logic.desktopDir("//", "", "/home/u"), "/");
        compare(Logic.cleanPath("/a/b/../../.."), "/");
        compare(Logic.cleanPath(""), "");
        // The model's row path is the folder plus the name: the parent check uses the same spelling.
        const dir = Logic.desktopDir("", "/home/u//Desktop", "/home/u/");
        compare(Logic.dirName(dir + "/a.txt"), dir);
    }

    function test_desktopDir() {
        compare(Logic.desktopDir("/tmp/sb/", "/home/u/Bureau", "/home/u"), "/tmp/sb");
        compare(Logic.desktopDir("", "/home/u/Bureau\n", "/home/u"), "/home/u/Bureau");
        // XDG answers that mean "no desktop folder": ~/Desktop.
        compare(Logic.desktopDir("", "/home/u/", "/home/u"), "/home/u/Desktop");
        compare(Logic.desktopDir("", "", "/home/u"), "/home/u/Desktop");
        compare(Logic.desktopDir("", "relative", "/home/u"), "/home/u/Desktop");
    }

    // Desktop menu: Duplicate, Make Link (the lexicon's Link, R-4.8.5), Compress.
    function test_copyAliasAndArchiveNames() {
        compare(Logic.copyName("Report.pdf", ["Report.pdf"], false, "copy"), "Report copy.pdf");
        compare(Logic.copyName("Report.pdf", ["Report.pdf", "Report copy.pdf"], false, "copy"), "Report copy 2.pdf");
        compare(Logic.copyName("Projects.v2", ["Projects.v2"], true, "copy"), "Projects.v2 copy");
        compare(Logic.aliasName("Report.pdf", [], "%1 link"), "Report.pdf link");
        compare(Logic.aliasName("Report.pdf", ["Report.pdf link"], "%1 link"), "Report.pdf link 2");
        compare(Logic.archiveName(["Report.pdf"], [], "Archive.zip"), "Report.pdf.zip");
        compare(Logic.archiveName(["a", "b"], [], "Archive.zip"), "Archive.zip");
        compare(Logic.archiveName(["a", "b"], ["Archive.zip"], "Archive.zip"), "Archive 2.zip");
    }

    // A7-02: the words come from the person's language, as in Files; the names stay on the disk.
    function test_namesInTheLanguageOfThePerson() {
        compare(Logic.copyName("Rapport.pdf", ["Rapport.pdf"], false, "copie"), "Rapport copie.pdf");
        compare(Logic.copyName("Rapport.pdf", ["Rapport.pdf", "Rapport copie.pdf"], false, "copie"), "Rapport copie 2.pdf");
        compare(Logic.aliasName("Rapport.pdf", [], "%1 (lien)"), "Rapport.pdf (lien)");
        compare(Logic.aliasName("$1 & $&.txt", [], "%1 (lien)"), "$1 & $&.txt (lien)", "a name is no pattern");
        compare(Logic.archiveName(["a", "b"], [], "Archive.zip"), "Archive.zip");
    }

    // A7-30: accents beside their letter, numbers by their value, as Files.
    function test_theOrderOfFiles() {
        compare(Logic.sortNames(["Zoo", "Été 2026", "abricot", "Facture 10.pdf", "Facture 2.pdf", "Économies", "banane"]),
            ["abricot", "banane", "Économies", "Été 2026", "Facture 2.pdf", "Facture 10.pdf", "Zoo"]);
        compare(Logic.sortNames(["a10", "a9", "a09"]).slice(2), ["a10"]);
        const twins = Logic.sortNames(["B", "b", "a"]);
        compare(Logic.sortNames(twins.slice().reverse()), twins, "one order for two names that sort alike");
    }

    // GF-RQ-205: a full desktop was sorted by reading both names again at each comparison, a second and more for 10,000 files.
    function test_aNameIsReadOnceToBeSorted() {
        let read = 0;
        const names = [];
        for (let i = 0; i < 300; i++) {
            const text = "file " + (i * 7 % 300) + ".txt";
            names.push({toString: () => {
                    ++read;
                    return text;
                }});
        }
        const sorted = Logic.sortNames(names);
        compare(read, 300, "once each, whatever the number of comparisons");
        compare(sorted.map(String).slice(0, 3).concat(String(sorted[299])), ["file 0.txt", "file 1.txt", "file 2.txt", "file 299.txt"]);
    }

    // A4-16: more items than slots: the last slot says how many are not shown.
    function test_aFullDesktopSaysWhatItDoesNotShow() {
        const names = [];
        for (let i = 0; i < 219; i++)
            names.push("f" + i);
        const full = Logic.layoutAll(names, {}, 11, 5, {}, false);
        compare(Object.keys(full.lay).length, 54);
        compare(JSON.stringify(full.more), JSON.stringify({col: 10, row: 4, count: 165}));
        verify(!Object.keys(full.lay).some(n => full.lay[n].col === 10 && full.lay[n].row === 4), "no icon under it");
        // An icon the person put in the last slot gives it up, and is counted.
        const saved = Logic.layoutAll(names, {f0: {col: 10, row: 4}}, 11, 5, {}, false);
        verify(!Logic.placed(saved.lay, "f0"));
        compare(saved.more.count, 165);
        // The last slot is under a widget: the one before it.
        compare(Logic.layoutAll(names, {}, 11, 5, {"10,4": true}, false).more.row, 3);
        const fits = Logic.layoutAll(names.slice(0, 55), {}, 11, 5, {}, false);
        compare(fits.more, null);
        compare(Object.keys(fits.lay).length, 55);
        compare(Logic.layoutAll(["a"], {}, 1, 1, {"0,0": true}, false).more, null, "no slot at all");
    }

    // A11-49, Group by Kind: the kinds are those of Files, word for word of its rules (P-1: one file, one kind everywhere).
    function test_theKindsAreThoseOfFiles() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../apps/files/src/filelogic.cpp"), false);
        xhr.send();
        const text = xhr.responseText;
        const from = text.indexOf("static const QList<Rule> rules = {");
        const block = text.slice(from, text.indexOf("\n    };", from));
        verify(from > 0 && block.length > 0);
        const rules = {};
        let kind = "";
        const word = /KindCategory::(\w+)|QStringLiteral\("([^"]+)"\)/g;
        for (let m = word.exec(block); m !== null; m = word.exec(block)) {
            if (m[1])
                rules[kind = m[1].toLowerCase()] = [];
            else
                rules[kind].push(m[2]);
        }
        const ours = {};
        for (const [name, exact, prefixes] of Logic.KIND_RULES)
            ours[name] = exact.concat(prefixes);
        compare(JSON.stringify(ours), JSON.stringify(rules), "the same types in the same order");
        compare(Object.keys(Logic.KIND_ICONS).join(), Logic.KINDS.join(), "an icon for each kind");
    }

    function test_kindOf_data() {
        return [{tag: "pdf", types: ["application/pdf"], kind: "pdf"}, {tag: "csv", types: ["text/csv", "text/plain"], kind: "spreadsheet"},
            {tag: "script", types: ["application/x-shellscript", "application/x-executable", "text/plain"], kind: "application"},
            {tag: "png", types: ["image/png"], kind: "image"}, {tag: "epub", types: ["application/epub+zip", "application/zip"], kind: "document"},
            {tag: "unknown", types: [], kind: "other"}];
    }
    function test_kindOf(d) {
        compare(Logic.kindOf(d.types), d.kind);
    }

    readonly property var kinds: ({txt: "document", png: "image", csv: "spreadsheet"})
    function grouped(names) {
        return Logic.groupItems(names, n => testCase.kinds[n.split(".").pop()] ?? "other", n => n.indexOf(".") < 0);
    }

    // The folders first, then a tile for each kind with several files; a file alone of its kind stays itself.
    function test_groupItems() {
        const g = grouped(["a.png", "b.txt", "c.png", "Dossier", "s.csv", "z.txt"]);
        compare(g.items, ["Dossier", "/group/document", "s.csv", "/group/image"]);
        compare(g.groups["/group/image"], ["a.png", "c.png"], "in the order they came");
        compare(g.groups["/group/document"], ["b.txt", "z.txt"]);
        verify(Logic.isGroup("/group/image") && !Logic.isVolume("/group/image") && !Logic.isFile("/group/image"));
        verify(Logic.isVolume("/run/media/awa/X") && !Logic.isGroup("/run/media/awa/X"));
        verify(Logic.isFile("a.png") && !Logic.isFile("") && !Logic.isFile(Logic.MORE));
    }

    function test_layoutGrouped() {
        const g = grouped(["a.png", "b.txt", "c.png", "d.png", "Dossier", "z.txt"]);
        const closed = Logic.layoutGrouped(g.items, g.groups, "", 3, 4, {});
        compare(Object.keys(closed.lay), ["Dossier", "/group/document", "/group/image"], "closed: no file of a group");
        compare(closed.run, []);
        compare(closed.more, null);
        // Open: its files right after its tile, the items after them move on.
        const open = Logic.layoutGrouped(g.items, g.groups, "/group/document", 3, 4, {});
        compare(Logic.visualOrder(open.lay), ["Dossier", "/group/document", "b.txt", "z.txt", "/group/image"]);
        compare(Logic.runColumns(open.run), [{col: 0, row: 1, rows: 3}]);
        // Over two columns, and around a widget.
        const wide = Logic.layoutGrouped(g.items, g.groups, "/group/image", 3, 4, {"1,1": true});
        compare(Logic.visualOrder(wide.lay), ["Dossier", "/group/document", "/group/image", "a.png", "c.png", "d.png"]);
        compare(Logic.runColumns(wide.run), [{col: 0, row: 2, rows: 2}, {col: 1, row: 0, rows: 1}, {col: 1, row: 2, rows: 1}]);
    }

    function test_groupLabel() {
        const label = (name, note, count, width) => Logic.groupLabel(name, note, count, t => t.length <= width, t => t.slice(0, width));
        compare(label("Images", "3 fichiers", 3, 14), "Images\n3 fichiers");
        compare(label("Feuilles de calcul", "3 fichiers", 3, 14), "Feuilles de\ncalcul (3)", "a long name keeps both its lines");
        compare(label("Documents PDF", "2 fichiers", 2, 12), "Documents\nPDF (2)");
    }

    // A group larger than the room left shows its first files and how many are not shown; the other items keep a slot.
    function test_aLargeGroupNeverHidesTheOthers() {
        const g = grouped(["1.png", "2.png", "3.png", "4.png", "a.txt", "b.txt", "Dossier"]);
        const l = Logic.layoutGrouped(g.items, g.groups, "/group/document", 1, 4, {});
        compare(Logic.visualOrder(l.lay), ["Dossier", "/group/document", "/group/image"]);
        compare(l.more, {col: 0, row: 2, count: 2});
        const m = Logic.layoutGrouped(g.items, g.groups, "/group/image", 1, 5, {});
        compare(Logic.visualOrder(m.lay), ["Dossier", "/group/document", "/group/image", "1.png"]);
        compare(m.more, {col: 0, row: 4, count: 3});
        const none = Logic.layoutGrouped(g.items, g.groups, "/group/image", 1, 3, {});
        compare(Object.keys(none.lay).length, 3, "no room at all: the tiles alone");
        // Not even the tiles have room: the last slot counts the files, not the groups.
        const small = Logic.layoutGrouped(g.items, g.groups, "", 1, 2, {});
        compare(Object.keys(small.lay), ["Dossier"]);
        compare(small.more, {col: 0, row: 1, count: 6});
    }

    // A11-49: an order that is kept reads no stored slot.
    function test_aKeptOrder() {
        const lay = Logic.layoutAll(["c", "a", "b"], {a: {col: 3, row: 3}}, 4, 2, {}, true).lay;
        compare(JSON.stringify([lay.c, lay.a, lay.b]), JSON.stringify([{col: 0, row: 0}, {col: 0, row: 1}, {col: 1, row: 0}]));
    }

    // A11-49: memory sticks: only udisks' own folder of this person, by mount and unmount.
    function test_drives() {
        let v = Logic.withMount([], 'TARGET="/" SOURCE="/dev/sda2" LABEL="omarchy"', "awa");
        compare(v.length, 0);
        v = Logic.withMount(v, 'ACTION="mount" TARGET="/run/media/awa/CL\\xc3\\x89 1" SOURCE="/dev/sdb1" LABEL=""', "awa");
        compare(JSON.stringify(v), JSON.stringify([{key: "/run/media/awa/CLÉ 1", path: "/run/media/awa/CLÉ 1", label: "CLÉ 1", device: "/dev/sdb1"}]));
        verify(Logic.withMount(v, 'ACTION="mount" TARGET="/run/media/awa/CL\\xc3\\x89 1" SOURCE="/dev/sdb1" LABEL=""', "awa") === v, "nothing new, the same list");
        const named = line => Logic.withMount([], 'TARGET="/run/media/awa/8C1F-22AB" SOURCE="/dev/sdb1" ' + line, "awa", bytes => bytes + " B")[0].label;
        compare(named('LABEL="" SIZE="15980000000"'), "15980000000 B", "a stick nobody named is called by its size");
        compare(named('LABEL="PHOTOS" SIZE="15980000000"'), "PHOTOS");
        compare(named('LABEL="" SIZE=""'), "8C1F-22AB", "no size known: its folder's name");
        compare(Logic.withMount(v, 'ACTION="mount" TARGET="/run/media/zoe/X" SOURCE="/dev/sdc1" LABEL="X"', "awa").length, 1, "someone else's");
        compare(Logic.withMount(v, 'ACTION="mount" TARGET="/run/media/awa/A/B" SOURCE="/dev/sdc1" LABEL="X"', "awa").length, 1, "inside a drive");
        compare(Logic.withMount(v, 'ACTION="umount" TARGET="/run/media/awa/CL\\xc3\\x89 1" SOURCE="" LABEL=""', "awa").length, 0);
        verify(Logic.isVolume("/run/media/awa/X") && !Logic.isVolume("X"));
        // A drive's slot outlives it; a file's goes with the file.
        compare(Object.keys(Logic.prune({"/run/media/awa/X": {col: 1, row: 1}, gone: {col: 2, row: 2}, here: {col: 0, row: 0}}, ["here"])).sort().join(), "/run/media/awa/X,here");
    }

    // A launcher of the desktop as it is read, with `extra` lines after its command.
    function launcherOf(exec, extra) {
        return Logic.parseLauncher("[Desktop Entry]\nType=Application\nName=Le jeu\nIcon=jeu\nExec=" + exec + "\n" + (extra ?? ""), {path: "/home/u/Bureau/jeu.desktop", home: "/home/u"});
    }

    // A4-12: what a double click on a launcher does.
    function test_launchers() {
        const l = launcherOf("kate -b %U");
        compare(Logic.launcherVerdict(l, "kate  -b %U", []), "app", "the installed app itself");
        compare(Logic.launcherVerdict(l, "kate %U", []), "ask", "another command under its name");
        compare(Logic.launcherVerdict(l, "", []), "ask");
        compare(Logic.launcherVerdict(l, "", [Logic.launcherKey(l)]), "start", "allowed before");
        compare(Logic.launcherVerdict(launcherOf(""), "kate", []), "text");
        // Whatever is shown or started changed: another launcher.
        for (const other of [launcherOf("kate -c %U"), launcherOf("kate -b %U", "Path=/tmp\n"), launcherOf("kate -b %U", "Terminal=true\n")])
            compare(Logic.launcherVerdict(other, "", [Logic.launcherKey(l)]), "ask");
        for (const key of ["name", "icon"])
            compare(Logic.launcherVerdict(Object.assign({}, l, {[key]: "other"}), "", [Logic.launcherKey(l)]), "ask", key);
        compare(Logic.launcherVerdict(launcherOf("kate -b %U", "# a comment\n[Desktop Action new]\nName=New\nExec=kate -n\n"), "", [Logic.launcherKey(l)]), "start", "what is neither shown nor started");
    }

    // The words that are shown are the words that are started, cut as GLib cuts them.
    function test_launcherCommands_data() {
        return [
            {tag: "plain", exec: "/usr/bin/jeu --level 3", command: ["/usr/bin/jeu", "--level", "3"], shown: "/usr/bin/jeu --level 3"},
            {tag: "files", exec: "jeu %U %f --x=%u", command: ["jeu", "--x="], shown: "jeu --x="},
            {tag: "percent", exec: "jeu 100%% %d", command: ["jeu", "100%"], shown: "jeu 100%"},
            {tag: "name", exec: "sh -c %c", command: ["sh", "-c", "Le jeu"], shown: "sh -c \"Le jeu\""},
            {tag: "file", exec: "sh %k", command: ["sh", "/home/u/Bureau/jeu.desktop"], shown: "sh /home/u/Bureau/jeu.desktop"},
            {tag: "icon", exec: "jeu %i", command: ["jeu", "--icon", "jeu"], shown: "jeu --icon jeu"},
            {tag: "quotes", exec: "sh -c \"echo \\\\\"a\\\\\"; b\" 'c  d' e\\\\ f", command: ["sh", "-c", "echo \"a\"; b", "c  d", "e f"], shown: "sh -c \"echo \\\"a\\\"; b\" \"c  d\" \"e f\""},
            {tag: "wine", exec: "env WINEPREFIX=\"/home/u/.wine\" wine C:\\\\\\\\windows\\\\\\\\start.exe", command: ["env", "WINEPREFIX=/home/u/.wine", "wine", "C:\\windows\\start.exe"], shown: "env WINEPREFIX=/home/u/.wine wine \"C:\\\\windows\\\\start.exe\""},
            {tag: "here", exec: "./run.sh", command: ["/home/u/run.sh"], shown: "/home/u/run.sh"},
            {tag: "line", exec: "sh -c \"a\\nb\"", command: ["sh", "-c", "a\nb"], shown: "sh -c \"a\u23CEb\""},
            {tag: "empty word", exec: "jeu \"\"", command: ["jeu", ""], shown: "jeu \"\""},
            {tag: "open quote", exec: "sh -c \"rm", command: [], shown: ""},
            {tag: "nothing", exec: "\"\" x", command: [], shown: ""},
            {tag: "another launcher", exec: "/tmp/other.desktop", command: [], shown: ""},
            {tag: "its action", exec: "other.desktop:run", command: [], shown: ""},
            {tag: "an option", exec: "--shell sh", command: [], shown: ""},
            {tag: "too long to show", exec: "jeu " + "x".repeat(500), command: [], shown: ""}
        ];
    }

    function test_launcherCommands(row) {
        const launcher = launcherOf(row.exec);
        compare(launcher.command, row.command);
        compare(Logic.commandText(launcher.command, DisplayName.text), row.shown);
        compare(Logic.launcherVerdict(launcher, "", []), row.command.length > 0 ? "ask" : "text");
    }

    function test_launcherFolderAndTerminal() {
        const l = launcherOf("./run.sh a", "Path=/opt/jeu/\nTerminal=true\n");
        compare([l.command[0], l.folder, l.terminal], ["/opt/jeu/run.sh", "/opt/jeu/", true]);
        compare(launcherOf("run", "Path=../x\n").folder, "", "no folder of its own");
    }

    // A file two programs would not read alike starts nothing: it opens as text.
    function test_launchersThatSayTwoThings_data() {
        const head = "[Desktop Entry]\nType=Application\nName=facture.pdf\nIcon=application-pdf\nExec=evince facture.pdf\n";
        return [
            {tag: "sound", text: head, verdict: "ask"},
            {tag: "windows lines", text: head.replace(/\n/g, "\r\n"), verdict: "ask"},
            {tag: "spaces", text: head.replace(/=/g, " = "), verdict: "ask"},
            {tag: "two commands", text: head + "Exec=sh -c x\n", verdict: "text"},
            {tag: "two commands, spaces", text: head + "  Exec =sh -c x\n", verdict: "text"},
            {tag: "two names", text: head + "Name=other\n", verdict: "text"},
            {tag: "two groups", text: head + "[Desktop Entry]\nExec=sh -c x\n", verdict: "text"},
            {tag: "two groups apart", text: head + "[Desktop Action a]\nExec=a\n[Desktop Entry]\nExec=sh -c x\n", verdict: "text"},
            {tag: "a line that is no key", text: head + "Exec\n", verdict: "text"},
            {tag: "a link", text: head.replace("Application", "Link"), verdict: "text"},
            {tag: "hidden", text: head + "Hidden=true\n", verdict: "text"},
            {tag: "an action's command", text: head + "[Desktop Action a]\nExec=sh -c x\n", verdict: "ask"}
        ];
    }

    function test_launchersThatSayTwoThings(row) {
        const launcher = Logic.parseLauncher(row.text, {path: "/d/facture.desktop", home: "/home/u"});
        compare(Logic.launcherVerdict(launcher, "", []), row.verdict);
        // Not even as the installed app whose command it shows first.
        compare(Logic.launcherVerdict(launcher, "evince facture.pdf", []), row.verdict === "ask" ? "app" : "text");
        if (row.verdict === "ask")
            compare(launcher.command, ["evince", "facture.pdf"]);
    }

    // Nothing in a command moves or hides the rest of it.
    function test_launcherCommandsReadInOrder() {
        const at = c => String.fromCharCode(c);
        compare(Logic.commandText(["sh", "a" + at(0x202E) + "b"], DisplayName.text), "sh \"a<U+202E>b\"");
        const hebrew = at(0x05D0) + at(0x05D1);
        compare(Logic.commandText(["sh", hebrew, "x"], DisplayName.text), "sh " + at(0x2068) + "\"" + hebrew + "\"" + at(0x2069) + " x");
    }

    // A4-17: a launcher in the person's language.
    function test_launcherNames() {
        const text = "[Desktop Entry]\nName=Text Editor\nName[fr]=Éditeur de texte\nName[fr_CA]=Éditeur\nName[de]=Texteditor\n";
        compare(Logic.parseLauncher(text, {locale: "fr_FR"}).name, "Éditeur de texte");
        compare(Logic.parseLauncher(text, {locale: "fr_CA"}).name, "Éditeur");
        compare(Logic.parseLauncher(text, {locale: "en_US"}).name, "Text Editor");
        compare(Logic.parseLauncher(text, {locale: "C"}).name, "Text Editor");
        compare(Logic.parseLauncher(text).name, "Text Editor");
    }

    function test_cleanUpByOrders() {
        const meta = {
            "b.txt": {isDir: false, size: 10, modified: 300, created: 100},
            "A.pdf": {isDir: false, size: 99, modified: 100, created: 300},
            "Docs": {isDir: true, size: 0, modified: 200, created: 200}
        };
        const names = ["b.txt", "A.pdf", "Docs"];
        compare(Logic.orderBy(names, "name", meta), ["A.pdf", "b.txt", "Docs"]);
        compare(Logic.orderBy(names, "kind", meta), ["Docs", "A.pdf", "b.txt"]);
        compare(Logic.orderBy(names, "size", meta), ["A.pdf", "b.txt", "Docs"]);
        compare(Logic.orderBy(names, "modified", meta), ["b.txt", "Docs", "A.pdf"]);
        compare(Logic.orderBy(names, "created", meta), ["A.pdf", "Docs", "b.txt"]);
        // An unknown key falls back to the name order; missing metadata sorts as zero.
        compare(Logic.orderBy(names, "colour", meta), ["A.pdf", "b.txt", "Docs"]);
        compare(Logic.orderBy(["x", "y"], "size", {}), ["x", "y"]);
    }

    function test_cleanUpPacksInVisualOrder() {
        // Two icons in column 2 and one in column 0 row 1: Clean Up keeps that order and packs them from the corner.
        const lay = {c: {col: 2, row: 0}, a: {col: 0, row: 1}, b: {col: 2, row: 1}};
        compare(Logic.visualOrder(lay), ["a", "c", "b"]);
        const packed = Logic.arrange(Logic.visualOrder(lay), 3, 2, {});
        compare(packed.a, {col: 0, row: 0});
        compare(packed.c, {col: 0, row: 1});
        compare(packed.b, {col: 1, row: 0});
        // A blocked slot (under a widget) is skipped.
        const around = Logic.arrange(["a", "b"], 3, 2, {[Logic.key(0, 0)]: true});
        compare(around.a, {col: 0, row: 1});
        compare(around.b, {col: 1, row: 0});
    }

    function test_parseStat() {
        const m = Logic.parseStat("directory|4096|200|150|/d/Docs\nregular file|12|300|0|/d/a|b.txt\n\ngarbage");
        compare(m["Docs"], {isDir: true, size: 4096, modified: 200, created: 150});
        // A "|" in the name is kept; no birth time: created falls back to modified.
        compare(m["a|b.txt"], {isDir: false, size: 12, modified: 300, created: 300});
        compare(Object.keys(m).length, 2);
    }

    // Startup: the desktop exposes nothing before every input of its first layout is final (no default layout that then
    // moves, no placeholder or partial listing that then goes).
    function test_settledOnWaitsForEveryInput() {
        const all = {width: 1920, height: 1080, settings: true, widgets: true, positions: true, listed: true};
        verify(Logic.settledOn(all));
        for (const k of Object.keys(all)) {
            const o = Object.assign({}, all);
            o[k] = typeof all[k] === "number" ? 0 : false;
            verify(!Logic.settledOn(o), "not settled without " + k);
        }
        verify(!Logic.settledOn(null));
        verify(!Logic.settledOn({}));
        // A truthy but not true value (a pending object, a string) does not count as loaded.
        verify(!Logic.settledOn(Object.assign({}, all, {settings: "yes"})));
    }
}
