pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import QtQuick.Window
import Quickshell
import Grassfield.Ui
import qs.dock
import qs.services
import "../dock/Stacks.js" as Stacks

// A folder stack of the Dock opened (cahier des charges R-4.2.3; docs/design-system.md section 12.4; docs/specs/dock.md
// requirement 27): the folder's items in a Highland Mist panel, as a Grid or a List, sorted as the stack's options say, then
// "Open in Files". Payload (Popups.data): path, name, sort, view. The panel has a tail pointing at the tile; the host supplies
// the blur region (Overlay, PopupKinds.blurCorner). Keyboard: arrows move, Return opens, Esc closes. Items open through the
// open policy (gio open), and are dragged out to any app (R-4.2.7; StackItemArea). No fan and no pile (R-4.2.3).
// An empty folder says so; one that is not there any more says so too, and its last row takes it out of the Dock.
FocusScope {
    id: root

    readonly property var info: Popups.data
    // Folders opened in place: the path of each (the panel's back row returns one level).
    property var trail: []
    // The name shown for each folder of the trail (a folder whose name is not UTF-8 is entered by its file: URI, F22).
    property var trailNames: []
    readonly property bool nested: trail.length > 0
    readonly property string folderPath: nested ? trail[trail.length - 1] : (info.path ? info.path : "")
    property var entries: []
    property bool loaded: false
    // The folder is not there any more (a stick taken out, a folder renamed): said in the panel.
    property bool gone: false
    // Index of the item under the keyboard or pointer; entries.length is the "Open in Files" row. -1: none.
    property int currentIndex: -1

    // "grid" or "list": "automatic" (and a stored "fan") opens as the Grid (Stacks.resolveView).
    readonly property string view: Stacks.resolveView(info.view)
    readonly property string align: Popups.align

    readonly property int rowCount: view === "list" ? Math.min(entries.length, Tokens.dockStackListMaxRows) : 0
    readonly property int columns: Stacks.gridColumns(entries.length, Tokens.dockStackGridMaxColumns)
    readonly property int gridRows: Math.max(1, Math.min(Tokens.dockStackGridMaxRows, Math.ceil(entries.length / columns)))
    readonly property real iconSize: Tokens.dockStackIconSize
    // The last row: the folder in Files; for one that is gone, out of the Dock (or back, from a folder inside it).
    readonly property string openText: !root.gone ? qsTr("Open in Files") : root.nested ? qsTr("Back") : qsTr("Remove from Dock")
    // What the panel says in the place of the items, "" when it has some.
    readonly property string emptyText: root.gone ? qsTr("This folder is no longer there.") : root.loaded && root.entries.length === 0 ? qsTr("This folder is empty.") : ""

    // Panel size.
    readonly property real panelPad: Tokens.menuPadding + Tokens.spacingXs
    readonly property real footerHeight: Tokens.menuItemHeight + Tokens.spacingXs
    // The back row of a sub-folder, above the items.
    readonly property real headerHeight: nested ? Tokens.menuItemHeight + Tokens.spacingXs : 0

    activeFocusOnTab: true
    focus: true
    Accessible.role: Accessible.PopupMenu
    Accessible.name: qsTr("%1 stack").arg(DisplayName.text(info.name ? info.name : Stacks.baseName(folderPath)))

    // Never narrower than its last row, nor than what an empty folder says (audit of 2026-12-25: one file made a panel of one
    // cell, its own text beside it on the wallpaper).
    readonly property real leastWidth: PixelGrid.snapUp(Math.max(footerMetrics.advanceWidth(openText) + 2 * Tokens.menuItemPadding + 2 * panelPad,
        emptyText !== "" ? 2 * Tokens.dockStackCellWidth + 2 * panelPad : 0), PixelGrid.ratio(Window.window, Screen.devicePixelRatio))

    FontMetrics {
        id: footerMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyMenuSize
        font.letterSpacing: Appearance.tracking(Tokens.typographyMenuSize)
        font.weight: Tokens.typographySmallWeight
    }

    width: view === "list" ? Tokens.dockStackListWidth : Math.max(leastWidth, columns * Tokens.dockStackCellWidth + 2 * panelPad)
    height: {
        // A list is a menu (ADR-0039 step 8): its rows, then a separator band and the Open in Files row, nothing in between.
        if (view === "list")
            return (emptyText !== "" ? 2 : rowCount) * Tokens.menuItemHeight + headerHeight + Tokens.menuSeparatorHeight + Tokens.menuItemHeight + 2 * Tokens.menuPadding;
        return gridRows * Tokens.dockStackCellHeight + footerHeight + headerHeight + 2 * panelPad;
    }

    // Lists `path` (a folder opened in place, or back to the one above).
    function reload(): void {
        entries = [];
        loaded = false;
        gone = false;
        currentIndex = -1;
    }

    // An item's file: URI, what a drag carries; a name that is not UTF-8 keeps its bytes (the helper's own URI).
    function uriOf(entry: var): string {
        return entry.uri || Stacks.fileUrl(entry.path);
    }

    function enter(path: string, name: string): void {
        trail = trail.concat([path]);
        trailNames = trailNames.concat([name !== "" ? name : Stacks.baseName(path)]);
        reload();
    }

    function back(): void {
        if (!nested)
            return;
        trail = trail.slice(0, -1);
        trailNames = trailNames.slice(0, -1);
        reload();
    }

    function open(index: int): void {
        const e = index >= 0 && index < entries.length ? entries[index] : null;
        // A folder opens in place; "Open in Files" opens the folder shown in Files.
        // A name that is not UTF-8 (shown with U+FFFD) is entered and opened by its file: URI, which keeps its bytes (the stack
        // helper and gio decode it, F22).
        if (e && e.isDir) {
            // (inside a folder entered by its URI, every entry goes on by its URI)
            const byUri = e.uri && (e.path.indexOf("\ufffd") >= 0 || e.path.startsWith("file://"));
            enter(byUri ? e.uri : e.path, e.name ?? "");
            return;
        }
        if (!e && root.gone) {
            root.leaveGone();
            return;
        }
        const target = e ? (e.uri || e.path) : folderPath;
        Popups.close();
        if (target !== "")
            Apps.openDetached(["gio", "open", target]);
    }

    // The last row of a folder that is gone: back to the one above it, or the stack leaves the Dock (as its menu's Remove).
    function leaveGone(): void {
        if (root.nested) {
            root.back();
            return;
        }
        const path = root.folderPath;
        Popups.close();
        Settings.setDockFolders(Settings.dockFolders.filter(f => Stacks.folderList([f], Quickshell.env("HOME"), 1)[0] !== path));
    }

    // The keyboard cursor stays in view (the Grid is virtualized: the cell may not exist yet).
    onCurrentIndexChanged: {
        if (currentIndex >= 0 && currentIndex < entries.length) {
            if (view === "grid")
                gridView.positionViewAtIndex(currentIndex, GridView.Contain);
            else if (view === "list")
                listView.positionViewAtIndex(currentIndex, ListView.Contain);
        }
    }

    function move(key: string): void {
        // The "Open in Files" row counts as one more item at the end.
        const count = entries.length + 1;
        const cols = view === "grid" ? columns : 1;
        currentIndex = Stacks.step(currentIndex, count, cols, key);
    }

    Keys.onEscapePressed: Popups.close()
    Keys.onUpPressed: move("up")
    Keys.onDownPressed: move("down")
    // Left in a List and Backspace go back out of a sub-folder.
    Keys.onLeftPressed: {
        if (nested && view === "list")
            back();
        else
            move("left");
    }
    Keys.onRightPressed: move("right")
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Backspace) {
            back();
            event.accepted = true;
        } else if (event.key === Qt.Key_Home) {
            move("home");
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            move("end");
            event.accepted = true;
        }
    }
    Keys.onReturnPressed: open(currentIndex)
    Keys.onEnterPressed: open(currentIndex)
    Keys.onSpacePressed: open(currentIndex)

    // The folder's first Tokens.dockStackItemMax entries in the stack's order, from the native helper (ADR-0025, shell/dock/StackHelper.qml):
    // a new window whenever the folder changes while the popup is open. Another folder (in place, back) restarts the helper.
    StackHelper {
        id: lister
        folder: root.folderPath
        sort: root.info.sort ? root.info.sort : "dateAdded"
        limit: Tokens.dockStackItemMax
        low: Math.round(Tokens.dockStackItemMax * 2 / 3)
        onArrived: {
            if (!loaded && !gone)
                return;
            root.entries = entries;
            root.gone = gone;
            root.loaded = true;
        }
    }

    // The popup's keyboard focus, for the current cell's ring (a press on the popup hands it to the pointer, and so does a
    // click that opened it: Popups.openedByPointer, step 8).
    KeyFocus {
        id: gridFocus
        pointer: Popups.openedByPointer
    }

    // The area under the panel (the legibility floor, Material.measureRect) is judged where the panel is. The host places the
    // popup from its size and the tile, so the panel is measured again whenever the host moves it.
    Connections {
        target: root.parent

        function onXChanged(): void {
            Qt.callLater(panel.measureRect);
        }

        function onYChanged(): void {
            Qt.callLater(panel.measureRect);
        }
    }

    // What the open stack shows is published for the test hooks (IPC target dockstack, which lives in Popups: a handler inside
    // this popup would not exist while it is closed), and the hooks' commands arrive as a signal.
    Binding {
        target: Popups
        property: "stackView"
        value: root.view
    }

    Binding {
        target: Popups
        property: "stackNames"
        value: root.entries.map(e => e.name)
    }

    Binding {
        target: Popups
        property: "stackDepth"
        value: root.trail.length
    }

    Connections {
        target: Popups

        function onStackCommand(command: string, argument: string): void {
            if (command === "back") {
                root.back();
            } else if (command === "enter") {
                const at = root.entries.findIndex(e => e.name === argument && e.isDir);
                if (at >= 0)
                    root.open(at);
            }
        }
    }

    // ---- The panel (Grid and List) ----

    // Shown once the first window of items is in: it appears at once, in place, with no motion of its own (nothing springs out of
    // the tile, R-4.2.3), so Reduce Motion has nothing to replace.
    Item {
        id: panelHost
        anchors.fill: parent
        opacity: root.loaded ? 1 : 0

        // Highland Mist, panel class (R-4.2.3, R-5.2.1; docs/design-system.md sections 4.3 and 12.4): the tint, the grain fixed to
        // the screen, the dew rim and the matt edge; the corner of a panel (R-4.5.1, radius.panel).
        Material {
            id: panel
            objectName: "stackPanel"
            mistClass: "panel"
            anchors.fill: parent
            radius: Tokens.radiusPanel
        }

        // Back row of a sub-folder opened in place: a chevron and the folder's name; a click goes back.
        Item {
            id: backRow
            visible: root.nested
            x: root.view === "list" ? Tokens.menuPadding : root.panelPad
            y: root.view === "list" ? Tokens.menuPadding : root.panelPad
            width: parent.width - 2 * x
            height: Tokens.menuItemHeight
            Accessible.role: Accessible.Button  // button-ok: the back row of a stack, a menu row
            Accessible.name: qsTr("Back to %1").arg(root.nested && root.trail.length > 1 ? DisplayName.text(root.trailNames[root.trailNames.length - 2]) : DisplayName.text(root.info.name))
            Accessible.onPressAction: root.back()

            // A control: the control fill, the control hover over it (ADR-0039 step 12, G6); concentric with the panel's corner,
            // which it hugs (the corner less its inset, step 13, G5).
            Rectangle {
                anchors.fill: parent
                radius: Tokens.radiusPanel - backRow.x
                color: Appearance.buttonFill

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)
                    // Hover shows at once and fades out in motion.fast (owner decision Q-46; UI audit of 2026-12-12, K2).
                    opacity: (backMouse.containsMouse) ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity {
                        id: hoverFade
                        NumberAnimation {
                            duration: hoverFade.targetValue > 0 ? 0 : Appearance.duration(Tokens.motionFast)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }
                }
            }

            Icon {
                id: backGlyph
                x: Tokens.menuItemPadding
                anchors.verticalCenter: parent.verticalCenter
                size: Tokens.menuIconSize
                name: "chevron-right"
                rotation: 180
            }

            ElidedText {
                textFormat: Text.PlainText
                x: backGlyph.x + Tokens.menuIconSize + Tokens.spacingSm
                width: parent.width - x - Tokens.menuItemPadding
                anchors.verticalCenter: parent.verticalCenter
                text: root.nested ? DisplayName.text(root.trailNames[root.trailNames.length - 1] ?? "") : ""
                elide: Text.ElideMiddle
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyMenuSize
                font.letterSpacing: Appearance.tracking(Tokens.typographyMenuSize)
                font.weight: Tokens.typographyTitleWeight
            }

            MouseArea {
                id: backMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.back()
            }
        }

        // Grid: virtualized (a GridView creates the cells that are on screen, not up to Tokens.dockStackItemMax of them, each with
        // a preview to decode).
        GridView {
            id: gridView
            visible: root.view === "grid"
            // In the middle of a panel wider than its columns (leastWidth).
            x: PixelGrid.snap((parent.width - width) / 2, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
            y: root.panelPad + root.headerHeight
            width: root.columns * Tokens.dockStackCellWidth
            height: root.gridRows * Tokens.dockStackCellHeight
            cellWidth: Tokens.dockStackCellWidth
            cellHeight: Tokens.dockStackCellHeight
            model: root.view === "grid" ? root.entries : []
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: Tokens.dockStackCellHeight
            interactive: contentHeight > height
            // A held button takes an item out (StackItemArea); the wheel, the keys and touch scroll.
            acceptedButtons: Qt.NoButton

            delegate: Item {
                id: cell

                required property var modelData
                required property int index
                readonly property bool current: root.currentIndex === index

                width: Tokens.dockStackCellWidth
                height: Tokens.dockStackCellHeight
                Accessible.role: Accessible.Button  // button-ok: a cell of the stack's grid
                Accessible.name: DisplayName.text(modelData.name)
                Accessible.onPressAction: root.open(index)

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: Tokens.spacingXs / 2
                    radius: Tokens.radiusControl
                    // The neutral selection of an item on the panel (one role, ADR-0039 step 12, G6).
                    color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialSelectionOpacity)
                    visible: cell.current

                    // The current cell carries the shared ring while the keys move it (ADR-0039 step 7).
                    FocusRing {
                        visible: gridFocus.active
                    }
                }

                StackIcon {
                    id: cellIcon
                    x: (parent.width - width) / 2
                    y: Tokens.spacingSm
                    path: cell.modelData.path
                    isDir: cell.modelData.isDir
                    stamp: String(cell.modelData.modified ?? "")
                    size: root.iconSize
                }

                FontMetrics {
                    id: labelMetrics
                    font: nameLabel.font
                }

                // Two lines at most, wrapped at words, the end cut in the middle of the second line (Stacks.labelLines): Qt's own
                // elide does not cut wrapped text, and would drop the extension.
                Text {
                    id: nameLabel
                    textFormat: Text.PlainText
                    x: Tokens.spacingXs
                    y: Tokens.spacingSm + root.iconSize + Tokens.spacingXs
                    width: parent.width - 2 * Tokens.spacingXs
                    text: Stacks.labelLines(DisplayName.text(cell.modelData.name), t => labelMetrics.advanceWidth(t) <= nameLabel.width, t => labelMetrics.elidedText(t, Qt.ElideMiddle, nameLabel.width))
                    maximumLineCount: 2
                    wrapMode: Text.NoWrap
                    horizontalAlignment: Text.AlignHCenter
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    font.letterSpacing: Appearance.tracking(Tokens.typographyCaptionSize)
                }

                StackItemArea {
                    anchors.fill: parent
                    uri: root.uriOf(cell.modelData)
                    picture: cellIcon
                    onEntered: root.currentIndex = cell.index
                    onClicked: root.open(cell.index)
                }
            }
        }

        // List
        ListView {
            id: listView
            visible: root.view === "list"
            x: Tokens.menuPadding
            y: Tokens.menuPadding + root.headerHeight
            width: parent.width - 2 * Tokens.menuPadding
            height: root.rowCount * Tokens.menuItemHeight
            model: root.view === "list" ? root.entries : []
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            acceptedButtons: Qt.NoButton
            currentIndex: root.currentIndex < root.entries.length ? root.currentIndex : -1
            highlightFollowsCurrentItem: false
            onCurrentIndexChanged: if (currentIndex >= 0)
                positionViewAtIndex(currentIndex, ListView.Contain)

            delegate: Item {
                id: row

                required property var modelData
                required property int index
                readonly property bool current: root.currentIndex === index

                width: ListView.view.width
                height: Tokens.menuItemHeight
                Accessible.role: Accessible.MenuItem
                Accessible.name: DisplayName.text(modelData.name)
                Accessible.onPressAction: root.open(index)

                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusHighlight
                    color: Appearance.colors.selection
                    visible: row.current
                }

                // A menu row's icon and label (MenuItem: the icon at the inset, the label after it and its gap; ADR-0039 step 8).
                StackIcon {
                    id: rowIcon
                    x: Tokens.menuItemPadding
                    anchors.verticalCenter: parent.verticalCenter
                    path: row.modelData.path
                    isDir: row.modelData.isDir
                    stamp: String(row.modelData.modified ?? "")
                    size: Tokens.menuIconSize
                }

                ElidedText {
                    textFormat: Text.PlainText
                    x: Tokens.menuItemPadding + Tokens.menuIconSize + Tokens.spacingSm
                    width: parent.width - x - Tokens.menuItemPadding
                    anchors.verticalCenter: parent.verticalCenter
                    text: DisplayName.text(row.modelData.name)
                    elide: Text.ElideMiddle
                    color: row.current ? Appearance.colors.selectionText : Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyMenuSize
                    font.letterSpacing: Appearance.tracking(Tokens.typographyMenuSize)
                    font.weight: Tokens.typographySmallWeight
                }

                StackItemArea {
                    anchors.fill: parent
                    uri: root.uriOf(row.modelData)
                    picture: rowIcon
                    onEntered: root.currentIndex = row.index
                    onClicked: root.open(row.index)
                }
            }
        }

        // Nothing to show: said in the items' place.
        StateMessage {
            objectName: "stackState"
            visible: root.emptyText !== ""
            x: root.panelPad
            y: (root.view === "list" ? Tokens.menuPadding : root.panelPad) + root.headerHeight
            width: parent.width - 2 * x
            height: root.view === "list" ? 2 * Tokens.menuItemHeight : root.gridRows * Tokens.dockStackCellHeight
            padding: 0
            color: Appearance.colors.textSecondary
            text: root.emptyText
        }

        // The footer: Open in Files (last row, after a separator).
        MenuSeparator {
            x: Tokens.menuPadding
            width: parent.width - 2 * Tokens.menuPadding
            // In a list, the menus' separator band right above the Open in Files row.
            y: root.view === "list" ? openRow.y - height : parent.height - root.footerHeight - root.panelPad - height / 2
        }

        Item {
            id: openRow
            readonly property bool current: root.currentIndex === root.entries.length
            x: root.view === "list" ? Tokens.menuPadding : root.panelPad
            width: parent.width - 2 * x
            height: Tokens.menuItemHeight
            y: parent.height - height - (root.view === "list" ? Tokens.menuPadding : root.panelPad)
            Accessible.role: Accessible.MenuItem
            Accessible.name: root.openText
            Accessible.onPressAction: root.open(-1)

            Rectangle {
                anchors.fill: parent
                // Concentric with the panel's corner, which it hugs (ADR-0039 step 13, G5).
                radius: Tokens.radiusPanel - openRow.x
                color: Appearance.colors.selection
                visible: openRow.current
            }

            Text {
                textFormat: Text.PlainText
                x: Tokens.menuItemPadding
                anchors.verticalCenter: parent.verticalCenter
                text: root.openText
                color: openRow.current ? Appearance.colors.selectionText : Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyMenuSize
                font.letterSpacing: Appearance.tracking(Tokens.typographyMenuSize)
                font.weight: Tokens.typographySmallWeight
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onEntered: root.currentIndex = root.entries.length
                onClicked: root.open(-1)
            }
        }

        // Tail pointing at the tile (the same drawing as the Dock menu's).
        Shape {
            visible: root.align === "above"
            readonly property real hostX: Math.max(Tokens.panelPopupMargin, Math.min(root.Window.width - root.width - Tokens.panelPopupMargin, Popups.anchorX - root.width / 2))
            // Off the panel's rounded corners.
            readonly property real tipX: Math.max(Tokens.radiusPanel + Tokens.dockMenuTailWidth / 2, Math.min(root.width - Tokens.radiusPanel - Tokens.dockMenuTailWidth / 2, Popups.anchorX - hostX))
            x: tipX - Tokens.dockMenuTailWidth / 2
            y: root.height - 1
            width: Tokens.dockMenuTailWidth
            height: Tokens.dockMenuTailHeight + 1
            preferredRendererType: Shape.CurveRenderer
            Accessible.ignored: true

            ShapePath {
                strokeWidth: 0
                fillColor: panel.fillColor // the panel's own Mist tint
                startX: 0
                startY: 0
                PathLine {
                    x: Tokens.dockMenuTailWidth
                    y: 0
                }
                PathLine {
                    x: Tokens.dockMenuTailWidth / 2
                    y: Tokens.dockMenuTailHeight + 1
                }
                PathLine {
                    x: 0
                    y: 0
                }
            }
        }
    }
}
