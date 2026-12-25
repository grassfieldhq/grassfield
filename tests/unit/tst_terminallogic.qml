import QtQuick
import QtTest
import "../../apps/terminal/qml/Commands.js" as Commands
import "../../apps/terminal/qml/SplitLogic.js" as SplitLogic
import "../../apps/terminal/qml/TabsLogic.js" as TabsLogic

// The Terminal's pure helpers (docs/specs/terminal.md TM2, TM3, TM17, TM18, TM26): the tree of a tab's panes, the slots of its strip, and
// the actions with their keys.
TestCase {
    name: "TerminalLogic"

    readonly property size least: Qt.size(100, 60)

    function whole(v: real): real {
        return Math.round(v);
    }

    function placed(tree: var, width: real, height: real): var {
        return SplitLogic.layout(tree, Qt.rect(0, 0, width, height), 1, least, whole);
    }

    function at(placed: var, id: string): string {
        const p = placed.panes.find(q => q.id === id);
        return [p.x, p.y, p.width, p.height].join(" ");
    }

    // a | (b over c)
    function three(): var {
        return SplitLogic.split(SplitLogic.split(SplitLogic.pane("a"), "a", "row", "b"), "b", "column", "c");
    }

    function test_split_and_remove() {
        const tree = three();
        compare(SplitLogic.ids(tree).join(), "a,b,c");
        compare(tree.direction, "row");
        compare(tree.second.direction, "column");
        // What shared the split takes the place of the one that leaves.
        compare(JSON.stringify(SplitLogic.remove(tree, "b")), JSON.stringify(SplitLogic.split(SplitLogic.pane("a"), "a", "row", "c")));
        compare(SplitLogic.remove(tree, "a").direction, "column");
        compare(SplitLogic.remove(SplitLogic.pane("a"), "a"), null);
        // A pane that is not there changes nothing, not even the object.
        verify(SplitLogic.remove(tree, "x") === tree);
        verify(SplitLogic.split(tree, "x", "row", "y") === tree);
        compare(SplitLogic.ids(null).length, 0);
        compare(SplitLogic.ids(SplitLogic.split(null, "", "row", "a")).join(), "a");
    }

    function test_layout() {
        const p = placed(three(), 801, 601);
        compare(at(p, "a"), "0 0 400 601");
        compare(at(p, "b"), "401 0 400 300");
        compare(at(p, "c"), "401 301 400 300");
        compare(p.dividers.length, 2);
        compare(p.dividers.map(d => [d.path, d.direction, d.x, d.y, d.width, d.height].join(" ")).join(" | "), " row 400 0 1 601 | 2 column 401 300 400 1");
        // Panes and dividers cover the whole area, whatever its size.
        for (const width of [300, 333, 512, 1366]) {
            const q = placed(SplitLogic.setRatio(three(), "", 0.37), width, 400);
            compare(q.panes.find(r => r.id === "a").width + 1 + q.panes.find(r => r.id === "b").width, width);
        }
    }

    function test_least_size() {
        // The least size of a pane holds a divider back while there is room for both.
        const far = placed(SplitLogic.setRatio(three(), "", 0.99), 801, 601);
        compare(at(far, "a"), "0 0 700 601");
        compare(placed(SplitLogic.setRatio(three(), "", 0), 801, 601).panes[0].width, 100);
        // Without the room, the parts are what is asked.
        compare(placed(SplitLogic.setRatio(three(), "", 0.5), 101, 601).panes[0].width, 50);
        // Three in a row need three times the least width.
        const row = SplitLogic.split(SplitLogic.split(SplitLogic.pane("a"), "a", "row", "b"), "b", "row", "c");
        compare(SplitLogic.need(row, "row", 1, least), 302);
        compare(SplitLogic.need(row, "column", 1, least), 60);
        const p = placed(three(), 801, 601);
        verify(SplitLogic.canSplit(p, "a", "row", 1, least));
        verify(!SplitLogic.canSplit(placed(three(), 401, 601), "a", "row", 1, least));
        verify(!SplitLogic.canSplit(p, "x", "row", 1, least));
    }

    function test_dividers_move() {
        const tree = three(), p = placed(tree, 801, 601);
        compare(placed(SplitLogic.resized(tree, "a", "right", 20, p), 801, 601).panes[0].width, 420);
        compare(placed(SplitLogic.resized(tree, "b", "left", 20, p), 801, 601).panes[0].width, 380);
        // The divider closest to the pane, in that direction.
        compare(at(placed(SplitLogic.resized(tree, "c", "up", 20, p), 801, 601), "b"), "401 0 400 280");
        verify(SplitLogic.resized(tree, "a", "down", 20, p) === tree, "no divider under a pane that has the whole height");
        // One held by the least size starts from where it is seen.
        const held = SplitLogic.setRatio(tree, "", 0.99);
        compare(placed(SplitLogic.resized(held, "a", "left", 20, placed(held, 801, 601)), 801, 601).panes[0].width, 680);
        compare(SplitLogic.setRatio(tree, "2", 0.25).second.ratio, 0.25);
        compare(SplitLogic.setRatio(tree, "2", 0.25).ratio, 0.5);
        compare(SplitLogic.setRatio(tree, "", 7).ratio, 1);
    }

    function test_equal_panes() {
        const row = SplitLogic.split(SplitLogic.split(three(), "a", "row", "d"), "d", "row", "e");
        const p = placed(SplitLogic.equalized(row), 1203, 601);
        compare(p.panes.filter(q => q.id !== "c").map(q => q.width).join(), "300,300,300,300");
        verify(SplitLogic.equalized(null) === null);
    }

    function test_neighbours() {
        const p = placed(SplitLogic.setRatio(three(), "2", 0.3), 801, 601);
        compare(SplitLogic.neighbour(p, "a", "right"), "c", "the one that faces most of it");
        compare(SplitLogic.neighbour(p, "b", "left"), "a");
        compare(SplitLogic.neighbour(p, "b", "down"), "c");
        compare(SplitLogic.neighbour(p, "c", "up"), "b");
        compare(SplitLogic.neighbour(p, "a", "left"), null);
        compare(SplitLogic.neighbour(p, "x", "left"), null);
        compare(SplitLogic.neighbour(placed(three(), 801, 601), "a", "right"), "b", "the first of equals");
    }

    function test_described_and_back() {
        const tree = SplitLogic.setRatio(three(), "2", 0.25);
        const kept = SplitLogic.describe(tree, id => ({directory: "/" + id}));
        compare(kept.second.ratio, 0.25);
        compare(kept.second.second.directory, "/c");
        compare(JSON.stringify(SplitLogic.rebuild(kept, leaf => leaf.directory.slice(1))), JSON.stringify(tree));
        compare(SplitLogic.describe(null, () => ({})), null);
    }

    function test_tabs() {
        compare(TabsLogic.indexAfterClose(2, 1, 3), 1);
        compare(TabsLogic.indexAfterClose(0, 1, 3), 0);
        compare(TabsLogic.indexAfterClose(0, 0, 3), 0);
        compare(TabsLogic.indexAfterClose(2, 2, 3), 1);
        compare(TabsLogic.indexAfterClose(0, 0, 1), 0);
        compare(TabsLogic.tabWidth(300, 3), 100);
        compare(TabsLogic.tabWidth(300, 0), 300);
        compare(TabsLogic.slotAt(-5, 100, 3), 0);
        compare(TabsLogic.slotAt(150, 100, 3), 1);
        compare(TabsLogic.slotAt(900, 100, 3), 2);
        compare(TabsLogic.slotAt(10, 0, 3), 0);
        // The others make room for the dragged one: in its strip, in another, and once it has left.
        compare([0, 1, 2].map(i => TabsLogic.visualSlot(i, 0, 2)).join(), "2,0,1");
        compare([0, 1, 2].map(i => TabsLogic.visualSlot(i, 2, 0)).join(), "1,2,0");
        compare([0, 1, 2].map(i => TabsLogic.visualSlot(i, -1, 1)).join(), "0,2,3");
        compare([0, 1, 2].map(i => TabsLogic.visualSlot(i, 0, -1)).join(), "0,0,1");
        compare(TabsLogic.moved(["a", "b", "c"], 0, 2).join(), "b,c,a");
        compare(TabsLogic.moved(["a", "b", "c"], 2, -4).join(), "c,a,b");
        compare(TabsLogic.moved(["a", "b", "c"], 7, 0).join(), "a,b,c");
        compare(TabsLogic.sessionsOf([{sessions: ["a", "b"]}, {sessions: []}, {sessions: ["c"]}]).join(), "a,b,c");
        compare(TabsLogic.sessionsOf([]).length, 0);
    }

    // A tab of another process has panes this one does not hold.
    function test_dropped_tab() {
        compare(TabsLogic.tabIdFrom("42:7", 42), 7);
        compare(TabsLogic.tabIdFrom("43:7", 42), -1);
        for (const text of ["", "42", "42:", "42:x", " 42:7", "42:7:1", undefined])
            compare(TabsLogic.tabIdFrom(text, 42), -1);
    }

    function test_actions() {
        const ids = Commands.all.map(c => c.id);
        compare(ids.filter((id, i) => ids.indexOf(id) !== i).join(), "", "every action once");
        const keys = Commands.all.reduce((all, c) => all.concat(c.keys), []);
        compare(keys.filter((k, i) => keys.indexOf(k) !== i).join(), "", "no keys for two actions");
        // Ctrl alone with a letter is the program's.
        compare(keys.filter(k => /^Ctrl\+[A-Z]$/.test(k)).join(), "");
    }

    function test_changed_keys() {
        const first = Commands.bindings({});
        compare(first.find.join(), "Ctrl+Shift+F,Meta+F");
        compare(Object.keys(first).length, Commands.all.length);
        let changed = Commands.withKeys({}, "clear", ["Ctrl+Alt+K"]);
        changed = Commands.withKeys(changed, "print", []);
        const now = Commands.bindings(changed);
        compare(now.clear.join(), "Ctrl+Alt+K");
        compare(now.print.length, 0);
        compare(Commands.usedBy(now, "Ctrl+Alt+K", "find").join(), "clear");
        compare(Commands.usedBy(now, "Ctrl+Alt+K", "clear").length, 0);
        // The first keys again: nothing is written for it.
        compare(Object.keys(Commands.withKeys(changed, "clear", ["Ctrl+Shift+K", "Meta+K"])).join(), "print");
        compare(changed.clear.join(), "Ctrl+Alt+K", "what was given is not changed");
    }

    function test_matching() {
        const rows = ["New Window", "New Tab", "Move Tab to New Window", "Nouvel onglet", "Réglages…", "Aller à l’onglet 1"].map((n, i) => ({id: String(i), name: n}));
        const found = typed => Commands.matching(rows, typed).map(r => r.id).join("");
        compare(found(""), "012345");
        compare(found("new"), "012");
        compare(found("tab"), "12", "a word that starts with it before one that has it inside");
        compare(found("WINDOW new"), "02");
        compare(found("reglages"), "4", "accents do not count");
        compare(found("onglet"), "35");
        compare(found("xyz"), "");
        compare(found("  "), "012345");
    }

    Item {
        id: field
        property string done: ""
        function copy(): void {
            field.done += "copy ";
        }
        function paste(): void {
            field.done += "paste ";
        }
        function selectAll(): void {
            field.done += "all ";
        }
    }

    function test_keys_in_a_field() {
        for (const action of ["copy", "paste", "select-all"])
            verify(Commands.inField(field, action));
        verify(!Commands.inField(field, "find"));
        compare(field.done, "copy paste all ");
    }
}
