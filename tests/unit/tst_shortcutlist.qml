import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/platform/MenuBridge.js" as MenuBridge

// The list of the keyboard shortcuts (ADR-0098): the shell's sheet (Super+/) and Settings > Keyboard show the session's own keys by
// group, the field filters them, an unknown word says so. In the shell's sheet the app in front has a list of its own beside it, read in
// its menus (cahier des charges R-6.14.11, ADR-0079 section 6; shell/platform/MenuBridge.js).
TestCase {
    id: testCase
    name: "ShortcutList"
    width: 600
    height: 600
    visible: true
    when: windowShown

    function read(file: string): string {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + file), false);
        xhr.send();
        return xhr.responseText;
    }

    // The real session's shortcuts on a US keyboard (tests/shell/key_layouts.py keeps the file).
    function shortcuts(): var {
        return Bindings.fromBinds(JSON.stringify(JSON.parse(read("tests/unit/data/binds.json")).us),
            Bindings.signs(read("config/hypr/grassfield/keysigns.lua"), ["us"]).us);
    }

    Component {
        id: component
        ShortcutList {
            width: 480
        }
    }

    function find(item: Item, test: var): Item {
        if (test(item))
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const hit = find(item.children[i], test);
            if (hit)
                return hit;
        }
        return null;
    }

    function test_listAndFilter() {
        const list = createTemporaryObject(component, testCase, {shortcuts: shortcuts()});
        verify(list.rows.length > 80, "rows: " + list.rows.length);
        // Every row of the real files has a group of its own title.
        verify(list.rows.every(r => r.group !== "" && r.keys.length > 0), JSON.stringify(list.rows.find(r => r.group === "")));
        // The groups are headed on screen (seen without headings: ListView's sections do not read an array's entries).
        const view = find(list, i => i instanceof ListView);
        tryVerify(() => view.itemAtIndex(0) !== null);
        const heading = i => find(view.itemAtIndex(i), x => x.objectName === "shortcutHeading");
        verify(heading(0).visible && heading(0).text === list.rows[0].group && heading(0).text !== "");
        verify(!heading(1).visible, "once a group");
        const field = find(list, i => i instanceof SearchField);
        verify(field !== null);
        list.forceActiveFocus();
        verify(field.activeFocus, "the field takes the keyboard");
        for (const c of "lock")
            keyClick(c);
        compare(list.rows.map(r => r.title), ["Lock screen"]);
        compare(list.rows[0].keys, ["Super+Ctrl+Q"]);
        keyClick(Qt.Key_Escape);
        verify(list.rows.length > 80, "Escape clears the field first");
        for (const c of "zzz")
            keyClick(c);
        const message = find(list, i => i instanceof StateMessage) as StateMessage;
        verify(message.visible && message.text.indexOf("zzz") >= 0);
    }

    // A list that could not be read says so whatever is typed: "No results" would say that the shortcut does not exist.
    function test_noListIsNotNoResult() {
        const list = createTemporaryObject(component, testCase, {shortcuts: []});
        const message = find(list, i => i instanceof StateMessage) as StateMessage;
        const said = message.text;
        verify(message.visible && said !== "");
        list.forceActiveFocus();
        for (const c of "lock")
            keyClick(c);
        verify(message.visible);
        compare(message.text, said);
    }

    function test_keysScroll() {
        const list = createTemporaryObject(component, testCase, {shortcuts: shortcuts()});
        list.forceActiveFocus();
        const view = find(list, i => i instanceof ListView);
        tryVerify(() => view.contentHeight > view.height);
        const top = view.contentY;
        keyClick(Qt.Key_Down);
        compare(view.contentY - top, Tokens.menuItemHeight);
        keyClick(Qt.Key_PageDown);
        verify(view.contentY - top > view.height / 2);
        keyClick(Qt.Key_Up);
        for (let i = 0; i < 60; i++)
            keyClick(Qt.Key_PageUp);
        compare(view.contentY, view.originY);
    }

    // The app in front: a list of its own under its name, and the one field over both.
    readonly property var appRows: [{group: "File", title: "New Window", keys: ["Ctrl+N"]}, {group: "File", title: "New Folder", keys: ["Ctrl+Shift+N"]},
        {group: "View", title: "Déplacer › À gauche", keys: ["Ctrl+1"]}]
    readonly property var few: [{keys: "Super + Space", description: "Search"}, {keys: "Super + Ctrl + Q", description: "Lock screen"}]

    function test_theAppInFront() {
        const list = createTemporaryObject(component, testCase, {shortcuts: few, appRows: appRows, appName: "Files", width: 780});
        verify(list.paired);
        const app = find(list, i => i.objectName === "appShortcuts");
        verify(app !== null);
        const theirs = find(app, i => i instanceof ListView) as ListView;
        const own = find(list, i => i instanceof ListView && i !== theirs) as ListView;
        verify(theirs !== null && own !== null);
        verify(app.mapToItem(list, 0, 0).x + app.width <= own.mapToItem(list, 0, 0).x, "side by side, the app's first");
        compare(theirs.Accessible.name, "Files");
        const field = find(list, i => i instanceof SearchField) as SearchField;
        list.forceActiveFocus();
        verify(field.activeFocus, "it opens in its field");
        // Typing keeps the rows whose name, keys or group hold every word, in both lists, whatever the accents.
        for (const [typed, l, r] of [["new", 2, 0], ["ctrl shift", 1, 0], ["deplacer", 1, 0], ["  super  ", 0, 2], ["zzz", 0, 0], ["", 3, 2]]) {
            field.text = typed;
            compare([theirs.count, own.count], [l, r], typed);
        }
        // Tab goes from the field through both lists and back.
        const order = [];
        for (let i = 0; i < 4 && order.length < 2; i++) {
            keyClick(Qt.Key_Tab);
            if (theirs.activeFocus || own.activeFocus)
                order.push(theirs.activeFocus ? "app" : "own");
        }
        compare(order, ["app", "own"]);
        list.appRows = [];
        verify(!list.paired);
        compare(find(list, i => i.objectName === "appShortcuts"), null, "an app that shares none has no list");
    }

    // Each list lies in a well, as every list of a sheet: without one, the row that goes on was cut in mid-air above the sheet's line
    // (audit of January 2027, VQ-078).
    function test_theListLiesInAWell() {
        const list = createTemporaryObject(component, testCase, {shortcuts: shortcuts(), appRows: appRows, appName: "Files", width: 780});
        const views = [];
        find(list, i => {
            if (i instanceof ListView)
                views.push(i);
            return false;
        });
        compare(views.length, 2);
        for (const view of views) {
            const well = view.parent as Rectangle;
            verify(well !== null, "a well");
            verify(well.color.a > 0 && well.border.width > 0, "drawn, with its hairline");
            compare(well.height, list.listHeight);
            compare([view.x, view.y, well.width - view.width, well.height - view.height], [Tokens.spacingXs, Tokens.spacingXs, 2 * Tokens.spacingXs, 2 * Tokens.spacingXs]);
        }
        // In an app's window, the well of its other lists (AppPickerSheet).
        list.inWindow = true;
        verify(Qt.colorEqual((views[0].parent as Rectangle).color, Appearance.colors.groupFill));
        compare((views[0].parent as Rectangle).radius, Tokens.radiusGroup);
    }

    // The keys stood a pixel under their action: one had a line of its own height, the other the font's (VQ-078).
    function test_theKeysStandOnTheActionsLine() {
        const list = createTemporaryObject(component, testCase, {shortcuts: shortcuts()});
        const view = find(list, i => i instanceof ListView) as ListView;
        tryVerify(() => view.itemAtIndex(1) !== null);
        const row = view.itemAtIndex(1);
        const text = said => find(row, i => i instanceof Text && i.visible && i.text === said) as Text;
        const baseline = t => t.mapToItem(row, 0, t.baselineOffset).y;
        compare(baseline(text(list.rows[1].keys.join("  "))), baseline(text(list.rows[1].title)));
    }

    // In French (the words of translations/grassfield_fr.ts, put in the rows), an action and its keys are on one line in the shell's sheet, and
    // on two at most beside Change… in Settings', which is as wide: at 420 px, 59 of 135 were broken, some over seven lines (VQ-079).
    function test_theActionsFitInFrench_data() {
        return [{tag: "shell", editing: false, lines: 1}, {tag: "Settings", editing: true, lines: 2}];
    }

    function test_theActionsFitInFrench(row) {
        const french = {};
        const context = read("translations/grassfield_fr.ts").split("<context>").find(c => c.indexOf("<name>Bindings</name>") >= 0);
        const plain = text => text.replace(/&apos;/g, "'").replace(/&amp;/g, "&");
        const pair = /<source>([^<]*)<\/source>\s*<translation>([^<]*)<\/translation>/g;
        for (let m = pair.exec(context); m !== null; m = pair.exec(context))
            french[plain(m[1])] = plain(m[2]);
        verify(french["Quit the app"] === "Quitter l’app", "the words are read");
        const keys = text => text.split("  ").map(k => k.split("+").map(w => french[w] ?? w).join("+")).join("  ");
        const binds = JSON.stringify(JSON.parse(read("tests/unit/data/binds.json")).fr);
        const signs = Bindings.signs(read("config/hypr/grassfield/keysigns.lua"), ["fr"]).fr;
        const list = createTemporaryObject(component, testCase, {width: Tokens.panelShortcutsWidth - 2 * Tokens.panelSheetPadding, listHeight: 6000,
            editing: row.editing, inWindow: row.editing, shortcuts: row.editing ? OwnShortcuts.withChanges(OwnShortcuts.entries(binds, [], signs), [], signs) : Bindings.fromBinds(binds, signs)});
        const view = find(list, i => i instanceof ListView) as ListView;
        tryVerify(() => view.count > 80 && view.itemAtIndex(view.count - 1) !== null);
        const broken = [];
        for (let i = 0; i < view.count; i++) {
            const texts = [];
            find(view.itemAtIndex(i), x => {
                if (x instanceof Text && (x.text === list.rows[i].title || x.text === list.rows[i].keys.join("  ")))
                    texts.push(x);
                return false;
            });
            const action = texts.find(t => t.wrapMode === Text.Wrap);
            const chord = texts.find(t => t !== action);
            if (chord)
                chord.text = keys(chord.text);
            action.text = french[action.text] ?? action.text;
            if (action.lineCount > row.lines)
                broken.push(action.lineCount + " " + action.text);
        }
        compare(broken, []);
    }

    // The menus as the bridge sends them, sanitised as every line of it.
    function test_rowsOfTheMenus() {
        const it = (id, label, extra) => Object.assign({id: id, type: "standard", label: label}, extra);
        const items = MenuBridge.sanitizeItems([
            it(1, "File", {submenu: true, children: [
                it(2, "New Window", {shortcut: [["Control", "N"]]}), {id: 3, type: "separator"}, it(4, "Rename"),
                it(5, "Hidden", {visible: false, shortcut: [["Control", "H"]]}), it(6, "Save", {enabled: false, shortcut: [["Control", "S"], ["F2"]]}),
                it(7, "Align", {submenu: true, children: [it(8, "Left", {shortcut: [["Alt", "Left"]]}), it(9, "Deeper", {submenu: true, children: [it(10, "Top", {shortcut: [["F5"]]})]})]})]}),
            it(11, "Secret", {visible: false, submenu: true, children: [it(12, "Nothing", {shortcut: [["F9"]]})]}),
            it(13, "Help", {submenu: true, children: []})
        ], 0, {items: 100});
        compare(MenuBridge.shortcutRows(items), [
            {group: "File", text: "New Window", keys: "Ctrl+N"},
            {group: "File", text: "Save", keys: "Ctrl+S"},
            {group: "File", text: "Align › Left", keys: "Alt+Left"},
            {group: "File", text: "Align › Deeper › Top", keys: "F5"}
        ]);
        compare(MenuBridge.shortcutRows([]), []);
        compare(MenuBridge.shortcutRows(undefined), []);
    }
}
