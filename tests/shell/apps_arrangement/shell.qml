pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.apps
import qs.services

// The person's own arrangement on the REAL Apps controller (scripts/dev/test.sh: `qs -p tests/shell/apps_arrangement`, offscreen; prints
// "apps-arrangement: PASS" or the failures; docs/specs/apps.md A13 to A15, audits A11-50, A13-08, A13-06):
// - an app goes first, before, after and into a folder from its menu; a folder opens, is named, and comes back apart;
// - a search and a category look through the folders, and move nothing;
// - the menu offers the Dock, the moves and Uninstall, and says why an app stays;
// - the order comes back from the text that is written.
ShellRoot {
    id: root

    property var failures: []

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    AppsController {
        id: c
    }

    function ids(): string {
        return c.items.map(i => i.id).join(" ");
    }

    function choose(key: string, id: string): void {
        c.openMenu(key);
        c.runMenu(id);
    }

    function has(key: string, id: string): bool {
        c.openMenu(key);
        const row = c.menuModel.find(r => r.id === id);
        c.menuKey = "";
        return row !== undefined && row.enabled !== false;
    }

    function run(): void {
        // Five apps of our own instead of the machine's.
        const recs = ["a", "b", "c", "d", "e"].map(n => ({id: "app." + n, name: n.toUpperCase(), genericName: "", comment: "What " + n + " does", keywords: [], icon: "", entry: null, category: n === "e" ? "games" : "utilities"}));
        const cache = {};
        for (const r of recs)
            cache[r.id] = {key: "app:" + r.id, id: r.id, name: r.name, detail: r.comment, rec: r, folder: false, apps: []};
        c.records = recs;
        c.itemById = cache;
        c.groups = {all: recs.map(r => cache[r.id]), utilities: recs.slice(0, 4).map(r => cache[r.id]), games: [cache["app.e"]]};
        c.chips = ["all", "utilities", "games"];
        c.rebuildItems();
        check("by name at first", ids() === "app.a app.b app.c app.d app.e");
        choose("app.d", "first");
        check("first from its menu", ids() === "app.d app.a app.b app.c app.e");
        choose("app.d", "later");
        check("after", ids() === "app.a app.d app.b app.c app.e");
        choose("app.b", "earlier");
        check("before", ids() === "app.a app.b app.d app.c app.e");
        check("no move past an end", !has("app.a", "earlier") && !has("app.a", "first") && !has("app.e", "later") && has("app.a", "later"));

        // The keys move what is selected, and the selection follows.
        c.setZone("grid");
        c.selected = 4;
        c.place("app.e", 3);
        check("the selection follows", ids() === "app.a app.b app.d app.e app.c" && c.selected === 3);
        c.setZone("search");

        // Folders.
        c.dropOnto("app.c", "app.a");
        check("two apps make a folder, which opens", c.folderId === "folder:1" && ids() === "app.a app.c");
        c.renameFolder("folder:1", "Travail");
        check("named", c.nameOf("folder:1") === "Travail");
        check("an app of the folder can go out", has("app.c", "takeOut"));
        choose("app.c", "first");
        check("moved in the folder", ids() === "app.c app.a");
        c.leaveFolder();
        check("back among the others, at the app's place", c.folderId === "" && ids() === "folder:1 app.b app.d app.e");
        check("the folder says its apps", c.items[0].folder && c.items[0].name === "Travail" && c.items[0].apps.length === 2);
        c.dropOnto("app.e", "folder:1");
        check("dropped on it", ids() === "folder:1 app.b app.d");
        choose("app.b", "into:folder:1");
        check("sent to it", ids() === "folder:1 app.d");
        c.dropOnto("folder:1", "app.d");
        check("a folder goes into nothing", ids() === "folder:1 app.d");
        c.activate(c.items[0]);
        check("a click opens it", c.folderId === "folder:1" && c.items.length === 4);
        c.leaveFolder();

        // A category and a search look through the folders.
        c.selectCategory("utilities");
        check("a category shows every app of its own", c.items.length === 4 && c.arranged.length === 0);
        check("...and moves nothing in it", !has("app.a", "earlier"));
        c.selectCategory("all");
        c.setQuery("B");
        check("a search finds an app of a folder", c.items.length > 0 && c.items[0].id === "app.b");
        c.setQuery("zzqqxx");
        check("nothing found", c.items.length === 0 && c.searching);
        c.setQuery("");

        // The view, the names again, the folder apart.
        choose(c.viewChip, "viewList");
        check("as a list, one a row", c.listView && c.grid.cols === 1);
        choose(c.viewChip, "viewGrid");
        choose("folder:1", "ungroup");
        check("apart, every app is back", c.items.length === 5 && !c.items.some(i => i.folder));
        choose(c.viewChip, "byName");
        check("by name again", ids() === "app.a app.b app.c app.d app.e");

        // The rest of the menu.
        const before = Settings.dockPinned;
        check("the Dock", has("app.a", "keepInDock") || has("app.a", "outOfDock"));
        c.openMenu("app.a");
        check("uninstall waits for the Store", c.menuModel.find(r => r.id === "uninstall").enabled === false);
        c.removableMap = {"app.a": {app: "pkg:a", name: "A", block: ""}, "app.b": {app: "pkg:b", name: "B", block: "system"}};
        c.removableKnown = true;
        check("...then offers it", c.menuModel.find(r => r.id === "uninstall").enabled === true);
        c.openMenu("app.b");
        const stays = c.menuModel.find(r => r.id === "uninstall");
        check("...or says why not", stays.enabled === false && stays.detail !== "");
        c.menuKey = "";
        check("nothing was kept in the Dock by looking", Settings.dockPinned === before);
        // The stops of the row under the heading, for the keyboard.
        c.setZone("chips");
        c.moveChip(10);
        check("the View button ends the chips", c.chipFocus === c.viewChip);
    }

    Timer {
        interval: 300
        running: true
        onTriggered: {
            root.run();
            if (root.failures.length === 0) {
                console.log("apps-arrangement: PASS");
                Qt.exit(0);
            } else {
                console.log("apps-arrangement: FAIL " + root.failures.join(", "));
                Qt.exit(1);
            }
        }
    }
}
