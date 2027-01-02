import QtQuick
import QtTest
import Grassfield.Ui
import "terminal"

// The Terminal's windows (apps/terminal/qml/Main.qml and TerminalWindow.qml, docs/specs/terminal.md) with a fake backend: tabs, panes, the
// questions before something is lost, Find, the command palette, the drop-down terminal, the windows brought back and the settings.
// The panes have no view here (src/terminalview.h is the app's); the engine has its gtest cases (tests/unit/terminal).
TestCase {
    id: testCase
    name: "TerminalWindow"
    width: 400
    height: 300
    visible: true
    when: windowShown

    Component {
        id: fakeBackend
        FakeTerminalBackend {}
    }

    property var manager: null

    // The app with one window. Its settings window is open while a test runs: without it the last window to go would quit, here the
    // test runner.
    function start(props: var): var {
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/terminal/qml/Main.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        testCase.manager = comp.createObject(testCase, {backend: fakeBackend.createObject(testCase, props ?? {}), globalMenu: false});
        verify(testCase.manager);
        testCase.manager.openSettings();
        return testCase.manager;
    }

    function cleanup() {
        const m = testCase.manager;
        testCase.manager = null;
        if (!m)
            return;
        for (const w of m.everyWindow())
            m.windowClosed(w);
        const backend = m.backend;
        m.settingsWindow.destroy();
        m.destroy();
        wait(0);
        backend.destroy();
    }

    // A window in front, with the keyboard.
    function window(props: var, where: string): var {
        const m = start(props);
        m.launched(where ?? "");
        const win = m.windows[m.windows.length - 1];
        win.requestActivate();
        tryVerify(() => win.active, 2000, "the window is active");
        return win;
    }

    function findAll(item: var, name: string, out: var): var {
        out = out ?? [];
        if (item.objectName === name)
            out.push(item);
        for (const c of item.children ?? [])
            findAll(c, name, out);
        return out;
    }

    function answer(win: var, yes: bool): void {
        tryVerify(() => win.sheet.shown);
        if (yes)
            win.sheet.accepted();
        else
            win.sheet.canceled();
        win.sheet.close();
        tryVerify(() => !win.sheet.shown);
    }

    function test_launched() {
        const win = window({}, "/home/ana/Projects"), m = manager;
        compare(m.windows.length, 1);
        compare(win.tabs.length, 1);
        compare(win.session.directory, "/home/ana/Projects");
        compare(win.title, "bash");
        compare(findAll(win.contentItem, "folder")[0].text, "~/Projects");
        compare(findAll(win.contentItem, "tab").filter(t => t.visible && t.parent.visible).length, 0, "one tab shows no strip");
        win.session.title = "vim";
        compare(win.title, "vim");
        verify(win.session.seen);
        // Every action's keys are told to the backend, which answers them before the program does.
        compare(m.backend.keys.bindings["new-tab"].join(), "Ctrl+Shift+T");
    }

    function test_tabs() {
        const win = window(), m = manager;
        verify(m.act(win, "new-tab", false));
        compare(win.tabs.length, 2);
        compare(win.currentIndex, 1);
        tryVerify(() => findAll(win.contentItem, "tab").length === 2);
        verify(win.tabs[0].parent === win.tabHost && !win.tabs[0].visible && win.tabs[1].visible);
        // A key held down makes one tab, and moves through them as long as it is held.
        verify(m.act(win, "new-tab", true));
        compare(win.tabs.length, 2);
        verify(m.act(win, "next-tab", true));
        compare(win.currentIndex, 0);
        m.act(win, "new-tab", false);
        m.act(win, "tab-2", false);
        compare(win.currentIndex, 1);
        m.act(win, "last-tab", false);
        compare(win.currentIndex, 2);
        verify(!m.act(win, "tab-7", false), "there is no seventh: its keys are the program's");
        const last = win.tab;
        m.act(win, "move-tab-left", false);
        verify(win.tabs[1] === last && win.currentIndex === 1);
        // The tab takes the name a person gives it, and the program's title again without one.
        win.run("rename-tab");
        tryVerify(() => win.sheet.shown);
        win.sheet.setField("  Server ");
        answer(win, true);
        compare(last.title, "Server");
        win.run("rename-tab");
        win.sheet.setField("");
        answer(win, true);
        compare(last.title, "bash");
        // The left neighbour comes to the front.
        m.act(win, "close-pane", false);
        compare(win.tabs.length, 2);
        compare(win.currentIndex, 0);
        verify(m.backend.log.indexOf("end 2") >= 0);
    }

    function test_panes() {
        const win = window(), m = manager, tab = win.tab, first = win.session;
        verify(!m.act(win, "pane-right", false), "alone, its keys are the program's");
        m.act(win, "split-right", false);
        compare(tab.sessions.length, 2);
        const second = win.session;
        verify(second !== first);
        compare(second.directory, first.directory);
        tryVerify(() => tab.pane.activeFocus);
        verify(tab.panes[0].width + tab.panes[1].width < tab.width && tab.panes[0].width > 0);
        compare(findAll(tab, "divider").length, 1);
        m.act(win, "split-down", false);
        const third = win.session;
        m.act(win, "pane-left", false);
        verify(win.session === first);
        compare(findAll(tab, "shade").filter(s => s.visible).length, 2, "the panes without the keyboard are shaded");
        m.act(win, "pane-right", false);
        verify(win.session === second);
        // Alone for a while, at the size of the tab; the others keep theirs.
        const before = tab.panes[0].width;
        m.act(win, "zoom-pane", false);
        compare(tab.pane.width, tab.width);
        compare(tab.panes[0].width, before);
        verify(!tab.panes[0].visible);
        // A button says so and brings them back.
        const all = findAll(win.contentItem, "allPanes")[0];
        verify(all.visible);
        all.clicked();
        verify(!all.visible && !tab.zoomed);
        m.act(win, "zoom-pane", false);
        m.act(win, "zoom-pane", false);
        verify(tab.panes[0].visible && tab.pane.width < tab.width);
        m.act(win, "resize-left", true);
        verify(tab.panes[0].width < before);
        m.act(win, "equalize-panes", false);
        compare(tab.panes[0].width, before);
        // The program of a pane ends: its place goes to the one beside it.
        second.finished(0);
        compare(tab.sessions.length, 2);
        verify(win.session === first || win.session === third);
        tryVerify(() => tab.pane.activeFocus, 1000, "and the keyboard with it (VQ-067)");
        third.finished(0);
        tryVerify(() => tab.pane.activeFocus);
        verify(win.session === first && win.tabs.length === 1);
        first.finished(0);
        compare(m.windows.length, 0, "with the last pane the tab and the window go");
    }

    function test_asks_before_a_program_is_lost() {
        const win = window(), m = manager, first = win.session;
        first.program = "cargo";
        win.run("close-pane");
        tryVerify(() => win.sheet.shown);
        verify(win.sheet.message.indexOf("“cargo”") >= 0);
        verify(win.sheet.destructive && win.sheet.returnCancels);
        verify(!m.act(win, "new-tab", false), "nothing else is done under a question");
        answer(win, false);
        verify(win.tabs.length === 1);
        win.close();
        verify(win.visible, "a window asks too");
        answer(win, false);
        // Two programs, asked about once.
        win.run("new-tab");
        win.session.program = "ssh";
        m.quit(win);
        tryVerify(() => win.sheet.shown);
        verify(win.sheet.message.indexOf("“cargo”") < 0 && win.sheet.message.indexOf("cargo") >= 0 && win.sheet.message.indexOf("ssh") >= 0);
        answer(win, false);
        compare(m.windows.length, 1);
        m.backend.settings.set("close.asks", false);
        win.run("close-pane");
        compare(win.tabs.length, 1, "a person can do without the question");
        m.backend.settings.set("close.asks", true);
        win.run("close-pane");
        answer(win, true);
        compare(m.windows.length, 0);
    }

    function test_paste() {
        const win = window(), b = manager.backend;
        win.run("paste");
        verify(b.log.indexOf("paste ls") >= 0);
        b.pasteAsks = true;
        b.clipboard = "sudo rm -r build\n";
        win.run("paste");
        tryVerify(() => win.sheet.shown);
        verify(win.sheet.returnCancels, "Return is what the text may hold: it does not paste");
        compare(win.sheet.question.text, b.clipboard, "the text is shown before anything is done with it");
        answer(win, false);
        verify(b.log.indexOf("paste sudo rm -r build\n") < 0);
        win.run("paste");
        answer(win, true);
        verify(b.log.indexOf("paste sudo rm -r build\n") >= 0);
    }

    Component {
        id: fakeView
        QtObject {
            property int ends: 0
            property real scrollSize: 0.5

            function scrollToBottom(): void {
                ends++;
            }
            function forceActiveFocus(): void {
            }
        }
    }

    function aView(): var {
        return fakeView.createObject(testCase);
    }

    // What was pasted is where the person sees it, though older lines were in view.
    function test_a_paste_goes_to_the_end() {
        const win = window(), b = manager.backend, first = win.session;
        const view = aView(), other = aView();
        win.tab.pane.view = view;
        win.run("split-right");
        win.tab.pane.view = other;
        win.paste(first, "ls");
        compare(view.ends, 1);
        compare(other.ends, 0, "only the pane it went to");
        b.pasteAsks = true;
        win.paste(first, "ls\n");
        tryVerify(() => win.sheet.shown);
        compare(view.ends, 1, "not before the answer");
        answer(win, true);
        compare(view.ends, 2);
        for (const p of win.tab.panes)
            p.view = null;
        view.destroy();
        other.destroy();
    }

    // Opened for a program, a pane is asked about as one whose shell runs it.
    function test_a_window_opened_for_a_program() {
        const win = window({single: true}), s = win.session;
        const leader = args => ({pid: 20, ppid: 1, pgid: 20, sid: 20, tpgid: 20, stopped: false, holds: true, shell: false, args: args});
        s.opened = [leader("nvim notes.md")];
        win.close();
        verify(win.visible);
        tryVerify(() => win.sheet.shown);
        verify(win.sheet.message.indexOf("“nvim”") >= 0);
        answer(win, false);
        s.opened = [leader("btop")];
        win.close();
        compare(manager.windows.length, 0, "it only shows something");
    }

    function test_clipboard_read() {
        const win = window(), s = win.session;
        const answers = () => s.log.filter(l => l.startsWith("clipboard"));
        s.clipboardReadAsked();
        answer(win, false);
        compare(answers().length, 0);
        s.clipboardReadAsked();
        answer(win, true);
        compare(answers().join(), "clipboard ls");
        // A second question while one is shown is a no.
        s.clipboardReadAsked();
        tryVerify(() => win.sheet.shown);
        win.askClipboard(s);
        answer(win, false);
        compare(answers().length, 1);
    }

    // It comes over what the person types for the pane, where Tab and Space are everyday keys: only what they reached here allows it.
    function test_clipboard_read_keys() {
        const win = window(), s = win.session, sheet = win.sheet;
        const answers = () => s.log.filter(l => l.startsWith("clipboard")).length;
        const rest = () => {
            wait(Tokens.panelAlertArmMs + 60);
            verify(sheet.guard.armed);
        };
        const allow = () => win.activeFocusItem !== null && win.activeFocusItem.text === "Allow";
        s.clipboardReadAsked();
        tryVerify(() => sheet.shown);
        verify(sheet.guard !== null, "a program asks it");
        verify(!sheet.guard.armed);
        // Completing a word right after it shows.
        for (const k of [Qt.Key_L, Qt.Key_Tab, Qt.Key_Tab, Qt.Key_Space, Qt.Key_Return])
            keyClick(k);
        verify(sheet.shown, "nothing counts so early, a refusal by Return neither");
        compare(answers(), 0);
        // The same later.
        rest();
        for (const k of [Qt.Key_Tab, Qt.Key_Tab, Qt.Key_Space])
            keyClick(k);
        verify(sheet.shown);
        compare(answers(), 0, "a Space on the heels of Tab");
        rest();
        keyClick(Qt.Key_Tab);
        keyClick(Qt.Key_L);
        verify(!allow() && !sheet.guard.armed, "a letter is for the pane");
        // Return refuses, from the sheet itself.
        rest();
        keyClick(Qt.Key_Return);
        tryVerify(() => !sheet.shown);
        compare(answers(), 0);
        // The person's own: Tab to Allow, then Space.
        s.clipboardReadAsked();
        tryVerify(() => sheet.shown);
        rest();
        for (let i = 0; i < 4 && !allow(); i++)
            keyClick(Qt.Key_Tab);
        verify(allow());
        wait(Tokens.panelAlertArmMs + 60);
        keyClick(Qt.Key_Space);
        tryVerify(() => !sheet.shown);
        compare(answers(), 1);
        // What the person just did keeps its rule.
        manager.backend.pasteAsks = true;
        manager.backend.clipboard = "ls\n";
        win.run("paste");
        tryVerify(() => sheet.shown);
        verify(sheet.guard === null);
        answer(win, false);
    }

    // Under Reduce Motion the field is open at once, as Files' (R-7.3): only its width moved, for a tenth of a second (VQ-093).
    function test_theFieldOpensAtOnceUnderReduceMotion() {
        const win = window();
        Appearance.reduceMotion = true;
        const folded = win.findField.width;
        manager.act(win, "find", false);
        tryVerify(() => win.findField.activeFocus);
        const open = win.findField.width;
        Appearance.reduceMotion = false;
        verify(folded < open);
        compare(open, Math.max(Tokens.terminalSearchMinWidth, Math.min(Tokens.terminalSearchWidth, win.width / 3)));
    }

    function test_find() {
        const win = window(), m = manager, s = win.session;
        m.act(win, "find", false);
        tryVerify(() => win.findField.activeFocus);
        for (const c of "err")
            keyClick(c);
        compare(s.log[s.log.length - 1], "find err");
        const matches = findAll(win.contentItem, "matches")[0];
        compare(matches.text, "1 of 3");
        keyClick(Qt.Key_Return);
        compare(matches.text, "2 of 3");
        keyClick(Qt.Key_Return, Qt.ShiftModifier);
        compare(matches.text, "1 of 3");
        verify(m.act(win, "select-all", false), "in the field, the field's");
        compare(s.log.indexOf("select-all"), -1);
        // The words follow the keyboard to another pane.
        m.act(win, "split-right", false);
        compare(s.log[s.log.length - 1], "find ");
        compare(win.session.log.join(), "find err");
        // A tab behind that ends by itself leaves the keyboard in the field.
        const tab = win.tab;
        m.newTab(win, "");
        win.selectTab(0);
        win.findField.forceActiveFocus();
        win.tabs[1].session.finished(0);
        verify(win.tabs.length === 1 && win.tab === tab && tab.visible);
        verify(win.findField.activeFocus);
        keyClick(Qt.Key_Escape);
        compare(win.findField.text, "");
        tryVerify(() => win.tab.pane.activeFocus);
        compare(win.session.matchCount, 0);
    }

    // Ask José… (docs/specs/jose.md section 7): about the selection, else about what the last command said.
    function test_askJose() {
        const win = window(), m = manager, session = win.session;
        verify(win.can("ask-jose"));
        m.act(win, "ask-jose", false);
        compare(session.log.filter(l => l === "select-output").length, 1, "the output is selected, so that the person sees what goes");
        compare(m.backend.log.filter(l => l === "ask José").length, 1);
        session.hasSelection = true;
        m.act(win, "ask-jose", false);
        compare(session.log.filter(l => l === "select-output").length, 1, "a selection stays what it is");
        session.hasSelection = false;
        session.marked = false;
        verify(!win.can("ask-jose"), "nothing to ask about");
    }

    function test_palette() {
        const win = window(), m = manager, palette = win.commands;
        m.act(win, "command-palette", false);
        verify(palette.shown && win.asking);
        tryVerify(() => palette.field.activeFocus);
        const ids = () => palette.found.map(r => r.id);
        verify(ids().indexOf("split-right") >= 0);
        compare(ids().indexOf("next-tab"), -1, "what has nothing to do here is not listed");
        for (const c of "split d")
            keyClick(c);
        compare(ids().join(), "split-down");
        keyClick(Qt.Key_Return);
        verify(!palette.shown);
        compare(win.tab.sessions.length, 2);
        tryVerify(() => win.tab.pane.activeFocus);
        m.act(win, "command-palette", false);
        keyClick(Qt.Key_Escape);
        verify(!palette.shown);
        m.act(win, "command-palette", false);
        m.act(win, "command-palette", false);
        verify(!palette.shown, "its keys close it too");
    }

    function test_progress_and_bells() {
        const win = window(), m = manager, first = win.tab, s = win.session;
        const lines = () => findAll(win.contentItem, "progress").filter(p => p.visible);
        compare(lines().length, 0);
        s.progressState = 1;
        s.progress = 40;
        compare(first.progressText, "40%");
        verify(lines().length >= 1, "one tab: in the toolbar");
        win.run("new-tab");
        const tab = () => findAll(win.contentItem, "tab")[0];
        tryVerify(() => tab() !== undefined);
        verify(tab().Accessible.name.indexOf("40%") >= 0);
        compare(lines().filter(p => Math.abs(p.value - 0.4) < 0.001).length, 1, "at the foot of its tab");
        s.progressState = 2;
        compare(first.progressText, "Error", "a state is never a colour alone");
        s.progressState = 4;
        compare(first.progressText, "Paused");
        s.progressState = 0;
        s.bells = 2;
        compare(first.bells, 2);
        verify(tab().Accessible.name.indexOf("bell") >= 0);
        verify(findAll(tab(), "bells")[0].visible);
    }

    function test_tabs_move_between_windows() {
        const win = window(), m = manager;
        win.run("new-tab");
        const tab = win.tab, session = win.session;
        m.moveTabToNewWindow(tab);
        compare(m.windows.length, 2);
        const other = m.windows[1];
        verify(other.tab === tab && other.session === session && tab.win === other);
        compare(win.tabs.length, 1);
        m.moveTabToNewWindow(win.tab);
        compare(m.windows.length, 2, "a window's only tab is a window already");
        // A drop is carried out once the drag is over.
        m.tabDragStarted(tab);
        m.dropTab(tab.tabId, win, 0);
        verify(tab.win === other);
        m.tabDragFinished(false);
        tryVerify(() => tab.win === win);
        verify(win.tabs[0] === tab && win.currentIndex === 0);
        compare(m.windows.length, 1, "the window that lost its last tab is gone");
        compare(m.backend.log.filter(l => l.startsWith("end")).length, 0, "no program ended");
        // A tab whose program ended meanwhile.
        m.dropTab(999, win, 0);
        compare(win.tabs.length, 2);
        // Out of every window.
        m.tabDragStarted(tab);
        m.tabDragFinished(true);
        tryVerify(() => m.windows.length === 2);
    }

    function test_drop_down() {
        const m = start();
        m.toggleDropDown();
        const win = m.dropDown;
        compare(m.windows.length, 0);
        compare(win.gfChromeRole, "terminal-dropdown-50");
        tryVerify(() => win.active);
        m.toggleDropDown();
        verify(!win.visible);
        m.toggleDropDown();
        verify(win.visible && m.dropDown === win);
        win.session.program = "htop";
        win.close();
        verify(!win.visible && !win.sheet.shown && win.session.running, "closing hides it, and asks nothing");
        m.toggleDropDown();
        win.session.finished(0);
        compare(m.dropDown, null);
        compare(m.backend.kept.length, 0, "its panes are not kept for the next session");
    }

    function test_windows_come_back() {
        const pane = where => ({directory: where, text: "earlier"});
        const kept = [
            {width: 900, height: 500, current: 1, tabs: [
                    {name: "Build", focus: 1, tree: {direction: "row", ratio: 0.25, first: pane("/a"), second: pane("/b")}},
                    {name: "", focus: 0, tree: pane("/c")}]},
            {width: 700, height: 420, current: 0, tabs: [{name: "", focus: 0, tree: pane("/d")}]}
        ];
        const m = start({kept: kept});
        m.launched("");
        compare(m.windows.length, 2);
        compare(m.windows[0].width, 900);
        compare(m.windows[1].width, 700);
        const build = m.windows[0].tabs[0];
        compare(build.title, "Build");
        compare(build.session.directory, "/b");
        compare(build.tree.ratio, 0.25);
        compare(m.windows[0].currentIndex, 1);
        compare(m.windows[1].session.text, "earlier");
        m.save();
        compare(m.backend.kept[0].tabs[0].tree.first.directory, "/a");
        compare(m.backend.kept[0].tabs[0].focus, 1);
        compare(m.backend.kept[1].width, 700);
        // Asked again: a new window, once they are back.
        m.launched("");
        compare(m.windows.length, 3);
        m.windowClosed(m.windows[2]);
        compare(m.backend.kept.length, 2);
    }

    // Log Out, Restart and Shut Down ask every window to close first: that is not a person closing them.
    function test_the_session_ends() {
        const win = window({}, "/a"), m = manager, b = m.backend;
        m.newWindow("/b");
        m.newWindow("/c");
        m.save();
        m.windows[2].close();
        compare(b.kept.length, 2, "a window that a person closes does not come back");
        b.ending = true;
        m.windows[1].session.program = "make";
        m.windows[1].close();
        compare(m.windows.length, 1, "a program that runs does not hold the session: the question of Log Out named it");
        verify(m.ending);
        win.close();
        compare(m.windows.length, 0);
        m.save();
        compare(b.kept.map(w => w.tabs[0].tree.directory).join(), "/a,/b");
        // It stays after all (an app kept its window): what there is now counts again.
        m.newWindow("/d");
        b.ending = false;
        m.stays.triggered();
        verify(!m.ending);
        m.save();
        compare(b.kept.map(w => w.tabs[0].tree.directory).join(), "/d");
    }

    function test_the_text_goes_with_its_setting() {
        window({kept: []});
        const m = manager;
        m.saving.stop();
        m.backend.settings.set("history.bringBackText", true);
        verify(m.saving.running);
        m.saving.stop();
        m.backend.settings.set("history.bringBackText", false);
        verify(m.saving.running, "the file is written without it");
    }

    function test_a_folder_opens_beside_what_comes_back() {
        const m = start({kept: [{width: 700, height: 420, current: 0, tabs: [{name: "", focus: 0, tree: {directory: "/d"}}]}]});
        m.launched("/home/ana/Projects");
        compare(m.windows.map(w => w.session.directory).join(), "/d,/home/ana/Projects");
    }

    // One command in a window of its own: it brings nothing back, and nothing is kept of it.
    function test_single() {
        const m = start({single: true, fixedTitle: "Update", kept: [{width: 700, height: 420, current: 0, tabs: [{name: "", focus: 0, tree: {directory: "/d"}}]}]});
        m.launched("");
        compare(m.windows.length, 1);
        compare(m.windows[0].title, "Update");
        m.sessionEnds();
        compare(m.backend.kept[0].tabs[0].tree.directory, "/d");
    }

    function test_text_size() {
        const win = window(), m = manager;
        const own = m.textSize(0);
        win.run("bigger");
        compare(m.textSize(win.session.textSteps), own + 1);
        win.run("actual-size");
        verify(!win.can("actual-size"));
        m.backend.settings.set("text.size", 40);
        verify(!win.can("bigger") && win.can("smaller"));
        compare(m.textSize(3), 40);
    }

    function test_links() {
        const win = window(), b = manager.backend;
        win.followLink("https://example.org/");
        verify(!win.chip.shown);
        b.opens = "copied";
        win.followLink("gopher://example.org/");
        verify(win.chip.shown);
        compare(win.chip.text, "Address copied");
        b.opens = "";
        win.followLink("https://example.org/");
        compare(win.chip.text, "The link couldn’t be opened");
        // Its menu says where it goes before it offers to go there.
        win.paneMenu({session: win.session, tab: win.tab, view: {linkAt: () => "https://evil.example/"}, mapToItem: () => Qt.point(0, 0)}, 0, 0);
        compare(win.menu.items.slice(0, 3).map(i => i.id).join(), "address,open,copy-address");
        verify(win.menu.items[0].text === "https://evil.example/" && !win.menu.items[0].enabled);
        win.menu.close();
    }

    // What the menus of the right button do, for the keyboard: a line in the palette, and keys if one gives them some (TM30, TM31).
    function test_links_by_the_keyboard() {
        const win = window(), m = manager, b = manager.backend, palette = win.commands, links = win.links;
        const ids = () => palette.found.map(r => r.id);
        m.act(win, "command-palette", false);
        verify(ids().indexOf("open-link") < 0 && ids().indexOf("copy-link") < 0, "no address in the pane");
        keyClick(Qt.Key_Escape);
        const shown = ["https://second.example/", "https://evil.example/", "https://first.example/"];
        win.tab.pane.view = {linksInView: () => shown, linkAt: () => ""};
        m.act(win, "command-palette", false);
        for (const c of "open link")
            keyClick(c);
        compare(ids().join(), "open-link");
        keyClick(Qt.Key_Return);
        verify(!palette.shown && links.shown && win.asking);
        tryVerify(() => links.field.activeFocus);
        compare(links.found.map(r => r.name).join(), shown.map(a => b.linkText(a)).join(), "each with the address it goes to");
        const opened = b.log.length;
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        verify(!links.shown);
        compare(b.log.slice(opened).join(), "open https://evil.example/");
        tryVerify(() => win.tab.pane.activeFocus);
        // Typing narrows, and Escape opens nothing.
        win.run("copy-link");
        for (const c of "first")
            keyClick(c);
        compare(links.found.length, 1);
        keyClick(Qt.Key_Return);
        compare(b.log.slice(opened + 1).join(), "copy https://first.example/");
        win.run("open-link");
        keyClick(Qt.Key_Escape);
        verify(!links.shown);
        compare(b.log.length, opened + 2);
        // A question takes its place.
        win.run("open-link");
        win.run("rename-tab");
        verify(win.sheet.shown && !links.shown);
        answer(win, false);
    }

    function test_tabs_by_the_keyboard() {
        const win = window(), m = manager;
        const can = () => ["move-tab-to-window", "close-other-tabs", "close-tab"].filter(a => win.can(a)).join();
        compare(can(), "close-tab", "there is one tab");
        for (let i = 0; i < 3; ++i)
            win.run("new-tab");
        compare(can(), "move-tab-to-window,close-other-tabs,close-tab");
        win.run("split-right");
        const split = win.tab;
        m.act(win, "close-tab", false);
        verify(win.tabs.length === 3 && win.tabs.indexOf(split) < 0, "with all its panes");
        const moved = win.tab;
        m.act(win, "move-tab-to-window", false);
        compare(win.tabs.length, 2);
        verify(moved.win !== win && moved.win.tabs.length === 1);
        const kept = win.tab;
        win.tabs.find(t => t !== kept).session.program = "make";
        m.act(win, "close-other-tabs", false);
        answer(win, true);
        verify(win.tabs.length === 1 && win.tabs[0] === kept);
    }

    function test_an_ended_program() {
        const win = window(), s = win.session;
        const bar = findAll(win.contentItem, "endedBar")[0];
        verify(!bar.visible);
        s.running = false;
        s.lingers = true;
        s.endText = "“make” ended with an error (2).";
        verify(bar.visible);
        compare(bar.Accessible.name, s.endText);
    }

    function test_an_ended_program_by_the_keyboard_data() {
        return [{tag: "Tab", key: Qt.Key_Tab}, {tag: "Shift+Tab", key: Qt.Key_Backtab}];
    }

    // The view lets go of Tab when its program has ended (tst_view.cpp).
    function test_an_ended_program_by_the_keyboard(data) {
        const win = window(), s = win.session;
        s.running = false;
        s.lingers = true;
        s.endText = "“make” ended with an error (2).";
        win.focusPane();
        verify(win.activeFocusItem.text !== "Run Again");
        keyClick(data.key);
        tryVerify(() => win.activeFocusItem.text === "Run Again");
        keyClick(Qt.Key_Space);
        compare(s.log[s.log.length - 1], "restart");
    }

    function test_the_pane_of_a_notification() {
        const win = window(), m = manager, first = win.session;
        win.run("split-right");
        win.run("zoom-pane");
        win.run("new-tab");
        m.backend.paneAsked(first);
        verify(win.session === first && win.currentIndex === 0 && !win.tab.zoomed);
    }

    function test_settings() {
        const win = window(), m = manager, s = m.settingsWindow, b = m.backend;
        s.requestActivate();
        tryVerify(() => s.active);
        s.pickTheme("colors.dark");
        keyClick(Qt.Key_D);
        keyClick(Qt.Key_U);
        keyClick(Qt.Key_Return);
        compare(b.settings.values["colors.dark"], "/themes/Dusk");
        compare(s.themeName("/themes/Dusk"), "Dusk");
        compare(s.themeName("/gone/Old"), "Old (missing)");
        // New keys: pressed; the ones of another command are taken from it at the second press.
        const sheet = Array.from(s.data).find(o => o && o.command !== undefined);
        sheet.ask("clear");
        tryVerify(() => b.keys.recording);
        b.keys.recorded("Ctrl+Alt+K");
        compare(m.bindings.clear.join(), "Ctrl+Alt+K");
        tryVerify(() => !b.keys.recording);
        sheet.ask("clear");
        tryVerify(() => b.keys.recording);
        b.keys.recorded("Ctrl+Shift+T");
        verify(sheet.shown && sheet.message.indexOf("New Tab") >= 0);
        compare(m.bindings["new-tab"].join(), "Ctrl+Shift+T");
        b.keys.recorded("Ctrl+Shift+T");
        compare(m.bindings.clear.join(), "Ctrl+Shift+T");
        compare(m.bindings["new-tab"].length, 0);
        tryVerify(() => !sheet.shown);
        compare(m.keysOf("new-tab"), "");
        // Restored, a command takes back all of its keys, each from whoever has it now.
        s.change("keys", {clear: ["Meta+F"], find: ["Ctrl+Alt+F"], paste: ["Ctrl+Shift+F", "Ctrl+Shift+V"]});
        sheet.ask("find");
        sheet.accepted();
        compare(m.bindings.find.join(), "Ctrl+Shift+F,Meta+F");
        compare(m.bindings.clear.length, 0);
        compare(m.bindings.paste.join(), "Ctrl+Shift+V");
        // Chosen by the keyboard, the keyboard goes back to the button that opened the list.
        s.pick("keys", [{id: "clear", name: "Clear"}], "", "", "");
        const button = Array.from(s.data).find(o => o && o.what === "keys").focusBack;
        keyClick(Qt.Key_Return);
        tryVerify(() => sheet.shown);
        b.keys.recorded("Ctrl+Alt+L");
        tryVerify(() => !sheet.shown);
        verify(s.activeFocusItem === button);
        // A file that cannot be written: the control says what is in force.
        b.settings.writable = false;
        s.change("bell.sound", true);
        verify(s.failed && !b.settings.values["bell.sound"]);
    }

    // The reason stays, with the file it is about, and there is a way out that keeps that file.
    function test_settings_that_cannot_be_read() {
        window();
        const m = manager, s = m.settingsWindow, file = m.backend.settings;
        const note = findAll(s.contentItem, "problem")[0], again = findAll(s.contentItem, "startAgain")[0];
        verify(!note.visible && !again.visible);
        file.problem = "unreadable";
        file.writable = false;
        s.change("bell.sound", true);
        verify(s.failed);
        verify(note.text.indexOf("can’t be read: ~/.config/grassfield/terminal.json") >= 0, note.text);
        verify(again.visible);
        again.clicked();
        verify(again.visible && note.text.indexOf("can’t be read") >= 0, "it could not be moved");
        file.writable = true;
        again.clicked();
        verify(!again.visible && !s.failed);
        verify(note.text.indexOf("terminal.json.corrupt-1") >= 0, note.text);
        s.change("bell.sound", true);
        verify(!note.visible);
        file.problem = "newer";
        verify(note.visible && !again.visible, "the settings of another version are not damaged");
    }

    function test_menus() {
        const win = window(), b = manager.backend;
        win.run("new-tab");
        win.run("split-right");
        win.paneMenu(win.tab.pane, 20, 20);
        const ids = () => win.menu.items.filter(i => !i.separator).map(i => i.id);
        verify(ids().indexOf("zoom-pane") >= 0 && ids().indexOf("open-link") < 0);
        verify(!win.menu.items.find(i => i.id === "copy").enabled, "nothing is selected");
        win.menu.chosen("select-all");
        verify(win.session.log.indexOf("select-all") >= 0);
        const tab = win.tabs[0];
        win.tabMenu(tab, 20, 60);
        compare(ids().join(), "rename,window,others,close");
        win.menu.chosen("others");
        compare(win.tabs.length, 1);
        verify(win.tabs[0] === tab);
        win.menu.close();
        // One of the others ends while the question about them is shown.
        for (let i = 0; i < 3; ++i)
            win.run("new-tab");
        win.tabs[3].session.program = "make";
        win.tabMenu(tab, 20, 60);
        win.menu.chosen("others");
        win.menu.close();
        tryVerify(() => win.sheet.shown);
        win.tabs[1].session.finished(0);
        compare(win.tabs.length, 3);
        answer(win, true);
        verify(win.tabs.length === 1 && win.tabs[0] === tab);
    }

    // A question is never asked where nobody sees it.
    function test_quit_with_a_program_in_the_hidden_drop_down() {
        const win = window(), m = manager;
        m.toggleDropDown();
        const down = m.dropDown;
        tryVerify(() => down.active);
        down.session.program = "htop";
        m.lastActive = down;
        down.visible = false;
        m.quit(m.settingsWindow);
        tryVerify(() => win.sheet.shown);
        answer(win, false);
        win.close();
        compare(m.windows.length, 0);
        m.quit(m.settingsWindow);
        tryVerify(() => down.sheet.shown && down.visible);
        answer(down, false);
        verify(m.dropDown === down);
    }
}
