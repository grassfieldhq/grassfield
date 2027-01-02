pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Nav.js" as Nav

// Column view: one column per folder from the first path segment to the tab's location, each with its
// own KIO listing. Selecting a folder opens it in the next column; selecting a file shows a preview
// column. Left/Right move between columns.
FocusScope {
    id: root
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    required property var tab

    property int activeColumn: -1
    // Set while the column view itself changes the tab location (keeps the focused column).
    property bool internalNav: false
    // Counts the columns made and removed: itemAt() is no property, and the Repeater may make a column after activeColumn
    // names it (the location a panel starts in: the binding stayed null, so the panel read another listing's selection;
    // integrator nested pass of f9a25ce, follow-up 1).
    property int columnsMade: 0
    // An edge is held (PaneEdge).
    property bool sizing: false
    readonly property Item activeItem: {
        // columnsMade is read inside the expression: a bare `void x;` statement may be dropped by the engine and the
        // binding then never re-evaluates (FilesColumns failed on Qt 6.12.1 in CI).
        return root.columnsMade >= 0 && root.activeColumn >= 0 ? columns.itemAt(root.activeColumn) : null;
    }
    readonly property var activeModel: root.activeItem ? (root.activeItem as FileColumn).model : null
    // The listing of the folder the title shows (the last column): where Paste, Move Item Here and New Folder put items, as in
    // the Finder (audit F11), whichever column has the keyboard.
    readonly property var titleModel: {
        const c = root.columnsMade >= 0 && columnsModel.count > 0 ? columns.itemAt(columnsModel.count - 1) as FileColumn : null;
        return c ? c.model : null;
    }
    readonly property var previewInfo: {
        const m = root.activeModel;
        if (!m || root.activeColumn !== columnsModel.count - 1 || m.selectedCount !== 1)
            return null;
        const r = m.selectedRows()[0];
        return m.isDirAt(r) ? null : m.info(r);
    }

    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("Columns")

    // The columns shown (one per folder from the first segment to the location) and the one at `index` (null past the end).
    readonly property int columnCount: columnsModel.count

    function columnAt(index: int): Item {
        return columns.itemAt(index);
    }

    function applyPrefs(): void {
        for (let i = 0; i < columns.count; i++) {
            const c = columns.itemAt(i) as FileColumn;
            if (c && c.model)
                root.tab.applyPrefs(c.model);
        }
    }

    function rowPosition(model: var, row: int): point {
        const c = root.activeItem as FileColumn;
        if (!c)
            return root.mapToItem(null, Tokens.spacingLg, Tokens.spacingLg);
        return c.rowPosition(row);
    }

    function focusView(): void {
        const c = root.activeItem as FileColumn;
        if (c)
            c.focusList();
    }

    // A system drag started from a column (Drag.Automatic runs QDrag::exec in a nested event loop inside that column's
    // mouse handler): the columns stay as they are until it has ended, as the tab keeps the view (BrowserTab.dragView),
    // else a spring-loaded folder could free the column the drag came from under the running drag. The location the drag
    // ends at is shown then.
    property bool dragging: dragSource.running
    property bool syncPending: false

    function syncAfterDrag(): void {
        if (root.dragging || !root.syncPending)
            return;
        root.syncPending = false;
        root.sync();
    }

    // The drag of a column's selection, shared by all columns: that of the column it starts in.
    DragSource {
        id: dragSource
        tab: root.tab
        onEnded: Qt.callLater(root.syncAfterDrag)
    }

    // The columns scroll sideways under a drag held at the end of their strip; each scrolls its own rows (FileColumn).
    DragScroll {
        view: flick
        tab: root.tab
        sideways: true
    }

    // Keep the columns that still match the location, replace the rest.
    function sync(): void {
        if (root.dragging) {
            root.syncPending = true;
            return;
        }
        const urls = root.tab.segments.map(s => String(s.url));
        const current = [];
        for (let i = 0; i < columnsModel.count; i++)
            current.push(columnsModel.get(i).url);
        const keep = Nav.commonPrefix(current, urls);
        if (columnsModel.count > keep)
            columnsModel.remove(keep, columnsModel.count - keep);
        for (let i = keep; i < urls.length; i++)
            columnsModel.append({url: urls[i]});
        // Each column selects the folder shown in the column after it, once listed; the last column has nothing to select. The
        // wish replaces the one before it (FolderModel.expectAlone): a column still listing never brings back the folder it
        // showed before the user chose another one in it (owner report 2026-11-07).
        for (let i = 0; i < columnsModel.count; i++) {
            const c = columns.itemAt(i) as FileColumn;
            if (c && c.model)
                c.model.expectAlone(i + 1 < columnsModel.count ? urls[i + 1] : "");
        }
        if (!root.internalNav)
            root.activeColumn = columnsModel.count - 1;
        root.internalNav = false;
        Qt.callLater(root.scrollToEnd);
        if (root.tab?.besideKeyboard !== true)
            Qt.callLater(root.focusView);
    }

    function scrollToEnd(): void {
        flick.contentX = Math.max(0, flick.contentWidth - flick.width);
    }

    // A user selection in column `index`: folders open in the next column, files truncate to a preview.
    function userSelected(index: int): void {
        const c = columns.itemAt(index) as FileColumn;
        if (!c || !c.model)
            return;
        root.activeColumn = index;
        const m = c.model;
        if (m.selectedCount !== 1) {
            root.internalNav = true;
            root.tab.navigate(c.url, false);
            root.internalNav = false;
            return;
        }
        const r = m.selectedRows()[0];
        root.internalNav = true;
        root.tab.navigate(m.isDirAt(r) ? m.urlAt(r) : c.url, false);
        // A navigation to the shown location changes nothing and runs no sync: the flag must not outlive this call, or the
        // next location set elsewhere (Back, the sidebar, the path bar) would keep a column that is no longer there active,
        // and the next key would act on it (owner report 2026-11-07).
        root.internalNav = false;
    }

    function enterNext(index: int): void {
        const next = columns.itemAt(index + 1) as FileColumn;
        if (!next || !next.model || next.model.count === 0)
            return;
        root.activeColumn = index + 1;
        next.model.select(0, 0);
        root.userSelected(index + 1);
        next.focusList();
    }

    function leavePrevious(index: int): void {
        if (index <= 0)
            return;
        root.activeColumn = index - 1;
        root.userSelected(index - 1);
        (columns.itemAt(index - 1) as FileColumn).focusList();
    }

    Connections {
        target: root.tab
        function onSegmentsChanged(): void {
            root.sync();
        }
    }

    Component.onCompleted: root.sync()

    ListModel {
        id: columnsModel
    }

    Flickable {  // focus-ok: columns of lists, each goes to its own row, and the view to the column
        id: flick
        anchors.fill: parent
        // With the grip of the last column's edge, which is past the column: the pointer could not take it, and its ring was cut.
        contentWidth: strip.width + Tokens.filesPaneEdgeGrip
        contentHeight: height
        // The preview column a file selection opens is scrolled into view, as Finder does: selecting a file keeps the
        // location, so no sync (which scrolls to the end) follows, and in a narrow window the column stayed past the right
        // edge (nested pass of 2026-10-31). The strip widens once its Row has laid the column out.
        // Not while an edge moves: it would run away from the pointer.
        onContentWidthChanged: if (previewColumn.active && !root.sizing) root.scrollToEnd()
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        acceptedButtons: Qt.NoButton
        clip: true

        Row {
            id: strip
            height: flick.height

            Repeater {
                id: columns
                model: columnsModel
                delegate: FileColumn {}
                onItemAdded: root.columnsMade++
                onItemRemoved: root.columnsMade++
            }

            // Preview column for a selected file (View > Show Preview, the column view's own setting): the preview pane on the
            // window's white.
            Loader {
                id: previewColumn
                active: root.previewInfo !== null && root.tab.app.columnPreview
                width: active ? root.tab.paneWidth : 0
                height: strip.height
                sourceComponent: PreviewPane {
                    tab: root.tab
                    model: root.activeModel
                    filled: false
                }

                // At its right, as every column: the strip starts at the left, so it grows that way.
                PaneEdge {
                    objectName: "previewColumnEdge"
                    visible: previewColumn.active
                    x: parent.width - width
                    height: parent.height
                    name: qsTr("Width of the preview")
                    value: root.tab.paneWidth
                    from: Tokens.filesPreviewPaneMinWidth
                    to: root.tab.paneRoom
                    onSizingChanged: root.sizing = sizing
                    onMoved: width => root.tab.draggedPaneWidth = width
                    onChosen: width => root.tab.keepPaneWidth(width)
                    onReset: root.tab.keepPaneWidth(0)
                    onDismissed: root.focusView()
                }
            }
        }
    }

    component FileColumn: FocusScope {
        id: col

        required property int index
        required property string url
        property var model: null
        readonly property bool active: root.activeColumn === col.index

        // The folder's own width (files.md, "Widths"), or the one its edge has while it moves; never wider than the view.
        readonly property real ownWidth: root.tab && root.tab.viewsRevision >= 0 ? root.tab.columnWidthOf(col.url) : 0
        property real draggedWidth: 0

        function keepWidth(width: real): void {
            root.tab.app.setFolderView(col.url, {columnWidth: Math.round(width)});
            col.draggedWidth = 0;
        }

        function neededBy(row: var): real {
            return row ? row.neededWidth : 0;
        }

        // As wide as the names in view.
        function fitWidth(): void {
            let width = Tokens.filesColumnMinWidth;
            for (let i = 0; i < lv.count; i++)
                width = Math.max(width, col.neededBy(lv.itemAtIndex(i)));
            col.keepWidth(Math.min(flick.width, Math.ceil(width)));
        }

        width: Math.max(Tokens.filesColumnMinWidth, Math.min(col.draggedWidth || col.ownWidth, flick.width))
        height: strip.height
        // Its edge lies over the next column.
        z: columnsModel.count - col.index
        Accessible.role: Accessible.List
        Accessible.name: col.model ? col.model.title : ""

        function focusList(): void {
            lv.forceActiveFocus();
        }

        // Rubber band from the column's empty space (Finder): the rows it covers, added to the selection with Shift or
        // Cmd. Points in lv.contentItem coordinates.
        property bool banding: false
        property point bandOrigin
        property point bandEnd
        property var bandBase: []
        // The rows the band covered at the last move: the same rows are not selected again (IconView's bandCells).
        property string bandRows: ""

        function rowPosition(row: int): point {
            return lv.mapToItem(null, Tokens.spacingLg, (Math.max(0, row) + 1) * Tokens.filesColumnRowHeight - lv.contentY + lv.originY);
        }

        Component.onCompleted: {
            col.model = root.tab.createModel(col);
            col.model.url = col.url;
            // The folder of the next column, if any, is selected here once listed.
            if (col.index + 1 < columnsModel.count)
                col.model.expectAlone(columnsModel.get(col.index + 1).url);
        }

        Connections {
            target: col.model
            ignoreUnknownSignals: true
            function onCurrentRowChanged(): void {
                if (col.model.currentRow >= 0)
                    lv.positionViewAtIndex(col.model.currentRow, ListView.Contain);
            }
            function onRevealRequested(row: int, rename: bool): void {
                lv.positionViewAtIndex(row, ListView.Contain);
                if (rename)
                    root.tab.startRename(col.model, row);
            }
        }

        Rectangle {
            anchors.right: parent.right
            width: root.hairline
            height: parent.height
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        DropArea {
            anchors.fill: parent
            keys: ["text/uri-list"]
            onDropped: drop => {
                if (drop.hasUrls) {
                    root.tab.dropUrls(drop.urls, col.url, col.model);
                    drop.accept(Qt.CopyAction);
                }
            }
        }

        DragScroll {
            view: lv
            tab: root.tab
        }

        MouseArea {
            id: colBackground
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            // The band keeps the pointer: the strip of columns would take a sideways drag for its own scroll.
            preventStealing: true
            onPressed: mouse => {
                root.activeColumn = col.index;
                lv.forceActiveFocus();
                if (mouse.button === Qt.RightButton) {
                    const p = mapToItem(null, mouse.x, mouse.y);
                    root.tab.contextMenu(col.model, -1, p.x, p.y, false);
                    return;
                }
                col.bandOrigin = colBackground.mapToItem(lv.contentItem, mouse.x, mouse.y);
                col.bandEnd = col.bandOrigin;
                col.bandBase = (mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) ? col.model.selectedUrls() : [];
                col.banding = false;
                col.bandRows = "";
            }
            onPositionChanged: mouse => {
                if (!pressed || mouse.buttons !== Qt.LeftButton)
                    return;
                const p = colBackground.mapToItem(lv.contentItem, mouse.x, mouse.y);
                if (!col.banding && Math.abs(p.x - col.bandOrigin.x) + Math.abs(p.y - col.bandOrigin.y) < Tokens.filesDragThreshold)
                    return;
                col.banding = true;
                col.bandEnd = p;
                const rows = Nav.cellsInRect(0, col.bandOrigin.y, 0, p.y, 1, Tokens.filesColumnRowHeight, 1, lv.count);
                const covered = rows.join(",");
                if (covered !== col.bandRows) {
                    col.bandRows = covered;
                    const urls = col.bandBase.slice();
                    for (let i = 0; i < rows.length; i++)
                        urls.push(col.model.urlAt(rows[i]));
                    col.model.selectUrls(urls);
                }
                if (mouse.y > lv.y + lv.height)
                    lv.contentY = Math.min(lv.contentY + Tokens.spacingSm, Math.max(lv.originY, lv.contentHeight - lv.height + lv.originY));
                else if (mouse.y < lv.y)
                    lv.contentY = Math.max(lv.originY, lv.contentY - Tokens.spacingSm);
            }
            onReleased: {
                // A band changed the selection: the columns after this one follow it; a plain click keeps them.
                if (col.banding)
                    root.userSelected(col.index);
                col.banding = false;
            }
            onCanceled: col.banding = false
        }

        ListView {
            id: lv
            anchors.fill: parent
            anchors.rightMargin: root.hairline
            anchors.topMargin: Tokens.spacingXs
            model: col.model
            clip: true
            focus: col.active
            activeFocusOnTab: col.active
            keyNavigationEnabled: false
            // The selected row holds the list's focus: a screen reader says it, and each one the arrows reach (R-8.2). The view itself
            // is moved by what moves the selection, never by this.
            currentIndex: col.model ? col.model.currentRow : -1
            highlightFollowsCurrentItem: false
            acceptedButtons: Qt.NoButton
            boundsBehavior: Flickable.StopAtBounds
            // Rows scrolled out are kept in a pool and given the rows scrolled in (the entry's pooled protocol below).
            reuseItems: true
            onActiveFocusChanged: if (activeFocus) root.activeColumn = col.index
            Accessible.role: Accessible.List
            Accessible.name: col.model ? col.model.title : ""

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Right && !(event.modifiers & Qt.ControlModifier)) {
                    root.enterNext(col.index);
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Left && !(event.modifiers & Qt.ControlModifier)) {
                    root.leavePrevious(col.index);
                    event.accepted = true;
                    return;
                }
                const before = col.model.currentRow;
                root.tab.handleViewKey(event, col.model, key => Nav.listMove(col.model.currentRow, key, lv.count, Math.max(1, Math.floor(lv.height / Tokens.filesColumnRowHeight))));
                if (col.model.currentRow !== before)
                    root.userSelected(col.index);
            }

            delegate: FocusScope {
                id: entry

                required property int index
                required property string name
                required property url url
                required property string iconName
                required property string emblem
                required property string thumbnail
                required property bool canPreview
                required property bool isPicture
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

                required property var model
                // What Git says of the item ("" nothing).
                readonly property string gitSign: entry.model.gitSign ?? ""
                readonly property string gitText: entry.model.gitText ?? ""

                readonly property bool renaming: root?.tab?.isRenaming(col.model, entry.url) ?? false
                // The one selection rule (docs/design-system.md section 12.9, SidebarRow; UI audit of 2026-12-12, K1): the accent in
                // the column the keyboard works in while the window is key; the path's folders in the other columns, and every
                // selection of a window in the background, the inactive selection.
                readonly property bool emphasized: entry.selected && !entry.renaming && col.active && root.tab?.besideKeyboard !== true && Appearance.looksKey(entry.Window.window, entry.Window.active)

                // Reused (reuseItems): in the pool a row is hidden but kept; a rename it showed is canceled (a field taken out
                // of the view cancels, RenameField) and a click's pending collapse is dropped. Taken again, its required
                // properties are the new row's.
                ListView.onReused: request.leavePool()
                ListView.onPooled: {
                    request.enterPool();
                    if (entry.renaming)
                        root.tab.cancelRename();
                    entryMouse.collapseOnRelease = false;
                }
                readonly property bool pooled: request.pooled
                readonly property PreviewRequest thumbnailRequest: PreviewRequest {
                    id: request
                    model: col.model
                    row: entry.index
                    url: entry.url
                    canPreview: entry.canPreview && entry.isPicture
                }

                // What the row needs to show its whole name.
                readonly property real neededWidth: entryName.x + entryName.implicitWidth + Tokens.spacingXs + entry.width - (entryGit.visible ? entryGit.x : entryDots.visible ? entryDots.x : chevron.x)

                width: lv.width
                height: Tokens.filesColumnRowHeight
                z: entry.renaming ? 1 : 0 // the field's ring over the rows beside it
                opacity: entry.dimmed ? Tokens.materialDisabledOpacity : entry.hidden || entry.cut ? Tokens.filesHiddenOpacity : 1
                Accessible.role: Accessible.ListItem
                Accessible.name: entry.gitText === "" ? DisplayName.text(entry.name) : qsTr("%1, %2", "an item and what Git says of it").arg(DisplayName.text(entry.name)).arg(entry.gitText)
                Accessible.selectable: true
                Accessible.selected: entry.selected
                Accessible.description: entryDots.names

                Rectangle {
                    id: entryPlate
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.spacingXs
                    anchors.rightMargin: Tokens.spacingXs
                    radius: Tokens.radiusControl
                    visible: entry.selected && !entry.renaming
                    color: entry.emphasized ? Appearance.colors.selection : Appearance.colors.inactiveSelection
                }

                // A folder under a drag: the one drop target (design-system 12.19).
                Item {
                    anchors.fill: entryPlate
                    DropRing {
                        active: entryDrop.containsDrag
                        shapeRadius: Tokens.radiusControl
                    }
                }

                // The spring delay running: the horizon line fills along the bottom of the entry until the folder opens (owner
                // decision Q-53; docs/design-system.md section 12.19); a still line under Reduce Motion.
                HorizonProgress {
                    objectName: "springLine"
                    x: entryPlate.x + entryPlate.radius
                    y: entryPlate.y + entryPlate.height - height - Tokens.horizonThickness
                    width: entryPlate.width - 2 * entryPlate.radius
                    waiting: root.tab.springWaiting === true && String(root.tab.springTarget) === String(entry.url)
                    visible: waiting
                }

                FileIcon {
                    id: entryIcon
                    x: Tokens.spacingSm + Tokens.spacingXs
                    anchors.verticalCenter: parent.verticalCenter
                    size: Tokens.filesListIconSize
                    overAccent: entry.emphasized
                    iconName: entry.iconName
                    thumbnail: entry.isPicture ? entry.thumbnail : ""
                    isDir: entry.isDir
                    folderColor: entry.folderColor
                    folderGlyph: entry.folderGlyph
                    emblem: entry.emblem
                }

                ElidedText {
                    id: entryName
                    textFormat: Text.PlainText
                    visible: !entry.renaming
                    anchors.left: entryIcon.right
                    anchors.leftMargin: Tokens.spacingSm
                    anchors.right: entryGit.visible ? entryGit.left : entryDots.visible ? entryDots.left : chevron.left
                    anchors.rightMargin: Tokens.spacingXs
                    anchors.verticalCenter: parent.verticalCenter
                    text: DisplayName.text(entry.name)
                    // At the left edge, also a name that starts with a right-to-left letter (as in the list view).
                    horizontalAlignment: Text.AlignLeft
                    elide: Text.ElideMiddle
                    color: entry.emphasized ? Appearance.colors.selectionText : Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }

                Loader {
                    active: entry.renaming
                    anchors.left: entryIcon.right
                    anchors.leftMargin: Tokens.spacingXs
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height - Tokens.spacingXs / 2
                    sourceComponent: RenameField {
                        originalName: entry.name
                        draft: root.tab.renameDraft ?? ""
                        baseLength: root.tab.app.baseNameLength(entry.name, entry.isDir)
                        onCommitted: name => root.tab.commitRename(name)
                        onCanceled: root.tab.cancelRename()
                    }
                }

                // Colour tags at the end of the row, before the folder chevron.
                TagDots {
                    id: entryDots
                    visible: !entry.renaming && entryDots.shown.length > 0
                    colors: entry.tagColors
                    anchors.right: chevron.left
                    anchors.rightMargin: Tokens.spacingXs
                    anchors.verticalCenter: parent.verticalCenter
                    ringColor: entry.emphasized ? Appearance.colors.selection : Appearance.windowFill
                }

                // What Git says, before them.
                Loader {
                    id: entryGit
                    active: entry.gitSign !== ""
                    visible: active && !entry.renaming
                    anchors.right: entryDots.visible ? entryDots.left : chevron.left
                    anchors.rightMargin: Tokens.spacingXs
                    anchors.verticalCenter: parent.verticalCenter
                    sourceComponent: GitSign {
                        sign: entry.gitSign
                        name: entry.gitText
                        color: entry.emphasized ? Appearance.colors.selectionText : Appearance.windowSecondary
                    }
                }

                Icon {
                    id: chevron
                    visible: entry.isDir
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    name: "chevron-right"
                    size: Tokens.filesChevronSize
                    color: entry.emphasized ? Appearance.colors.selectionText : Appearance.windowSecondary
                }

                DropArea {
                    id: entryDrop
                    anchors.fill: parent
                    enabled: entry.isDir && !entry.selected
                    keys: ["text/uri-list"]
                    onEntered: root.tab.springHover(entry.url)
                    onExited: root.tab.springLeave(entry.url)
                    onDropped: event => {
                        if (event.hasUrls) {
                            root.tab.dropUrls(event.urls, entry.url, col.model);
                            event.accept(Qt.CopyAction);
                        }
                    }
                }

                MouseArea {
                    id: entryMouse
                    anchors.fill: parent
                    enabled: !entry.renaming
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    drag.target: col.model && col.model.isApplications ? null : dragSource
                    drag.threshold: Tokens.filesDragThreshold
                    // Pressed on a row of a selection of several: the selection stays for a drag, a click without one
                    // selects the row at the release (Finder).
                    property bool collapseOnRelease: false
                    onPressed: event => {
                        root.activeColumn = col.index;
                        lv.forceActiveFocus();
                        if (event.button === Qt.RightButton) {
                            // A right click selects the row as a click does, and the columns after it follow: the menu's
                            // item and the next column agree (the next column kept the folder selected before, and a Right
                            // arrow then went back to it).
                            const p = mapToItem(null, event.x, event.y);
                            if (entry.selected) {
                                root.tab.contextMenu(col.model, entry.index, p.x, p.y, false);
                                return;
                            }
                            col.model.select(entry.index, 0, true);
                            root.userSelected(col.index);
                            // After the columns' own focus call (sync), so that the menu keeps the keyboard.
                            // The item is kept by its URL: rows listed above it meanwhile shift its row, and the menu
                            // would select and act on another file.
                            const model = col.model;
                            const url = model.urlAt(entry.index);
                            Qt.callLater(() => {
                                const row = model.rowForUrl(url);
                                if (row >= 0)
                                    root.tab.contextMenu(model, row, p.x, p.y, false);
                            });
                            return;
                        }
                        const mods = event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier);
                        if (entry.selected && mods === 0 && col.model.selectedCount > 1) {
                            entryMouse.collapseOnRelease = true;
                            dragSource.prepare(col.model, entry);
                            return;
                        }
                        col.model.select(entry.index, mods, true);
                        root.userSelected(col.index);
                        dragSource.prepare(col.model, entry);
                    }
                    onReleased: {
                        if (entryMouse.collapseOnRelease && !entryMouse.drag.active) {
                            col.model.select(entry.index, 0, true);
                            root.userSelected(col.index);
                        }
                        entryMouse.collapseOnRelease = false;
                    }
                    onCanceled: entryMouse.collapseOnRelease = false
                    drag.onActiveChanged: {
                        if (entryMouse.drag.active) {
                            entryMouse.collapseOnRelease = false;
                            dragSource.start(col.model);
                        }
                    }
                    // Open with one click (Settings > Mouse): a file opens; a folder shows its column at the first click as always.
                    onClicked: event => {
                        if (root.tab.app.openWithOneClick && !entry.isDir && event.button === Qt.LeftButton && (event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)) === 0)
                            root.tab.activate(entry.index, col.model, event.modifiers);
                    }
                    onDoubleClicked: event => {
                        if (root.tab.app.openWithOneClick && !entry.isDir)
                            return;
                        if (event.button === Qt.LeftButton && Nav.columnDoubleClickOpens(entry.isDir, (event.modifiers & Qt.ControlModifier) !== 0))
                            root.tab.activate(entry.index, col.model, event.modifiers);
                    }
                }
            }
        }

        Rectangle {
            parent: lv.contentItem
            z: 1
            visible: col.banding
            x: Math.min(col.bandOrigin.x, col.bandEnd.x)
            y: Math.min(col.bandOrigin.y, col.bandEnd.y)
            width: Math.abs(col.bandEnd.x - col.bandOrigin.x)
            height: Math.abs(col.bandEnd.y - col.bandOrigin.y)
            color: Appearance.withAlpha(Appearance.colors.accent, Tokens.filesRubberBandOpacity)
            border.width: root.hairline
            border.color: Appearance.colors.accent
        }

        ScrollBar {
            flickable: lv
            anchors.right: parent.right
            anchors.rightMargin: root.hairline
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.spacingXs
        }

        // A column still listing (UI audit 2026-11-05 U33): the shared spinner over "Loading…" once it has shown nothing for
        // files.loadingDelay, as the other views' note (BrowserTab's loadingNote).
        Item {
            id: colLoading
            readonly property bool waiting: col.model !== null && col.model.loading && lv.count === 0
            property bool delayed: false

            anchors.fill: lv
            visible: colLoading.waiting && colLoading.delayed
            onWaitingChanged: if (!colLoading.waiting)
                colLoading.delayed = false

            Timer {
                interval: Tokens.filesLoadingDelay
                running: colLoading.waiting && !colLoading.delayed
                onTriggered: colLoading.delayed = true
            }

            // The shared StateMessage, busy (UI audit of 2026-12-12, K8).
            StateMessage {
                anchors.fill: parent
                busy: colLoading.visible
                text: col.model && col.model.isSearch ? qsTr("Searching…") : qsTr("Loading…")
            }
        }

        // Its edge is a stop of Tab in the column the keyboard works in.
        PaneEdge {
            objectName: "columnEdge"
            x: col.width
            height: col.height
            activeFocusOnTab: col.active
            name: qsTr("Width of the column %1").arg(DisplayName.text(col.model ? col.model.title : ""))
            value: col.width
            from: Tokens.filesColumnMinWidth
            to: flick.width
            onSizingChanged: root.sizing = sizing
            onMoved: width => col.draggedWidth = width
            onChosen: width => col.keepWidth(width)
            onReset: col.fitWidth()
            onDismissed: col.focusList()
            // With its grip, its ring is in the view.
            onActiveFocusChanged: {
                const end = col.x + col.width + Tokens.filesPaneEdgeGrip;
                if (activeFocus && end > flick.contentX + flick.width)
                    flick.contentX = end - flick.width;
            }
        }

        // A column that could not be listed says why, centred in it, in the views' shared state form (FolderState, U33).
        FolderState {
            objectName: "columnState"
            anchors.fill: lv
            visible: lv.count === 0 && col.model !== null && !col.model.loading && col.model.error !== ""
            model: col.model
            keyboard: root.tab
        }
    }
}
