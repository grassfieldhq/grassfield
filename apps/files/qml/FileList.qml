pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "IconSource.js" as IconSource
import "Nav.js" as Nav

// List view: Name, Date Modified, Size and Kind columns; clicking a header sorts by it (again: reverses).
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

    readonly property real nameWidth: Math.max(Tokens.filesListNameMinWidth, list.width - Tokens.filesListDateWidth - Tokens.filesListSizeWidth - Tokens.filesListKindWidth)
    // The columns keep their widths: a list narrower than them (a narrow window, the preview pane) scrolls sideways, the
    // header with it.
    readonly property real columnsWidth: root.nameWidth + Tokens.filesListDateWidth + Tokens.filesListSizeWidth + Tokens.filesListKindWidth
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

    // The last column says the kind or, when the list is sorted by something that has no column of its own, that: the order in force can
    // always be read on the list.
    readonly property var lastTitles: ({1: qsTr("Kind"), 4: qsTr("Created"), 5: qsTr("Last Opened"), 6: qsTr("Tags"), 7: qsTr("Application")})
    readonly property int lastKey: root.tab.sortKey > 1 && root.lastTitles[root.tab.sortKey] !== undefined ? root.tab.sortKey : 1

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
        function onRevealRequested(row: int, rename: bool): void {
            list.positionViewAtIndex(row, ListView.Contain);
            if (rename)
                root.tab.startRename(root.model, row);
        }
    }

    Item {
        id: dragProxy
        visible: false
        width: Tokens.filesListIconSize
        height: Tokens.filesListIconSize
        Drag.dragType: Drag.Automatic
        // No link: Wayland drag and drop has none (a drop proposing it is refused); Files makes an alias itself
        // for Option-Cmd (FilesApp.drop).
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
        Drag.proposedAction: Qt.MoveAction
        Drag.onDragFinished: dropAction => {
            dragProxy.Drag.active = false;
            root.tab.dragFinished(dropAction);
        }
    }

    readonly property bool trashItself: String(root.tab.url) === "trash:/"

    // Header ------------------------------------------------------------------------------------
    Row {
        id: headerRow
        x: list.x - (list.contentX - list.originX)
        width: list.contentWidth
        height: Tokens.filesListHeaderHeight

        Repeater {
            model: [
                {key: 0, title: qsTr("Name")},
                // The Trash says when and from where (FolderModel, ModifiedRole and KindRole).
                {key: 2, title: root.trashItself ? qsTr("Deleted") : qsTr("Date Modified")},
                {key: 3, title: qsTr("Size")},
                {key: root.lastKey, title: root.trashItself && root.lastKey === 1 ? qsTr("Was in") : root.lastTitles[root.lastKey]}
            ]

            delegate: Item {
                id: column
                required property var modelData
                readonly property bool active: root.tab.sortKey === column.modelData.key

                width: column.modelData.key === 0 ? root.nameWidth : column.modelData.key === 2 ? Tokens.filesListDateWidth : column.modelData.key === 3 ? Tokens.filesListSizeWidth : Tokens.filesListKindWidth
                height: headerRow.height
                activeFocusOnTab: false
                Accessible.role: Accessible.ColumnHeader
                Accessible.name: column.modelData.title
                Accessible.onPressAction: root.tab.sortBy(column.modelData.key, true)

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
                    visible: column.modelData.key !== 0
                    width: root.hairline
                    height: parent.height - Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                }

                ElidedText {
                    textFormat: Text.PlainText
                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.spacingSm
                    anchors.right: arrow.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: column.modelData.title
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

                MouseArea {
                    id: headerMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.tab.sortBy(column.modelData.key, true)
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

        Keys.onPressed: event => root.tab.handleViewKey(event, root.model, key => Nav.listMove(root.model.currentRow, key, list.count, root.pageRows))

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
                font.pixelSize: Tokens.typographyBodySize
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
            required property string modifiedText
            required property string sizeText
            required property string kind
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

            readonly property bool renaming: root.tab.isRenaming(root.model, row.url)
            // The one row rule (SidebarRow, docs/design-system.md section 12.9; UI audit of 2026-12-12, K1): the accent while the
            // window is key, with the focus or not; the inactive selection while it is not.
            // A row being renamed has no plate: its field (the accent's own green over it) and the field's ring would not show.
            readonly property bool emphasized: plate.accented && !row.renaming

            // Reused (reuseItems): in the pool a row is hidden but kept; what it held for its old row ends there, as when it
            // was destroyed: a rename it showed is canceled (a field taken out of the view cancels, RenameField), a band
            // started on it ends, a click's pending collapse is dropped. Taken again, its required properties are the new row's.
            ListView.onPooled: {
                if (row.renaming)
                    root.tab.cancelRename();
                mouse.endBand();
                mouse.collapseOnRelease = false;
            }
            readonly property color foreground: row.emphasized ? Appearance.colors.selectionText : Appearance.colors.text
            readonly property color secondary: row.emphasized ? Appearance.colors.selectionText : Appearance.windowSecondary

            width: list.contentWidth
            height: Tokens.filesListRowHeight
            z: row.renaming ? 1 : 0 // the field's ring over the rows beside it
            opacity: row.dimmed ? Tokens.materialDisabledOpacity : row.hidden || row.cut ? Tokens.filesHiddenOpacity : 1
            Accessible.role: Accessible.Row
            Accessible.name: DisplayName.text(row.name)
            Accessible.description: [row.modifiedText, row.sizeText, row.kind, rowDots.names].filter(t => t !== "").join(", ")
            Accessible.selectable: true
            Accessible.selected: row.selected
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
                selected: row.selected

                // A folder under a drag: the one drop target (design-system 12.19).
                DropRing {
                    active: rowDrop.containsDrag
                    shapeRadius: plate.radius
                }
            }

            FileIcon {
                id: icon
                x: Tokens.spacingSm + Tokens.spacingXs
                anchors.verticalCenter: parent.verticalCenter
                size: Tokens.filesListIconSize
                overAccent: row.emphasized
                iconName: row.iconName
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
                width: root.nameWidth - icon.x - icon.width - 2 * Tokens.spacingSm - (rowDots.visible ? rowDots.width + Tokens.spacingSm : 0)
                text: DisplayName.text(row.name)
                // Names start at the left edge, also one that starts with a right-to-left letter (Finder; Qt aligns such a
                // text right by itself; integrator nested pass of step 5c, NIT).
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideMiddle
                color: row.foreground
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }

            // The spring delay running: the horizon line fills under the folder's name until it opens (owner decision Q-53;
            // docs/design-system.md section 12.19); a still line under Reduce Motion.
            HorizonProgress {
                objectName: "springLine"
                x: nameText.x
                y: parent.height - height - Tokens.horizonThickness
                width: nameText.width
                waiting: root.tab.springWaiting === true && String(root.tab.springTarget) === String(row.url)
                visible: waiting
            }

            // Colour tags right after the name.
            TagDots {
                id: rowDots
                visible: !row.renaming && rowDots.shown.length > 0
                colors: row.tagColors
                x: nameText.x + nameText.paintedWidth + Tokens.spacingSm
                anchors.verticalCenter: parent.verticalCenter
                ringColor: row.emphasized ? Appearance.colors.selection : Appearance.windowFill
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

            ElidedText {
                textFormat: Text.PlainText
                x: root.nameWidth + Tokens.spacingSm
                width: Tokens.filesListDateWidth - 2 * Tokens.spacingSm
                anchors.verticalCenter: parent.verticalCenter
                text: row.modifiedText
                color: row.secondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }

            ElidedText {
                textFormat: Text.PlainText
                x: root.nameWidth + Tokens.filesListDateWidth + Tokens.spacingSm
                width: Tokens.filesListSizeWidth - 2 * Tokens.spacingSm
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                text: row.sizeText
                // Tabular figures: a changing number keeps its width and does not move what stands beside it (UI audit of 2026-12-12, T4).
                font.features: {"tnum": 1}
                color: row.secondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }

            ElidedText {
                textFormat: Text.PlainText
                x: root.nameWidth + Tokens.filesListDateWidth + Tokens.filesListSizeWidth + Tokens.spacingSm
                width: Tokens.filesListKindWidth - 2 * Tokens.spacingSm
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    if (root.lastKey === 1)
                        return row.kind;
                    void row.tagColors; // read again with the item's tags
                    return DisplayName.text(root.model.sortTextAt(row.index, root.lastKey));
                }
                color: row.secondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }

            DropArea {
                id: rowDrop
                anchors.fill: parent
                enabled: row.isDir && !row.selected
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

            MouseArea {
                id: mouse
                anchors.fill: parent
                enabled: !row.renaming
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                drag.target: (root.model.isApplications || mouse.bandStart) ? null : dragProxy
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
                        dragProxy.Drag.mimeData = root.tab.app.dragData(root.model.selectedUrls());
                        dragProxy.Drag.imageSource = IconSource.url(row.iconName);
                        root.tab.dragStarted();
                        dragProxy.Drag.active = true;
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
