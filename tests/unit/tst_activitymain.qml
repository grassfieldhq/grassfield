import QtQuick
import QtTest
import Grassfield.Ui
import "activity"
import "rings.js" as Rings

// The activity monitor's window (apps/activity/qml/Main.qml, ADR-0038 steps 2a to 2d) with a fake backend: the title with
// the view as its subtitle, the five tabs, the live search, the table's headers (sort, the columns menu) and rows, the
// keyboard and the accessible names, the summary band's figures and graphs, the Disk pop-up and the Network tab's line, the
// Stop button, the action and context menus and the sheets of Quit, Force Quit and Send Signal; the Info button and the
// Inspect windows; the three views (Processes, Performance, App History) that replaced the five windows of their own (UI
// audit 2026-12-09, T7). The backend's own logic has its gtest cases (tests/unit/activity/window).
TestCase {
    id: testCase
    name: "ActivityMain"
    width: 800
    height: 600
    visible: true
    when: windowShown

    Component {
        id: fakeBackend
        FakeActivityBackend {}
    }

    function make() {
        const backend = fakeBackend.createObject(testCase);
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/activity/qml/Main.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const win = createTemporaryObject(comp, testCase, {backend: backend, globalMenu: false});
        verify(win);
        win.requestActivate();
        tryVerify(() => win.active, 2000, "the window is active");
        wait(50);
        return {backend: backend, win: win};
    }

    // Each item once: a ListView's rows are reached through its children and through its contentItem.
    function findAll(item, pred, out) {
        out = out || [];
        if (!item)
            return out;
        if (pred(item) && out.indexOf(item) < 0)
            out.push(item);
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++)
            findAll(kids[i], pred, out);
        if (item.contentItem && item.contentItem !== item)
            findAll(item.contentItem, pred, out);
        return out;
    }

    function texts(root) {
        return findAll(root, i => i.text !== undefined && typeof i.text === "string" && i.visible && i.text !== "").map(i => i.text);
    }

    function test_titleTabsAndHeaders() {
        const t = make();
        compare(t.win.title, "Activity");
        const shown = texts(t.win.contentItem);
        verify(shown.indexOf("All Processes") >= 0, "the view is the subtitle (AM3)");
        compare(t.win.tabs.model.length, 5);
        compare(t.win.tabs.value, "cpu");
        for (const title of ["Process Name", "% CPU", "PID", "User"])
            verify(shown.indexOf(title) >= 0, title + " is a header");
        verify(shown.indexOf("Wake Ups") < 0, "an optional column stays hidden");
        verify(shown.indexOf("firefox") >= 0 && shown.indexOf("12.3") >= 0, "the rows' cells");
        const headers = findAll(t.win.contentItem, i => i.Accessible && i.Accessible.role === Accessible.ColumnHeader);
        compare(headers.length, 4);
        const table = findAll(t.win.contentItem, i => i.Accessible && i.Accessible.role === Accessible.Table);
        compare(table.length, 1);
        compare(table[0].Accessible.name, "Processes");
    }

    function test_tabsSearchAndSort() {
        const t = make();
        t.win.tabs.picked("memory");
        compare(t.backend.tab, "memory");
        // AM14: the search filters as it is typed, no Return needed.
        keyClick(Qt.Key_F, Qt.ControlModifier);
        tryVerify(() => t.win.searchField.activeFocus);
        keyClick(Qt.Key_F);
        keyClick(Qt.Key_I);
        compare(t.backend.search, "fi");
        // AM10: a header clicked sorts by its column.
        const pidHeader = findAll(t.win.contentItem, i => i.Accessible && i.Accessible.role === Accessible.ColumnHeader && i.Accessible.name === "PID")[0];
        verify(pidHeader);
        mouseClick(pidHeader);
        compare(t.backend.sortKey, "pid");
        verify(t.backend.calls.indexOf("sortBy:pid") >= 0);
    }

    // A search that matches nothing says so in the list (ADR-0039 step 27's checklist); an empty list without a search says
    // nothing.
    function test_aSearchWithoutResultsSaysSo() {
        const t = make();
        const note = findAll(t.win.contentItem, i => i.objectName === "noResults")[0];
        verify(note);
        verify(!note.visible, "rows shown: no note");
        t.backend.table = t.backend.makeTable([]);
        t.backend.search = "zzz";
        tryVerify(() => note.visible, 1000, "no row for the search: the note");
        compare(note.text, "No results", "sentence case, the shared state form");
        verify(Qt.colorEqual(note.color, Appearance.windowSecondary));
        t.backend.search = "";
        verify(!note.visible, "no search: no note");
    }

    // AM3: every toolbar control has a tooltip, under it.
    function test_toolbarTooltips() {
        const t = make();
        const tip = findAll(t.win.contentItem, i => i.objectName === "toolbarTip")[0];
        verify(tip);
        verify(!tip.visibleNow);
        mouseMove(t.win.tabs, t.win.tabs.width / 2, t.win.tabs.height / 2);
        tryVerify(() => tip.visibleNow, 3000, "the tabs' tooltip");
        compare(tip.text, "Choose the resource the table shows");
        verify(tip.y >= t.win.tabs.mapToItem(t.win.contentItem, 0, t.win.tabs.height).y, "under the control");
        mouseMove(t.win.searchField, t.win.searchField.width / 2, t.win.searchField.height / 2);
        tryVerify(() => tip.text === "Search processes by name, user, command or PID", 3000, "the search field's tooltip");
        verify(tip.visibleNow);
    }

    // Owner report 2026-12-12: the five tabs have a row of their own under the toolbar (the resource bar), never folded; a
    // narrow window narrows only the search field, and the toolbar's right group never reaches the lights or the title's room.
    function test_resourceBarAndNarrowToolbar() {
        const t = make();
        verify(!t.win.compactToolbar, "the default width keeps the full search field");
        verify(t.win.tabs.visible);
        compare(t.win.searchField.width, Tokens.activitySearchWidth);
        const bar = findChild(t.win.contentItem, "resourceBar");
        verify(bar !== null && bar.visible);
        const tabsAt = t.win.tabs.mapToItem(t.win.contentItem, 0, 0);
        const summaryAt = t.win.summary.mapToItem(t.win.contentItem, 0, 0);
        verify(tabsAt.y + t.win.tabs.height <= summaryAt.y, "the tabs over the summary");
        verify(Math.abs(tabsAt.x + t.win.tabs.width / 2 - t.win.width / 2) <= 1, "centred");
        const searchAt = t.win.searchField.mapToItem(t.win.contentItem, 0, 0);
        verify(tabsAt.y >= searchAt.y + t.win.searchField.height, "under the toolbar");
        // Without the tabs the toolbar holds at the minimum width with the full search field; it narrows only where the
        // title would keep less than its room (a larger text size).
        t.win.width = Tokens.activityWindowMinWidth;
        wait(0);
        verify(t.win.tabs.visible, "the tabs never fold");
        verify(t.win.tabs.width >= t.win.tabs.implicitWidth, "the five tabs whole at the minimum width");
        compare(t.win.searchField.width, t.win.compactToolbar ? Tokens.activitySearchCompactWidth : Tokens.activitySearchWidth);
        t.win.tabs.picked("disk");
        compare(t.backend.tab, "disk");
        const actions = t.win.stopButton.mapToItem(t.win.contentItem, 0, 0).x;
        verify(actions >= Tokens.activityToolbarTitleMinWidth, "the actions start right of the title's room: " + actions);
        const searchEnd = t.win.searchField.mapToItem(t.win.contentItem, t.win.searchField.width, 0).x;
        verify(searchEnd <= t.win.width, "the search field inside the window: " + searchEnd);
        // Narrower than the title's room allows (as a larger text size leaves it): the search field narrows, the tabs share
        // their row.
        t.win.minimumWidth = 0;
        t.win.width = Tokens.activityWindowMinWidth - Tokens.activitySearchWidth;
        tryVerify(() => t.win.compactToolbar, 1000, "a narrower window narrows the search field");
        compare(t.win.searchField.width, Tokens.activitySearchCompactWidth);
        verify(t.win.tabs.visible && t.win.tabs.width <= t.win.width, "the tabs inside the window");
        t.win.minimumWidth = Tokens.activityWindowMinWidth;
        t.win.width = Tokens.activityWindowWidth;
        tryVerify(() => !t.win.compactToolbar, 1000, "wide: the full search field");
    }

    function test_columnsMenuShowsAnOptionalColumn() {
        const t = make();
        const header = findAll(t.win.contentItem, i => i.Accessible && i.Accessible.role === Accessible.ColumnHeader && i.Accessible.name === "% CPU")[0];
        mouseClick(header, 5, 5, Qt.RightButton);
        const menu = t.win.processList.headerMenu;
        tryVerify(() => menu.opened);
        compare(menu.items.map(x => x.id), ["cpuPercent", "wakeUps", "pid", "user"]); // never the name (AM15)
        compare(menu.items.map(x => x.checked), [true, false, true, true]);
        menu.chosen("wakeUps");
        verify(t.backend.calls.indexOf("setColumnShown:wakeUps:true") >= 0);
        tryVerify(() => texts(t.win.contentItem).indexOf("Wake Ups") >= 0);
    }

    // AM5: the summary band under the toolbar, over the table (UI audit 2026-12-09, 5.13): the graph first, then the figures; a
    // figure a graph draws has its colour's square.
    function test_summaryFiguresAndGraphs() {
        const t = make();
        const shown = texts(t.win.summary);
        for (const text of ["System:", "5.0%", "User:", "Idle:", "70.0%", "Threads:", "1734", "Processes:", "412", "CPU Load"])
            verify(shown.indexOf(text) >= 0, text + " in the summary");
        compare(t.backend.summary.capacity, Tokens.activityHistorySamples);
        const graphs = findAll(t.win.summary, i => i.visible && i.Accessible && i.Accessible.role === Accessible.Graphic);
        compare(graphs.length, 1);
        compare(graphs[0].Accessible.name, "CPU Load");
        compare(t.win.summary.height, Tokens.activitySummaryHeight);
        const top = t.win.summary.mapToItem(t.win.contentItem, 0, 0).y;
        const table = t.win.processList.mapToItem(t.win.contentItem, 0, 0).y;
        verify(top < table, "the summary heads the table");
        verify(top + t.win.summary.height <= table + 0.5, "the table starts under it");
        const graphX = graphs[0].mapToItem(t.win.summary, 0, 0).x;
        const figure = findAll(t.win.summary, i => i.text === "System:" && i.visible)[0];
        verify(graphX < figure.mapToItem(t.win.summary, 0, 0).x, "the graph first, then the figures");
        const squares = findAll(t.win.summary, i => i.width === Tokens.activitySwatchSize && i.height === Tokens.activitySwatchSize && i.visible);
        compare(squares.length, 2); // System and User, not Idle
        verify(Qt.colorEqual(squares[0].color, Appearance.colors.activityGraphSystem));
    }

    // Graph.qml resolves the block's colour names for its GraphItem (series 0, series 1, the bars' three levels) and draws the
    // middle line of a mirrored graph; without the app's Grassfield.Activity (this runner) it makes no GraphItem and reports
    // nothing. The bands, their gaps (AM5, AM8) and their pixels: tests/unit/activity/qml/tst_graph.cpp.
    function test_graphColoursAndMiddleLine() {
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/activity/qml/Graph.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const g = createTemporaryObject(comp, testCase, {width: 100, height: 50, capacity: 5,
            graph: {style: "area", max: 1, series: [{values: [0.5, -1, 0.2, 0.4, -1], color: "activityGraphUser"}]}});
        verify(g);
        compare(g.surface, null, "no Grassfield.Activity here");
        verify(Qt.colorEqual(g.colors[0], Appearance.colors.activityGraphUser));
        verify(Qt.colorEqual(g.colors[1], "transparent"));
        const line = findAll(g, i => i.color !== undefined && i.height === g.hairline)[0];
        verify(line && !line.visible, "no middle line on an area");
        g.graph = {style: "mirrored", max: 10, series: [{values: [5, 10], color: "activityGraphRead"}, {values: [-1, 5], color: "activityGraphWrite"}]};
        verify(Qt.colorEqual(g.colors[0], Appearance.colors.activityGraphRead));
        verify(Qt.colorEqual(g.colors[1], Appearance.colors.activityGraphWrite));
        verify(line.visible, "the middle line of a mirrored graph");
        g.graph = {style: "bars", max: 1, series: [{values: [0.5], color: ""}], levels: [1],
            levelColors: ["activityPressureGreen", "activityPressureYellow", "activityPressureRed"]};
        verify(Qt.colorEqual(g.colors[3], Appearance.colors.activityPressureYellow));
    }

    // AM42: the pop-up above the Disk graph; a new sample leaves it in place (the delegates are kept, not rebuilt).
    function test_graphModePopUp() {
        const t = make();
        t.backend.summary.blocks = t.backend.diskBlocks;
        const combo = findAll(t.win.summary, i => i.objectName === "graphMode-disk")[0];
        verify(combo && combo.visible);
        compare(combo.value, "io");
        combo.picked("data");
        verify(t.backend.calls.indexOf("setGraphMode:disk:data") >= 0);
        // Open, then the next sample: the same pop-up, still open (a rebuilt delegate would close it).
        combo.popup.open();
        tryVerify(() => combo.popup.opened);
        t.backend.summary.blocks = t.backend.diskBlocks.map(b => Object.assign({}, b));
        wait(50); // a delegate replaced would be gone by now
        const now = findAll(t.win.summary, i => i.objectName === "graphMode-disk");
        compare(now.length, 1);
        compare(now[0], combo);
        verify(combo.popup.opened);
        combo.popup.close();
    }

    // AM43: the Network tab's line under the table, on that tab only.
    function test_networkNote() {
        const t = make();
        verify(!t.win.networkNote.visible);
        t.backend.tab = "network";
        verify(t.win.networkNote.visible);
        compare(t.win.networkNote.text, "UDP traffic, such as some video, is counted only in the totals above.");
        verify(t.win.processList.y + t.win.processList.height <= t.win.networkNote.y + 0.5);
    }

    // AM13, AM49: an outline's rows are indented by level; the triangle and Right/Left open and close a row; a GPU's header
    // has no icon.
    function test_outlineRows() {
        const t = make();
        const r = (name, depth, expandable, group) => Object.assign(t.backend.row(name, "1.0", group ? "" : "10"), {depth: depth, expandable: expandable, expanded: true, group: group, icon: group ? "" : "org.grassfield.Test"});
        t.backend.view = "tree";
        t.backend.table = t.backend.makeTable([r("systemd", 0, true, false), r("Hyprland", 1, false, false), r("Intel UHD Graphics", 0, true, true)]);
        const rowsNow = () => findAll(t.win.contentItem, i => i.Accessible && i.Accessible.role === Accessible.Row);
        tryVerify(() => rowsNow().length === 3 && rowsNow()[2].Accessible.name.startsWith("Intel"));
        const rows = rowsNow().sort((a, b) => a.y - b.y);
        // Qt 6.12 states the disclosure to a screen reader, Qt 6.11.2 cannot (ProcessList sets it only where it exists, and
        // A-W1 checks it on 6.12): the rows load either way. The guard's test sees a state Qt has and not one it lacks.
        verify("checked" in rows[0].Accessible && !("disclosed" in rows[0].Accessible));
        if ("expanded" in rows[0].Accessible) {
            verify(rows[0].Accessible.expandable);
            verify(rows[0].Accessible.expanded);
            verify(!rows[1].Accessible.expandable);
        }
        verify(!rows[2].Accessible.selectable, "a GPU's header is not a process");
        const triangles = findAll(t.win.contentItem, i => i.objectName === "disclosure" && i.visible);
        compare(triangles.length, 2); // systemd's and the header's
        const glyphs = findAll(rows[1], i => i.source !== undefined && String(i.source).startsWith("image://icon/") && i.visible);
        const first = findAll(rows[0], i => i.source !== undefined && String(i.source).startsWith("image://icon/") && i.visible);
        compare(glyphs[0].x - first[0].x, Tokens.activityTreeIndent, "one level further in");
        compare(findAll(rows[2], i => i.source !== undefined && String(i.source).startsWith("image://icon/") && i.visible).length, 0);
        const p = triangles[0].mapToItem(rows[0], triangles[0].width / 2, triangles[0].height / 2);
        mouseClick(rows[0], p.x, p.y);
        verify(t.backend.table.clicks.indexOf("toggle:0") >= 0);
        compare(t.backend.table.clicks.filter(c => c.startsWith("0:")).length, 0, "the triangle does not select");
        mouseClick(rows[1], 120, 5);
        keyClick(Qt.Key_Left);
        verify(t.backend.table.clicks.indexOf("expanded:1:false") >= 0);
        keyClick(Qt.Key_Right);
        verify(t.backend.table.clicks.indexOf("expanded:1:true") >= 0);
    }

    function test_rowsAndKeyboard() {
        const t = make();
        const rows = findAll(t.win.contentItem, i => i.Accessible && i.Accessible.role === Accessible.Row);
        verify(rows.length >= 3);
        compare(rows[0].Accessible.name, "firefox, % CPU 12.3");
        mouseClick(rows[1], 30, 5);
        compare(t.backend.table.clicks[0], "1:0");
        keyClick(Qt.Key_Down, Qt.ShiftModifier);
        compare(t.backend.table.clicks[1], "move:1:true");
        keyClick(Qt.Key_A, Qt.ControlModifier);
        verify(t.backend.table.clicks.indexOf("selectAll") >= 0);
        keyClick(Qt.Key_C, Qt.ControlModifier);
        verify(t.backend.calls.indexOf("copy") >= 0);
    }

    // ---- Step 2c: Quit, Force Quit and Send Signal (AM50 to AM56) -----------------------------------------------------
    function buttons(sheet) {
        return findAll(sheet, i => i.text !== undefined && i.clicked !== undefined && i.visible && i.width > 0);
    }
    function buttonNamed(sheet, text) {
        return buttons(sheet).find(b => b.text === text);
    }
    function calls(t) {
        return t.backend.calls.filter(c => !c.startsWith("saveSize") && !c.startsWith("saveWindowSize"));
    }

    // AM50: the Stop button follows the selection; its tooltip says why it is off.
    function test_stopButtonFollowsTheSelection() {
        const t = make();
        verify(!t.win.stopButton.enabled);
        t.backend.actions.refusal = "You can only quit your own processes.";
        const tip = findAll(t.win.contentItem, i => i.objectName === "toolbarTip")[0];
        mouseMove(t.win.stopButton, t.win.stopButton.width / 2, t.win.stopButton.height / 2);
        tryCompare(tip, "text", "You can only quit your own processes.");
        t.backend.actions.canQuit = true;
        t.backend.actions.refusal = "";
        verify(t.win.stopButton.enabled);
        compare(tip.text, "Quit the selected processes");
        // A disabled Stop opens nothing (View > Quit Process's key too).
        t.backend.actions.canQuit = false;
        keyClick(Qt.Key_Q, Qt.ControlModifier | Qt.AltModifier);
        verify(!t.win.sheets.shown);
        compare(calls(t).filter(c => c.startsWith("prepare")).length, 0);
    }

    // AM50, AM52: the sheet's title and buttons; Quit is the default (Return); the sheet closes and lets its processes go.
    function test_quitSheet() {
        const t = make();
        t.backend.actions.canQuit = true;
        mouseClick(t.win.stopButton);
        const sheet = t.win.sheets.quitSheet;
        verify(sheet.shown);
        compare(sheet.title, "Are you sure you want to quit this process?");
        compare(sheet.message, "“foot” (PID 2001)\nStop ends it at once: work that isn’t saved is lost.");
        verify(buttonNamed(sheet, "Stop") && buttonNamed(sheet, "Cancel") && buttonNamed(sheet, "Quit"));
        keyClick(Qt.Key_Return);
        verify(!sheet.shown);
        compare(calls(t), ["prepare:quit", "quit", "release"]);
        // Several processes; Force Quit; Esc cancels.
        t.backend.actions.sheet = Object.assign({}, t.backend.actions.sheet, {count: 3});
        keyClick(Qt.Key_Q, Qt.ControlModifier | Qt.AltModifier);
        compare(sheet.title, "Are you sure you want to quit these 3 processes?");
        compare(sheet.message, "Stop ends them at once: work that isn’t saved is lost.");
        verify(buttonNamed(sheet, "Stop").destructive, "drawn as the choice that loses something");
        mouseClick(buttonNamed(sheet, "Stop"));
        verify(!sheet.shown);
        compare(calls(t).slice(3), ["prepare:quit", "forceQuit", "release"]);
        keyClick(Qt.Key_Q, Qt.ControlModifier | Qt.AltModifier);
        keyClick(Qt.Key_Escape);
        verify(!sheet.shown);
        compare(calls(t).slice(6), ["prepare:quit", "release"]);
    }

    // AM80: with the Apps view the sheet names the app, not a process and its number.
    function test_quitSheetOfAnApp() {
        const t = make();
        t.backend.view = "apps";
        t.backend.actions.canQuit = true;
        mouseClick(t.win.stopButton);
        const sheet = t.win.sheets.quitSheet;
        compare(sheet.title, "Are you sure you want to quit “foot”?");
        compare(sheet.message, "Stop ends it at once: work that isn’t saved is lost.");
        keyClick(Qt.Key_Escape);
        verify(!sheet.shown);
    }

    // AM52, AM53: Quit that cannot be done safely leaves Force Quit alone, which Return does not trigger; an error stays shown.
    function test_quitUnsafeLeavesForceQuit() {
        const t = make();
        t.backend.actions.canQuit = true;
        t.backend.actions.quitResult = {done: false, unsafe: true, error: "The process couldn’t be quit safely."};
        mouseClick(t.win.stopButton);
        const sheet = t.win.sheets.quitSheet;
        keyClick(Qt.Key_Return);
        verify(sheet.shown);
        compare(sheet.errorText, "The process couldn’t be quit safely.");
        compare(buttons(sheet).map(b => b.text).filter(x => x === "Quit").length, 0);
        verify(buttonNamed(sheet, "Stop") && buttonNamed(sheet, "Cancel"));
        keyClick(Qt.Key_Return); // cancels: a forced quit is never the default
        verify(!sheet.shown);
        compare(calls(t).indexOf("forceQuit"), -1);
        // Again, and Force Quit fails: its message is shown, the sheet stays.
        t.backend.actions.forceQuitResult = {done: false, unsafe: false, error: "The process couldn’t be quit."};
        mouseClick(t.win.stopButton);
        keyClick(Qt.Key_Return);
        mouseClick(buttonNamed(sheet, "Stop"));
        verify(sheet.shown);
        compare(sheet.errorText, "The process couldn’t be quit.");
        verify(calls(t).indexOf("forceQuit") >= 0);
        keyClick(Qt.Key_Escape);
    }

    // AM54: a session process gets the warning first; Cancel (the default) stops there, Continue shows the action's sheet.
    function test_sessionProcessWarnsFirst() {
        const t = make();
        t.backend.actions.canQuit = true;
        t.backend.actions.canSignal = true;
        t.backend.actions.sheet = Object.assign({}, t.backend.actions.sheet, {name: "Hyprland", session: "Hyprland"});
        mouseClick(t.win.stopButton);
        const warning = t.win.sheets.sessionSheet;
        verify(warning.shown);
        verify(!t.win.sheets.quitSheet.shown);
        compare(warning.title, "Quitting “Hyprland” may end your session or stop part of it.");
        keyClick(Qt.Key_Return);
        verify(!warning.shown);
        verify(!t.win.sheets.quitSheet.shown);
        compare(calls(t), ["prepare:quit", "release"]);
        mouseClick(t.win.stopButton);
        mouseClick(buttonNamed(warning, "Continue"));
        verify(t.win.sheets.quitSheet.shown);
        keyClick(Qt.Key_Escape);
        // Send Signal's warning, then its sheet.
        t.win.sheets.openSignal();
        compare(warning.title, "Sending a signal to “Hyprland” may end your session or stop part of it.");
        mouseClick(buttonNamed(warning, "Continue"));
        verify(t.win.sheets.signalSheet.shown);
        keyClick(Qt.Key_Escape);
    }

    // AM55: from the action menu; Terminate first chosen; the signal picked is sent; the app itself is refused.
    function test_sendSignal() {
        const t = make();
        t.backend.actions.canQuit = true;
        t.backend.actions.canSignal = true;
        t.backend.table.selectedCount = 1;
        mouseClick(t.win.moreButton);
        verify(t.win.actionMenu.opened);
        compare(t.win.actionMenu.items.filter(i => !i.separator).map(i => i.text),
                ["Quit Process", "Inspect Process", "Send Signal to Process…", "Efficiency Mode", "Copy"]);
        compare(t.win.actionMenu.items[0].shortcut, "Ctrl+Alt+Q");
        compare(t.win.actionMenu.items[1].shortcut, "Ctrl+I");
        t.win.actionMenu.chosen("signal");
        t.win.actionMenu.close();
        const sheet = t.win.sheets.signalSheet;
        tryVerify(() => sheet.shown);
        compare(sheet.title, "Choose a signal to send to “foot” (PID 2001).");
        compare(t.win.sheets.signalPicker.displayText, "Terminate (SIGTERM)");
        compare(t.win.sheets.signalPicker.model.length, 11);
        t.win.sheets.signalPicker.picked("10");
        compare(t.win.sheets.signalPicker.displayText, "User Defined 1 (SIGUSR1)");
        mouseClick(buttonNamed(sheet, "Send"));
        verify(!sheet.shown);
        compare(calls(t), ["prepare:signal", "send:10", "release"]);
        // The app's own row: refused before anything is sent.
        t.backend.actions.sheet = Object.assign({}, t.backend.actions.sheet, {self: true});
        t.win.sheets.openSignal();
        compare(sheet.errorText, "This app can’t send a signal to itself.");
        verify(!buttonNamed(sheet, "Send").enabled);
        keyClick(Qt.Key_Return);
        verify(sheet.shown);
        keyClick(Qt.Key_Escape);
        verify(!sheet.shown);
        compare(calls(t).filter(c => c.startsWith("send")).length, 1);
        compare(calls(t)[calls(t).length - 1], "release", "Cancel lets the sheet's processes go (review of 1153365)");
    }

    // AM50: a row's context menu selects the row under the pointer, then shows the action menu there.
    function test_rowContextMenu() {
        const t = make();
        const rows = findAll(t.win.contentItem, i => i.Accessible && i.Accessible.role === Accessible.Row).sort((a, b) => a.y - b.y);
        mouseClick(rows[2], 40, 5, Qt.RightButton);
        compare(t.backend.table.clicks[0], "2:0");
        verify(t.win.actionMenu.opened);
        compare(t.win.actionMenu.items.map(i => i.text || "-"), ["Quit Process", "Inspect Process", "Send Signal to Process…", "Efficiency Mode", "-", "Copy"]);
        t.win.actionMenu.close();
    }

    // The keyboard's way to the same menu (audit of 2026-12-26, A8-29): Shift+F10 and the Menu key, on the current row.
    function test_rowContextMenuWithTheKeyboard() {
        const t = make();
        t.win.processList.forceActiveFocus();
        keyClick(Qt.Key_Down);
        for (const press of [() => keyClick(Qt.Key_F10, Qt.ShiftModifier), () => keyClick(Qt.Key_Menu)]) {
            press();
            tryVerify(() => t.win.actionMenu.opened, 1000);
            verify(t.win.actionMenu.byKeyboard, "its first row is selected");
            verify(t.win.actionMenu.y > t.win.processList.mapToItem(t.win.contentItem, 0, 0).y, "under its row");
            keyClick(Qt.Key_Escape);
            tryVerify(() => !t.win.actionMenu.opened, 1000);
            verify(t.win.processList.activeFocus, "the list has the keyboard again");
        }
    }

    // AM52 (audit of 2026-12-26, A5-57): what was asked to quit and is still there some seconds later is said, with the way to
    // stop it; never the default.
    function test_whatDidNotQuitIsSaid() {
        const t = make();
        const sheet = t.win.sheets.stillThereSheet;
        t.backend.actions.stillThere();
        verify(sheet.shown);
        compare(sheet.title, "“foot” did not quit. Stop it?");
        keyClick(Qt.Key_Return);
        verify(!sheet.shown, "Return cancels");
        compare(calls(t).indexOf("forceQuit"), -1);
        // While another sheet is up it waits for it.
        t.backend.actions.canQuit = true;
        mouseClick(t.win.stopButton);
        verify(t.win.sheets.quitSheet.shown);
        t.backend.actions.stillThereResult = {ok: true, count: 2, name: "foot", pid: 2001};
        t.backend.actions.stillThere();
        verify(!sheet.shown);
        keyClick(Qt.Key_Escape);
        tryVerify(() => sheet.shown, 1000);
        mouseClick(buttonNamed(sheet, "Stop"));
        verify(!sheet.shown);
        verify(calls(t).indexOf("forceQuit") >= 0);
        // Ended meanwhile: nothing is said.
        t.backend.actions.stillThereResult = {ok: false};
        t.backend.actions.stillThere();
        verify(!sheet.shown);
    }

    // AM80 (audit of 2026-12-26, A13-07): the view of apps says what it does not list, and leads to it.
    function test_theOtherProgramsUnderTheApps() {
        const t = make();
        const other = findAll(t.win.contentItem, i => i.objectName === "othersRow")[0];
        verify(other && !other.visible, "nothing in the other views");
        t.backend.view = "apps";
        const rows = t.backend.makeTable([t.backend.row("Firefox", "12.3", "1234")]);
        rows.others = ["Other programs", "85.0", "", ""];
        t.backend.table = rows;
        tryVerify(() => other.visible, 1000);
        verify(texts(other).indexOf("Other programs") >= 0 && texts(other).indexOf("85.0") >= 0);
        compare(other.Accessible.name, "Other programs, % CPU 85.0");
        const list = findAll(t.win.contentItem, i => i.objectName === "processRows")[0];
        verify(list.y + list.height <= other.y, "under the rows, never over one");
        mouseClick(other);
        compare(t.backend.view, "all");
        verify(t.win.processList.activeFocus);
        t.backend.view = "apps";
        other.forceActiveFocus(Qt.TabFocusReason);
        compare(Rings.wrong(t.win.contentItem), "", "its ring, cut above and below (VQ-075)");
        keyClick(Qt.Key_Return);
        compare(t.backend.view, "all", "with the keyboard too");
    }

    // The views do not change the window (audit of 2026-12-26, A5-57): one already shown is not shown again, which on Wayland
    // asks the compositor for another size.
    function test_theViewsKeepTheWindowAsItIs() {
        const t = make();
        t.win.visibility = Window.Maximized;
        tryCompare(t.win, "visibility", Window.Maximized);
        t.win.showPerformance();
        t.win.showMain();
        compare(t.win.visibility, Window.Maximized);
    }

    // AM52, AM61 (step 3): Quit of a process that owns windows waits for the shell (at most a second): the sheet takes no
    // click or key meanwhile, then closes on the answer, or offers Force Quit alone.
    function test_quitWaitsForTheShell() {
        const t = make();
        t.backend.actions.canQuit = true;
        t.backend.actions.quitResult = {pending: true};
        mouseClick(t.win.stopButton);
        const sheet = t.win.sheets.quitSheet;
        keyClick(Qt.Key_Return);
        verify(sheet.shown);
        verify(t.win.sheets.waiting);
        verify(sheet.holdInput);
        verify(!sheet.confirmEnabled);
        compare(sheet.errorText, "");
        t.backend.actions.quitFinished({done: true});
        verify(!sheet.shown);
        verify(!t.win.sheets.waiting);
        compare(calls(t), ["prepare:quit", "quit", "release"]);
        mouseClick(t.win.stopButton);
        keyClick(Qt.Key_Return);
        t.backend.actions.quitFinished({done: false, unsafe: true, error: "The process couldn’t be quit safely."});
        verify(sheet.shown);
        compare(sheet.errorText, "The process couldn’t be quit safely.");
        compare(sheet.confirmText, "Stop");
        keyClick(Qt.Key_Escape);
        verify(!sheet.shown);
    }

    // AM68, AM76: Efficiency Mode, a checked item of the action menu for the selected process (absent without the user
    // manager); the first time on asks with its sheet ("Don’t ask again" remembered), off at once; a failure says so.
    function test_efficiencyMode() {
        const t = make();
        const e = t.backend.efficiency;
        const item = () => t.win.actionItems().find(i => i.id === "efficiency");
        verify(!item().enabled);
        e.available = true;
        verify(item().enabled);
        verify(!item().checked);
        t.win.runAction("efficiency");
        const sheet = t.win.sheets.efficiencySheet;
        verify(sheet.shown);
        compare(sheet.title, "Turn on Efficiency Mode for “Foot”?");
        keyClick(Qt.Key_Escape); // Cancel: nothing set
        verify(!sheet.shown);
        compare(calls(t).filter(c => c.startsWith("efficiency")), []);
        t.win.runAction("efficiency");
        const box = findChild(sheet, "dontAskEfficiency");
        verify(box);
        box.checked = true;
        keyClick(Qt.Key_Return);
        verify(!sheet.shown);
        verify(!t.backend.askEfficiency);
        compare(calls(t).filter(c => c.startsWith("efficiency")), ["efficiency:true"]);
        t.win.runAction("efficiency"); // no sheet any more
        verify(!sheet.shown);
        e.on = true;
        verify(item().checked);
        t.win.runAction("efficiency");
        compare(calls(t).filter(c => c.startsWith("efficiency")), ["efficiency:true", "efficiency:true", "efficiency:false"]);
        e.busy = true;
        verify(!item().enabled);
        e.busy = false;
        e.finished("Efficiency Mode couldn’t be turned off.");
        tryVerify(() => t.win.sheets.efficiencyError.shown);
        compare(t.win.sheets.efficiencyError.title, "Efficiency Mode couldn’t be turned off.");
        keyClick(Qt.Key_Return);
        verify(!t.win.sheets.efficiencyError.shown);
        // An answer from inside Turn On (the process ended meanwhile) shows once the first sheet has closed.
        e.on = false;
        t.backend.askEfficiency = true;
        e.nextError = "The process has ended.";
        t.win.runAction("efficiency");
        verify(sheet.shown);
        keyClick(Qt.Key_Return);
        tryVerify(() => t.win.sheets.efficiencyError.shown);
        compare(t.win.sheets.efficiencyError.title, "The process has ended.");
        keyClick(Qt.Key_Return);
        e.nextError = "";
        e.supported = false;
        compare(item(), undefined);
    }

    // UI audit 2026-12-09 (T7): one window, three views in the toolbar's view group; the table's controls only with Processes.
    function test_threeViews() {
        const t = make();
        compare(t.win.view, "processes");
        const group = t.win.viewGroup;
        const buttons = findAll(group, i => i.objectName && i.objectName.startsWith("view-"));
        compare(buttons.map(b => b.Accessible.name), ["Apps", "Processes", "Performance", "App History"]);
        compare(buttons.map(b => b.checked), [false, true, false, false]);
        verify(t.win.tabs.visible && t.win.searchField.visible && t.win.stopButton.visible);
        mouseClick(buttons[2]);
        compare(t.win.view, "performance");
        verify(t.win.performanceView !== null && t.win.performanceView.visible && !t.win.summary.visible && !t.win.processList.visible);
        compare(t.win.historyView, null, "a view not shown is not made");
        verify(!t.win.tabs.visible && !t.win.searchField.visible && !t.win.stopButton.visible, "the table's controls go with it");
        verify(texts(t.win.contentItem).indexOf("Performance") >= 0, "the view is the subtitle");
        compare(t.win.ownWindows.length, 0, "no window of its own");
        keyClick(Qt.Key_6, Qt.ControlModifier);
        compare(t.win.view, "history");
        verify(t.win.historyView !== null && t.win.historyView.visible);
        compare(t.win.performanceView, null);
        keyClick(Qt.Key_1, Qt.ControlModifier);
        compare(t.win.view, "processes");
        verify(t.win.processList.activeFocus, "the table takes the keyboard back");
        // Ctrl+F from another view: back to the table's search.
        t.win.view = "performance";
        keyClick(Qt.Key_F, Qt.ControlModifier);
        compare(t.win.view, "processes");
        tryVerify(() => t.win.searchField.activeFocus);
    }

    // AM80 (audit of 2026-12-24, U14): Apps and Processes are one click apart, the two choices of one table; Processes comes back
    // to the last view that lists processes, and with Apps the window speaks of apps.
    function test_appsAndProcesses() {
        const t = make();
        const buttons = findAll(t.win.viewGroup, i => i.objectName && i.objectName.startsWith("view-"));
        t.backend.view = "mine";
        mouseClick(buttons[0]);
        compare(t.backend.view, "apps");
        verify(t.win.appsShown && t.win.processesShown && t.win.tabs.visible && t.win.searchField.visible);
        compare(buttons.map(b => b.checked), [true, false, false, false]);
        compare(t.win.stopButton.accessibleName, "Quit App");
        compare(t.win.actionItems()[0].text, "Quit App");
        compare(t.win.processList.headerOf({key: "name", title: "Process Name"}), "App");
        compare(t.win.processList.headerOf({key: "cpuPercent", title: "% CPU"}), "% CPU");
        mouseClick(buttons[3]);
        compare(t.win.view, "history");
        verify(!t.win.appsShown && !buttons[0].checked);
        mouseClick(buttons[0]);
        verify(t.win.appsShown, "back on the apps");
        mouseClick(buttons[1]);
        compare(t.backend.view, "mine", "the last view of the processes");
        compare(t.win.stopButton.accessibleName, "Quit Process");
        verify(!t.win.appsShown);
    }

    // AM67: View > App History (Ctrl+6): the view, read each time it shows; the period pop-up reads again; a header sorts; no
    // journal shows the message alone.
    function test_appHistoryView() {
        const t = make();
        compare(calls(t).filter(c => c.startsWith("history")), [], "nothing read while hidden");
        keyClick(Qt.Key_6, Qt.ControlModifier);
        const w = t.win.historyView;
        verify(w.visible);
        compare(calls(t).filter(c => c.startsWith("history")), ["history:reload"]);
        tryCompare(w.rows, "count", 2);
        verify(w.rows.activeFocus, "its list takes the keyboard");
        w.periodPicker.picked("7d");
        compare(t.backend.appHistory.period, "7d");
        verify(calls(t).indexOf("history:period:7d") >= 0);
        verify(findChild(w, "historyHeaders"));
        verify(!w.unavailableText.visible);
        t.backend.appHistory.unavailable = true;
        verify(w.unavailableText.visible);
        verify(!w.rows.visible);
        verify(!w.periodPicker.visible);
        t.backend.appHistory.unavailable = false;
        // Shown again: made and read again.
        keyClick(Qt.Key_1, Qt.ControlModifier);
        compare(t.win.historyView, null);
        t.win.showAppHistory();
        compare(calls(t).filter(c => c === "history:reload").length, 2);
    }

    // AM66, AM71, AM72: Ctrl+5 Performance (the sidebar selects, CPU's pop-up shows the logical processors), Ctrl+2 CPU's
    // overall graph with a bar per processor, Ctrl+3 CPU's logical processors and Ctrl+4 the first GPU, Ctrl+K clears; the
    // view tells the backend when it is on screen.
    function test_performanceView() {
        const t = make();
        keyClick(Qt.Key_5, Qt.ControlModifier);
        const perf = t.win.performanceView;
        compare(t.win.view, "performance");
        verify(t.backend.auxShown.performance === true, "on screen");
        tryCompare(perf.sidebar, "count", 3);
        verify(perf.sidebar.activeFocus, "the sidebar takes the keyboard");
        perf.step(1); // Down in the sidebar
        compare(t.backend.performance.selected, "memory");
        verify(t.backend.auxShown.cpuUsage === false, "no processor bars away from CPU");
        perf.step(5); // past the end: the last one
        compare(t.backend.performance.selected, "disk:nvme0n1");
        t.backend.performance.selected = "cpu";
        verify(t.backend.auxShown.cpuUsage === true, "the processor bars under CPU's overall graph");
        verify(perf.cpuModePicker.visible);
        perf.cpuModePicker.forceActiveFocus(Qt.TabFocusReason);
        compare(Rings.wrong(perf), "", "the picker in the page's corner");
        compare(perf.figures.children.filter(c => c.Accessible && c.Accessible.role === Accessible.StaticText).length, 2);

        // Ctrl+2: CPU Usage is CPU's overall graph and each processor's bar, System from the bottom.
        t.backend.performance.selected = "memory";
        keyClick(Qt.Key_2, Qt.ControlModifier);
        compare(t.backend.performance.selected, "cpu");
        compare(t.backend.performance.cpuMode, "overall");
        verify(perf.usageBars.visible);
        const bars = findAll(perf.usageBars, i => i.Accessible && i.Accessible.role === Accessible.StaticText && i.Accessible.name.startsWith("Processor"));
        compare(bars.length, 2);
        compare(bars[0].Accessible.name, "Processor 1: 60%");
        compare(bars[0].systemShare, 0.1);

        // Ctrl+3: CPU History is CPU's logical processors, a graph each that names its value.
        keyClick(Qt.Key_3, Qt.ControlModifier);
        compare(t.backend.performance.cpuMode, "logical");
        verify(perf.logicalTiles.visible && !perf.usageBars.visible);
        verify(t.backend.auxShown.cpuUsage === false);
        const named = findAll(perf.logicalTiles, i => i.Accessible && i.Accessible.role === Accessible.Graphic).map(i => i.Accessible.name);
        verify(named.indexOf("Processor 1: 60%") >= 0, JSON.stringify(named));

        // Ctrl+4: GPU History is the first GPU's row; without one, the detail says no app uses a GPU.
        keyClick(Qt.Key_4, Qt.ControlModifier);
        compare(t.backend.performance.selected, "cpu", "the fake has no GPU resource");
        const noGpu = findAll(perf, i => i.objectName === "noGpu")[0];
        verify(noGpu.visible);
        compare(noGpu.text, "No app is using a GPU.");
        t.backend.performance.resources = t.backend.performance.resources.concat([{key: "gpu:0000", kind: "gpu", title: "GPU 0", subtitle: "Intel UHD Graphics", value: "40%", graph: t.backend.performance.graph}]);
        compare(t.backend.performance.selected, "gpu:0000", "the GPU that comes after the request is chosen");
        verify(!noGpu.visible);
        t.backend.performance.selected = "cpu";
        keyClick(Qt.Key_4, Qt.ControlModifier);
        compare(t.backend.performance.selected, "gpu:0000");
        verify(!noGpu.visible);

        t.win.clearCpuHistory();
        verify(calls(t).indexOf("performance:clear") >= 0);
        // Another view: off screen.
        keyClick(Qt.Key_1, Qt.ControlModifier);
        verify(t.backend.auxShown.performance === false, "off screen with Processes");
        compare(t.win.ownWindows.length, 0, "no window of its own at any point");
    }

    // AM54: the app's own row quit: the window closes.
    function test_selfQuitClosesTheWindow() {
        const t = make();
        verify(t.win.visible);
        t.backend.actions.closeWindowRequested();
        verify(!t.win.visible);
    }

    // AM3, AM57: the Info button between Stop and the action menu, enabled with one row; it, Ctrl+I, the action menu and a
    // double-click ask the backend for the selected (or clicked) row's Inspect window.
    function test_infoButtonAndInspectRequests() {
        const t = make();
        verify(!t.win.infoButton.enabled);
        compare(t.win.infoButton.Accessible.name, "Inspect Process");
        verify(t.win.stopButton.x < t.win.infoButton.x && t.win.infoButton.x < t.win.moreButton.x, "Stop, Info, then …");
        t.backend.canInspect = true;
        verify(t.win.infoButton.enabled);
        const tip = findAll(t.win.contentItem, i => i.objectName === "toolbarTip")[0];
        mouseMove(t.win.infoButton, t.win.infoButton.width / 2, t.win.infoButton.height / 2);
        tryCompare(tip, "text", "Inspect the selected process");
        mouseClick(t.win.infoButton);
        keyClick(Qt.Key_I, Qt.ControlModifier);
        t.win.runAction("inspect");
        const rows = findAll(t.win.contentItem, i => i.Accessible && i.Accessible.role === Accessible.Row).sort((a, b) => a.y - b.y);
        mouseDoubleClickSequence(rows[1], 40, 5);
        compare(calls(t), ["inspectSelection", "inspectSelection", "inspectSelection", "inspectRow:1"]);
    }

    // AM57, AM59: one Inspect window per inspection, raised by a second request; its header, tabs and rows; Quit through the
    // sheets for this process alone; the window closes when its process ends (AD45), and with the main window (AD17).
    function test_inspectWindow() {
        const t = make();
        const one = t.backend.inspectionComponent.createObject(t.backend);
        t.backend.inspectRequested(one);
        compare(t.win.ownWindows.length, 1);
        const w = t.win.ownWindows[0];
        compare(w.title, "foot (2001)");
        compare(w.inspection, one);
        compare(one.watched, w);
        tryVerify(() => w.visible);
        t.backend.inspectRequested(one); // a second request: the same window
        compare(t.win.ownWindows.length, 1);
        const shown = texts(w.contentItem);
        for (const text of ["Parent Process:", "fish (1990)", "Process Group:", "User:", "alice (1000)", "% CPU:", "0.4",
                            "Recent hangs:", "Real Memory Size:", "51.2 MB"])
            verify(shown.indexOf(text) >= 0, text + " is shown");
        compare(w.tabs.model.map(m => m.text), ["Memory", "Statistics", "Open Files and Ports"]);
        w.tabs.picked("statistics");
        compare(one.tab, "statistics");
        tryVerify(() => texts(w.contentItem).indexOf("foot --server") >= 0, 2000, "the Statistics rows");
        w.tabs.picked("files");
        tryVerify(() => texts(w.contentItem).indexOf("TCP 127.0.0.1:8080 (listening)") >= 0, 2000, "the descriptors");
        // A click on the parent inspects it.
        w.parentLink.activated();
        verify(calls(t).indexOf("inspectParent:2001:500") >= 0);
        // Quit: AM50's sheet, this process alone.
        verify(w.quitButton.enabled);
        mouseClick(w.quitButton);
        verify(w.sheets.quitSheet.shown);
        compare(w.sheets.quitSheet.message, "“foot” (PID 2001)\nStop ends it at once: work that isn’t saved is lost.");
        mouseClick(buttonNamed(w.sheets.quitSheet, "Quit"));
        verify(!w.sheets.quitSheet.shown);
        compare(calls(t).filter(c => c.startsWith("inspect-")), ["inspect-prepare:quit", "inspect-quit", "inspect-release"]);
        // Another owner's: Quit off, its tooltip says why.
        one.actions.canQuit = false;
        one.actions.refusal = "You can only quit your own processes.";
        verify(!w.quitButton.enabled);
        w.requestActivate();
        tryVerify(() => w.active, 2000);
        const tip = findAll(w.contentItem, i => i.objectName === "inspectTip")[0];
        verify(tip);
        mouseMove(w.quitButton, w.quitButton.width / 2, w.quitButton.height / 2);
        tryVerify(() => tip.visibleNow, 3000, "the disabled Quit's tooltip");
        compare(tip.text, "You can only quit your own processes.");
        // AD45: the process ended; the window closes and tells the backend.
        one.ended();
        tryVerify(() => t.win.ownWindows.length === 0);
        tryVerify(() => calls(t).indexOf("closeInspection:2001:500") >= 0, 2000, "the window, once destroyed, lets its inspection go");
        // A new window, closed with the main window (AD17).
        const two = t.backend.inspectionComponent.createObject(t.backend, {key: "2002:600", title: "fish (2002)"});
        t.backend.inspectRequested(two);
        compare(t.win.ownWindows.length, 1);
        t.win.close();
        tryVerify(() => t.win.ownWindows.length === 0);
        tryVerify(() => calls(t).indexOf("closeInspection:2002:600") >= 0, 2000);
    }

    // A key belongs to the key window alone: while an Inspect window has the keyboard, the main window's keys wait.
    function test_inspectWindowKeepsItsKeys() {
        const t = make();
        t.backend.canInspect = true;
        t.backend.inspectRequested(t.backend.inspectionComponent.createObject(t.backend));
        const w = t.win.ownWindows[0];
        verify(!t.win.childIsKey);
        t.backend.focusWindow = w;
        verify(t.win.childIsKey);
        keyClick(Qt.Key_I, Qt.ControlModifier);
        compare(calls(t).filter(c => c === "inspectSelection").length, 0);
        t.backend.focusWindow = t.win;
        verify(!t.win.childIsKey);
        w.close();
    }
}
