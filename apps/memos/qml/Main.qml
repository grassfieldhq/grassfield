pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "MemoLogic.js" as MemoLogic

// Grassfield Memos (ADR-0051): one window per memo. At start the stored memos open (a new one when there are none); New Memo
// opens one near the front memo; a memo closed is kept, and the last one closed or deleted quits. A store this build may not write (a newer schema, an I/O error) opens no memo, only the alert that says so.
QtObject {
    id: root

    // Set by the launcher (src/main.cpp): a MemosApp.
    required property var backend
    // The registrar is there (kept up to date by src/main.cpp): each memo exports its menus to the global menu bar.
    required property bool globalMenu

    // The open memo windows, oldest first.
    property var windows: []
    // Memos were closed since they were all shown: File > Show All Memos brings them back.
    property bool someAway: false
    // The memo the user worked in last (New Memo opens near it).
    property var lastActive: null
    property var refusalWindow: null
    // Quit waits for a write that passes (M1 of the 2026-11 audit): the memo that holds the alert, null when none.
    property var quitAlertWindow: null
    // New Memo near the front memo waits for the frames the backend reads on its worker: how many are waiting, and the
    // front memo's id when they were asked for.
    property int newMemosWaiting: 0
    property string newMemoFront: ""

    // The memos are paper (Theme.paper); the refusal alert, a window of its own, follows the appearance.
    property Theme theme: Theme {
        backend: root.backend
        paper: root.refusalWindow === null
    }

    // Every save (Quit, SIGTERM, a memo left, the debounce) first takes the text each window still holds: the backend asks,
    // the windows push, synchronously, before it writes.
    property Connections saves: Connections {
        target: root.backend
        function onAboutToSave(): void {
            root.flushAll();
        }
        // A write passed while Quit waited for one: Quit goes on.
        function onSaved(ok: bool): void {
            if (ok && root.quitAlertWindow)
                root.requestQuit();
        }
        function onFramesRead(): void {
            const n = root.newMemosWaiting;
            root.newMemosWaiting = 0;
            for (let i = 0; i < n; i++)
                root.createNear(root.newMemoFront, 0);
        }
    }

    function flushAll(): void {
        for (let i = 0; i < root.windows.length; i++)
            root.windows[i].flush();
    }

    property Component memoComponent: Component {
        MemoWindow {}
    }

    property Component refusalComponent: Component {
        RefusalWindow {}
    }

    function openMemo(m: var): var {
        const w = root.memoComponent.createObject(root, {
            backend: root.backend,
            manager: root,
            memoId: m.id,
            colorName: MemoLogic.validColor(m.color),
            initialHtml: m.html,
            collapsed: m.collapsed,
            translucent: m.translucent,
            expandedHeight: m.height,
            width: m.width,
            height: MemoLogic.windowHeight(m.collapsed, m.height, Tokens.memosStripHeight, Tokens.memosWindowMinHeight),
            gfChromeRole: MemoLogic.clearTag(m.tag, m.translucent && !Appearance.reduceTransparency),
            globalMenu: Qt.binding(() => root.globalMenu)
        });
        if (!w) {
            console.warn("grassfield-memos: cannot create a memo window:", root.memoComponent.errorString());
            return null;
        }
        root.windows = root.windows.concat([w]);
        return w;
    }

    // With a memo open, the new one waits for the frames (where the front memo is now, read on the backend's worker) and
    // opens when they are in (null is returned); with none, it opens at once.
    function newMemo(): var {
        if (root.backend.refusal !== "")
            return null;
        const front = MemoLogic.frontMemo(root.windows, root.lastActive);
        if (!front)
            return root.createNear("", 0);
        root.newMemoFront = front.memoId;
        root.newMemosWaiting++;
        root.backend.refreshFrames();
        return null;
    }

    // A memo that holds `text` (MemosInstance NewMemo), in front: an empty one that is open takes it, as it would what the person types.
    function newMemoWith(text: string): bool {
        if (root.backend.refusal !== "")
            return false;
        const front = MemoLogic.frontMemo(root.windows, root.lastActive);
        const w = root.windows.find(m => m.editor.length === 0) ?? root.createNear(front ? front.memoId : "", 0);
        if (!w)
            return false;
        if (w.collapsed)
            w.setCollapsed(false);
        w.pastePlain(text);
        w.flush();
        w.raise();
        w.requestActivate();
        return true;
    }

    // `height`: the new memo's height, memos.windowHeight unless given (the first memo of a first launch opens taller).
    function createNear(frontId: string, height: int): var {
        const h = height > 0 ? height : Tokens.memosWindowHeight;
        const m = root.backend.createMemo(frontId, Tokens.memosWindowWidth, h, Tokens.memosCascadeStep);
        if (!m.id)
            return null;
        const w = root.openMemo(m);
        if (w)
            w.requestActivate();
        return w;
    }

    function forget(w: var): void {
        root.windows = root.windows.filter(x => x !== w);
        if (root.lastActive === w)
            root.lastActive = null;
        if (root.quitAlertWindow === w)
            root.quitAlertWindow = null;
    }

    function quitWhenEmpty(): void {
        if (root.windows.length > 0)
            return;
        root.requestQuit();
    }

    // Quit (Ctrl+Q, the last memo closed): every change is written first, and the app stays while that fails. The memos come
    // back if the compositor had closed them, and the front one asks: Cancel (the backend keeps trying; each memo says "Not
    // saved") or Quit Anyway. With no memo left only deletions would be lost: it quits.
    function requestQuit(): void {
        // Cleared before the write: saveNow() reports saved(true) synchronously, and onSaved must not come back here.
        root.quitAlertWindow = null;
        if (root.backend.saveNow() || root.backend.count() === 0) {
            root.backend.quit();
            return;
        }
        if (root.windows.length === 0)
            root.reopenStored();
        const front = MemoLogic.frontMemo(root.windows, root.lastActive);
        if (!front) {
            root.backend.quit();
            return;
        }
        if (front.collapsed)
            front.setCollapsed(false);
        root.quitAlertWindow = front;
        front.raise();
        front.requestActivate();
    }

    function cancelQuit(): void {
        const w = root.quitAlertWindow;
        root.quitAlertWindow = null;
        if (w)
            w.takeFocus();
    }

    function quitAnyway(): void {
        root.quitAlertWindow = null;
        root.backend.quit();
    }

    // Every stored memo without a window gets one again.
    function reopenStored(): void {
        const open = root.windows.map(w => w.memoId);
        const stored = root.backend.current();
        for (let i = 0; i < stored.length; i++) {
            if (open.indexOf(stored[i].id) < 0)
                root.openMemo(stored[i]);
        }
        root.someAway = false;
    }

    // Delete Memo… (after the alert for a memo with text, whose text is then in the Trash): the memo is deleted.
    function deleteMemo(w: var): void {
        root.backend.remove(w.memoId);
        root.forget(w);
        w.deleting = true;
        w.close();
        w.destroy();
        root.quitWhenEmpty();
    }

    // A memo's window closed (Close, Super+W, Quit from the Dock, which closes them all): the memo is kept, an empty one is not.
    function windowClosed(w: var): void {
        if (MemoLogic.hasText(w.plainText()))
            root.someAway = true;
        else
            root.backend.remove(w.memoId);
        root.forget(w);
        w.destroy();
        root.quitWhenEmpty();
    }

    // File > Show All Memos: the memos that were closed open again, and all come forward.
    function showAll(): void {
        root.activate();
    }

    // A second launch (src/main.cpp, MemosInstance): the memos come forward, those that were closed open again, and a new memo
    // opens when there is none.
    function activate(): void {
        if (root.refusalWindow) {
            root.refusalWindow.raise();
            root.refusalWindow.requestActivate();
            return;
        }
        root.reopenStored();
        if (root.windows.length === 0) {
            root.newMemo();
            return;
        }
        for (let i = 0; i < root.windows.length; i++)
            root.windows[i].raise();
        const front = MemoLogic.frontMemo(root.windows, root.lastActive);
        front.raise();
        front.requestActivate();
    }

    Component.onCompleted: {
        const stored = root.backend.open(Tokens.memosWindowWidth, Tokens.memosWindowHeight);
        if (root.backend.refusal !== "") {
            root.refusalWindow = root.refusalComponent.createObject(root, {reason: root.backend.refusal});
            return;
        }
        for (let i = 0; i < stored.length; i++)
            root.openMemo(stored[i]);
        // Launching the app with no note opens a new one, ready to type in; it shows the first memo's scene (owner decision
        // Q-55) until something is typed, at memos.firstWindowHeight so that the whole message shows (GF-RQ-305).
        if (root.windows.length === 0) {
            const first = root.createNear("", Tokens.memosFirstWindowHeight);
            if (first)
                first.first = true;
        }
    }
}
