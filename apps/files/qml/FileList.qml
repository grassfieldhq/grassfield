pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Nav.js" as Nav

// List view: Name, then the folder's columns (files.md F4: tab.listColumns). A click on a header sorts by it (again: reverses), a drag moves
// its column, the edge between two headers sets their widths, a right-click chooses the columns; the keyboard does the same once the
// header has it (headerRow).
FocusScope {
    id: root
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    required property var tab
    required property var model

    // The columns chosen for the folder and, when the list is sorted by something that has none of them, that one in the place of Kind: the
    // order in force can always be read on the list. It is only lent: what is kept for the folder is what was chosen.
    readonly property var shownColumns: Nav.shownListColumns(root.tab.listColumns ?? Nav.defaultListColumns(false), root.tab.sortKey)
    // The columns' names in a string: the rows' cells are made again when the columns change, never for a width.
    readonly property string columnKey: root.shownColumns.map(c => c.id).join(" ")
    readonly property var columnIds: root.columnKey === "" ? [] : root.columnKey.split(" ")
    // Their widths; those of the edge being dragged until it is let go, when they are kept for the folder.
    property var draggedWidths: null
    readonly property var columnWidths: root.draggedWidths ?? root.shownColumns.map(c => c.width > 0 ? c.width : root.defaultWidth(c.id))
    readonly property real otherWidth: root.columnWidths.reduce((sum, w) => sum + w, 0)
    // Name takes what the others leave.
    readonly property real nameWidth: Math.max(Tokens.filesListNameMinWidth, list.width - root.otherWidth)
    // The columns keep their widths: a list narrower than them (a narrow window, the preview pane) scrolls sideways, the
    // header with it.
    readonly property real columnsWidth: root.nameWidth + root.otherWidth

    function defaultWidth(id: string): real {
        return id === "size" ? Tokens.filesListSizeWidth : id === "kind" || id === "tags" || id === "application" || id === "comment" ? Tokens.filesListKindWidth : Tokens.filesListDateWidth;
    }

    // Where column `index` of columnIds starts.
    function columnX(index: int): real {
        let x = root.nameWidth;
        for (let i = 0; i < index && i < root.columnWidths.length; i++)
            x += root.columnWidths[i];
        return x;
    }

    // Folders expanded in place (files.md F4): where the listing has any to expand, every row leaves room for the chevron, and
    // the rows of an expanded folder stand one step further in. A name always keeps half of its column.
    readonly property bool expands: root.model?.expandable === true
    readonly property real expandStep: Tokens.filesChevronSize + Tokens.spacingXs

    function inset(depth: int): real {
        return root.expands ? root.expandStep + Math.min(depth * root.expandStep, root.nameWidth / 2 - root.expandStep) : 0;
    }

    // Right and Left on the rows. Right expands the selected folders, then goes to the first item inside; Left closes them, then
    // goes to the folder that holds the item. True: the key was one of the two and folders expand here.
    function expandKey(key: int, modifiers: int): bool {
        const pressed = modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier);
        if (!root.expands || pressed !== Qt.NoModifier || (key !== Qt.Key_Left && key !== Qt.Key_Right))
            return false;
        const open = key === Qt.Key_Right;
        const current = root.model.currentRow;
        const rows = root.model.selectedRows().filter(r => root.model.isDirAt(r) && root.model.isExpanded(r) !== open);
        if (rows.length > 0) {
            // From the last one up: the rows above keep their place.
            for (const r of rows.sort((a, b) => b - a))
                root.model.setExpanded(r, open);
        } else if (open) {
            if (current >= 0 && root.model.holderRow(current + 1) === current)
                root.model.select(current + 1);
        } else if (current >= 0 && root.model.holderRow(current) >= 0) {
            root.model.select(root.model.holderRow(current));
        }
        return true;
    }

    function columnTitle(id: string): string {
        switch (id) {
        case "name":
            return qsTr("Name");
        case "size":
            return qsTr("Size");
        case "kind":
            return root.trashItself ? qsTr("Was in") : qsTr("Kind");
        case "created":
            return qsTr("Date Created");
        case "opened":
            return qsTr("Date Last Opened");
        case "tags":
            return qsTr("Tags");
        case "application":
            return qsTr("App");
        case "comment":
            return qsTr("Comment");
        }
        // The Trash says when each item went there, and from where (FolderModel, ModifiedRole and KindRole).
        return root.trashItself ? qsTr("Deleted") : qsTr("Date Modified");
    }

    // Scrolls sideways as little as it takes to show header `current` (0: Name): the keyboard's, or a column just added.
    function showColumn(current: int): void {
        const start = current === 0 ? 0 : root.columnX(current - 1);
        const end = root.columnX(current);
        const x = list.contentX - list.originX;
        list.contentX = list.originX + Math.max(0, Math.min(start, Math.max(x, end - list.width)));
    }

    // The columns with new widths: a width equal to the column's own is not kept, so it follows that one.
    function keepWidths(widths: var): void {
        root.tab.setListColumns(root.shownColumns.map((column, i) => {
            if (column.instead !== undefined)
                return column.instead;
            const id = column.id;
            const w = Math.round(widths[i]);
            return w === root.defaultWidth(id) ? {id: id} : {id: id, width: w};
        }));
    }

    // The widths beside Name once the edge at the right of header `edge` (0: Name) has moved by `delta` from `widths`, Name first.
    function edgeWidths(widths: var, edge: int, delta: real): var {
        const mins = [Tokens.filesListNameMinWidth].concat(root.columnIds.map(() => Tokens.filesListColumnMinWidth));
        return Nav.moveListEdge(widths, mins, edge, delta).slice(1);
    }

    // Column `index` made `delta` wider at the expense of Name (the keyboard).
    function widen(index: int, delta: real): void {
        const widths = root.columnWidths.slice();
        widths[index] = Math.max(Tokens.filesListColumnMinWidth, widths[index] + Math.min(delta, root.nameWidth - Tokens.filesListNameMinWidth));
        root.keepWidths(widths);
    }

    // A double-click on an edge: the column at its left, or the first one for Name's edge, takes the width of what it shows.
    function fitColumn(index: int): void {
        let width = headerCells.itemAt(index + 1)?.fitWidth ?? 0;
        for (let i = 0; i < list.count; i++) {
            const row = list.itemAtIndex(i);
            if (row)
                width = Math.max(width, row.cellWidth(index));
        }
        const widths = root.columnWidths.slice();
        widths[index] = Math.max(Tokens.filesListColumnMinWidth, Math.ceil(width));
        root.keepWidths(widths);
    }
    readonly property int pageRows: Math.max(1, Math.floor(list.height / Tokens.filesListRowHeight))
    // The rows have moved up under the toolbar (the window draws the toolbar's hairline then).
    readonly property bool scrolled: list.contentY > list.originY

    // Rubber band (Finder): a drag from the empty space under the rows, or from a row outside its icon and name, selects
    // the rows it covers (with Shift or Cmd, added to the selection there was). Points in list.contentItem coordinates.
    property bool banding: false
    property point bandOrigin
    property point bandEnd
    property var bandBase: []
    // The rows the band covered at the last move: the same rows are not selected again (IconView's bandCells).
    property string bandRows: ""

    function bandPress(item: Item, x: real, y: real, modifiers: int): void {
        root.bandOrigin = item.mapToItem(list.contentItem, x, y);
        root.bandEnd = root.bandOrigin;
        root.bandBase = (modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) ? root.model.selectedUrls() : [];
        root.banding = false;
        root.bandRows = "";
    }

    function bandMove(item: Item, x: real, y: real): void {
        const p = item.mapToItem(list.contentItem, x, y);
        if (!root.banding && Math.abs(p.x - root.bandOrigin.x) + Math.abs(p.y - root.bandOrigin.y) < Tokens.filesDragThreshold)
            return;
        root.banding = true;
        root.bandEnd = p;
        const groups = root.model.groupBy > 0 || root.model.grouped === true ? root.model.groups : [];
        const rows = groups.length > 0 ? Nav.groupedRowsInSpan(root.bandOrigin.y, p.y, Tokens.filesListRowHeight, Tokens.filesListGroupHeight, groups)
                                       : Nav.cellsInRect(0, root.bandOrigin.y, 0, p.y, 1, Tokens.filesListRowHeight, 1, list.count);
        const covered = rows.join(",");
        if (covered !== root.bandRows) {
            root.bandRows = covered;
            const urls = root.bandBase.slice();
            for (let i = 0; i < rows.length; i++)
                urls.push(root.model.urlAt(rows[i]));
            root.model.selectUrls(urls);
        }
        // Scroll while the band reaches past the edges.
        const inList = item.mapToItem(list, x, y);
        if (inList.y > list.height)
            list.contentY = Math.min(list.contentY + Tokens.spacingSm, Math.max(list.originY, list.contentHeight - list.height + list.originY));
        else if (inList.y < 0)
            list.contentY = Math.max(list.originY, list.contentY - Tokens.spacingSm);
    }

    clip: true
    Accessible.role: Accessible.Table
    Accessible.name: qsTr("Files")

    function applyPrefs(): void {
    }

    function focusView(): void {
        list.forceActiveFocus();
    }

    function rowPosition(model: var, row: int): point {
        if (row < 0)
            return root.mapToItem(null, Tokens.spacingLg, headerRow.height + Tokens.spacingLg);
        return list.mapToItem(null, Tokens.spacingLg * 2, (row + 1) * Tokens.filesListRowHeight - list.contentY + list.originY);
    }

    Connections {
        target: root.model
        ignoreUnknownSignals: true
        function onCurrentRowChanged(): void {
            if (root.model.currentRow >= 0)
                list.positionViewAtIndex(root.model.currentRow, ListView.Contain);
        }
        function onExpandFailed(name: string, sentence: string): void {
            root.tab.win.showBanner(qsTr("“%1” can’t be opened here. %2").arg(DisplayName.text(name)).arg(sentence));
        }
        function onRevealRequested(row: int, rename: bool): void {
            list.positionViewAtIndex(row, ListView.Contain);
            if (rename)
                root.tab.startRename(root.model, row);
        }
    }

    // The drag of the selection, shared by all rows, and the listing that scrolls under a drag held at its edge.
    DragSource {
        id: dragSource
        tab: root.tab
    }

    DragScroll {
        view: list
        tab: root.tab
    }

    readonly property bool trashItself: String(root.tab.url) === "trash:/"

    // Header ------------------------------------------------------------------------------------
    // One stop of the Tab key. There, the arrows go from header to header, Space or Return sorts, Shift and the arrows set the
    // column's width, Ctrl and the arrows move it, the Menu key (or Shift+F10) chooses the columns, Down or Escape goes back to the rows.
    FocusScope {
        id: headerRow
        objectName: "listHeader"
        x: list.x - (list.contentX - list.originX)
        width: list.contentWidth
        height: Tokens.filesListHeaderHeight
        activeFocusOnTab: true
        Accessible.role: Accessible.Grouping
        Accessible.name: qsTr("List Columns")

        // The header the keyboard is on (0: Name), and the column a drag moves (-1: none) to the gap `gap`.
        property int current: 0
        property int moving: -1
        property int gap: 0
        readonly property int last: root.columnIds.length
        onLastChanged: headerRow.current = Math.min(headerRow.current, headerRow.last)
        onCurrentChanged: {
            if (headerRow.activeFocus)
                Qt.callLater(root.showColumn, headerRow.current);
        }
        onActiveFocusChanged: {
            if (headerRow.activeFocus && headerKeyFocus.active)
                root.showColumn(headerRow.current);
        }

        function moveCurrent(step: int): void {
            const from = headerRow.current - 1;
            const to = from + step;
            if (from < 0 || to < 0 || to >= headerRow.last)
                return;
            root.tab.setListColumns(Nav.moveListColumn(root.tab.listColumns, from, step > 0 ? to + 1 : to));
            headerRow.current = to + 1;
        }

        function openMenu(): void {
            const p = headerRow.mapToItem(null, headerRow.current === 0 ? 0 : root.columnX(headerRow.current - 1), headerRow.height);
            root.tab.listColumnMenu(p.x, p.y, headerRow, true);
        }

        Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Left || event.key === Qt.Key_Right || event.key === Qt.Key_Space || event.key === Qt.Key_Escape
        Keys.onPressed: event => {
            const step = event.key === Qt.Key_Left ? -1 : event.key === Qt.Key_Right ? 1 : 0;
            const modifiers = event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier);
            event.accepted = true;
            if (step !== 0 && modifiers === Qt.NoModifier)
                headerRow.current = Math.max(0, Math.min(headerRow.last, headerRow.current + step));
            else if (step !== 0 && modifiers === Qt.ShiftModifier && headerRow.current > 0)
                root.widen(headerRow.current - 1, step * Tokens.spacingSm);
            else if (step !== 0 && modifiers === Qt.ControlModifier)
                headerRow.moveCurrent(step);
            else if ((event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && modifiers === Qt.NoModifier)
                root.tab.sortBy(headerCells.itemAt(headerRow.current).sortKey, true);
            else if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && modifiers === Qt.ShiftModifier))
                headerRow.openMenu();
            else if ((event.key === Qt.Key_Down || event.key === Qt.Key_Escape) && modifiers === Qt.NoModifier)
                list.forceActiveFocus();
            else
                event.accepted = false;
        }

        KeyFocus {
            id: headerKeyFocus
        }

        Repeater {
            id: headerCells
            model: ["name"].concat(root.columnIds)

            delegate: Item {
                id: column
                required property string modelData
                required property int index
                readonly property int sortKey: column.index === 0 ? 0 : Nav.listColumnKeys[column.modelData]
                readonly property bool active: root.tab.sortKey === column.sortKey
                readonly property bool keyed: headerKeyFocus.active && headerRow.current === column.index
                // What the title and its arrow need (fitColumn).
                readonly property real fitWidth: title.implicitWidth + arrow.width + 3 * Tokens.spacingSm

                x: column.index === 0 ? 0 : root.columnX(column.index - 1)
                width: column.index === 0 ? root.nameWidth : root.columnWidths[column.index - 1] ?? 0
                height: headerRow.height
                z: column.keyed ? 1 : 0
                opacity: headerRow.moving === column.index - 1 && column.index > 0 ? Tokens.materialDisabledOpacity : 1
                Accessible.role: Accessible.ColumnHeader
                Accessible.name: root.columnTitle(column.modelData)
                Accessible.description: !column.active ? "" : root.tab.sortDescending ? qsTr("Descending") : qsTr("Ascending")
                Accessible.focusable: true
                Accessible.focused: headerRow.activeFocus && headerRow.current === column.index
                Accessible.onPressAction: root.tab.sortBy(column.sortKey, true)

                Rectangle {
                    anchors.fill: parent
                    color: headerMouse.containsMouse && headerRow.moving < 0 ? Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity) : "transparent"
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
                    id: title
                    textFormat: Text.PlainText
                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.spacingSm
                    anchors.right: arrow.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.columnTitle(column.modelData)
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
                    size: Tokens.filesChevronSize
                    color: Appearance.windowSecondary
                    rotation: root.tab.sortDescending ? 0 : 180
                }

                // Inside the header's own edges: the header ends at the window's.
                Item {
                    anchors.fill: parent
                    anchors.margins: ring.outset

                    FocusRing {
                        id: ring
                        visible: column.keyed
                    }
                }

                MouseArea {
                    id: headerMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    preventStealing: true
                    property real pressX: 0
                    property bool moved: false

                    onPressed: mouse => {
                        headerMouse.pressX = mouse.x;
                        headerMouse.moved = false;
                        headerRow.current = column.index;
                        if (mouse.button === Qt.RightButton) {
                            const p = headerMouse.mapToItem(null, mouse.x, mouse.y);
                            root.tab.listColumnMenu(p.x, p.y, list, false);
                        }
                    }
                    onPositionChanged: mouse => {
                        if (!(mouse.buttons & Qt.LeftButton) || (!headerMouse.moved && Math.abs(mouse.x - headerMouse.pressX) < Tokens.filesDragThreshold))
                            return;
                        headerMouse.moved = true;
                        // Name stays the first column.
                        if (column.index === 0)
                            return;
                        headerRow.moving = column.index - 1;
                        headerRow.gap = Nav.listColumnGap(headerMouse.mapToItem(headerRow, mouse.x, 0).x, root.nameWidth, root.columnWidths);
                    }
                    onReleased: {
                        const from = headerRow.moving;
                        headerRow.moving = -1;
                        if (from >= 0 && headerRow.gap !== from && headerRow.gap !== from + 1)
                            root.tab.setListColumns(Nav.moveListColumn(root.tab.listColumns, from, headerRow.gap));
                    }
                    onCanceled: headerRow.moving = -1
                    onClicked: mouse => {
                        if (mouse.button === Qt.LeftButton && !headerMouse.moved)
                            root.tab.sortBy(column.sortKey, true);
                    }
                }
            }
        }

        // The edges between the headers: a drag sets the widths of the columns on both sides, a double-click fits a column to
        // what it shows.
        Repeater {
            model: root.columnIds.length

            delegate: MouseArea {
                id: edge
                required property int index
                objectName: "columnEdge" + edge.index
                property real pressX: 0
                property var startWidths: []

                x: root.columnX(edge.index) - width / 2
                z: 2
                width: Tokens.filesListColumnGrip
                height: headerRow.height
                cursorShape: Qt.SplitHCursor
                preventStealing: true
                Accessible.ignored: true

                onPressed: mouse => {
                    edge.pressX = edge.mapToItem(root, mouse.x, 0).x;
                    edge.startWidths = [root.nameWidth].concat(root.columnWidths);
                }
                onPositionChanged: mouse => root.draggedWidths = root.edgeWidths(edge.startWidths, edge.index, edge.mapToItem(root, mouse.x, 0).x - edge.pressX)
                onReleased: edge.finish()
                onCanceled: edge.finish()
                onDoubleClicked: root.fitColumn(Math.max(0, edge.index - 1))

                function finish(): void {
                    const widths = root.draggedWidths;
                    root.draggedWidths = null;
                    if (widths !== null)
                        root.keepWidths(widths);
                }
            }
        }

        // Where a dragged header will go: the insertion line of the sidebar, upright.
        Rectangle {
            objectName: "columnGap"
            z: 3
            visible: headerRow.moving >= 0
            x: PixelGrid.snap(root.columnX(headerRow.gap) - width / 2, root.pixelRatio)
            y: Tokens.spacingXs
            width: Tokens.filesDropBorder
            height: headerRow.height - 2 * Tokens.spacingXs
            radius: width / 2
            color: Appearance.colors.accent
        }
    }

    Rectangle {
        anchors.top: headerRow.bottom
        width: parent.width
        height: root.hairline
        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    // Background --------------------------------------------------------------------------------
    DropArea {
        anchors.fill: list
        keys: ["text/uri-list"]
        // Recents is a list, not a place (Finder): the drag is refused there and shows it.
        onEntered: event => event.accepted = !root.tab.app.isRecents(root.model.url)
        onDropped: drop => {
            if (drop.hasUrls) {
                root.tab.dropUrls(drop.urls, root.model.url, root.model);
                drop.accept(Qt.CopyAction);
            }
        }
    }

    MouseArea {
        id: background
        anchors.fill: list
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: mouse => {
            list.forceActiveFocus();
            if (mouse.button === Qt.RightButton) {
                const p = mapToItem(null, mouse.x, mouse.y);
                root.tab.contextMenu(root.model, -1, p.x, p.y, false);
                return;
            }
            root.bandPress(background, mouse.x, mouse.y, mouse.modifiers);
            if (root.bandBase.length === 0)
                root.model.clearSelection();
        }
        onPositionChanged: mouse => {
            if (pressed && mouse.buttons === Qt.LeftButton)
                root.bandMove(background, mouse.x, mouse.y);
        }
        onReleased: root.banding = false
        onCanceled: root.banding = false
    }

    ListView {
        id: list
        anchors.top: headerRow.bottom
        anchors.topMargin: root.hairline
        anchors.left: parent.left
        anchors.right: parent.right
        // The overlay scroll bar floats over the rows, no lane of its own (UI audit 2026-11-05 U32); the rows keep
        // their inner padding.
        anchors.bottom: parent.bottom
        model: root.model
        clip: true
        contentWidth: Math.max(list.width, root.columnsWidth)
        flickableDirection: Flickable.AutoFlickIfNeeded
        focus: true
        activeFocusOnTab: true
        keyNavigationEnabled: false
        acceptedButtons: Qt.NoButton
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: root.model ? root.model.currentRow : -1
        cacheBuffer: Tokens.filesListRowHeight * 20
        // Rows scrolled out are kept in a pool and given the rows scrolled in (the row's pooled/reused protocol below).
        reuseItems: true
        Accessible.role: Accessible.Table
        Accessible.name: qsTr("Files")

        Keys.onPressed: event => {
            if (root.expandKey(event.key, event.modifiers))
                event.accepted = true;
            else
                root.tab.handleViewKey(event, root.model, key => Nav.listMove(root.model.currentRow, key, list.count, root.pageRows));
        }

        // View > Group By: a header above each group (no capture of the Finder's grouped list: visual NOT verified).
        section.property: root.model && (root.model.groupBy > 0 || root.model.grouped === true) ? "group" : ""
        section.criteria: ViewSection.FullString
        section.delegate: Item {
            id: groupHeader

            required property string section

            width: list.contentWidth
            height: Tokens.filesListGroupHeight
            Accessible.role: Accessible.Heading
            Accessible.name: groupHeader.section

            ElidedText {
                textFormat: Text.PlainText
                x: Tokens.spacingSm + Tokens.spacingXs
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Tokens.spacingXs
                width: parent.width - 2 * x
                text: groupHeader.section
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyHeadlineSize
                font.variableAxes: Appearance.axes(Tokens.typographyHeadlineSize)
                font.weight: Tokens.typographyTitleWeight
            }

            Rectangle {
                anchors.bottom: parent.bottom
                x: Tokens.spacingXs
                width: parent.width - 2 * x
                height: root.hairline
                color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
            }
        }

        delegate: FocusScope {
            id: row

            required property int index
            required property string name
            required property url url
            required property string iconName
            required property string emblem
            required property string thumbnail
            required property bool canPreview
            required property bool isPicture
            // The columns' texts: a role is read only for a column that is shown.
            required property var model
            required property bool selected
            required property bool isDir
            required property string folderColor
            required property string folderGlyph
            required property bool hidden
            // Cut and not pasted yet (FilesApp, the clipboard): drawn faded like a hidden item until Paste moves it.
            required property bool cut
            // A file the Open or Save panel cannot take (FolderModel.chooser).
            required property bool dimmed
            required property var tagColors

            function cellText(id: string): string {
                switch (id) {
                case "size":
                    return row.model.sizeText ?? "";
                case "kind":
                    return row.model.kind ?? "";
                case "created":
                    return row.model.createdText ?? "";
                case "opened":
                    return row.model.openedText ?? "";
                case "tags":
                    return row.model.tagsText ?? "";
                case "application":
                    return DisplayName.text(row.model.application ?? "");
                case "comment":
                    return DisplayName.text(row.model.comment ?? "");
                }
                return row.model.modifiedText ?? "";
            }

            // What cell `index` needs to show its text whole (fitColumn).
            function cellWidth(index: int): real {
                return (cells.itemAt(index)?.implicitWidth ?? 0) + 2 * Tokens.spacingSm;
            }

            // What Git says of the item ("" nothing).
            readonly property string gitSign: row.model.gitSign ?? ""
            readonly property string gitText: row.model.gitText ?? ""

            readonly property bool renaming: root?.tab?.isRenaming(root.model, row.url) ?? false
            // Folders expanded in place: how deep the row is under them, and whether it is one.
            readonly property int depth: root.expands ? row.model.depth ?? 0 : 0
            readonly property bool expanded: root.expands && row.model.expanded === true
            // The one row rule (SidebarRow, docs/design-system.md section 12.9; UI audit of 2026-12-12, K1): the accent while the
            // window is key, with the focus or not; the inactive selection while it is not.
            // A row being renamed has no plate: its field (the accent's own green over it) and the field's ring would not show.
            readonly property bool emphasized: plate.accented && !row.renaming

            // Reused (reuseItems): in the pool a row is hidden but kept; what it held for its old row ends there, as when it
            // was destroyed: a rename it showed is canceled (a field taken out of the view cancels, RenameField), a band
            // started on it ends, a click's pending collapse is dropped. Taken again, its required properties are the new row's.
            ListView.onReused: request.leavePool()
            ListView.onPooled: {
                request.enterPool();
                if (row.renaming)
                    root.tab.cancelRename();
                mouse.endBand();
                mouse.collapseOnRelease = false;
            }
            readonly property bool pooled: request.pooled
            readonly property PreviewRequest thumbnailRequest: PreviewRequest {
                id: request
                model: root.model
                row: row.index
                url: row.url
                canPreview: row.canPreview && row.isPicture
            }
            readonly property color foreground: row.emphasized ? Appearance.colors.selectionText : Appearance.colors.text
            readonly property color secondary: row.emphasized ? Appearance.colors.selectionText : Appearance.windowSecondary

            width: list.contentWidth
            height: Tokens.filesListRowHeight
            z: row.renaming ? 1 : 0 // the field's ring over the rows beside it
            opacity: row.dimmed ? Tokens.materialDisabledOpacity : row.hidden || row.cut ? Tokens.filesHiddenOpacity : 1
            Accessible.role: Accessible.Row
            Accessible.name: row.gitText === "" ? DisplayName.text(row.name) : qsTr("%1, %2", "an item and what Git says of it").arg(DisplayName.text(row.name)).arg(row.gitText)
            Accessible.description: root.columnIds.map(id => row.cellText(id)).concat(root.columnIds.includes("tags") ? "" : rowDots.names).filter(t => t !== "").join(", ")
            Accessible.selectable: true
            Accessible.selected: row.selected
            // Accessible.expandable and Accessible.expanded are Qt 6.12; bind them only where the attached object has them (Qt 6.11).
            Binding {
                target: row.Accessible
                property: "expandable"
                value: root.expands && row.isDir
                when: "expandable" in row.Accessible
            }
            Binding {
                target: row.Accessible
                property: "expanded"
                value: row.expanded
                when: "expanded" in row.Accessible
            }
            Accessible.onPressAction: root.tab.activate(row.index, root.model, Qt.NoModifier)

            // The stripe of every other row, under the plate.
            Rectangle {
                anchors.fill: plate
                radius: plate.radius
                visible: !row.selected && row.index % 2 === 1
                color: Appearance.withAlpha(Appearance.colors.fill, Tokens.filesStripeOpacity)
            }

            SidebarRow {
                id: plate
                visible: !row.renaming
                anchors.fill: parent
                anchors.leftMargin: Tokens.spacingXs
                anchors.rightMargin: Tokens.spacingXs
                keyLook: root.tab?.besideKeyboard !== true && Appearance.looksKey(plate.Window.window, plate.Window.active)
                selected: row.selected

                // A folder under a drag: the one drop target (design-system 12.19).
                Loader {
                    anchors.fill: parent
                    active: row.isDir
                    sourceComponent: DropRing {
                        active: rowDrop.item?.containsDrag ?? false
                        shapeRadius: plate.radius
                    }
                }
            }

            FileIcon {
                id: icon
                x: Tokens.spacingSm + Tokens.spacingXs + root.inset(row.depth)
                anchors.verticalCenter: parent.verticalCenter
                size: Tokens.filesListIconSize
                overAccent: row.emphasized
                iconName: row.iconName
                thumbnail: row.isPicture ? row.thumbnail : ""
                isDir: row.isDir
                folderColor: row.folderColor
                folderGlyph: row.folderGlyph
                emblem: row.emblem
            }

            ElidedText {
                id: nameText
                textFormat: Text.PlainText
                visible: !row.renaming
                anchors.left: icon.right
                anchors.leftMargin: Tokens.spacingSm
                anchors.verticalCenter: parent.verticalCenter
                width: root.nameWidth - icon.x - icon.width - 2 * Tokens.spacingSm - (rowDots.visible ? rowDots.width + Tokens.spacingSm : 0) - (rowGit.visible ? rowGit.width + Tokens.spacingSm : 0)
                text: DisplayName.text(row.name)
                // Names start at the left edge, also one that starts with a right-to-left letter (Finder; Qt aligns such a
                // text right by itself; integrator nested pass of step 5c, NIT).
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideMiddle
                color: row.foreground
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }

            // The parts few rows need are made for those alone: a row is made for each line in view, and a folder of thousands of files
            // opens as fast as they are.

            // The horizon line under a folder's name: it fills while the spring delay runs, until the folder opens (owner decision Q-53;
            // docs/design-system.md section 12.19); it crosses while an expanded folder takes long to answer. A still line under Reduce
            // Motion.
            Loader {
                readonly property bool springing: row.isDir && root.tab.springWaiting === true && String(root.tab.springTarget) === String(row.url)
                active: springing || (root.expands && row.model.expanding === true)
                x: nameText.x
                y: parent.height - height - Tokens.horizonThickness
                width: nameText.width
                sourceComponent: springing ? springLine : expandLine
            }

            Component {
                id: springLine

                HorizonProgress {
                    objectName: "springLine"
                    waiting: true
                }
            }

            Component {
                id: expandLine

                HorizonProgress {
                    objectName: "expandLine"
                    indeterminate: true
                    visible: lineDelay.passed
                    accessibleName: qsTr("Loading…")

                    Timer {
                        id: lineDelay
                        property bool passed: false
                        interval: Tokens.filesLoadingDelay
                        running: true
                        onTriggered: lineDelay.passed = true
                    }
                }
            }

            // Colour tags right after the name.
            Loader {
                id: rowDots
                active: (row.tagColors?.length ?? row.tagColors?.count ?? 0) > 0
                visible: active && !row.renaming
                x: nameText.x + nameText.paintedWidth + Tokens.spacingSm
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: TagDots {
                    colors: row.tagColors
                    ringColor: row.emphasized ? Appearance.colors.selection : Appearance.windowFill
                }
            }

            // What Git says, at the end of the name's room: the signs of a folder read in one column.
            Loader {
                id: rowGit
                active: row.gitSign !== ""
                visible: active && !row.renaming
                x: root.nameWidth - width - Tokens.spacingSm
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: GitSign {
                    sign: row.gitSign
                    name: row.gitText
                    color: row.secondary
                }
            }

            Loader {
                active: row.renaming
                anchors.left: icon.right
                anchors.leftMargin: Tokens.spacingXs
                anchors.verticalCenter: parent.verticalCenter
                width: root.nameWidth - icon.x - icon.width - Tokens.spacingSm
                height: parent.height - Tokens.spacingXs / 2
                sourceComponent: RenameField {
                    originalName: row.name
                    draft: root.tab.renameDraft ?? ""
                    baseLength: root.tab.app.baseNameLength(row.name, row.isDir)
                    onCommitted: name => root.tab.commitRename(name)
                    onCanceled: root.tab.cancelRename()
                }
            }

            Repeater {
                id: cells
                model: root.columnIds

                delegate: ElidedText {
                    id: cell
                    required property string modelData
                    required property int index
                    objectName: "cell-" + cell.modelData
                    readonly property bool isSize: cell.modelData === "size"

                    textFormat: Text.PlainText
                    x: root.columnX(cell.index) + Tokens.spacingSm
                    width: (root.columnWidths[cell.index] ?? 0) - 2 * Tokens.spacingSm
                    anchors.verticalCenter: row.verticalCenter
                    horizontalAlignment: cell.isSize ? Text.AlignRight : Text.AlignLeft
                    text: row.cellText(cell.modelData)
                    // Tabular figures: a changing number keeps its width and does not move what stands beside it (UI audit of 2026-12-12, T4).
                    font.features: cell.isSize ? {"tnum": 1} : {}
                    color: row.secondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }
            }

            Loader {
                id: rowDrop
                anchors.fill: parent
                active: row.isDir
                sourceComponent: DropArea {
                    enabled: !row.selected
                    keys: ["text/uri-list"]
                    onEntered: root.tab.springHover(row.url)
                    onExited: root.tab.springLeave(row.url)
                    onDropped: event => {
                        if (event.hasUrls) {
                            root.tab.dropUrls(event.urls, row.url, root.model);
                            event.accept(Qt.CopyAction);
                        }
                    }
                }
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                enabled: !row.renaming
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                drag.target: (root.model.isApplications || mouse.bandStart) ? null : dragSource
                drag.threshold: Tokens.filesDragThreshold
                property bool collapseOnRelease: false
                // Pressed outside the icon and the name: a drag draws a rubber band, a click selects the row.
                property bool bandStart: false
                property int pressModifiers: 0

                onPressed: event => {
                    list.forceActiveFocus();
                    if (event.button === Qt.RightButton) {
                        const p = mouse.mapToItem(null, event.x, event.y);
                        root.tab.contextMenu(root.model, row.index, p.x, p.y, false);
                        return;
                    }
                    const mods = event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier);
                    const nameEnd = rowDots.visible ? rowDots.x + rowDots.width : nameText.x + Math.min(nameText.paintedWidth, nameText.width);
                    mouse.bandStart = event.x > nameEnd + Tokens.spacingSm;
                    mouse.onName = !mouse.bandStart;
                    if (mouse.bandStart) {
                        mouse.pressModifiers = mods;
                        root.bandPress(mouse, event.x, event.y, mods);
                        return;
                    }
                    collapseOnRelease = row.selected && mods === 0;
                    if (!row.selected || mods !== 0)
                        root.model.select(row.index, mods, true);
                    dragSource.prepare(root.model, row);
                }
                onPositionChanged: event => {
                    if (mouse.bandStart && pressed && event.buttons === Qt.LeftButton)
                        root.bandMove(mouse, event.x, event.y);
                }
                onReleased: event => {
                    if (mouse.bandStart) {
                        if (!root.banding)
                            root.model.select(row.index, mouse.pressModifiers, true);
                        root.banding = false;
                        mouse.bandStart = false;
                        return;
                    }
                    if (collapseOnRelease && !drag.active)
                        root.model.select(row.index, 0, true);
                    collapseOnRelease = false;
                }
                // A band whose row went away (scrolled far past the cache) or whose press was taken ends there.
                onCanceled: mouse.endBand()
                Component.onDestruction: mouse.endBand()
                function endBand(): void {
                    if (!mouse.bandStart)
                        return;
                    mouse.bandStart = false;
                    root.banding = false;
                }
                // Open with one click (Settings > Mouse): a plain click on the name or the icon that was no drag opens; with Shift or
                // Control, or beside the name, it selects.
                property bool onName: false
                onClicked: event => {
                    if (root.tab.app.openWithOneClick && mouse.onName && event.button === Qt.LeftButton && (event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)) === 0)
                        root.tab.activate(row.index, root.model, event.modifiers);
                }
                onDoubleClicked: event => {
                    if (event.button === Qt.LeftButton && !(root.tab.app.openWithOneClick && mouse.onName))
                        root.tab.activate(row.index, root.model, event.modifiers);
                }
                drag.onActiveChanged: {
                    if (drag.active) {
                        collapseOnRelease = false;
                        dragSource.start(root.model);
                    }
                }
            }

            // A folder's chevron, in a zone from the row's edge to the icon, wider than the chevron. It selects nothing.
            Loader {
                active: root.expands && row.isDir
                x: icon.x - width
                height: parent.height
                sourceComponent: MouseArea {
                    objectName: "disclosureZone"
                    enabled: !row.renaming
                    width: root.expandStep + Tokens.spacingXs
                    height: row.height
                    Accessible.role: Accessible.Button  // button-ok: the disclosure of a row, its chevron
                    Accessible.name: row.expanded ? qsTr("Hide Contents") : qsTr("Show Contents")
                    Accessible.onPressAction: root.model.setExpanded(row.index, !row.expanded)
                    onPressed: list.forceActiveFocus()
                    onClicked: root.model.setExpanded(row.index, !row.expanded)
                    onDoubleClicked: root.model.setExpanded(row.index, !row.expanded)

                    Icon {
                        objectName: "disclosure"
                        anchors.right: parent.right
                        anchors.rightMargin: Tokens.spacingXs
                        anchors.verticalCenter: parent.verticalCenter
                        name: row.expanded ? "chevron-down" : "chevron-right"
                        size: Tokens.filesChevronSize
                        color: row.secondary
                    }
                }
            }
        }
    }

    Rectangle {
        parent: list.contentItem
        z: 1
        visible: root.banding
        x: Math.min(root.bandOrigin.x, root.bandEnd.x)
        y: Math.min(root.bandOrigin.y, root.bandEnd.y)
        width: Math.abs(root.bandEnd.x - root.bandOrigin.x)
        height: Math.abs(root.bandEnd.y - root.bandOrigin.y)
        color: Appearance.withAlpha(Appearance.colors.accent, Tokens.filesRubberBandOpacity)
        border.width: root.hairline
        border.color: Appearance.colors.accent
    }

    ScrollBar {
        id: scrollBar
        flickable: list
        anchors.right: parent.right
        anchors.top: list.top
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.spacingXs
    }

    FolderState {
        objectName: "folderState"
        anchors.fill: list
        visible: list.count === 0 && !!root.model && !root.model.loading
        tab: root.tab
        model: root.model
    }
}
