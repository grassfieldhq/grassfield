pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Commands.js" as Commands
import "SplitLogic.js" as SplitLogic
import "TabsLogic.js" as TabsLogic

// The Terminal (docs/specs/terminal.md): its windows, the drop-down terminal and the settings window. One process holds them all (ADR-0078
// section 4), so tabs move between windows and a program outlives the window it was started in. It quits when none of them is left.
QtObject {
    id: root

    // src/main.cpp: a TerminalApp, and whether the global menu bar takes menus.
    required property var backend
    required property bool globalMenu

    readonly property var settings: root.backend.settings.values
    readonly property var colors: root.theme.colors
    // The keys of every action, by its id.
    readonly property var bindings: Commands.bindings(root.settings.keys)
    readonly property var textRange: root.backend.settings.range("text.size")
    // The compiled shader the panes are drawn through (ShaderPass.qml), empty for none.
    readonly property string shaderUrl: String(root.backend.shader.url)

    property var windows: []
    property var dropDown: null
    property var settingsWindow: null
    property var lastActive: null
    property int lastTabId: 0
    // The windows of the last time were brought back, or there were none: from here on the ones there are now are kept (TM6).
    property bool keeps: false
    // The session is being ended (Log Out, Restart, Shut Down): every window is asked to close, and that is not a person closing it.
    // What was open when the first one went comes back; if the session stays after all, what is left is kept again.
    property bool ending: false
    readonly property bool keepsText: root.settings["history.bringBackText"]

    // The tab being dragged (TabStrip.qml), null for none. The platform's drag runs an event loop of its own inside the strip's mouse
    // handler, and the drop is delivered inside that loop: moving the tab then would rebuild the strip and could close its window
    // under the drag. A drop is noted, and carried out once the drag has ended and its handlers have returned.
    property var draggedTab: null
    property var pendingDrop: null
    // How many of our strips and windows the dragged tab is over (Qt may enter the next before it leaves the last).
    property int tabDragAreas: 0

    onBindingsChanged: root.backend.keys.bindings = root.bindings
    Component.onCompleted: root.backend.keys.bindings = root.bindings
    onKeepsTextChanged: root.changed() // the text that was written goes at once with the setting

    property Theme theme: Theme {
        backend: root.backend
    }
    property Component windowComponent: Component {
        TerminalWindow {}
    }
    property Component settingsComponent: Component {
        SettingsWindow {}
    }
    // Tabs are made here and belong to this holder, not to a window: a tab lives on when its window closes.
    property Item holder: Item {}
    property Component tabComponent: Component {
        TerminalTab {}
    }
    property Timer saving: Timer {
        interval: 1000
        onTriggered: root.save()
    }
    // The text of the panes changes without a word: it is written every minute, as the compositor can go without one either.
    property Timer savingText: Timer {
        interval: 60000
        repeat: true
        running: root.keeps && root.keepsText
        onTriggered: root.save()
    }
    property Timer stays: Timer {
        interval: 2000
        repeat: true
        running: root.ending
        onTriggered: {
            root.ending = root.backend.sessionEnding();
            root.changed();
        }
    }
    property Connections asked: Connections {
        target: root.backend

        function onPaneAsked(session: var): void {
            root.showSession(session);
        }
        function onFailed(message: string): void {
            root.lastActive?.notice(message);
        }
    }

    // What src/main.cpp calls ------------------------------------------------------------------

    // A key press that is one of ours, in `window`. False: it goes on to the program.
    function act(window: var, action: var, repeated: var): var {
        // A held key does again what makes sense again; the rest it does once, and the program never sees it.
        if (repeated && !Commands.find(action).repeats)
            return true;
        if (window === root.settingsWindow)
            return root.settingsWindow.act(action);
        const win = root.everyWindow().find(w => w === window);
        return win ? win.act(action) : false;
    }

    // The Terminal was started, or asked again for a window; `where`: the folder it was asked for, empty for none.
    function launched(where: var): void {
        if (root.backend.single) {
            root.openWindow({}, [root.makeTab(root.newSession(where, true, ""), root.backend.fixedTitle)], 0);
            return;
        }
        if (!root.keeps) {
            root.keeps = true;
            if (root.bringBack() > 0 && where === "")
                return;
        }
        root.newWindow(where);
    }

    function toggleDropDown(): void {
        if (root.dropDown === null) {
            root.dropDown = root.windowComponent.createObject(root, {manager: root, dropDown: true});
            root.newTab(root.dropDown, "");
        } else if (root.dropDown.visible && root.dropDown.keyLook) {
            root.dropDown.visible = false;
            return;
        }
        // One that is open somewhere else comes to the display and the desktop in use: they are chosen as a window opens.
        root.dropDown.visible = false;
        root.dropDown.visible = true;
        root.dropDown.requestActivate();
    }

    // The desktop's session ends: what is open now is what comes back.
    function sessionEnds(): void {
        root.save();
        root.keeps = false;
    }

    // Windows and tabs --------------------------------------------------------------------------

    function newWindow(where: string): void {
        root.openWindow({}, [root.makeTab(root.newSession(where, false, ""), "")], 0);
    }

    function openWindow(props: var, tabs: var, current: int): void {
        const win = root.windowComponent.createObject(root, Object.assign({manager: root}, props));
        root.windows = root.windows.concat(win);
        for (const t of tabs)
            win.adopt(t, -1);
        win.selectTab(current);
        win.visible = true;
        win.requestActivate();
    }

    function newTab(win: var, where: string): void {
        win.adopt(root.makeTab(root.newSession(where, false, ""), ""), -1);
    }

    function makeTab(session: var, name: string): var {
        const tab = root.tabComponent.createObject(root.holder, {manager: root, tabId: ++root.lastTabId, name: name, session: session});
        tab.setTree(SplitLogic.pane(session));
        return tab;
    }

    function newSession(where: string, launched: bool, text: string): var {
        const session = root.backend.newSession(where, launched, text);
        session.finished.connect(() => root.closePane(session));
        session.titleChanged.connect(root.changed);
        session.clipboardReadAsked.connect(() => root.tabOf(session)?.win?.askClipboard(session));
        return session;
    }

    // The drop-down terminal is one of them.
    function everyWindow(): var {
        return root.windows.concat(root.dropDown ?? []);
    }

    function everyTab(): var {
        return root.everyWindow().reduce((all, w) => all.concat(w.tabs), []);
    }

    function tabOf(session: var): var {
        return root.everyTab().find(t => t.sessions.indexOf(session) >= 0) ?? null;
    }

    // Ends a pane, with its tab when it was the last there.
    function closePane(session: var): void {
        const tab = root.tabOf(session);
        if (!tab)
            return;
        if (tab.remove(session))
            root.backend.endSession(session);
        else
            root.closeTab(tab);
    }

    // Its program may have ended by itself while a question about it was shown.
    function closeTab(tab: var): void {
        if (root.everyTab().indexOf(tab) < 0)
            return;
        tab.win.detach(tab);
        root.endTab(tab);
    }

    function endTab(tab: var): void {
        const sessions = tab.sessions;
        tab.destroy();
        for (const s of sessions)
            root.backend.endSession(s);
    }

    // A window closed: by the person, by its last program, or because its last tab left.
    function windowClosed(win: var): void {
        if (root.keeps && !root.ending && root.backend.sessionEnding()) {
            root.save();
            root.ending = true;
        }
        const tabs = win.tabs;
        win.tabs = [];
        for (const t of tabs) {
            t.win = null;
            root.endTab(t);
        }
        if (win === root.dropDown)
            root.dropDown = null;
        root.windows = root.windows.filter(w => w !== win);
        if (root.lastActive === win)
            root.lastActive = null;
        Qt.callLater(win.destroy);
        root.save();
        root.leaveIfDone();
    }

    function leaveIfDone(): void {
        // Not Qt.quit(): it asks the windows first, and the one that is going would refuse.
        if (root.windows.length === 0 && root.dropDown === null && root.settingsWindow === null)
            Qt.exit(0);
    }

    // Every window, asked once for all that runs in them, over the one it was asked in, else over one that is seen.
    function quit(from: var): void {
        const all = root.everyWindow(), seen = all.filter(w => w.visible);
        const over = [from, root.lastActive].find(w => seen.indexOf(w) >= 0) ?? seen[0] ?? all[0];
        const leave = () => {
            root.settingsWindow?.close();
            for (const w of root.everyWindow())
                root.windowClosed(w);
        };
        if (!over) {
            leave();
            return;
        }
        over.askToEnd(TabsLogic.sessionsOf(root.everyTab()), qsTr("Quit Terminal?"), leave);
        if (over !== from && over.sheet.shown) {
            over.visible = true;
            over.raise();
            over.requestActivate();
        }
    }

    // The pane of a notification.
    function showSession(session: var): void {
        const tab = root.tabOf(session);
        if (!tab)
            return;
        if (tab.zoomed && tab.session !== session)
            tab.zoomed = false;
        tab.session = session;
        tab.win.visible = true;
        tab.win.selectTab(tab.win.tabs.indexOf(tab));
        tab.win.raise();
        tab.win.requestActivate();
    }

    function openSettings(): void {
        if (root.settingsWindow === null)
            root.settingsWindow = root.settingsComponent.createObject(root, {manager: root});
        root.settingsWindow.visible = true;
        root.settingsWindow.requestActivate();
    }

    function settingsClosed(): void {
        Qt.callLater(root.settingsWindow.destroy);
        root.settingsWindow = null;
        root.leaveIfDone();
    }

    // Tabs that move -----------------------------------------------------------------------------

    function moveTabToNewWindow(tab: var): void {
        if (!tab.win || tab.win.tabs.length < 2)
            return;
        const size = {width: tab.win.width, height: tab.win.height};
        const props = tab.win.dropDown ? {} : size;
        tab.win.detach(tab);
        root.openWindow(props, [tab], 0);
    }

    function tabDragStarted(tab: var): void {
        root.draggedTab = tab;
        root.pendingDrop = null;
        root.tabDragAreas = 0; // a tab of another Terminal that was dropped here left without a word
    }

    // `out`: nothing took it and it ended outside every window of ours: it becomes a window.
    function tabDragFinished(out: bool): void {
        const tab = root.draggedTab, drop = root.pendingDrop;
        root.draggedTab = null;
        root.pendingDrop = null;
        root.tabDragAreas = 0;
        if (drop)
            Qt.callLater(root.moveDroppedTab, drop.id, drop.target, drop.slot);
        else if (out && tab)
            Qt.callLater(root.moveTabToNewWindow, tab);
    }

    function dropTab(id: int, target: var, slot: int): void {
        if (root.draggedTab !== null)
            root.pendingDrop = {id: id, target: target, slot: slot};
        else
            root.moveDroppedTab(id, target, slot);
    }

    function moveDroppedTab(id: int, target: var, slot: int): void {
        const tab = root.everyTab().find(t => t.tabId === id);
        // Its program may have ended, or the window closed, since the drop.
        if (!tab || root.everyWindow().indexOf(target) < 0)
            return;
        if (tab.win === target) {
            if (slot >= 0)
                target.moveTab(target.tabs.indexOf(tab), slot);
            return;
        }
        tab.win.detach(tab);
        target.adopt(tab, slot);
        target.requestActivate();
    }

    // The windows to bring back --------------------------------------------------------------------

    // Something that is kept has changed: written once it has settled.
    function changed(): void {
        if (root.keeps)
            root.saving.start();
    }

    function save(): void {
        root.saving.stop();
        if (!root.keeps || root.ending)
            return;
        root.backend.saveWindows(root.windows.filter(w => w.tabs.length > 0).map(w => ({
            width: w.width,
            height: w.height,
            current: w.currentIndex,
            tabs: w.tabs.map(t => ({
                name: t.name,
                focus: t.sessions.indexOf(t.session),
                tree: SplitLogic.describe(t.tree, s => ({directory: s.currentDirectory(), text: root.backend.heldText(s)}))
            }))
        })));
    }

    function bringBack(): int {
        const saved = root.backend.savedWindows();
        for (const w of saved) {
            root.openWindow({width: w.width, height: w.height}, w.tabs.map(t => {
                let first = null;
                const tree = SplitLogic.rebuild(t.tree, pane => {
                    const session = root.newSession(pane.directory, false, pane.text ?? "");
                    first = first ?? session;
                    return session;
                });
                const tab = root.makeTab(first, t.name);
                tab.setTree(tree);
                tab.session = tab.sessions[t.focus] ?? first;
                return tab;
            }), w.current);
        }
        return saved.length;
    }

    // Shared by the windows --------------------------------------------------------------------------

    function nameOf(action: string): string {
        return qsTranslate("Commands", Commands.find(action).name);
    }

    // Keys as a menu shows them.
    function shownKeys(keys: string): string {
        return keys === "" ? "" : MenuShortcut.label(root.backend.keys.shown(keys), Appearance.shortcutStyle);
    }

    function keysOf(action: string): string {
        return root.shownKeys(root.bindings[action][0] ?? "");
    }

    // The size of a pane's text, before Text Size (accessibility): the settings' or the design's, and the pane's own steps.
    function textSize(steps: int): real {
        const size = (root.settings["text.size"] || Tokens.terminalTextSize) + steps;
        return Math.max(root.textRange.minimum, Math.min(root.textRange.maximum, size));
    }
}
