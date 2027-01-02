import QtQuick
import QtTest
import Grassfield.Ui
import "memos"
import "../../apps/memos/qml/MemoLogic.js" as MemoLogic

// Grassfield Memos (apps/memos/qml, ADR-0051, docs/specs/memos.md): MemoLogic.js, a memo window with a fake backend (colours,
// collapse, the close rule and its alert, Translucent, the collapse's size tag, the Font keys and the plain paste, the text
// pushed to the backend), and Main.qml opening the stored memos, a new one near the front one, and a memo the compositor
// closed coming back on activation. The backend's own logic has its gtest cases (tests/unit/memos).
TestCase {
    id: testCase
    name: "Memos"
    width: 400
    height: 300
    visible: true
    when: windowShown
    // The backend of the refusal test (typed var: a created object is a QObject to qmllint).
    property var refusingBackend: null

    Component {
        id: fakeBackend
        FakeMemosBackend {}
    }

    Component {
        id: otherWindow
        Window {
            width: 50
            height: 50
            visible: true
        }
    }

    Component {
        id: fakeManager
        QtObject {
            property var lastActive: null
            property var quitAlertWindow: null
            property int quitRequests: 0
            property var deleted: []
            property var closed: []
            property int newMemos: 0
            property bool someAway: false
            property int shownAll: 0
            function showAll() {
                shownAll++;
            }
            function deleteMemo(w) {
                deleted = deleted.concat([w.memoId]);
                w.deleting = true;
                w.close();
            }
            function windowClosed(w) {
                closed = closed.concat([w.memoId]);
            }
            function newMemo() {
                newMemos++;
            }
            function requestQuit() {
                quitRequests++;
            }
            function cancelQuit() {
                quitAlertWindow = null;
            }
            function quitAnyway() {
            }
        }
    }

    // `toplevel`: the memo has no transient parent (Main.qml's windows have none): a window with one reads as active while
    // its parent's family has the focus, so only a toplevel memo can be seen losing it.
    function makeMemo(props, toplevel) {
        const backend = fakeBackend.createObject(testCase) as FakeMemosBackend;
        backend.stored = [{id: "a", color: "blue", html: "", width: 240, height: 200, collapsed: false, translucent: false}];
        backend.open(240, 200);
        const manager = fakeManager.createObject(testCase);
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/memos/qml/MemoWindow.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const all = Object.assign({backend: backend, manager: manager, memoId: "a", colorName: "blue", width: 240, height: 200,
            expandedHeight: 200, gfChromeRole: "memo:a"}, props || {});
        const win = toplevel ? comp.createObject(null, all) : createTemporaryObject(comp, testCase, all);
        verify(win);
        win.requestActivate();
        tryVerify(() => win.active, 2000, "the memo is active");
        return {backend: backend, manager: manager, win: win};
    }

    function find(item, name) {
        if (!item)
            return null;
        if (item.objectName === name)
            return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++) {
            const f = find(kids[i], name);
            if (f)
                return f;
        }
        if (item.contentItem && item.contentItem !== item)
            return find(item.contentItem, name);
        return null;
    }

    // ---- MemoLogic.js ----

    // Ask José… (docs/specs/jose.md section 7): about what is selected, else about the whole memo, selected so that the person sees it.
    function test_askJose() {
        const t = makeMemo({});
        t.win.editor.text = "";
        t.win.editor.insert(0, "milk, bread");
        t.win.editor.select(0, 4);
        t.win.askJose();
        t.win.editor.deselect();
        t.win.askJose();
        compare(t.backend.askedJose, ["milk", "milk, bread"]);
        compare(t.win.editor.selectedText, "milk, bread");
    }

    function test_logicColours() {
        // Six papers drawn from the palette (owner decision Q-33), in their own order.
        compare(MemoLogic.colors, ["gold", "sage", "lichen", "lake", "earth", "light"]);
        compare(MemoLogic.validColor("earth"), "earth");
        compare(MemoLogic.validColor("magenta"), "gold");
        // A name saved before Q-33 is the paper it now is.
        compare(MemoLogic.validColor("yellow"), "gold");
        compare(MemoLogic.validColor("pink"), "earth");
        compare(MemoLogic.validColor("grey"), "light");
        compare(MemoLogic.paper(Tokens, "sage"), Tokens.memosSagePaper);
        compare(MemoLogic.strip(Tokens, "light"), Tokens.memosLightStrip);
        compare(MemoLogic.paper(Tokens, "nope"), Tokens.memosGoldPaper);
        compare(MemoLogic.colorForKey(1), "gold");
        compare(MemoLogic.colorForKey(6), "light");
        compare(MemoLogic.colorForKey(7), "");
        compare(MemoLogic.colorShortcut(2), "Ctrl+3");
    }

    function test_logicHeightsAndClose() {
        compare(MemoLogic.windowHeight(true, 300, 18, 72), 18);
        compare(MemoLogic.windowHeight(false, 300, 18, 72), 300);
        compare(MemoLogic.windowHeight(false, 40, 18, 72), 72);
        verify(!MemoLogic.keepsHeight(true, 300, 18));
        verify(!MemoLogic.keepsHeight(false, 18, 18));
        verify(MemoLogic.keepsHeight(false, 200, 18));
        verify(!MemoLogic.hasText(""));
        verify(!MemoLogic.hasText("  \n\t"));
        verify(!MemoLogic.hasText(undefined));
        verify(MemoLogic.hasText("milk"));
        // The live document's text as an ordinary one: new lines (audit of 2026-12-26, A5-52).
        compare(MemoLogic.plainLines("List\u2029one\u2028two\u00a0x"), "List\none\ntwo\u00a0x");
        compare(MemoLogic.plainLines(undefined), "");
        compare(MemoLogic.title("  Groceries ", "Memo"), "Groceries");
        compare(MemoLogic.title("", "Memo"), "Memo");
    }

    function test_logicFrontMemo() {
        const a = {}, b = {}, c = {};
        compare(MemoLogic.frontMemo([a, b], b), b);
        compare(MemoLogic.frontMemo([a, b], c), b, "a memo no longer open: the newest");
        compare(MemoLogic.frontMemo([a, b], null), b);
        compare(MemoLogic.frontMemo([], null), null);
    }

    // ---- the memo window ----

    // The titlebar row of every window on the paper (R-4.1.3, R-4.1.6; the UI audit of 2026-12-09, 5.13).
    function test_titlebarPaperAndColour() {
        const t = makeMemo();
        const bar = find(t.win.contentItem, "memoTitlebar");
        verify(bar);
        compare(bar.height, Tokens.windowTitlebarHeight);
        compare(Tokens.memosStripHeight, Tokens.windowTitlebarHeight);
        compare(bar.style, "titlebar");
        const paper = find(t.win.contentItem, "memoPaper");
        verify(Qt.colorEqual(paper.color, Tokens.memosLakePaper));
        verify(Qt.colorEqual(t.win.paperColor, Tokens.memosLakePaper));
        compare(t.win.title, "Memo");
        t.win.setColor("earth");
        verify(Qt.colorEqual(paper.color, Tokens.memosEarthPaper));
        compare(t.backend.lastUpdate("a", "color"), "earth");
        // A colour key (Ctrl+5: earth).
        keyClick(Qt.Key_5, Qt.ControlModifier);
        compare(t.win.colorName, "earth");
        t.win.setColor("magenta");
        compare(t.win.colorName, "gold", "an unknown name is the default colour");
    }

    // The middle button pastes the text last selected, plain, where it is pressed; with Settings' switch off it pastes nothing, and the
    // press does not reach the text under it, which would paste by itself.
    function test_theMiddleButtonPastesUnlessItIsOff() {
        const t = makeMemo();
        const text = find(t.win.contentItem, "memoText");
        const inserts = () => t.backend.formatter.calls.filter(c => c.name === "insert").length;
        const before = inserts();
        mouseClick(text, text.width / 2, Tokens.spacingSm, Qt.MiddleButton);
        compare(inserts(), before + 1);
        const length = text.length;
        t.backend.middleClickPaste = false;
        mouseClick(text, text.width / 2, Tokens.spacingSm, Qt.MiddleButton);
        compare(inserts(), before + 1, "off: nothing is pasted");
        compare(text.length, length, "nor by the text itself");
    }

    // The capsule's close is the memo's Close; a memo is paper, light in both appearances, so its controls take the light
    // appearance (A2).
    function test_theCapsuleClosesTheMemo() {
        const t = makeMemo();
        const bar = find(t.win.contentItem, "memoTitlebar");
        verify(bar.controls.visible, "the window capsule");
        verify(!bar.showTitle, "no title over the text while expanded");
        verify(!Appearance.dark, "the paper's light appearance");
        bar.controls.closeWindow();
        compare(t.manager.closed, ["a"], "put away: Main.qml keeps it, or drops it when it is empty");
        compare(t.manager.deleted, []);
    }

    // A Wayland client cannot resize its floating window: a collapse and an expand send the tag again with the size the
    // compositor's rule gives the window (ADR-0051 D-6, placement.lua memo_resize).
    function test_collapseAndExpandSendTheSizeOnTheTag() {
        const t = makeMemo({height: 260, expandedHeight: 260, width: 250});
        t.win.toggleCollapsed();
        tryVerify(() => t.backend.retags.length === 1, 2000, "the tag goes out once the new size is committed");
        compare(t.backend.retags[0], "memo:a!250x" + Tokens.memosStripHeight);
        t.win.toggleCollapsed();
        tryVerify(() => t.backend.retags.length === 2, 2000);
        compare(t.backend.retags[1], "memo:a!250x260");
        compare(MemoLogic.sizedTag("memo:a@5,6!240x18", 250, 260.4), "memo:a@5,6!250x260", "an older size is replaced");
    }

    // VQ-062: what is behind a memo is blurred only while it lets it through: the tag says so (windows.lua gf-memos-blur).
    function test_onlyATranslucentMemoAsksForTheBlur() {
        const t = makeMemo({height: 260, expandedHeight: 260, width: 250});
        compare(t.backend.retags.length, 0, "an opaque memo says nothing");
        t.win.toggleTranslucent();
        compare(t.backend.retags.join(), "memo:a~");
        t.win.toggleCollapsed();
        tryVerify(() => t.backend.retags.length === 2, 2000);
        compare(t.backend.retags[1], "memo:a!250x" + Tokens.memosStripHeight + "~", "the size and the mark go together");
        Appearance.reduceTransparency = true;
        compare(t.backend.retags[2], "memo:a!250x" + Tokens.memosStripHeight, "opaque again with Reduce Transparency");
        Appearance.reduceTransparency = false;
        t.win.toggleTranslucent();
        compare(t.backend.retags[t.backend.retags.length - 1], "memo:a!250x" + Tokens.memosStripHeight);
        compare(MemoLogic.clearTag("memo:a@5,6", true), "memo:a@5,6~", "a memo that opens translucent has the mark from the start");
        compare(MemoLogic.clearTag("memo:a@5,6~", true), "memo:a@5,6~");
        compare(MemoLogic.clearTag("memo:a@5,6~", false), "memo:a@5,6");
    }

    function test_collapseKeepsTheMemosHeight() {
        const t = makeMemo({height: 260, expandedHeight: 260});
        t.win.toggleCollapsed();
        verify(t.win.collapsed);
        compare(t.win.height, Tokens.memosStripHeight);
        compare(t.win.maximumHeight, Tokens.memosStripHeight);
        compare(t.win.expandedHeight, 260, "the stored height is not the strip's");
        compare(t.backend.lastUpdate("a", "collapsed"), true);
        compare(t.backend.lastUpdate("a", "height"), undefined, "the strip's height is never pushed as the memo's");
        verify(!find(t.win.contentItem, "memoGrip").visible);
        const bar = find(t.win.contentItem, "memoTitlebar");
        verify(bar.showTitle, "collapsed: the first line is the title");
        tryVerify(() => bar.width > 0 && t.win.contentItem.height === Tokens.memosStripHeight, 2000, "the window is its titlebar");
        // Collapse again expands it (the titlebar's double-click calls the same function: emptyDoubleClicked; QtTest's
        // synthetic double-click carries no TapHandler double-tap, as UnifiedToolbar's tests note).
        bar.doubleClicked();
        verify(!t.win.collapsed || t.win.pendingCollapse >= 0, "the double-click asks for the expand");
        t.win.setCollapsed(true);
        keyClick(Qt.Key_C, Qt.ControlModifier | Qt.AltModifier);
        verify(!t.win.collapsed);
        compare(t.win.height, 260);
        tryVerify(() => t.win.contentItem.height === 260, 2000);
        compare(t.backend.lastUpdate("a", "collapsed"), false);
    }

    // Close has one meaning (audit of 2026-12-26, S2-13): Ctrl+W, the capsule and the compositor's close put the memo away.
    function test_everyCloseKeepsTheMemo() {
        const t = makeMemo({initialHtml: "<p>milk</p>"});
        keyClick(Qt.Key_W, Qt.ControlModifier);
        verify(!find(t.win.contentItem, "memoDeleteAlert").visible, "nothing is lost: no question");
        compare(t.manager.closed, ["a"]);
        compare(t.manager.deleted, []);
        const other = makeMemo({initialHtml: "<p>eggs</p>"});
        find(other.win.contentItem, "memoTitlebar").controls.closeWindow();
        compare(other.manager.closed, ["a"]);
        compare(other.manager.deleted, []);
        compare(other.backend.trashed, []);
    }

    function test_anEmptyMemoIsDeletedAtOnce() {
        const t = makeMemo();
        t.win.requestDelete();
        compare(t.manager.deleted, ["a"]);
    }

    function test_showAllMemosHasAKey() {
        const t = makeMemo();
        keyClick(Qt.Key_A, Qt.ControlModifier | Qt.ShiftModifier);
        compare(t.manager.shownAll, 1);
    }

    function test_memoWithTextAsksBeforeDeleting() {
        const t = makeMemo({initialHtml: "<p>milk</p>"});
        compare(t.win.title, "milk");
        const alert = find(t.win.contentItem, "memoDeleteAlert");
        verify(!alert.visible);
        keyClick(Qt.Key_Backspace, Qt.ControlModifier | Qt.ShiftModifier);
        verify(alert.visible);
        compare(t.manager.deleted, []);
        // It comes in, and goes, without a cut (R-7.2); it has the keyboard from the first frame.
        verify(alert.opacity < 1 && alert.activeFocus, "it fades in: " + alert.opacity);
        tryCompare(alert, "opacity", 1, 1000);
        // Escape cancels and keeps the memo; the text has the keyboard again at once.
        keyClick(Qt.Key_Escape);
        verify(!alert.enabled && t.win.editor.activeFocus, "the text has the keyboard while it fades");
        tryVerify(() => !alert.visible, 1000, "it fades out");
        compare(t.manager.deleted, []);
        verify(t.win.editor.activeFocus, "back to the text");
        // Asked again; Delete, the default, sends the text to the Trash first (ADR-0051 D-5, amended on
        // 2026-12-24).
        t.win.requestDelete();
        verify(alert.visible);
        compare(find(alert, "memoDeleteDetail").text, "Its text goes to the Trash.");
        const del = find(t.win.contentItem, "memoConfirmDelete");
        verify(del.primary && !del.destructive, "nothing is lost: Delete is the default");
        compare(del.width, find(t.win.contentItem, "memoCancelDelete").width, "the alert's buttons share its width");
        mouseClick(del);
        compare(t.backend.trashed, [{title: "milk", text: "milk"}]);
        compare(t.manager.deleted, ["a"]);
        // Return takes the default.
        const other = makeMemo({initialHtml: "<p>eggs</p><p>bread</p>"});
        other.win.requestDelete();
        keyClick(Qt.Key_Return);
        compare(other.manager.deleted, ["a"]);
        compare(other.backend.trashed, [{title: "eggs", text: "eggs\nbread"}], "an ordinary text, its lines kept (A5-52)");
    }

    // Asked from a collapsed memo, the question has the keyboard once the memo is open again: nothing is typed behind it (audit
    // of 2026-12-26, A5-53). The compositor's frames come later, as in a session.
    function test_theQuestionOfACollapsedMemoHasTheKeyboard() {
        const t = makeMemo({initialHtml: "<p>milk</p>"});
        t.win.toggleCollapsed();
        verify(t.win.collapsed);
        t.backend.deferFrames = true;
        t.win.requestDelete();
        t.backend.emitFrames();
        verify(!t.win.collapsed);
        const alert = find(t.win.contentItem, "memoDeleteAlert");
        verify(alert.visible && alert.activeFocus, "the question has the keyboard");
        keyClick(Qt.Key_X);
        keyClick(Qt.Key_B, Qt.ControlModifier);
        compare(t.win.plainText(), "milk", "nothing goes into the memo behind it");
        compare(t.backend.formatter.calls.length, 0);
        keyClick(Qt.Key_Escape);
        tryVerify(() => !alert.visible, 1000, "it fades out");
        verify(t.win.editor.activeFocus);
        keyClick(Qt.Key_X);
        compare(t.win.plainText().length, 5, "the text again");
    }

    // The buttons of a memo's questions stay inside it whatever their labels (audit of 2026-12-26, A9-07): stacked when they do
    // not fit side by side, Cancel first where the other one loses something.
    function test_theQuestionsButtonsStayInsideTheMemo() {
        const t = makeMemo({initialHtml: "<p>milk</p>"});
        t.manager.quitAlertWindow = t.win;
        const alert = find(t.win.contentItem, "memoQuitAlert");
        verify(alert.visible && alert.activeFocus);
        const cancel = find(alert, "memoCancelQuit"), quit = find(alert, "memoQuitAnyway");
        cancel.text = "Annuler";
        quit.text = "Quitter quand même";
        tryVerify(() => find(alert, "memoQuitButtons").stacked, 1000);
        for (const b of [cancel, quit]) {
            const at = b.mapToItem(alert, 0, 0);
            verify(at.x >= 0 && at.x + b.width <= alert.width, b.text + " inside the memo's sides");
            verify(at.y >= 0 && at.y + b.height <= alert.height, b.text + " inside its height");
            verify(b.width >= b.implicitWidth, b.text + " whole");
        }
        verify(cancel.y < quit.y, "Cancel on top");
        t.manager.quitAlertWindow = null;
        verify(t.win.editor.activeFocus);
    }

    // The text could not go to the Trash: the memo stays, the alert says that Delete now loses it, and Return cancels.
    function test_aMemoStaysWhenTheTrashRefusesIt() {
        const t = makeMemo({initialHtml: "<p>milk</p>"});
        t.backend.trashResult = false;
        const alert = find(t.win.contentItem, "memoDeleteAlert");
        const del = find(t.win.contentItem, "memoConfirmDelete");
        t.win.requestDelete();
        mouseClick(del);
        compare(t.manager.deleted, [], "kept");
        verify(alert.visible && t.win.trashFailed);
        verify(find(alert, "memoDeleteDetail").text.indexOf("can’t be recovered") >= 0);
        verify(del.destructive && !del.primary, "it loses the text now: never the default");
        keyClick(Qt.Key_Return);
        tryVerify(() => !alert.visible, 1000, "it fades out");
        compare(t.manager.deleted, []);
        t.win.requestDelete();
        verify(!t.win.trashFailed, "asked afresh");
        mouseClick(del);
        mouseClick(del);
        compare(t.manager.deleted, ["a"], "deleted for good, once told so");
        compare(t.backend.trashed, []);
    }

    function test_aCompositorCloseKeepsTheMemo() {
        const t = makeMemo({initialHtml: "<p>keep</p>"});
        t.win.close();
        compare(t.manager.closed, ["a"]);
        compare(t.manager.deleted, []);
        compare(t.backend.removed, []);
    }

    function test_translucentAndNoFloatOnTop() {
        const t = makeMemo();
        const paper = find(t.win.contentItem, "memoPaper");
        compare(t.win.paperOpacity, 1);
        keyClick(Qt.Key_T, Qt.ControlModifier | Qt.AltModifier);
        verify(t.win.translucent);
        compare(t.win.paperOpacity, Tokens.memosTranslucentOpacity);
        compare(t.backend.lastUpdate("a", "translucent"), true);
        // The paper alone lets the desktop through: the text keeps its full opacity (R-5.2.1).
        compare(paper.color.a.toFixed(2), Tokens.memosTranslucentOpacity.toFixed(2));
        compare(t.win.editor.opacity, 1);
        let item = t.win.editor;
        while (item) {
            compare(item.opacity, 1, "no opacity on the text's parents");
            item = item.parent;
        }
        // Reduce Transparency: opaque.
        Appearance.reduceTransparency = true;
        compare(t.win.paperOpacity, 1);
        Appearance.reduceTransparency = false;
        // Float on Top is not shipped (ADR-0051 D-6): its key does nothing and no tag is sent again.
        keyClick(Qt.Key_F, Qt.ControlModifier | Qt.AltModifier);
        verify(t.win.floating === undefined);
    }

    function test_fontKeysAndPlainPaste() {
        const t = makeMemo({initialHtml: "<p>hello world</p>"});
        const edit = t.win.editor;
        edit.forceActiveFocus();
        edit.select(0, 5);
        keyClick(Qt.Key_B, Qt.ControlModifier);
        keyClick(Qt.Key_I, Qt.ControlModifier);
        keyClick(Qt.Key_U, Qt.ControlModifier);
        keyClick(Qt.Key_Minus, Qt.ControlModifier);
        const calls = t.backend.formatter.calls;
        compare(calls.map(c => c.name), ["bold", "italic", "underline", "size"]);
        compare(calls[0].args[1], 0);
        compare(calls[0].args[2], 5);
        compare(calls[3].args[3], -Tokens.memosTextSizeStep);
        compare(calls[3].args[4], Tokens.memosTextSize);
        // Ctrl+V never reaches the TextEdit's own rich paste: the backend inserts the clipboard's plain text.
        keyClick(Qt.Key_V, Qt.ControlModifier);
        const last = t.backend.formatter.calls[t.backend.formatter.calls.length - 1];
        compare(last.name, "insert");
        compare(last.args[3], "pasted");
    }

    // File > Print… on Super+P (owner decision Q-32, docs/specs/memos.md MM19): the memo's text, titled by its first line; nothing
    // for a memo with no text. Super reaches the app as Qt's Meta.
    function test_printTheMemo() {
        const t = makeMemo({initialHtml: "<p>Groceries</p><p>bread</p>"});
        tryVerify(() => t.win.canPrint, 2000, "a memo with text");
        t.win.editor.forceActiveFocus();
        keyClick(Qt.Key_P, Qt.MetaModifier);
        compare(t.backend.printed.length, 1, "Super+P");
        keyClick(Qt.Key_P, Qt.ControlModifier);
        compare(t.backend.printed.length, 2, "Super+P as the Grassfield session sends it: Ctrl+P (ADR-0098)");
        compare(t.backend.printed[0].title, "Groceries", "titled by its first line");
        const empty = makeMemo();
        verify(!empty.win.canPrint, "an empty memo");
        empty.win.editor.forceActiveFocus();
        keyClick(Qt.Key_P, Qt.MetaModifier);
        empty.win.printMemo();
        compare(empty.backend.printed.length, 0, "nothing to print");
    }

    function test_textReachesTheBackend() {
        const t = makeMemo();
        const edit = t.win.editor;
        edit.forceActiveFocus();
        keyClick(Qt.Key_H);
        keyClick(Qt.Key_I);
        tryVerify(() => t.backend.lastUpdate("a", "html") !== undefined, 2000);
        verify(t.backend.lastUpdate("a", "html").indexOf("hi") >= 0);
        compare(t.win.title, "hi");
    }

    // Review of the memos slice (MAJOR): text typed in the last 300 ms was lost on a close, a Quit or SIGTERM.
    function test_aCloseKeepsTextTypedJustBefore() {
        const t = makeMemo();
        t.win.editor.forceActiveFocus();
        keyClick(Qt.Key_Z);
        compare(t.backend.lastUpdate("a", "html"), undefined, "still in the window's short pause");
        t.win.close();
        const html = t.backend.lastUpdate("a", "html");
        verify(html !== undefined && html.indexOf("z") >= 0, "pushed by the close itself");
    }

    function test_deactivationSavesWhatWasTyped() {
        const t = makeMemo({}, true);
        t.win.editor.forceActiveFocus();
        keyClick(Qt.Key_Q);
        const saves = t.backend.asyncSaves;
        const other = otherWindow.createObject(null);
        other.requestActivate();
        tryVerify(() => other.active && !t.win.active, 2000, "another window takes the focus");
        verify(t.backend.asyncSaves > saves, "a memo that loses the focus is written (on the backend's worker: save(), not saveNow())");
        const html = t.backend.lastUpdate("a", "html");
        verify(html !== undefined && html.indexOf("q") >= 0);
        other.destroy();
        t.win.deleting = true;
        t.win.destroy();
    }

    function test_resizeIsStored() {
        const t = makeMemo();
        t.win.width = 300;
        t.win.height = 250;
        // The platform reports the new size on its own turn.
        tryVerify(() => t.backend.lastUpdate("a", "width") === 300 && t.backend.lastUpdate("a", "height") === 250, 2000);
        verify(t.backend.updates.every(u => u.id === "a"), "nothing is pushed before the memo knows its id");
        compare(t.win.expandedHeight, 250);
    }

    // ---- Main.qml ----

    function makeMain(stored) {
        const backend = fakeBackend.createObject(testCase) as FakeMemosBackend;
        backend.stored = stored;
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/memos/qml/Main.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const main = createTemporaryObject(comp, testCase, {backend: backend, globalMenu: false});
        verify(main);
        return {backend: backend, main: main};
    }

    function cleanupMain(m) {
        const ws = m.main.windows.slice();
        for (let i = 0; i < ws.length; i++) {
            ws[i].deleting = true;
            ws[i].destroy();
        }
    }

    function test_mainOpensTheStoredMemos() {
        const m = makeMain([{id: "a", color: "green", html: "<p>one</p>", width: 250, height: 210, collapsed: false, translucent: false},
                            {id: "b", color: "pink", html: "", width: 200, height: 300, collapsed: true, translucent: true}]);
        compare(m.main.windows.length, 2);
        const a = m.main.windows[0], b = m.main.windows[1];
        compare(a.colorName, "sage", "a name saved before Q-33 migrates");
        compare(a.width, 250);
        compare(a.height, 210);
        compare(a.gfChromeRole, "memo:a");
        verify(b.collapsed);
        compare(b.height, Tokens.memosStripHeight);
        compare(b.expandedHeight, 300);
        verify(b.translucent);
        cleanupMain(m);
    }

    function test_mainOpensANewMemoWhenThereIsNone() {
        const m = makeMain([]);
        compare(m.main.windows.length, 1);
        compare(m.backend.created, 1);
        compare(m.main.windows[0].colorName, "gold");
        compare(m.main.windows[0].width, Tokens.memosWindowWidth);
        // The first launch's memo shows the Memos scene until something is typed (owner decision Q-55).
        verify(m.main.windows[0].first, "the first memo of a first launch");
        cleanupMain(m);
    }

    // The first memo's state: the shared StateMessage with the Memos scene in the paper's light form, decorative, gone for good
    // with the first character (owner decision Q-55).
    function test_theFirstMemoShowsItsScene() {
        const m = makeMemo({first: true});
        const state = find(m.win.contentItem, "firstMemoState");
        verify(state !== null, "the first memo's state");
        verify(state.visible, "shown while the memo is empty");
        compare(state.scene, "memo");
        verify(!state.sceneDark, "the paper's light form in both appearances");
        const scene = find(state, "stateScene");
        verify(scene.visible && scene.Accessible.ignored, "the scene, decorative");
        m.win.editor.insert(0, "a");
        verify(!state.visible, "gone with the first character");
        m.win.editor.remove(0, m.win.editor.length);
        verify(!state.visible && !m.win.first, "for good");
        const other = makeMemo({});
        verify(!find(other.win.contentItem, "firstMemoState").visible, "any other memo shows none");
    }

    // The welcome is whole in the memo's own window whatever the language and the text size (audit of 2026-12-24: the French
    // text was cut at the bottom): the picture gives its place to the words when both do not fit.
    function test_theFirstMemosWordsAreWhole_data() {
        return [
            {tag: "English", text: "Your first memo", detail: "Type here. Memos keeps what you write.", scale: 1, scene: true},
            {tag: "French", text: "Votre premier mémo", detail: "Écrivez ici. Mémos garde ce que vous écrivez.", scale: 1, scene: true},
            {tag: "French, larger", text: "Votre premier mémo", detail: "Écrivez ici. Mémos garde ce que vous écrivez.", scale: 1.3, scene: false},
            {tag: "long", text: "Ihre erste Notiz auf diesem Computer", detail: "Schreiben Sie hier. Memos bewahrt alles auf, was Sie schreiben, bis Sie es löschen.", scale: 1.3, scene: false}
        ];
    }
    function test_theFirstMemosWordsAreWhole(data) {
        const m = makeMemo({first: true});
        m.backend.textScale = data.scale;
        const state = find(m.win.contentItem, "firstMemoState");
        state.text = data.text;
        state.detail = data.detail;
        verify(waitForPolish(m.win, 2000));
        const detail = find(state, "stateDetail");
        const bottom = detail.mapToItem(state, 0, detail.height).y;
        verify(bottom <= state.height, data.tag + ": " + bottom + " in " + state.height);
        compare(find(state, "stateScene").visible, data.scene);
        m.backend.textScale = 1;
    }

    // GF-RQ-305: the first memo of a first launch shows its whole message, the scene, the sentence and the detail's last line
    // inside its writing area (no clipped text, docs/design-system.md section 16.1), in English and in French (about 30 %
    // longer), at text size 1 and 1.3 and on whole device pixels at scales 1 and 1.25. At memos.windowHeight the area is 152
    // and the message 183 to 198: "you write." was cut by the paper's edge.
    function test_theFirstMemoShowsItsWholeMessage() {
        for (const textScale of [1, 1.3]) {
            const m = makeMain([]);
            m.backend.textScale = textScale;
            const w = m.main.windows[0];
            const state = find(w.contentItem, "firstMemoState");
            const detail = find(state, "stateDetail");
            const scene = find(state, "stateScene");
            for (const lang of ["en", "fr"]) {
                if (lang === "fr") {
                    state.text = "Votre premier mémo";
                    state.detail = "Écrivez ici. Mémos garde ce que vous écrivez.";
                }
                for (const ratio of [1, 1.25]) {
                    state.pixelRatio = ratio;
                    const where = " (text size " + textScale + ", " + lang + ", scale " + ratio + ")";
                    tryCompare(Appearance, "textScale", textScale, 1000, "the text size" + where);
                    waitForRendering(w.contentItem);
                    verify(state.visible && scene.visible, "the scene shows" + where);
                    verify(state.implicitHeight <= state.height,
                           "the message (" + state.implicitHeight + ") fits the writing area (" + state.height + ")" + where);
                    const bottom = detail.mapToItem(state, 0, detail.height).y;
                    verify(bottom <= state.height, "the detail's last line (" + bottom + ") is inside the paper (" + state.height + ")" + where);
                }
            }
            compare(w.height, Tokens.memosFirstWindowHeight, "the first memo opens at its own height");
            cleanupMain(m);
        }
        const later = makeMain([{id: "a", color: "gold", html: "<p>x</p>", width: 240, height: 200, collapsed: false, translucent: false}]);
        later.main.newMemo();
        tryVerify(() => later.main.windows.length === 2, 2000, "a later memo");
        compare(later.main.windows[1].height, Tokens.memosWindowHeight, "later memos keep the default height");
        cleanupMain(later);
    }

    function test_mainReopensWhatTheCompositorClosed() {
        const m = makeMain([{id: "a", color: "yellow", html: "<p>x</p>", width: 240, height: 200, collapsed: false, translucent: false},
                            {id: "b", color: "blue", html: "<p>y</p>", width: 240, height: 200, collapsed: false, translucent: false}]);
        m.main.windowClosed(m.main.windows[0]);
        compare(m.main.windows.length, 1);
        compare(m.backend.removed, [], "the memo is kept");
        verify(m.main.someAway, "File > Show All Memos can bring it back");
        m.main.showAll();
        compare(m.main.windows.length, 2);
        verify(!m.main.someAway);
        compare(m.main.windows.map(w => w.memoId).sort(), ["a", "b"]);
        // New Memo near the front one.
        m.main.newMemo();
        compare(m.main.windows.length, 3);
        cleanupMain(m);
    }

    // An empty memo closed holds nothing to keep: it does not come back.
    function test_mainDropsAnEmptyMemoThatIsClosed() {
        const m = makeMain([{id: "a", color: "gold", html: "<p>x</p>", width: 240, height: 200, collapsed: false, translucent: false},
                            {id: "b", color: "lake", html: "", width: 240, height: 200, collapsed: false, translucent: false}]);
        m.main.windows[1].requestClose();
        compare(m.backend.removed, ["b"]);
        verify(!m.main.someAway);
        compare(m.main.windows.length, 1);
        cleanupMain(m);
    }

    // Quit and SIGTERM save through backend.saveNow(): every window pushes what it holds first.
    function test_mainFlushesEveryWindowBeforeASave() {
        const m = makeMain([{id: "a", color: "yellow", html: "", width: 240, height: 200, collapsed: false, translucent: false},
                            {id: "b", color: "blue", html: "", width: 240, height: 200, collapsed: false, translucent: false}]);
        m.main.windows[0].editor.insert(0, "first");
        m.main.windows[1].editor.insert(0, "second");
        compare(m.backend.lastUpdate("a", "html"), undefined);
        m.backend.saveNow();
        verify(String(m.backend.lastUpdate("a", "html")).indexOf("first") >= 0);
        verify(String(m.backend.lastUpdate("b", "html")).indexOf("second") >= 0);
        // A window the compositor closes pushes its text before it is destroyed.
        m.main.windows[1].editor.insert(0, "more ");
        m.main.windows[1].close();
        compare(m.main.windows.length, 1);
        verify(String(m.backend.lastUpdate("b", "html")).indexOf("more second") >= 0);
        cleanupMain(m);
    }

    function test_mainRefusesANewerStore() {
        const m = makeMain([{id: "a", color: "yellow", html: "", width: 240, height: 200, collapsed: false, translucent: false}]);
        cleanupMain(m);
        testCase.refusingBackend = fakeBackend.createObject(testCase, {refusal: "newer"});
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/memos/qml/Main.qml"));
        const main = createTemporaryObject(comp, testCase, {backend: testCase.refusingBackend, globalMenu: false});
        compare(main.windows.length, 0);
        verify(main.refusalWindow);
        compare(testCase.refusingBackend.created, 0);
        verify(main.newMemo() === null);
        main.refusalWindow.destroy();
    }

    // ---- 2026-11 audit, round 2 ----

    // M3: the first line comes from the live document's plain text (no HTML written and parsed again for it).
    function test_logicFirstLine() {
        compare(MemoLogic.firstLine(""), "");
        compare(MemoLogic.firstLine("\u2029  \u2029 Groceries \u2029milk"), "Groceries");
        compare(MemoLogic.firstLine("a\u2028b"), "a");
        compare(MemoLogic.firstLine("\n\r\n x \n"), "x");
        compare(MemoLogic.firstLine("￼\u2029Second"), "Second", "an object placeholder alone is not a line");
        compare(MemoLogic.firstLine(undefined), "");
    }

    function test_firstLineFromTheLiveDocument() {
        const t = makeMemo({initialHtml: "<p></p><p>  <b>Shopping</b> list</p><p>eggs</p>"});
        compare(t.win.firstLine, "Shopping list");
        // The fake backend has no firstLine(html) any more: a window that asked it would throw.
        t.win.editor.insert(0, "nb");
        tryVerify(() => t.win.firstLine === "nbShopping list", 2000, "first line: " + t.win.firstLine);
        verify(String(t.backend.lastUpdate("a", "html")).indexOf("nb") >= 0);
        compare(t.win.title, "nbShopping list");
    }

    // M3: a collapse waits for the frames the backend reads on its worker, then sends the corner it read.
    function test_collapseWaitsForTheFrames() {
        const t = makeMemo({height: 260, expandedHeight: 260, width: 250});
        t.backend.deferFrames = true;
        t.win.toggleCollapsed();
        compare(t.backend.frameReads, 1);
        verify(!t.win.collapsed, "not before the frames are in");
        t.win.toggleCollapsed(); // changed its mind before they came: nothing to do once they are in
        t.win.toggleCollapsed(); // and back: a collapse is waiting again
        t.backend.memos[0].id = "a";
        t.backend.emitFrames();
        verify(t.win.collapsed);
        compare(t.win.height, Tokens.memosStripHeight);
        tryVerify(() => t.backend.retags.length === 1, 2000);
        compare(t.backend.retags[0], "memo:a!250x" + Tokens.memosStripHeight);
    }

    // M1: a write that fails is said in every memo, until one passes.
    function test_unsavedBandWhileTheWriteFails() {
        const t = makeMemo();
        const band = find(t.win.contentItem, "memoUnsavedBand");
        verify(band);
        verify(!band.visible);
        t.backend.saveError = "The disk is full.";
        verify(band.visible);
        compare(find(t.win.contentItem, "memoUnsavedText").text, "Not saved: The disk is full.");
        t.win.toggleCollapsed();
        verify(t.win.collapsed);
        verify(!band.visible, "collapsed, the strip says it");
        compare(find(t.win.contentItem, "memoTitlebar").title, "Not saved");
        t.win.toggleCollapsed();
        t.backend.saveError = "";
        verify(!band.visible);
    }

    // M1: Quit waits while the memos cannot be written; the front memo asks; a write that passes lets it go on.
    function test_quitWaitsForAWriteThatPasses() {
        const m = makeMain([{id: "a", color: "yellow", html: "<p>x</p>", width: 240, height: 200, collapsed: false, translucent: false},
                            {id: "b", color: "blue", html: "<p>y</p>", width: 240, height: 200, collapsed: false, translucent: false}]);
        m.backend.saveResult = false;
        m.backend.saveError = "The disk is full.";
        m.main.requestQuit();
        compare(m.backend.quits, 0, "no quit while the write fails");
        const front = m.main.windows[1];
        compare(m.main.quitAlertWindow, front);
        verify(front.confirmingQuit);
        const alert = find(front.contentItem, "memoQuitAlert");
        verify(alert && alert.visible);
        compare(find(front.contentItem, "memoQuitReason").text, "The disk is full.");
        // Cancel: the app stays.
        verify(waitForPolish(front, 2000));
        mouseClick(find(front.contentItem, "memoCancelQuit"));
        compare(m.main.quitAlertWindow, null);
        tryVerify(() => !alert.visible, 1000, "it fades out");
        compare(m.backend.quits, 0);
        // Again; then the backend's retry passes: Quit goes on by itself.
        m.main.requestQuit();
        verify(front.confirmingQuit);
        m.backend.saveResult = true;
        m.backend.saveError = "";
        m.backend.saved(true);
        compare(m.backend.quits, 1);
        cleanupMain(m);
    }

    function test_quitAnywayLeavesAndTheCompositorsCloseComesBack() {
        const m = makeMain([{id: "a", color: "yellow", html: "<p>x</p>", width: 240, height: 200, collapsed: false, translucent: false}]);
        m.backend.saveResult = false;
        // The Dock's Quit closes every window: they come back, with the alert, while the write fails.
        m.main.windowClosed(m.main.windows[0]);
        compare(m.backend.quits, 0);
        compare(m.main.windows.length, 1, "the memo is shown again");
        verify(m.main.windows[0].confirmingQuit);
        verify(waitForPolish(m.main.windows[0], 2000));
        mouseClick(find(m.main.windows[0].contentItem, "memoQuitAnyway"));
        compare(m.backend.quits, 1);
        cleanupMain(m);
    }

    function test_deletingTheLastMemoQuitsEvenUnsaved() {
        // Only the deletion itself would be lost: no alert.
        const m = makeMain([{id: "a", color: "yellow", html: "", width: 240, height: 200, collapsed: false, translucent: false}]);
        m.backend.saveResult = false;
        m.main.deleteMemo(m.main.windows[0]);
        compare(m.backend.quits, 1);
    }

    // A memo written by José (docs/specs/memos.md, New Memo from the shell): an empty one that is open takes the text, else a new one; as it is, and saved.
    function test_aMemoWithItsText() {
        const m = makeMain([{id: "a", color: "yellow", html: "<p>one</p>", width: 240, height: 200, collapsed: false, translucent: false}]);
        verify(m.main.newMemoWith("Buy <b>milk</b>\nand bread"));
        compare(m.main.windows.length, 2);
        const inserted = () => m.backend.formatter.calls.filter(c => c.name === "insert").map(c => [c.args[0], c.args[3]]);
        compare(inserted(), [[m.main.windows[1].editor.textDocument, "Buy <b>milk</b>\nand bread"]], "into the new memo, as plain text");
        verify(m.main.newMemoWith("Second"));
        compare(m.main.windows.length, 2, "an empty memo that is open takes it (the fake writes nothing into one)");
        compare(inserted().length, 2);
        compare(inserted()[1][0], m.main.windows[1].editor.textDocument);
        m.backend.refusal = "newer";
        verify(!m.main.newMemoWith("Third"), "a store that cannot be written takes none");
        compare(m.main.windows.length, 2);
        cleanupMain(m);
    }

    // M3: New Memo near a memo waits for the frames (where the front memo is now); with none it opens at once.
    function test_newMemoWaitsForTheFrames() {
        const m = makeMain([{id: "a", color: "yellow", html: "", width: 240, height: 200, collapsed: false, translucent: false}]);
        m.backend.deferFrames = true;
        verify(m.main.newMemo() === null);
        m.main.newMemo();
        compare(m.main.windows.length, 1, "not before the frames are in");
        m.backend.emitFrames();
        compare(m.main.windows.length, 3, "both wait and open");
        compare(m.backend.created, 2);
        cleanupMain(m);
    }
}
