pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Commands.js" as Commands
import "SplitLogic.js" as SplitLogic
import "TabsLogic.js" as TabsLogic

// A window of the Terminal (docs/specs/terminal.md TM1): the toolbar, the tabs from two on, and the panes of the tab in front on an opaque
// ground. It does what Commands.js names, for its keys, its menus, its buttons and the command palette alike. The drop-down
// terminal (TM5) is the same window under a thin bar; closing it hides it, and its panes go on running.
Window {
    id: root

    // Main.qml: the windows, the sessions and the tabs that move between windows.
    required property var manager
    property bool dropDown: false
    property var tabs: []
    property int currentIndex: 0
    // Nothing more to ask before it closes.
    property bool mayClose: false
    // The pane the words of the Find field are looked for in.
    property var searched: null

    readonly property var backend: root.manager.backend
    readonly property var tab: root.tabs[Math.min(root.currentIndex, root.tabs.length - 1)] ?? null
    readonly property var session: root.tab?.session ?? null
    readonly property var view: root.tab?.pane?.view ?? null
    readonly property bool keyLook: Appearance.looksKey(root, root.active)
    // A sheet or the palette holds the keyboard.
    readonly property bool asking: sheet.shown || commands.shown
    readonly property alias tabHost: tabHost
    readonly property alias sheet: sheet
    readonly property alias commands: commands
    readonly property alias findField: findField
    readonly property alias menu: menu
    readonly property alias chip: chip
    // ADR-0015: the window draws its own chrome; its tag names it for the compositor, the drop-down terminal with its height in percent
    // of the screen (config/hypr/grassfield/placement.lua).
    property string gfChromeRole: root.dropDown ? "terminal-dropdown-" + root.manager.settings["dropDown.height"] : "terminal"

    title: DisplayName.text(root.tab?.title ?? qsTr("Terminal"))
    width: Tokens.terminalWindowWidth
    height: Tokens.terminalWindowHeight
    minimumWidth: Tokens.terminalWindowMinWidth
    minimumHeight: Tokens.terminalWindowMinHeight
    color: root.manager.colors.background

    // The first height fits the screen's free area (R-8.5; WindowActions.initialExtent).
    Component.onCompleted: root.height = WindowActions.initialExtent(root.height, root.minimumHeight, Screen.desktopAvailableHeight, Tokens.placementReservedHeight)
    onWidthChanged: root.manager?.changed()
    onHeightChanged: root.manager?.changed() // the size of a window brought back comes before its manager
    onSessionChanged: {
        if (root.searched && root.searched !== root.session)
            root.searched.find("");
        root.search();
    }
    onActiveChanged: {
        if (root.active)
            root.manager.lastActive = root;
    }
    // Another window has the keyboard (a menu of the shell keeps the window's look: it does not count).
    onKeyLookChanged: {
        if (!root.keyLook && root.dropDown && root.manager.settings["dropDown.hides"])
            root.visible = false;
    }
    onClosing: close => {
        if (root.dropDown) {
            close.accepted = false;
            root.visible = false;
            return;
        }
        const all = TabsLogic.sessionsOf(root.tabs);
        if (root.mayClose || root.busy(all).length === 0) {
            root.manager.windowClosed(root);
            return;
        }
        close.accepted = false;
        root.askToEnd(all, qsTr("Close this window?"), () => {
            root.mayClose = true;
            root.close();
        });
    }

    // Tabs -----------------------------------------------------------------------------------

    // Takes a tab, at `slot` or at the end, and brings it to the front.
    function adopt(tab: var, slot: int): void {
        const list = root.tabs.slice();
        const at = slot < 0 ? list.length : Math.min(slot, list.length);
        list.splice(at, 0, tab);
        tab.win = root;
        tab.parent = tabHost;
        tab.anchors.fill = tabHost;
        root.tabs = list;
        root.selectTab(at);
        root.manager.changed();
    }

    // Lets a tab go: it lives on in another window, or the manager ends it. A window without a tab closes.
    function detach(tab: var): void {
        const at = root.tabs.indexOf(tab);
        if (at < 0)
            return;
        const front = root.tab, next = TabsLogic.indexAfterClose(root.currentIndex, at, root.tabs.length);
        tab.anchors.fill = undefined;
        root.tabs = root.tabs.filter(t => t !== tab);
        root.manager.changed();
        if (root.tabs.length > 0 && tab !== front) {
            root.currentIndex = next; // the same tab in front: the keyboard stays where it is, in Find for one
        } else if (root.tabs.length > 0) {
            root.selectTab(next);
        } else if (root.dropDown) {
            root.visible = false;
            root.manager.windowClosed(root);
        } else {
            root.close();
        }
    }

    function selectTab(index: int): void {
        root.currentIndex = Math.max(0, Math.min(index, root.tabs.length - 1));
        for (const t of root.tabs)
            t.visible = t === root.tab;
        if (!root.asking)
            root.focusPane();
        root.manager.changed();
    }

    function moveTab(from: int, to: int): void {
        const front = root.tab;
        root.tabs = TabsLogic.moved(root.tabs, from, to);
        root.currentIndex = root.tabs.indexOf(front);
        root.manager.changed();
    }

    function focusPane(): void {
        root.tab?.focusSession(root.session);
    }

    // A tab dropped on this window: `slot` in its strip, -1 for its end.
    function takeDroppedTab(drop: var, slot: int): void {
        const id = TabsLogic.tabIdFrom(drop.getDataAsString(TabsLogic.tabMimeType), root.backend.processId);
        if (id < 0)
            return;
        root.manager.dropTab(id, root, slot);
        drop.accept(Qt.MoveAction);
    }

    // Questions --------------------------------------------------------------------------------

    // One question at a time, over the window: {title, message?, text? (what would be pasted), field?, confirm, destructive?, cancels?
    // (Return cancels), yes(field), no?}. A question that comes while another is shown is answered no.
    function ask(question: var): void {
        if (sheet.shown) {
            question.no?.();
            return;
        }
        commands.close();
        sheet.question = question;
        sheet.setField(question.field ?? "");
        sheet.open();
    }

    // The programs that would be lost with these panes (TM4).
    function busy(sessions: var): var {
        return root.manager.settings["close.asks"] ? sessions.map(s => s.busyProgram()).filter(n => n !== "") : [];
    }

    function askToEnd(sessions: var, title: string, then: var): void {
        const names = root.busy(sessions).map(n => DisplayName.text(n));
        if (names.length === 0) {
            then();
            return;
        }
        root.ask({
            title: title,
            message: names.length === 1 ? qsTr("“%1” is still running. It will be stopped.").arg(names[0])
                                        : qsTr("%n programs are still running and will be stopped: %1.", "", names.length).arg(Qt.locale().createSeparatedList(names)),
            confirm: qsTr("Stop and Close"),
            destructive: true,
            yes: then
        });
    }

    function askToCloseTab(tab: var): void {
        root.askToEnd(tab.sessions, qsTr("Close this tab?"), () => root.manager.closeTab(tab));
    }

    function renameTab(tab: var): void {
        root.ask({
            title: qsTr("Name of the Tab"),
            message: qsTr("Leave it empty to show the title of the program."),
            field: tab.name,
            confirm: qsTr("Rename"),
            yes: name => {
                if (root.manager.everyTab().indexOf(tab) < 0)
                    return; // its program has ended meanwhile
                tab.name = name.trim();
                root.manager.changed();
            }
        });
    }

    // Text for the program in a pane; one that could run by itself is shown first (TM22).
    function paste(session: var, text: string): void {
        if (!session || root.backend.paste(session, text, false) !== "asks")
            return;
        root.ask({
            title: qsTr("Paste this text?"),
            message: qsTr("It can run as soon as it is pasted."),
            text: text,
            confirm: qsTr("Paste"),
            cancels: true,
            yes: () => root.backend.paste(session, text, true)
        });
    }

    // A program wants to read the clipboard (TM23): each time, and no unless the person says yes.
    function askClipboard(session: var): void {
        root.ask({
            title: qsTr("Let “%1” read the clipboard?").arg(DisplayName.text(session.title)),
            message: qsTr("What you copied last will be sent to this program, this once."),
            confirm: qsTr("Allow"),
            cancels: true,
            yes: () => session.answerClipboardRead(root.backend.clipboardText())
        });
    }

    function notice(text: string): void {
        chip.text = text;
        chip.shown = true;
        chipTime.restart();
    }

    function followLink(address: string): void {
        const done = root.backend.followLink(address);
        if (done === "copied")
            root.notice(qsTr("Address copied"));
        else if (done === "")
            root.notice(qsTr("The link couldn’t be opened"));
    }

    // Find ---------------------------------------------------------------------------------------

    function search(): void {
        root.searched = findField.text === "" ? null : root.session;
        root.session?.find(findField.text);
    }

    function endFind(): void {
        findField.text = "";
        root.focusPane();
    }

    // Actions -------------------------------------------------------------------------------------

    // The keys of an action (src/keys.h). False: they are not taken, and go where the keyboard is.
    function act(action: string): bool {
        // In a field of this window, Copy, Paste and Select All are the field's, and Shift+Home and Shift+End select in it.
        const field = root.activeFocusItem as TextInput;
        if (field && Commands.inField(field, action))
            return true;
        if (field && (action === "scroll-top" || action === "scroll-bottom"))
            return false;
        if (action === "command-palette" && commands.shown) {
            commands.close();
            return true;
        }
        if (root.asking)
            return false;
        if (!root.can(action))
            return !Commands.find(action).yields;
        root.run(action);
        return true;
    }

    // The action has something to do here now: its keys are taken, its row in a menu is alive, and the palette lists it.
    function can(action: string): bool {
        const tab = root.tab, session = root.session, count = root.tabs.length;
        switch (action) {
        case "copy":
        case "copy-colors":
            return session?.hasSelection ?? false;
        case "select-output":
        case "previous-prompt":
        case "next-prompt":
            return session?.marked ?? false;
        case "find-next":
        case "find-previous":
            return (session?.matchCount ?? 0) > 0;
        case "scroll-page-up":
        case "scroll-page-down":
        case "scroll-top":
        case "scroll-bottom":
            return (root.view?.scrollSize ?? 1) < 1;
        case "split-right":
            return tab?.canSplit("row") ?? false;
        case "split-down":
            return tab?.canSplit("column") ?? false;
        case "bigger":
            return session !== null && root.manager.textSize(session.textSteps + 1) > root.manager.textSize(session.textSteps);
        case "smaller":
            return session !== null && root.manager.textSize(session.textSteps - 1) < root.manager.textSize(session.textSteps);
        case "actual-size":
            return (session?.textSteps ?? 0) !== 0;
        case "previous-tab":
        case "next-tab":
        case "last-tab":
        case "move-tab-left":
        case "move-tab-right":
            return count > 1;
        }
        if (/^(pane|resize)-|^(zoom|equalize)-/.test(action))
            return (tab?.sessions.length ?? 0) > 1;
        if (action.startsWith("tab-"))
            return count > 1 && Number(action.slice(4)) <= count;
        return session !== null;
    }

    function run(action: string): void {
        const tab = root.tab, session = root.session, view = root.view, count = root.tabs.length;
        const side = action.slice(action.lastIndexOf("-") + 1);
        switch (action) {
        case "new-window":
            root.manager.newWindow(session.currentDirectory());
            break;
        case "new-tab":
            root.manager.newTab(root, session.currentDirectory());
            break;
        case "split-right":
            tab.split("row");
            break;
        case "split-down":
            tab.split("column");
            break;
        case "close-pane":
            root.askToEnd([session], qsTr("Close this pane?"), () => root.manager.closePane(session));
            break;
        case "quit":
            root.manager.quit(root);
            break;
        case "copy":
        case "copy-colors":
            root.backend.copy(session, action === "copy-colors");
            break;
        case "paste":
            root.paste(session, root.backend.clipboardText(session));
            break;
        case "select-all":
            session.selectAll();
            break;
        case "select-output":
            session.selectOutput();
            break;
        case "find":
            findField.forceActiveFocus(Qt.ShortcutFocusReason);
            findField.selectAll();
            break;
        case "find-next":
        case "find-previous":
            session.findNext(action === "find-next");
            break;
        case "clear":
            session.clear();
            break;
        case "previous-prompt":
        case "next-prompt":
            view.scrollToPrompt(action === "next-prompt" ? 1 : -1);
            break;
        case "scroll-page-up":
        case "scroll-page-down":
            view.scrollPages(side === "down" ? 1 : -1);
            break;
        case "scroll-top":
            view.scrollToTop();
            break;
        case "scroll-bottom":
            view.scrollToBottom();
            break;
        case "bigger":
            session.textSteps++;
            break;
        case "smaller":
            session.textSteps--;
            break;
        case "actual-size":
            session.textSteps = 0;
            break;
        case "pane-left":
        case "pane-right":
        case "pane-up":
        case "pane-down":
            {
                const to = tab.neighbour(side);
                if (to)
                    tab.focusSession(to);
                break;
            }
        case "zoom-pane":
            tab.zoomed = !tab.zoomed;
            break;
        case "equalize-panes":
            tab.setTree(SplitLogic.equalized(tab.tree));
            break;
        case "resize-left":
        case "resize-right":
        case "resize-up":
        case "resize-down":
            tab.resizePane(side);
            break;
        case "previous-tab":
            root.selectTab((root.currentIndex + count - 1) % count);
            break;
        case "next-tab":
            root.selectTab((root.currentIndex + 1) % count);
            break;
        case "last-tab":
            root.selectTab(count - 1);
            break;
        case "move-tab-left":
            root.moveTab(root.currentIndex, root.currentIndex - 1);
            break;
        case "move-tab-right":
            root.moveTab(root.currentIndex, root.currentIndex + 1);
            break;
        case "rename-tab":
            root.renameTab(tab);
            break;
        case "command-palette":
            commands.open();
            break;
        case "print":
            if (!root.backend.printText(session))
                root.notice(qsTr("There is no text to print"));
            break;
        case "settings":
            root.manager.openSettings();
            break;
        default:
            root.selectTab(Number(side) - 1);
        }
    }

    // Menus -------------------------------------------------------------------------------------

    function row(action: string): var {
        return {id: action, text: root.manager.nameOf(action), shortcut: root.manager.keysOf(action), enabled: root.can(action)};
    }

    function openMenu(items: var, x: real, y: real, other: var): void {
        menu.items = items;
        menu.other = other;
        menu.openAt(x, y);
    }

    function paneMenu(pane: var, x: real, y: real): void {
        const link = pane.view?.linkAt(x, y) ?? "", at = pane.mapToItem(null, x, y);
        // Where it really goes first: what the text says may be another address (ADR-0078 section 7).
        const items = link === "" ? [] : [{id: "address", text: root.backend.linkText(link), enabled: false}, {id: "open-link", text: qsTr("Open Link")}, {id: "copy-link", text: qsTr("Copy Link")}, {separator: true}];
        items.push(root.row("copy"), root.row("paste"), root.row("select-all"), {separator: true}, root.row("split-right"), root.row("split-down"));
        if (pane.tab.sessions.length > 1)
            items.push(Object.assign(root.row("zoom-pane"), {checked: pane.tab.zoomed}));
        items.push({separator: true}, root.row("close-pane"));
        root.openMenu(items, at.x, at.y, id => {
            if (id === "open-link")
                root.followLink(link);
            else
                root.backend.copyText(link);
        });
    }

    function tabMenu(tab: var, x: real, y: real): void {
        const many = root.tabs.length > 1;
        root.openMenu([
            {id: "rename", text: root.manager.nameOf("rename-tab")},
            {id: "window", text: qsTr("Move Tab to New Window"), enabled: many},
            {separator: true},
            {id: "others", text: qsTr("Close Other Tabs"), enabled: many},
            {id: "close", text: qsTr("Close Tab")}
        ], x, y, id => {
            if (id === "rename") {
                root.renameTab(tab);
            } else if (id === "window") {
                root.manager.moveTabToNewWindow(tab);
            } else if (id === "close") {
                root.askToCloseTab(tab);
            } else {
                const others = root.tabs.filter(t => t !== tab);
                root.askToEnd(TabsLogic.sessionsOf(others), qsTr("Close the other tabs?"), () => others.forEach(t => root.manager.closeTab(t)));
            }
        });
    }

    // -------------------------------------------------------------------------------------------

    UnifiedToolbar {
        id: toolbar
        width: parent.width
        window: root
        style: root.dropDown ? "titlebar" : "unified"
        title: root.title
        showTitle: root.dropDown
        doubleClickAction: root.dropDown ? "none" : root.backend.appearance.titlebarDoubleClick
        canMinimize: !root.dropDown && root.backend.appearance.canMinimize
        controls.canZoom: !root.dropDown

        trailing: [
            // The progress of a window without tabs to show it (Q-44: never along the top).
            Item {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.tabs.length < 2 && root.tab !== null && root.tab.working !== null
                width: Math.max(Tokens.toolbarGroupButtonWidth, progressText.implicitWidth)
                height: progressText.implicitHeight + 2 * Tokens.horizonThickness

                Text {
                    id: progressText
                    anchors.horizontalCenter: parent.horizontalCenter
                    textFormat: Text.PlainText
                    text: root.tab?.progressText ?? ""
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    font.features: ({"tnum": 1})
                }
                TabProgress {
                    y: parent.height - height
                    width: parent.width
                    tab: root.tab
                    accessibleName: root.title
                }
            },
            Text {
                objectName: "matches"
                anchors.verticalCenter: parent.verticalCenter
                visible: findField.text !== ""
                textFormat: Text.PlainText
                text: {
                    const count = root.session?.matchCount ?? 0;
                    if (count > 0)
                        return qsTr("%1 of %2").arg(root.session.matchIndex + 1).arg(count);
                    return root.session?.searching ? qsTr("Searching…") : qsTr("Not found");
                }
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                font.features: ({"tnum": 1})
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            },
            ToolbarGroup {
                anchors.verticalCenter: parent.verticalCenter
                // In a narrow window the open Find field takes their room.
                visible: !root.dropDown && !(findField.expanded && root.width < 2 * root.minimumWidth)

                ToolButton {
                    iconName: "plus"
                    visible: root.tabs.length < 2
                    accessibleName: root.manager.nameOf("new-tab")
                    tooltip: accessibleName
                    onClicked: root.run("new-tab")
                }
                ToolButton {
                    iconName: "split-right"
                    accessibleName: root.manager.nameOf("split-right")
                    tooltip: accessibleName
                    enabled: root.can("split-right")
                    onClicked: root.run("split-right")
                }
                ToolButton {
                    iconName: "split-down"
                    accessibleName: root.manager.nameOf("split-down")
                    tooltip: accessibleName
                    enabled: root.can("split-down")
                    onClicked: root.run("split-down")
                }
            },
            FindField {
                id: findField
                anchors.verticalCenter: parent.verticalCenter
                win: root
                onTextChanged: root.search()
            }
        ]

        // The title and the folder under it, in the one title style of every app (docs/design-system.md section 12.9).
        Column {
            x: toolbar.contentStart
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, toolbar.titleEnd - x)
            visible: !root.dropDown

            ElidedText {
                width: parent.width
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
                text: root.title
                color: root.keyLook ? Appearance.colors.text : Appearance.withAlpha(Appearance.colors.text, Appearance.inactiveTextOpacity)
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.windowTitleSize
                font.weight: Tokens.typographyTitleWeight
                Accessible.role: Accessible.Heading
                Accessible.name: text
            }
            ElidedText {
                objectName: "folder"
                width: parent.width
                visible: text !== "" && text !== root.title
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
                text: root.backend.shownPath(root.session?.directory ?? "")
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCalloutSize
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
        }
    }

    TabStrip {
        id: strip
        y: toolbar.height
        width: parent.width
        height: root.tabs.length > 1 ? implicitHeight : 0
        visible: root.tabs.length > 1
        win: root
    }

    Item {
        id: tabHost
        anchors {
            top: strip.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
    }

    // A tab dropped on the panes joins this window at its end.
    DropArea {
        id: tabDrops
        anchors.fill: tabHost
        keys: [TabsLogic.tabMimeType]
        onEntered: root.manager.tabDragAreas++
        onExited: root.manager.tabDragAreas = Math.max(0, root.manager.tabDragAreas - 1)
        onDropped: drop => root.takeDroppedTab(drop, -1)

        Item {
            anchors.fill: parent
            anchors.margins: ring.outset

            DropRing {
                id: ring
                active: tabDrops.containsDrag
                shapeRadius: Tokens.radiusControl
            }
        }
    }

    // What was just done, when nothing else shows it.
    Chip {
        id: chip
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.spacingLg
        maximumWidth: root.width - 2 * Tokens.spacingLg

        Timer {
            id: chipTime
            interval: Tokens.terminalNoticeTime
            onTriggered: chip.shown = false
        }
    }

    MenuPopup {
        id: menu

        // What a row that is no action of the Terminal does.
        property var other: null

        // Kept inside the window.
        margins: Tokens.spacingXs
        focusBack: root.tab?.pane ?? null
        onChosen: id => {
            if (Commands.find(id))
                root.run(id);
            else
                menu.other(id);
        }
    }

    // The command palette (TM18): every action that has something to do here, by its name, with its keys.
    Picker {
        id: commands
        objectName: "palette"
        y: toolbar.height
        height: parent.height - y
        inset: strip.height
        accessibleName: qsTr("Command Palette")
        placeholder: qsTr("Type a command")
        noneText: qsTr("No such command")
        rows: commands.shown ? Commands.all.filter(c => c.id !== "command-palette" && root.can(c.id)).map(c => ({id: c.id, name: root.manager.nameOf(c.id), note: root.manager.keysOf(c.id)})) : []
        focusBack: root.tab?.pane ?? null
        onPicked: id => root.run(id)
    }

    Sheet {
        id: sheet

        property var question: null

        // Its answer, once; the sheet may ask the next one meanwhile.
        function answer(yes: bool): void {
            const question = sheet.question;
            if (yes)
                question.yes(sheet.fieldText);
            else
                question.no?.();
        }

        title: sheet.question?.title ?? ""
        message: sheet.question?.message ?? ""
        withField: sheet.question?.field !== undefined
        confirmText: sheet.question?.confirm ?? ""
        destructive: sheet.question?.destructive ?? false
        returnCancels: sheet.destructive || (sheet.question?.cancels ?? false)
        focusBack: root.tab?.pane ?? null
        onAccepted: sheet.answer(true)
        onCanceled: sheet.answer(false)

        PastePreview {
            width: parent.width
            text: sheet.question?.text ?? ""
        }
    }

    Loader {
        active: root.manager.globalMenu
        sourceComponent: GlobalMenu {
            win: root
        }
    }
}
