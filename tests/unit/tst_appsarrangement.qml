import QtQuick
import QtTest
import "../../shell/apps/Arrangement.js" as Arrangement

// The person's own arrangement of the Apps panel (docs/specs/apps.md A13; audit A11-50): what they placed first, in their order, then
// the rest by name, folders among them; every change leaves the order exactly as it is seen, and an app that goes and comes back finds
// its place.
TestCase {
    name: "AppsArrangement"

    readonly property var apps: ["agenda", "bureau", "calc", "dessin", "echecs", "files"]

    function names(state) {
        return key => Arrangement.isFolder(key) ? Arrangement.folder(state, key).name.toLowerCase() : key;
    }

    function shownOrder(state, installed) {
        const name = names(state);
        return Arrangement.topLevel(state, installed || apps, (a, b) => name(a) < name(b));
    }

    function moved(state, key, to) {
        return Arrangement.move(state, shownOrder(state), key, to, "");
    }

    function test_withoutAnArrangementByName() {
        compare(shownOrder(Arrangement.empty()), apps);
        compare(shownOrder(Arrangement.parse("")), apps);
        compare(Arrangement.empty().view, "grid");
    }

    function test_placedAppsComeFirstThenTheRestByName() {
        const s = moved(Arrangement.empty(), "files", 0);
        compare(s.placed, ["files"]);
        compare(shownOrder(s), ["files", "agenda", "bureau", "calc", "dessin", "echecs"]);
        const t = moved(s, "calc", 1);
        compare(t.placed, ["files", "calc"]);
        compare(shownOrder(t, apps.concat(["bravo"]).sort()), ["files", "calc", "agenda", "bravo", "bureau", "dessin", "echecs"], "a new app goes by its name");
        compare(Arrangement.empty().placed, [], "a change gives a new state");
    }

    function test_everyMoveIsSeenAsMade() {
        // Whatever goes wherever, the order shown is the one made.
        let s = Arrangement.empty();
        const steps = [["files", 0], ["calc", 4], ["agenda", 5], ["files", 3], ["dessin", 0], ["echecs", 1], ["files", 0], ["agenda", 2]];
        for (const [key, to] of steps) {
            const want = shownOrder(s);
            want.splice(want.indexOf(key), 1);
            want.splice(to, 0, key);
            s = moved(s, key, to);
            compare(shownOrder(s), want, key + " to " + to);
        }
        compare(shownOrder(Arrangement.byName(s)), apps);
        compare(moved(s, "nowhere", 0), s, "what is not shown does not move");
    }

    function test_folders() {
        const made = Arrangement.newFolder(Arrangement.empty(), shownOrder(Arrangement.empty()), "Bureau 2", ["dessin", "calc"]);
        const id = made.id;
        let s = made.state;
        compare(id, "folder:1");
        compare(shownOrder(s), ["agenda", "bureau", id, "echecs", "files"], "in the place of its first app");
        compare(Arrangement.folderApps(s, id, apps), ["dessin", "calc"]);
        s = Arrangement.addToFolder(s, id, "agenda");
        compare(Arrangement.folderApps(s, id, apps), ["dessin", "calc", "agenda"]);
        s = Arrangement.move(s, Arrangement.folderApps(s, id, apps), "agenda", 0, id);
        compare(Arrangement.folderApps(s, id, apps), ["agenda", "dessin", "calc"], "its own order");
        s = Arrangement.rename(s, id, "  Zone\nde travail ");
        compare(Arrangement.folder(s, id).name, "Zone de travail");
        compare(shownOrder(s), ["bureau", id, "echecs", "files"], "a new name does not move it");
        compare(shownOrder(Arrangement.byName(s)), ["bureau", "echecs", "files", id], "by name, a folder goes by its own");
        compare(Arrangement.rename(s, id, "  "), s, "a folder keeps a name");
        s = moved(s, id, 0);
        compare(shownOrder(s)[0], id, "a folder is placed as an app is");
        s = Arrangement.takeOut(s, "dessin");
        compare(shownOrder(s), [id, "bureau", "dessin", "echecs", "files"]);
        s = Arrangement.removeFolder(s, id);
        compare(shownOrder(Arrangement.byName(s)), apps, "its apps come back");
        compare(s.placed, ["bureau"], "the rest keeps its place");
    }

    function test_aFolderTakesThePlaceOfAPlacedApp() {
        const s = moved(moved(Arrangement.empty(), "files", 0), "calc", 1);
        const made = Arrangement.newFolder(s, shownOrder(s), "Z", ["files", "echecs"]);
        compare(made.state.placed, [made.id, "calc"]);
        compare(shownOrder(made.state), [made.id, "calc", "agenda", "bureau", "dessin"]);
        // The last app out: the folder goes.
        const out = Arrangement.takeOut(Arrangement.takeOut(made.state, "files"), "echecs");
        compare(out.folders, []);
        compare(out.placed, ["calc"]);
        compare(Arrangement.newFolder(s, shownOrder(s), "Z", ["folder:1"]), null, "a folder holds apps only");
    }

    function test_whatIsNotInstalledKeepsItsPlace() {
        const made = Arrangement.newFolder(moved(Arrangement.empty(), "files", 0), apps, "Jeux", ["echecs"]);
        const s = made.state;
        const without = apps.filter(a => a !== "echecs" && a !== "files");
        compare(shownOrder(s, without), ["agenda", "bureau", "calc", "dessin"], "an empty folder does not show");
        const later = Arrangement.move(s, shownOrder(s, without), "calc", 0, "");
        verify(later.placed.indexOf("files") > 0, "the missing app is not forgotten");
        verify(shownOrder(later).indexOf(made.id) >= 0 && shownOrder(later)[0] === "calc");
    }

    function test_theFileRoundTripsAndBadPartsAreLeftOut() {
        let s = Arrangement.withView(moved(Arrangement.newFolder(Arrangement.empty(), apps, "Jeux", ["echecs"]).state, "files", 0), "list");
        compare(Arrangement.parse(Arrangement.serialize(s)), s);
        compare(Arrangement.withView(s, "spiral").view, "list");
        const read = Arrangement.parse(JSON.stringify({v: 1, view: "x", placed: ["a", 3, "a", "folder:9", "c", "folder:2"],
            folders: [{id: "folder:2", name: "B", apps: ["c", "d", "folder:3"]}, {id: "folder:2", name: "twice", apps: ["e"]}, {id: "nope", apps: ["f"]}, {id: "folder:4", apps: ["d"]}, 7]}));
        compare(read, {view: "grid", placed: ["a", "folder:2"], folders: [{id: "folder:2", name: "B", apps: ["c", "d"]}]});
        compare(Arrangement.parse("{\"v\": 2, \"placed\": [\"a\"]}"), Arrangement.empty(), "a newer file is not read as this one");
    }

    function test_whereADropLands() {
        // Three columns of 100 x 100, seven items.
        const at = (x, y) => Arrangement.dropAt(x, y, 7, 3, 100, 100, false);
        compare(at(50, 50), {index: 0, onto: 0}, "the middle of a cell: onto it");
        compare(at(10, 50), {index: 0, onto: -1}, "its start: before it");
        compare(at(190, 50), {index: 2, onto: -1}, "its end: after it");
        compare(at(290, 150), {index: 6, onto: -1});
        compare(at(250, 250), {index: 7, onto: -1}, "past the last one: at the end");
        compare(at(-20, -20), {index: 0, onto: -1});
        const row = (x, y) => Arrangement.dropAt(x, y, 7, 1, 300, 48, true);
        compare(row(200, 50), {index: 1, onto: -1});
        compare(row(200, 72), {index: 1, onto: 1});
        compare(row(200, 94), {index: 2, onto: -1});
    }
}
