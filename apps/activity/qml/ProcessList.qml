pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The table of processes (spec AM10 to AM19): Files' list header and rows (ADR-0038 AD24), with the tab's shown columns.
// A click on a header sorts by it, again reverses; a header's right edge resizes its column; the headers' context menu shows
// and hides the optional columns; a row's opens the window's action menu (step 2c). The rows keep their identity across
// samples (the model never resets), so the scroll position never jumps (AM11).
FocusScope {
    id: root
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    required property var backend
    readonly property var table: root.backend.table
    readonly property var columns: root.backend.shownColumns
    // AM13, AM49, AM65: the views whose rows have levels, a disclosure triangle before the name of a row that has rows under it.
    readonly property bool outline: root.backend.view === "tree" || root.backend.view === "byGpu" || root.backend.view === "byType"
    readonly property int pageRows: Math.max(1, Math.floor(list.height / Tokens.activityRowHeight))
    // A column's width while its edge is dragged (key → width); written to activity.json when the drag ends.
    property var liveWidths: ({})
    // The headers' context menu (the tests open it).
    readonly property alias headerMenu: headerMenu

    // A row's context menu (AM50): the window opens its action menu at (x, y) in this item, the row selected first; `keyboard`:
    // asked with the Menu key or Shift+F10.
    signal contextMenuRequested(real x, real y, bool keyboard)
    // AM57: a row double-clicked (a process, not a group's header), by its index in the table.
    signal rowActivated(int row)
    // AM80: the line of what belongs to no app was clicked: the person wants to see those processes.
    signal othersActivated

    // A column's header, as the header draws it while it sorts (the heavier weight): its title is never cut at the default
    // width, in French either ("Fils d'exécution", "Temps processeur": owner report 2026-12-12).
    FontMetrics {
        id: headerMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.weight: Tokens.typographyTitleWeight
    }
    // The first column's header names what its rows are: apps, or processes (AM80).
    function headerOf(column: var): string {
        return column.key === "name" && root.backend.view === "apps" ? qsTr("App") : column.title;
    }

    function headerWidth(column: var): real {
        return Math.ceil(headerMetrics.advanceWidth(column.title)) + 2 * Tokens.spacingSm + Tokens.spacingXs + Appearance.symbolSize(Tokens.activityChevronSize);
    }

    function baseWidth(column: var): real {
        if (root.liveWidths[column.key] !== undefined)
            return root.liveWidths[column.key];
        if (column.width > 0)
            return column.width;
        const base = column.key === "name" ? Tokens.activityNameColumnWidth : column.key === "command" ? Tokens.activityCommandColumnWidth : Tokens.activityColumnWidth;
        return Math.max(base, root.headerWidth(column));
    }
    readonly property real othersWidth: {
        let sum = 0;
        for (const c of root.columns) {
            if (c.key !== "name")
                sum += root.baseWidth(c);
        }
        return sum;
    }
    // The name takes what the other columns leave, never less than its own width: a narrow window scrolls sideways,
    // the header with it (as Files' list).
    function widthOf(column: var): real {
        if (column.key !== "name")
            return root.baseWidth(column);
        return Math.max(root.baseWidth(column), list.width - root.othersWidth);
    }
    readonly property real columnsWidth: {
        let sum = 0;
        for (const c of root.columns)
            sum += root.widthOf(c);
        return sum;
    }

    function headerMenuItems(): var {
        return root.backend.columns.filter(c => c.hideable).map(c => ({id: c.key, text: c.title, checked: c.shown}));
    }

    // The context menu asked with the keyboard (Menu, Shift+F10), under the current row, as Files' lists do.
    function menuAtRow(): void {
        if (root.table.currentRow < 0)
            root.move(1, false);
        const item = root.table.currentRow >= 0 ? list.itemAtIndex(root.table.currentRow) : null;
        if (!item)
            return;
        const p = item.mapToItem(root, Tokens.spacingLg, item.height);
        root.contextMenuRequested(p.x, p.y, true);
    }

    function move(delta: int, extend: bool): void {
        root.table.moveCurrent(delta, extend);
        if (root.table.currentRow >= 0)
            list.positionViewAtIndex(root.table.currentRow, ListView.Contain);
    }

    // Header ------------------------------------------------------------------------------------
    Row {
        id: headerRow
        objectName: "columnHeaders"
        x: list.x - (list.contentX - list.originX)
        width: list.contentWidth
        height: Tokens.activityHeaderHeight

        Repeater {
            model: root.columns

            delegate: Item {
                id: column
                required property var modelData
                required property int index
                readonly property bool active: root.backend.sortKey === column.modelData.key

                width: root.widthOf(column.modelData)
                height: headerRow.height
                activeFocusOnTab: false
                Accessible.role: Accessible.ColumnHeader
                Accessible.name: root.headerOf(column.modelData)
                Accessible.description: column.active ? (root.backend.sortDescending ? qsTr("Sorted descending") : qsTr("Sorted ascending")) : ""
                Accessible.onPressAction: root.backend.sortBy(column.modelData.key)

                Rectangle {
                    anchors.fill: parent
                    color: headerMouse.containsMouse ? Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity) : "transparent"
                    // Hover shows at once and fades out in motion.fast (owner decision Q-46; UI audit of 2026-12-12, K2).
                    Behavior on color {
                        id: hoverFade
                        ColorAnimation {
                            duration: hoverFade.targetValue.a > 0 ? 0 : Appearance.duration(Tokens.motionFast)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }
                }

                Rectangle {
                    visible: column.index > 0
                    width: root.hairline
                    height: parent.height - Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                }

                ElidedText {
                    textFormat: Text.PlainText
                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.spacingSm
                    anchors.right: arrow.visible ? arrow.left : parent.right
                    anchors.rightMargin: arrow.visible ? 0 : Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: column.modelData.numeric ? Text.AlignRight : Text.AlignLeft
                    text: root.headerOf(column.modelData)
                    color: column.active ? Appearance.colors.text : Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    font.weight: column.active ? Tokens.typographyTitleWeight : Tokens.typographyMenuWeight
                }

                Icon {
                    id: arrow
                    visible: column.active
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    name: "chevron-down"
                    size: Tokens.activityChevronSize
                    color: Appearance.windowSecondary
                    rotation: root.backend.sortDescending ? 0 : 180
                }

                MouseArea {
                    id: headerMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            const p = mapToItem(root, mouse.x, mouse.y);
                            headerMenu.items = root.headerMenuItems();
                            headerMenu.openAt(p.x, p.y);
                        } else {
                            root.backend.sortBy(column.modelData.key);
                        }
                    }
                }

                // The column's right edge resizes it (AM15); remembered per tab when the drag ends.
                MouseArea {
                    id: edge
                    property real startX: 0
                    property real startWidth: 0
                    anchors.right: parent.right
                    width: Tokens.spacingSm
                    height: parent.height
                    cursorShape: Qt.SplitHCursor
                    onPressed: mouse => {
                        edge.startX = mapToItem(root, mouse.x, 0).x;
                        edge.startWidth = root.widthOf(column.modelData);
                    }
                    onPositionChanged: mouse => {
                        if (!pressed)
                            return;
                        const w = Math.max(Tokens.activityColumnMinWidth, edge.startWidth + mapToItem(root, mouse.x, 0).x - edge.startX);
                        const live = Object.assign({}, root.liveWidths);
                        live[column.modelData.key] = w;
                        root.liveWidths = live;
                    }
                    onReleased: {
                        const w = root.liveWidths[column.modelData.key];
                        if (w !== undefined)
                            root.backend.setColumnWidth(column.modelData.key, Math.round(w));
                        root.liveWidths = ({});
                    }
                }
            }
        }
    }

    Rectangle {
        anchors.top: headerRow.bottom
        width: parent.width
        height: root.hairline
        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    MenuPopup {
        id: headerMenu
        accessibleName: qsTr("Columns")
        focusBack: list
        onChosen: id => {
            const c = root.backend.columns.find(x => x.key === id);
            if (c)
                root.backend.setColumnShown(id, !c.shown);
        }
    }

    // Rows --------------------------------------------------------------------------------------
    MouseArea {
        anchors.fill: list
        onPressed: {
            list.forceActiveFocus();
            root.table.clearSelection();
        }
    }

    // A search that matches no process says so in the list, in the shared state form as Files' views do (StateMessage; UI audit
    // 2026-12-09, section 10.6; ADR-0039 step 27's checklist).
    StateMessage {
        objectName: "noResults"
        anchors.fill: list
        // Apps (AM80) with none open says so too, from the second sample on: the first may come before the list of windows, and
        // Activity itself is then an app that is not there yet (seen on screen: "No app is open" for a moment at each start).
        readonly property bool searching: String(root.backend.search || "") !== ""
        visible: list.count === 0 && (searching || (root.backend.view === "apps" && root.backend.processSamples > 1))
        glyph: searching ? "search" : "apps"
        text: searching ? qsTr("No results") : qsTr("No app is open")
    }

    ListView {
        id: list
        objectName: "processRows"
        anchors.top: headerRow.bottom
        anchors.topMargin: root.hairline
        anchors.left: parent.left
        anchors.right: parent.right
        // The overlay scroll bar floats over the rows, no lane of its own (UI audit 2026-11-05 U32); the rows keep
        // their inner padding.
        anchors.bottom: othersRow.visible ? othersRow.top : parent.bottom
        model: root.table
        clip: true
        contentWidth: Math.max(list.width, root.columnsWidth)
        flickableDirection: Flickable.AutoFlickIfNeeded
        focus: true
        activeFocusOnTab: true
        keyNavigationEnabled: false
        // The selected row holds the list's focus: a screen reader says it, and each one the arrows reach (R-8.2). The view itself
        // is moved by what moves the selection, never by this.
        currentIndex: root.table ? root.table.currentRow : -1
        highlightFollowsCurrentItem: false
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        cacheBuffer: Tokens.activityRowHeight * 20
        Accessible.role: Accessible.Table
        Accessible.name: qsTr("Processes")

        Keys.onPressed: event => {
            const extend = (event.modifiers & Qt.ShiftModifier) !== 0;
            switch (event.key) {
            case Qt.Key_Up:
                root.move(-1, extend);
                break;
            case Qt.Key_Down:
                root.move(1, extend);
                break;
            case Qt.Key_PageUp:
                root.move(-root.pageRows, extend);
                break;
            case Qt.Key_PageDown:
                root.move(root.pageRows, extend);
                break;
            case Qt.Key_Home:
                root.move(-list.count, extend);
                break;
            case Qt.Key_End:
                root.move(list.count, extend);
                break;
            case Qt.Key_Right: // an outline's row opens, as in any outline view
            case Qt.Key_Left:
                if (!root.outline || root.table.currentRow < 0)
                    return;
                root.table.setExpanded(root.table.currentRow, event.key === Qt.Key_Right);
                break;
            case Qt.Key_F10:
                if (!extend)
                    return;
                root.menuAtRow();
                break;
            case Qt.Key_Menu:
                root.menuAtRow();
                break;
            default:
                return;
            }
            event.accepted = true;
        }

        delegate: Item {
            id: row

            required property int index
            required property var cells
            required property string name
            required property string icon
            required property bool selected
            required property string accessibleText
            required property int depth
            required property bool expandable
            required property bool expanded
            required property bool group
            required property bool notResponding

            // The one row rule (SidebarRow, docs/design-system.md section 12.9; UI audit of 2026-12-12, K1): the accent while the
            // window is key, with the focus or not; the inactive selection while it is not.
            readonly property bool emphasized: plate.accented
            readonly property color foreground: row.emphasized ? Appearance.colors.selectionText : Appearance.colors.text

            width: list.contentWidth
            height: Tokens.activityRowHeight
            Accessible.role: Accessible.Row
            Accessible.name: row.accessibleText
            Accessible.selectable: !row.group
            Accessible.selected: row.selected
            // Qt 6.12 tells a screen reader which rows open and which are open; Qt 6.11.2 has neither property, and the
            // app must load on it too (integrator, PR #53). They are set only where they exist.
            Component.onCompleted: {
                const accessible = row.Accessible;
                if ("expanded" in accessible) {
                    accessible["expandable"] = Qt.binding(() => row.expandable);
                    accessible["expanded"] = Qt.binding(() => row.expanded);
                }
            }

            // The stripe of every other row, under the plate.
            Rectangle {
                anchors.fill: plate
                radius: plate.radius
                visible: !row.selected && row.index % 2 === 1
                color: Appearance.withAlpha(Appearance.colors.fill, Tokens.activityRowAlternate)
            }

            SidebarRow {
                id: plate
                anchors.fill: parent
                anchors.leftMargin: Tokens.spacingXs
                anchors.rightMargin: Tokens.spacingXs
                selected: row.selected
            }

            Row {
                height: parent.height

                Repeater {
                    model: root.columns

                    delegate: Item {
                        id: cell
                        required property var modelData
                        required property int index
                        readonly property bool isName: cell.modelData.key === "name"
                        // The outline's indentation: a level per depth, and the triangle's place on every row.
                        readonly property real lead: cell.isName && root.outline ? (row.depth + 1) * Tokens.activityTreeIndent : 0

                        width: root.widthOf(cell.modelData)
                        height: row.height

                        Icon {
                            id: disclosure
                            objectName: "disclosure"
                            visible: cell.isName && root.outline && row.expandable
                            x: Tokens.spacingSm + row.depth * Tokens.activityTreeIndent
                            anchors.verticalCenter: parent.verticalCenter
                            size: Tokens.activityChevronSize
                            name: "chevron-right"
                            color: row.foreground
                            rotation: row.expanded ? 90 : 0
                        }

                        // An app's icon, on its processes and on its header (AM65); a process that belongs to no app, a GPU's
                        // or a kind's header has none, its name in the icon's place aligned with the others (a column of the
                        // same generic icon told nothing: owner report 2026-12-12).
                        Image {
                            id: glyph
                            readonly property bool shown: cell.isName && row.icon !== ""
                            visible: glyph.shown
                            x: Tokens.spacingSm + Tokens.spacingXs + cell.lead
                            anchors.verticalCenter: parent.verticalCenter
                            width: Tokens.activityIconSize
                            height: Tokens.activityIconSize
                            sourceSize.width: Tokens.activityIconSize * 2
                            sourceSize.height: Tokens.activityIconSize * 2
                            source: glyph.shown ? "image://icon/" + row.icon : ""
                            asynchronous: false
                            smooth: true
                        }

                        ElidedText {
                            textFormat: Text.PlainText
                            anchors.left: glyph.shown ? glyph.right : parent.left
                            anchors.leftMargin: cell.isName ? (!glyph.shown ? Tokens.spacingSm + Tokens.spacingXs + cell.lead + (row.group ? 0 : Tokens.activityIconSize + Tokens.spacingXs) : Tokens.spacingXs) : Tokens.spacingSm
                            anchors.right: parent.right
                            anchors.rightMargin: Tokens.spacingSm
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: cell.modelData.numeric ? Text.AlignRight : Text.AlignLeft
                            // AM17: a name is elided in the middle; the other values at their end.
                            elide: cell.isName ? Text.ElideMiddle : Text.ElideRight
                            text: row.cells[cell.index] ?? ""
                            // AM27: a process that does not respond has its name in the destructive colour.
                            color: cell.isName && row.notResponding && !row.emphasized ? Appearance.colors.danger : row.foreground
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                            font.weight: row.group ? Tokens.typographyTitleWeight : Tokens.typographyMenuWeight
                            font.features: cell.modelData.numeric ? {"tnum": 1} : {}
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: mouse => {
                    list.forceActiveFocus();
                    // The context menu acts on the row under the pointer: it is selected first unless it already is (AM50).
                    if (mouse.button === Qt.RightButton) {
                        if (!row.selected && !row.group)
                            root.table.click(row.index, 0);
                        const p = mapToItem(root, mouse.x, mouse.y);
                        root.contextMenuRequested(p.x, p.y, false);
                        return;
                    }
                    // The disclosure triangle (and a little around it) opens or closes the row; elsewhere a click selects.
                    const triangle = Tokens.spacingSm + row.depth * Tokens.activityTreeIndent;
                    if (root.outline && row.expandable && mouse.x >= triangle - Tokens.spacingXs
                        && mouse.x <= triangle + Appearance.symbolSize(Tokens.activityChevronSize) + Tokens.spacingXs) {
                        root.table.toggleExpanded(row.index);
                        return;
                    }
                    root.table.click(row.index, mouse.modifiers);
                }
                onDoubleClicked: mouse => {
                    if (mouse.button === Qt.LeftButton && !row.group)
                        root.rowActivated(row.index);
                }
            }
        }
    }

    ScrollBar {
        id: scrollBar
        flickable: list
        anchors.right: parent.right
        anchors.top: list.top
        anchors.bottom: list.bottom
        anchors.margins: Tokens.spacingXs
    }

    // AM80: what belongs to no app, as the last line of Apps, always in view under the rows: a program without a window that
    // takes the processor is found there (audit of 2026-12-26, A13-07). It opens the processes; no row of the table (nothing
    // acts on it).
    Item {
        id: othersRow
        objectName: "othersRow"

        readonly property var cells: root.table.others || []

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Tokens.activityRowHeight + root.hairline
        visible: othersRow.cells.length > 0
        clip: true
        activeFocusOnTab: true
        Accessible.role: Accessible.Button // button-ok: a row of the table, the sum of what it leaves out
        Accessible.name: {
            const parts = [othersRow.cells[0] ?? ""];
            for (let i = 1; i < othersRow.cells.length; i++) {
                if (othersRow.cells[i] !== "" && root.columns[i])
                    parts.push(root.columns[i].title + " " + othersRow.cells[i]);
            }
            return parts.join(", ");
        }
        Accessible.description: qsTr("Shows all the processes")
        Accessible.onPressAction: root.othersActivated()
        Keys.onSpacePressed: root.othersActivated()
        Keys.onReturnPressed: root.othersActivated()
        Keys.onEnterPressed: root.othersActivated()

        Rectangle {
            width: parent.width
            height: root.hairline
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        SidebarRow {
            anchors.fill: parent
            anchors.topMargin: root.hairline
            anchors.leftMargin: Tokens.spacingXs
            anchors.rightMargin: Tokens.spacingXs
            hovered: othersMouse.containsMouse
        }

        // The line stands between the rows and the window's edge: its ring is inside it, as in a row of Settings (SettingsRow).
        Item {
            anchors.fill: parent
            anchors.topMargin: root.hairline + othersRing.outset
            anchors.bottomMargin: othersRing.outset
            anchors.leftMargin: Tokens.spacingXs + othersRing.outset
            anchors.rightMargin: Tokens.spacingXs + othersRing.outset

            FocusRing {
                id: othersRing
                objectName: "othersRing"
                shapeRadius: 0
                visible: othersRow.activeFocus
            }
        }

        Row {
            y: root.hairline
            x: headerRow.x
            height: Tokens.activityRowHeight

            Repeater {
                model: root.columns

                delegate: Item {
                    id: otherCell

                    required property var modelData
                    required property int index
                    readonly property bool isName: otherCell.modelData.key === "name"

                    width: root.widthOf(otherCell.modelData)
                    height: Tokens.activityRowHeight

                    ElidedText {
                        id: otherText
                        textFormat: Text.PlainText
                        anchors.left: parent.left
                        anchors.leftMargin: otherCell.isName ? Tokens.spacingSm + 2 * Tokens.spacingXs + Tokens.activityIconSize : Tokens.spacingSm
                        anchors.right: otherCell.isName ? undefined : parent.right
                        anchors.rightMargin: Tokens.spacingSm
                        width: otherCell.isName ? Math.min(implicitWidth, parent.width - anchors.leftMargin - Tokens.spacingSm - Appearance.symbolSize(Tokens.activityChevronSize)) : undefined
                        anchors.verticalCenter: parent.verticalCenter
                        horizontalAlignment: otherCell.modelData.numeric ? Text.AlignRight : Text.AlignLeft
                        text: othersRow.cells[otherCell.index] ?? ""
                        color: Appearance.windowSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                        font.features: otherCell.modelData.numeric ? {"tnum": 1} : {}
                    }

                    // It leads somewhere.
                    Icon {
                        visible: otherCell.isName
                        anchors.left: otherText.right
                        anchors.leftMargin: Tokens.spacingXs
                        anchors.verticalCenter: parent.verticalCenter
                        size: Tokens.activityChevronSize
                        name: "chevron-right"
                        color: Appearance.windowSecondary
                    }
                }
            }
        }

        MouseArea {
            id: othersMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.othersActivated()
        }
    }
}
