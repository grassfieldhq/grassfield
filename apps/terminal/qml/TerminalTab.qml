pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "SplitLogic.js" as SplitLogic

// A tab: its panes, split as a tree (docs/specs/terminal.md TM3). It is made and kept by the manager (Main.qml), not by its window: it
// goes on living, its programs with it, when it moves to another window or while another tab is in front.
Item {
    id: root

    required property var manager
    required property int tabId
    // The window that holds it (TerminalWindow.qml).
    property var win: null
    // SplitLogic: its panes are sessions.
    property var tree: null
    // The pane that has the keyboard, or takes it back when the tab comes to the front.
    property var session: null
    // That pane alone fills the tab.
    property bool zoomed: false
    // The name a person gave it, before any other.
    property string name: ""

    property var panes: []
    readonly property var pane: root.panes.find(p => p.session === root.session) ?? null
    readonly property var sessions: SplitLogic.ids(root.tree)
    readonly property string title: root.name !== "" ? root.name : root.session?.title || qsTr("Terminal")
    readonly property int bells: root.sessions.reduce((sum, s) => sum + s.bells, 0)
    // The pane whose progress the tab shows: its own first, else the first that has one (TM2).
    readonly property var working: [root.session].concat(root.sessions).find(s => s && s.progressState > 0) ?? null
    // That progress in words: its state, else its number; empty for a command that gives none.
    readonly property string progressText: root.working === null ? "" : root.working.progressState === 2 ? qsTr("Error")
        : root.working.progressState === 4 ? qsTr("Paused") : root.working.progress >= 0 ? qsTr("%1%").arg(root.working.progress) : ""

    readonly property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real line: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
    readonly property size least: Qt.size(Tokens.terminalPaneMinWidth, Tokens.terminalPaneMinHeight)
    readonly property var placed: SplitLogic.layout(root.tree, Qt.rect(0, 0, root.width, root.height), root.line, root.least, v => PixelGrid.snap(v, root.pixelRatio))

    onPlacedChanged: root.place()
    onZoomedChanged: root.place()
    onSessionChanged: root.place()

    // Other panes, or the same in other places; the ones that left are gone from the screen, not ended.
    function setTree(tree: var): void {
        root.tree = tree;
        const wanted = SplitLogic.ids(tree);
        for (const p of root.panes.filter(q => wanted.indexOf(q.session) < 0))
            p.destroy();
        root.panes = wanted.map(s => root.panes.find(p => p.session === s) ?? paneComponent.createObject(root, {tab: root, session: s}));
        root.place();
        root.manager.changed();
    }

    // Whole device pixels, so no text is ever drawn between two. A pane behind the zoomed one keeps its size: its program is not told
    // of anything.
    function place(): void {
        for (const p of root.panes) {
            const alone = root.zoomed && p.session === root.session;
            const spot = alone ? Qt.rect(0, 0, root.width, root.height) : root.placed.panes.find(q => q.id === p.session);
            if (!spot)
                continue;
            p.x = spot.x;
            p.y = spot.y;
            p.width = spot.width;
            p.height = spot.height;
            p.visible = alone || !root.zoomed;
        }
    }

    function focusSession(session: var): void {
        root.session = session;
        root.pane?.forceActiveFocus();
    }

    function canSplit(direction: string): bool {
        return root.session !== null && !root.zoomed && SplitLogic.canSplit(root.placed, root.session, direction, root.line, root.least);
    }

    function split(direction: string): void {
        if (!root.canSplit(direction))
            return;
        const added = root.manager.newSession(root.session.currentDirectory(), false, "");
        root.setTree(SplitLogic.split(root.tree, root.session, direction, added));
        root.focusSession(added);
    }

    // Without that pane: the one beside it takes the keyboard. False when it was the last.
    function remove(session: var): bool {
        const at = root.sessions.indexOf(session);
        const rest = root.sessions.filter(s => s !== session);
        if (at < 0 || rest.length === 0)
            return at < 0;
        // The pane is the focus scope, not the tab: asked of the tab, the keyboard was lost with the pane (VQ-067).
        const had = root.session === session, active = root.pane?.activeFocus ?? false;
        root.zoomed = root.zoomed && !had;
        if (had)
            root.session = rest[Math.max(0, at - 1)];
        root.setTree(SplitLogic.remove(root.tree, session));
        if (had && active)
            root.focusSession(root.session);
        return true;
    }

    function neighbour(side: string): var {
        return root.zoomed ? null : SplitLogic.neighbour(root.placed, root.session, side);
    }

    function resizePane(side: string): void {
        root.setTree(SplitLogic.resized(root.tree, root.session, side, Tokens.terminalPaneResizeStep, root.placed));
    }

    Component {
        id: paneComponent
        Pane {}
    }

    // The lines between the panes: a hairline to see, a wider strip to take. Counted, not listed: the line a pointer holds must stay
    // while it moves.
    Repeater {
        model: root.zoomed ? 0 : root.placed.dividers.length

        delegate: Item {
            id: divider

            required property int index
            readonly property var spot: root.placed.dividers[divider.index] ?? {path: "", direction: "row", start: 0, room: 0, x: 0, y: 0, width: 0, height: 0}
            readonly property bool beside: divider.spot.direction === "row"

            objectName: "divider"
            z: 1
            x: divider.spot.x
            y: divider.spot.y
            width: divider.spot.width
            height: divider.spot.height
            Accessible.role: Accessible.Separator
            Accessible.name: qsTr("Divider")

            // The ground first: a separator's colour is translucent, and nothing else is behind it.
            Rectangle {
                anchors.fill: parent
                color: Appearance.colors.windowBackground

                Rectangle {
                    anchors.fill: parent
                    color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                }

                Rectangle {
                    anchors.fill: parent
                    color: Appearance.colors.accentLine
                    opacity: grab.containsMouse || grab.pressed ? 1 : 0
                    HoverFade on opacity {}
                }
            }

            MouseArea {
                id: grab

                readonly property real extra: (Tokens.terminalDividerGrab - root.line) / 2

                anchors.fill: parent
                anchors.leftMargin: divider.beside ? -extra : 0
                anchors.rightMargin: divider.beside ? -extra : 0
                anchors.topMargin: divider.beside ? 0 : -extra
                anchors.bottomMargin: divider.beside ? 0 : -extra
                hoverEnabled: true
                cursorShape: divider.beside ? Qt.SplitHCursor : Qt.SplitVCursor
                preventStealing: true
                onPositionChanged: mouse => {
                    if (!pressed || divider.spot.room <= 0)
                        return;
                    const p = grab.mapToItem(root, mouse.x, mouse.y);
                    const at = (divider.beside ? p.x : p.y) - divider.spot.start;
                    root.setTree(SplitLogic.setRatio(root.tree, divider.spot.path, at / divider.spot.room));
                }
                onDoubleClicked: root.setTree(SplitLogic.equalized(root.tree))
            }
        }
    }
}
