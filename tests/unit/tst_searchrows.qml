pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../../shell/search/KeyedRows.js" as KeyedRows

// Search results as keyed rows updated in place (audit B-05): the results ListView's model was a JS array replaced on every
// keystroke (and again when the file hits landed), so the view reset and every row delegate was destroyed and made again
// inside onTextChanged. Search.setResults now brings a ListModel of {key, itemIndex} in line by key (KeyedRows.sync).
// - the rows follow the keys in order, itemIndex is the position, duplicate keys still give one row each;
// - a result that stays keeps its delegate (no destruction, no creation) across keystrokes and the file hits' arrival;
// - a seeded random sequence of key lists always ends with the model equal to the keys;
// - lot 5 (cahier des charges section 6.6, docs/design-system.md section 12.8): the first row of each group carries its group's
//   header (`header`), updated in place with the row, and the list knows where each row ends with the headers counted.
TestCase {
    id: tc

    name: "SearchRows"
    width: 300
    height: 600
    visible: true
    when: windowShown

    property var created: ({})
    property var destroyed: ({})

    ListModel {
        id: rows
    }

    ListView {
        id: view
        width: 300
        height: 600
        model: rows
        delegate: Item {
            id: d
            required property string key
            required property int itemIndex
            required property string header
            readonly property string myKey: key
            width: 300
            height: 20
            Component.onCompleted: tc.created[d.myKey] = (tc.created[d.myKey] || 0) + 1
            Component.onDestruction: tc.destroyed[d.myKey] = (tc.destroyed[d.myKey] || 0) + 1
        }
    }

    function init() {
        rows.clear();
        tc.created = {};
        tc.destroyed = {};
    }

    function keysOf() {
        const out = [];
        for (let i = 0; i < rows.count; i++) {
            compare(rows.get(i).itemIndex, i, "itemIndex is the position");
            out.push(rows.get(i).key);
        }
        return out;
    }

    function test_followsTheKeys() {
        KeyedRows.sync(rows, ["app:firefox", "cmd:lock", "file:/a"]);
        compare(keysOf(), ["app:firefox", "cmd:lock", "file:/a"]);
        KeyedRows.sync(rows, ["file:/a", "app:firefox"]);
        compare(keysOf(), ["file:/a", "app:firefox"]);
        KeyedRows.sync(rows, ["calc", "calc", "app:x"]);
        compare(keysOf(), ["calc", "calc#1", "app:x"], "a repeated key still gives its own row");
        KeyedRows.sync(rows, []);
        compare(rows.count, 0);
    }

    function test_rowsThatStayKeepTheirDelegate() {
        // Typing "f", "fi", "fir", "fire", then the file hits land: the apps that still match keep their rows.
        const steps = [
            ["top:app:files", "app:firefox", "app:foot", "app:fractal", "cmd:forcequit"],
            ["top:app:firefox", "app:files", "cmd:find"],
            ["top:app:firefox", "app:files"],
            ["top:app:firefox"],
            ["top:app:firefox", "file:/home/u/fire.txt", "file:/home/u/fireworks.png"]
        ];
        KeyedRows.sync(rows, steps[0]);
        waitForRendering(view);
        tc.created = {};
        const stats = KeyedRows.sync(rows, steps[1]);
        compare(stats.inserted, 3, "the new keys only");
        compare(tc.destroyed["app:firefox"], undefined, "app:firefox stayed: no destruction");
        tryVerify(() => tc.destroyed["app:fractal"] === 1, 1000, "a row that left is destroyed");
        for (let i = 2; i < steps.length; i++) {
            KeyedRows.sync(rows, steps[i]);
            compare(keysOf(), steps[i]);
        }
        waitForRendering(view);
        compare(tc.created["top:app:firefox"], 1, "the Top Hit row was made once, at the second keystroke, and kept since");
        compare(tc.destroyed["top:app:firefox"], undefined);
        compare(tc.created["file:/home/u/fire.txt"], 1);
    }

    function test_randomSequences() {
        let seed = 7;
        const rnd = n => {
            seed = (seed * 1103515245 + 12345) & 0x7fffffff;
            return seed % n;
        };
        const pool = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l"];
        for (let round = 0; round < 300; round++) {
            const n = rnd(pool.length + 1);
            const keys = [];
            for (let i = 0; i < n; i++)
                keys.push(pool[rnd(pool.length)]);
            KeyedRows.sync(rows, keys);
            compare(keysOf(), KeyedRows.uniqueKeys(keys), "round " + round);
        }
    }

    function headersOf() {
        const out = [];
        for (let i = 0; i < rows.count; i++)
            out.push(rows.get(i).header);
        return out;
    }

    // The first row of a group carries the group's title, the others none (KeyedRows.headers).
    function test_headersOpenEachGroup() {
        const titles = {top: "Best Result", apps: "Applications", commands: "Commands"};
        compare(KeyedRows.headers(["top", "apps", "apps", "commands"], id => titles[id]), ["Best Result", "Applications", "", "Commands"]);
        compare(KeyedRows.headers([], id => titles[id]), []);
        compare(KeyedRows.headers(["clip", "clip"], id => undefined), ["", ""], "no title, no header");
    }

    // A row that stays keeps its delegate while its header changes (an app moves from its group's top, or a group opens on it).
    function test_headersFollowTheRowsInPlace() {
        KeyedRows.sync(rows, ["top:app:files", "app:firefox", "app:foot"], ["Best Result", "Applications", ""]);
        compare(headersOf(), ["Best Result", "Applications", ""]);
        waitForRendering(view);
        tc.created = {};
        tc.destroyed = {};
        // "firefox" leaves; "foot" now opens Applications: same delegate, new header.
        KeyedRows.sync(rows, ["top:app:files", "app:foot", "cmd:find"], ["Best Result", "Applications", "Commands"]);
        compare(keysOf(), ["top:app:files", "app:foot", "cmd:find"]);
        compare(headersOf(), ["Best Result", "Applications", "Commands"]);
        compare(tc.destroyed["app:foot"], undefined, "the row stayed: its header changed in place");
        // A move keeps its header in step too.
        KeyedRows.sync(rows, ["app:foot", "top:app:files"], ["Applications", ""]);
        compare(headersOf(), ["Applications", ""]);
        // Without headers (the Clipboard view): none.
        KeyedRows.sync(rows, ["clip:1", "clip:2"]);
        compare(headersOf(), ["", ""]);
    }

    // Where a row ends, the headers counted (the list scrolls to the top while the selected row is in the first screenful).
    function test_rowBottom() {
        const h = ["Best Result", "Applications", "", "Commands"];
        compare(KeyedRows.rowBottom(h, 0, 63, 32), 95);
        compare(KeyedRows.rowBottom(h, 1, 63, 32), 95 + 95);
        compare(KeyedRows.rowBottom(h, 2, 63, 32), 95 + 95 + 63);
        compare(KeyedRows.rowBottom(h, 3, 63, 32), 95 + 95 + 63 + 95);
        compare(KeyedRows.rowBottom(h, 4, 63, 32), -1);
        compare(KeyedRows.rowBottom(h, -1, 63, 32), -1);
        compare(KeyedRows.rowBottom(["", ""], 1, 63, 32), 126);
    }

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    // The shell's list really is the keyed model (Search and SearchPanel need Quickshell; their wiring is checked here).
    function test_wiring() {
        const panel = source("shell/search/SearchPanel.qml");
        verify(panel.indexOf("model: root.controller.rowModel") >= 0, "the results ListView's model is Search.rowModel");
        compare(panel.indexOf("model: root.controller.rows\n"), -1, "not the JS array");
        const search = source("shell/search/Search.qml");
        verify(search.indexOf("KeyedRows.sync(rowStore, flat.map(it => it.key), rowHeaders)") >= 0, "setResults syncs the rows by key, with their headers");
        verify(panel.indexOf("required property string header") >= 0, "a row draws its group's header");
        compare((search.match(/\n\s*items = /g) || []).length, 1, "the results are set in setResults only");
    }

    // The field takes a query of 1,024 characters at most (the stability audit of 2026-12-30, ST-V04): every key sends the whole
    // text to each provider.
    // The text of the block that opens at the first brace after `at`.
    function blockAt(text, at) {
        const from = text.indexOf("{", at);
        let depth = 0;
        for (let i = from; i < text.length; i++) {
            if (text[i] === "{")
                depth++;
            else if (text[i] === "}" && --depth === 0)
                return text.slice(from, i + 1);
        }
        return "";
    }

    // A row is made again at each search: what only a clipboard row shows (its page, its picture and the mask of it, its two buttons, the
    // badge of its app) is made for a clipboard row alone. They were half of the cost of every row (gate P4).
    function test_aResultIsMadeWithoutTheClipboardsParts() {
        const panel = source("shell/search/SearchPanel.qml");
        const row = blockAt(panel, panel.indexOf("delegate: Item {", panel.indexOf("model: root.controller.rowModel")));
        verify(row.length > 0, "the row was found");
        const parts = ["ToolButton {", "MultiEffect {", "Repeater {", "id: page", "objectName: \"clipThumbnail\"", "win.clipAppIcon("];
        let ordinary = row;
        let clipboard = "";
        for (let at = ordinary.indexOf("Loader {"); at >= 0; at = ordinary.indexOf("Loader {", at + 1)) {
            const block = blockAt(ordinary, at);
            if (!/^\{(?:\s*(?:\/\/.*|[\w.]+: .*))*?\s*active: row\.entry !== null\n/.test(block))
                continue;
            clipboard += block;
            ordinary = ordinary.slice(0, at) + ordinary.slice(at + "Loader ".length + block.length);
        }
        for (const part of parts) {
            verify(clipboard.indexOf(part) >= 0, part + " is made for a clipboard row");
            verify(ordinary.indexOf(part) < 0, part + " is not made for another row");
        }
        verify(ordinary.indexOf("objectName: \"filePicture\"") >= 0, "a picture found by its name still shows itself");
    }

    function test_theQueryHasAMaximumLength() {
        const panel = source("shell/search/SearchPanel.qml");
        verify(/\n    readonly property int queryMaxLength: 1024\n/.test(panel), "the limit");
        verify(/SearchField \{\s*id: field\s[^]*?\n                maximumLength: root\.queryMaxLength\n[^]*?onTextChanged:/.test(panel), "the query's field has it");
    }
}
