import QtQuick
import QtTest
import "../../shell/lib/WindowSets.js" as Sets
import "../../shell/platform/Minimized.js" as Minimized
import "../../shell/platform/WindowTiling.js" as WindowTiling

// Mise en place (docs/specs/window-tools.md § 3): what is kept, how it reads back, and which window and which desktop each place takes.
TestCase {
    name: "WindowSets"

    readonly property var files: ({app: "org.example.Files", display: "Studio|A1", desktop: 1, frame: [0, 0, 500, 1000], layout: "user-1", zone: 0})
    readonly property var web: ({app: "web", display: "Studio|A1", desktop: 2, frame: [100, 50, 600, 700]})

    function test_storedSetsAreReadBackClean() {
        const raw = [
            {id: "set-1", name: "  Work\n", windows: [Object.assign({title: "Secret plan", exec: "sh -c x"}, files), web]},
            {id: "set-1", name: "Twice", windows: [web]},
            {id: "work", name: "Bad id", windows: [web]},
            {id: "set-2", name: " ", windows: [web]},
            {id: "set-3", name: "Nothing", windows: []},
            {id: "set-4", name: "Bad places", windows: [{app: "a/b", display: "D", desktop: 1, frame: [0, 0, 1, 1]}, null, "x"]},
            null
        ];
        compare(Sets.fromStored(raw, 40), [{id: "set-1", name: "Work", windows: [files, web]}]);
        compare(Sets.fromStored({}, 40), []);
        compare(Sets.fromStored(undefined, 40), []);
        compare(Sets.fromStored([{id: "set-1", name: "abcdef", windows: [web]}], 3)[0].name, "abc");
    }

    function test_onlyAppsAndPlacesAreKept() {
        const kept = Sets.placeOf(Object.assign({title: "t", address: "0x1", document: "/home/a", command: "c", pid: 3}, files));
        compare(Object.keys(kept).sort(), ["app", "desktop", "display", "frame", "layout", "zone"]);
        compare(Object.keys(Sets.placeOf(Object.assign({place: "top-left"}, web))).sort(), ["app", "desktop", "display", "frame", "place"]);
    }

    function test_aPlaceOutOfBounds_data() {
        return [
            {tag: "no app", change: {app: ""}},
            {tag: "a path", change: {app: "/usr/bin/x"}},
            {tag: "two lines", change: {app: "a\nb"}},
            {tag: "no display", change: {display: ""}},
            {tag: "desktop 0", change: {desktop: 0}},
            {tag: "desktop 65", change: {desktop: 65}},
            {tag: "a frame past the display", change: {frame: [600, 0, 500, 100]}},
            {tag: "an empty frame", change: {frame: [0, 0, 0, 100]}},
            {tag: "a frame of words", change: {frame: ["0", 0, 1, 1]}}
        ];
    }
    function test_aPlaceOutOfBounds(data) {
        compare(Sets.placeOf(Object.assign({}, web, data.change)), null);
    }

    // A layout removed in the editor: a later one may get its id.
    function test_aLayoutThatIsGoneLeavesTheFrame() {
        const sets = [{id: "set-1", name: "Work", windows: [files, web]}, {id: "set-2", name: "Home", windows: [web]}];
        const next = Sets.withoutLayouts(sets, ["user-1"]);
        compare(next[0].windows, [{app: files.app, display: files.display, desktop: 1, frame: files.frame}, web]);
        compare(next[1], sets[1]);
        verify(Sets.withoutLayouts(sets, ["user-2"]) === sets, "nothing named it");
    }

    function test_aTileThatDoesNotReadLeavesTheFrame() {
        for (const bad of [{layout: "user-1"}, {layout: "user-1", zone: 8}, {layout: "X\"", zone: 1}, {place: "Left!"}, {place: 4}])
            compare(Sets.placeOf(Object.assign({}, web, bad)), web);
    }

    // Joined windows (tiling.md TL43): kept with their number, joined again once all of them are where they go.
    function test_joinedWindows() {
        compare(Sets.placeOf(Object.assign({}, web, {joined: 2})).joined, 2);
        for (const bad of [0, 25, 1.5, "1", null])
            compare(Sets.placeOf(Object.assign({}, web, {joined: bad})), web, String(bad));
        const groups = [{members: [{address: "a"}, {address: "b"}]}, {members: [{address: "c"}, {address: "d"}]}];
        compare(Sets.joinedPlace(groups, "d"), {joined: 2});
        compare(Sets.joinedPlace(groups, "e"), {});
        compare(Sets.joinedPlace(null, "a"), {});
        const step = (joined, state, desktop) => ({place: {joined: joined}, state: state, goal: {desktop: desktop}, toplevel: {}});
        const two = [step(1, "done", 3), step(1, "done", 3), step(undefined, "done", 3)];
        compare(Sets.joinedReady(two), [[two[0], two[1]]]);
        compare(Sets.joinedReady([step(1, "done", 3), step(1, "moved", 3)]), [], "one is on its way");
        compare(Sets.joinedReady([step(1, "done", 3), step(1, "left", 3)]), [], "one never came");
        compare(Sets.joinedReady([step(1, "done", 3), step(1, "done", 4)]), [], "on two desktops");
        compare(Sets.joinedReady([step(1, "done", 3), step(1, "left", 3), step(1, "done", 3)]).length, 1, "the two that came");
    }

    // A display's identity is its maker's text: two spaces or a space at its end are kept as they are.
    function test_theIdentityIsKeptAsItIs() {
        compare(Sets.placeOf(Object.assign({}, web, {display: "Studio  27 |A1"})).display, "Studio  27 |A1");
        compare(Sets.placeOf(Object.assign({}, web, {display: "Studio\n"})), null);
    }

    function test_theList() {
        const n = "%1 %2";
        let sets = Sets.added([], "Work", [web], n, 40);
        sets = Sets.added(sets, "Mail", [files], n, 40);
        compare(sets.map(s => s.id), ["set-1", "set-2"]);
        compare(Sets.renamed(sets, "set-1", " Code ", n, 40)[0].name, "Code");
        compare(Sets.renamed(sets, "set-1", "  ", n, 40), sets);
        // No two with one name.
        compare(Sets.renamed(sets, "set-1", "Mail", n, 40).map(s => s.name), ["Mail 2", "Mail"]);
        compare(Sets.renamed(sets, "set-1", "Work", n, 40).map(s => s.name), ["Work", "Mail"]);
        compare(Sets.added(sets, "Mail", [web], n, 40)[2].name, "Mail 2");
        const one = Sets.removed(sets, "set-1");
        compare(one.map(s => s.id), ["set-2"]);
        compare(Sets.added(one, "Again", [web], n, 40)[1].id, "set-1");
        compare(Sets.added(one, "", [web], n, 40), one);
        compare(Sets.added(one, "Empty", [], n, 40), one);
        let many = [];
        for (let i = 0; i < 20; i++)
            many = Sets.added(many, "S" + i, [web], n, 40);
        compare(many.length, 16);
        verify(!Sets.canAdd(many));
    }

    function test_aFreeName() {
        compare(Sets.freeName([], "Set %1"), "Set 1");
        compare(Sets.freeName([{name: "Set 1"}, {name: "Set 3"}], "Set %1"), "Set 2");
    }

    function test_frames() {
        const area = {x: 1920, y: 28, w: 1600, h: 872};
        const frame = Sets.frameOf({x: 1920, y: 28, w: 800, h: 872}, area);
        compare(frame, [0, 0, 500, 1000]);
        compare(Sets.boxOf(frame, area), {x: 1920, y: 28, w: 800, h: 872});
        // Partly off the display: kept, brought inside it.
        compare(Sets.frameOf({x: 1820, y: 28, w: 800, h: 436}, area), [0, 0, 500, 500]);
        compare(Sets.frameOf({x: 3400, y: 800, w: 800, h: 436}, area), [500, 500, 500, 500]);
        compare(Sets.frameOf({x: 1920, y: 0, w: 5000, h: 5000}, area), [0, 0, 1000, 1000]);
        for (const f of [Sets.frameOf({x: 1933, y: 77, w: 611, h: 333}, area)])
            verify(Sets.frameOk(f));
    }

    function test_openWindowsAreUsedFirst() {
        const places = [web, Object.assign({}, web, {desktop: 1}), files];
        const open = [
            {key: "a", app: "web", display: "Other|B", desktop: 1},
            {key: "b", app: "web", display: "Studio|A1", desktop: 1},
            {key: "c", app: "mail", display: "Studio|A1", desktop: 1}
        ];
        // The window already on the place's desktop, then any other; none twice; an app with none starts.
        compare(Sets.matched(places, open), ["a", "b", ""]);
        compare(Sets.matched([web], open), ["b"]); // its display before another one
        compare(Sets.matched([web], []), [""]);
    }

    function test_whereThePlacesGo() {
        const screens = [{name: "eDP-1", identity: "Built|1", desktops: [1, 4]}, {name: "DP-1", identity: "Studio|A1", desktops: [2]}];
        const at = (display, desktop) => ({display: display, desktop: desktop});
        const goals = Sets.targets([at("Studio|A1", 1), at("Studio|A1", 3), at("Studio|A1", 5), at("Studio|A1", 3), at("Gone|9", 2), at("Gone|9", 3)], screens, 7);
        compare(goals.map(g => g.screen), ["DP-1", "DP-1", "DP-1", "DP-1", "eDP-1", "eDP-1"]);
        compare(goals[0], {screen: "DP-1", desktop: 2, fresh: false});
        compare(goals[4], {screen: "eDP-1", desktop: 4, fresh: false}); // a display that is gone: the main one
        // New desktops: one for a number, in their order, never the same one on two displays.
        compare(goals.map(g => g.fresh), [false, true, true, true, false, true]);
        compare(goals.filter(g => g.fresh).map(g => g.desktop), [8, 9, 8, 7]);
        compare(Sets.targets([web], [], 3), [null]);
        // Shown: the front place's desktop on each display, the front one of all last.
        compare(Sets.shownFirst(goals).map(g => g.screen + g.desktop), ["DP-18", "eDP-17"]);
    }

    function test_theRequests() {
        compare(Minimized.frameRequests("0xAB", {x: 10, y: -20, w: 300, h: 200}), [
            "hl.dsp.window.resize({ x = 300, y = 200, exact = true, window = \"address:0xab\" })",
            "hl.dsp.window.move({ x = 10, y = -20, exact = true, window = \"address:0xab\" })"
        ]);
        compare(Minimized.frameRequests("zz", {x: 1, y: 1, w: 1, h: 1}), []);
        compare(Minimized.frameRequests("0xab", {x: 1, y: 1, w: 0, h: 1}), []);
        compare(Minimized.frameRequests("0xab", {x: 1.5, y: 1, w: 1, h: 1}), []);
        compare(Minimized.frameRequests("0xab", null), []);
    }

    function test_theTilesOfTheReply() {
        const reply = windows => JSON.stringify({v: "gfc/1", type: "tiling", outputs: [{name: "eDP-1", windows: windows}]});
        const tile = (address, more) => Object.assign({address: address, state: "tiled", place: "", layout: "", zone: 0, sides: ""}, more);
        compare(WindowTiling.parseTiles(reply([
            tile("a1", {place: "left"}),
            tile("a2", {layout: "user-1", zone: 2}),
            tile("a3", {layout: "user-1", zone: 0, zones: [0, 1]}), // several zones: its frame says it
            tile("a4", {place: "left", sides: "right"}), // extended: its frame says it
            tile("a5", {place: "fill", state: "suspended"})
        ])), {a1: {place: "left"}, a2: {layout: "user-1", zone: 2}});
        compare(WindowTiling.parseTiles("{"), null);
        compare(WindowTiling.parseTiles("{}"), null);
    }
}
