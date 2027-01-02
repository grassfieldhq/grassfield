pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import "Model.js" as Model

// Apps overlay: ONE transparent full-screen layer-shell window (a click outside the panel closes it), on the controller's screen,
// holding the Apps panel (cahier des charges section 6.9; docs/design-system.md section 12.15): one Mist overlay (R-5.2.1) with,
// inside it, the heading "Apps" and the search field on one row, the category chips and the scrolling grid. Keyboard
// exclusive while open; typing goes to the field at once. The compositor blurs the region of `frame` (never faked).
//
// One window for every display (it was one per display, each with its own grid, its own warmed cell pool and its own copy of
// every change of the list at each keystroke): the window moves to the display Apps opens on. It is unmapped whenever Apps is
// closed, so the move costs nothing more than the mapping every opening does.
Scope {
    id: root

    required property var controller

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        // The display Apps is on (the controller's), else the first one until it has chosen.
        readonly property ShellScreen modelData: Screens.list.find(s => s.name === root.controller.screenName) ?? (Screens.list.length > 0 ? Screens.list[0] : null)

        readonly property bool shown: root.controller.open && root.controller.screenName === (modelData ? modelData.name : "")
        // 0 = hidden, 1 = fully shown: the panel clears as it rises launcher.openRise into place (R-7.1, R-7.7); Reduce Motion: it
        // only fades, in at most motion.reducedMax (R-7.3). While a pinch drives Apps, the fingers' progress
        // (AppsController.gesture, CIO-01).
        property real progress: shown && root.controller.gesture.progress >= 0 ? root.controller.gesture.progress : (shown ? 1 : 0)

        screen: modelData
        // Never unmapped in the same turn that drops the keyboard (also with Reduce Motion, where the fade is instant):
        // a layer destroyed while Exclusive leaves the compositor with no keyboard focus.
        visible: release.mapped || progress > 0.001
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "grassfield-apps"
        // qmllint disable missing-type
        // The whole surface takes input while shown; nothing once it closed: it stays mapped for the fade and the keyboard
        // release, and a click then belongs to the window under it (never to a tile that is fading out).
        mask: shown ? null : passThrough
        // The blur from the middle of the panel's fade (win.progress), in and out (owner decision Q-47; UI audit of 2026-12-12, C3).
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && Appearance.blurShown(win.progress) ? blur : null
        // qmllint enable missing-type

        Region {
            id: blur
            item: frame
            radius: Tokens.radiusPanel

            // Only while a menu is open: a Loader keeps its last size once it unloads.
            Region {
                item: root.controller.menuKey !== "" ? menuLoader : null
                radius: Tokens.radiusMenu
            }
        }

        // Where the open menu hangs, in the window.
        property point menuAt: Qt.point(0, 0)

        // The menu of an item: at the pointer, or under the item for the keyboard; the View menu under its button.
        function openMenu(key: string, item: Item, x: real, y: real): void {
            const p = item.mapToItem(win.contentItem, x, y);
            win.menuAt = Qt.point(p.x, p.y);
            root.controller.openMenu(key);
        }

        function openViewMenu(): void {
            win.openMenu(root.controller.viewChip, viewButton, viewButton.width, viewButton.height + Tokens.spacingXs);
        }

        function openSelectedMenu(): void {
            const c = root.controller;
            if (c.selected < 0 || c.selected >= c.items.length)
                return;
            grid.positionViewAtIndex(c.selected, GridView.Contain);
            const cell = grid.itemAtIndex(c.selected) as AppsCell;
            if (cell)
                win.openMenu(c.items[c.selected].id, cell, cell.width / 2, cell.iconTop + cell.iconSize);
        }

        Region {
            id: passThrough
        }

        // The screen zoom follows the keyboard here.
        ZoomFollow {
            screen: win.modelData
        }

        KeyboardRelease {
            id: release
            shown: win.shown
        }

        // Closed but still mapped (the fade, the hold): a press the compositor delivered before the empty mask landed (late
        // whenever the GUI thread was busy) is swallowed here, never launching the tile under it.
        MouseArea {
            anchors.fill: parent
            z: 1000
            visible: !win.shown
            acceptedButtons: Qt.AllButtons
        }

        // The way in and out (docs/design-system.md section 8, lot D): motion.normal, on the curve of an element arriving on the
        // way in and of one leaving on the way out (the target is 0 only when Apps closes); the window stays mapped and takes no
        // input through the exit, and opened again meanwhile the panel comes back from where it is. Each step of a pinch is drawn
        // as it comes; the rest of the way animates from there. The compositor adds no fade (windows.lua, gf-panels-no-anim).
        Behavior on progress {
            id: progressMotion

            NumberAnimation {
                duration: root.controller.gesture.active ? 0 : Appearance.duration(Tokens.motionNormal)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: progressMotion.targetValue > 0 ? Tokens.motionCurveEnter : Tokens.motionCurveExit
            }
        }

        // The panel stands and has been drawn: the time to fill the cell pool (the first query would pay for it otherwise), never
        // between the request and its first frame. The window is built by that request (ADR-0056 amendment 2), so there is no idle
        // time before it.
        readonly property bool settled: shown && progress === 1 && firstFrame.done
        onSettledChanged: {
            if (settled)
                grid.warmPool();
        }

        onShownChanged: {
            if (shown) {
                field.text = "";
                grid.toBeginning();
                host.focusZone("search");
                // The field takes the focus as Apps opens, for typing at once: the caret marks it, and its ring waits for a key
                // that moves the focus (R-8.3; ADR-0039 step 8: a surface that gives an item the focus when it opens).
                fieldFocus.pointer = true;
                host.updateView();
            } else {
                firstFrame.done = false;
            }
        }

        // Logs IPC call -> first rendered frame once per opening (P3).
        Connections {
            id: firstFrame

            // Drawn since Apps opened.
            property bool done: false

            target: win.shown ? frame.Window.window : null

            function onFrameSwapped(): void {
                if (done)
                    return;
                done = true;
                console.info("grassfield-shell: apps open->visible", Date.now() - root.controller.openStartMs, "ms,", root.controller.items.length, "items");
            }
        }

        // Logs query change -> next rendered frame when a keystroke takes more than three frames.
        Connections {
            target: win.shown && root.controller.pendingSearchMs.length > 0 ? frame.Window.window : null

            // Each keystroke is timed from its own query change to the frame that shows it.
            function onFrameSwapped(): void {
                const now = Date.now();
                const pending = root.controller.pendingSearchMs;
                root.controller.pendingSearchMs = [];
                for (const start of pending) {
                    if (root.controller.trace || now - start > 50)
                        console.info("grassfield-shell: apps search->frame", now - start, "ms,", root.controller.items.length, "items");
                }
            }
        }

        // The field follows the controller's query (a chip click clears it).
        Connections {
            target: win.shown ? root.controller : null

            function onQueryChanged(): void {
                if (field.text !== root.controller.query)
                    field.text = root.controller.query;
            }

            function onItemsChanged(): void {
                if (!root.controller.listRefresh)
                    grid.positionViewAtBeginning();
                host.updateView();
            }

            function onSelectedChanged(): void {
                const at = root.controller.selected;
                // The first row with the room above it, as the panel opens.
                if (at >= 0 && at < root.controller.grid.cols)
                    grid.toBeginning();
                else if (at >= 0)
                    grid.positionViewAtIndex(at, GridView.Contain);
            }

            function onLevelShown(): void {
                grid.toBeginning();
            }

            // A folder just made, or renamed from its menu: its name is there to be typed over.
            function onNameFolder(): void {
                Qt.callLater(() => {
                    nameField.forceActiveFocus(Qt.OtherFocusReason);
                    nameField.selectAll();
                });
            }

            function onMenuKeyChanged(): void {
                // The keyboard goes back where it was as the menu closes.
                if (root.controller.menuKey === "" && !nameField.activeFocus)
                    host.focusZone(root.controller.zone);
            }
        }

        Item {
            id: host

            readonly property var c: root.controller
            readonly property var zones: ["search", "chips", "grid"]

            anchors.fill: parent

            // Moves the keyboard focus to a zone (the controller records it).
            function focusZone(z: string): void {
                c.setZone(z);
                if (z === "search")
                    field.forceActiveFocus();
                else if (z === "elsewhere")
                    storeButton.visible ? storeButton.forceActiveFocus(Qt.TabFocusReason) : webButton.forceActiveFocus(Qt.TabFocusReason);
                else
                    keys.forceActiveFocus();
            }

            // Tab order: search, chips, grid (while it is empty, the two ways on of a search that found nothing).
            function cycleZone(dir: int): void {
                const order = c.items.length > 0 ? zones : c.searching ? ["search", "chips", "elsewhere"] : ["search", "chips"];
                const i = Math.max(0, order.indexOf(c.zone));
                focusZone(order[(i + dir + order.length) % order.length]);
            }

            // Publishes the first and last item whose row is in the view (IPC status, tests).
            function updateView(): void {
                if (!win.shown)
                    return;
                const n = c.items.length;
                if (n === 0) {
                    c.viewFirst = -1;
                    c.viewLast = -1;
                    return;
                }
                const cols = c.grid.cols;
                const cellH = c.grid.cellH;
                c.viewFirst = Math.min(n - 1, Math.floor(Math.max(0, grid.contentY) / cellH) * cols);
                c.viewLast = Math.min(n - 1, (Math.floor((Math.max(0, grid.contentY) + grid.height - 1) / cellH) + 1) * cols - 1);
            }

            // Return or Space on the ringed stop of the row under the heading.
            function pressChip(): void {
                if (c.chipFocus === c.viewChip)
                    win.openViewMenu();
                else if (c.chipFocus === "back")
                    c.leaveFolder();
                else if (c.chipFocus === "name")
                    c.nameFolder();
                else
                    c.selectCategory(c.chipFocus);
            }

            function handleKey(event: var, inField: bool): void {
                event.accepted = true;
                const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
                // The selected item's menu, and its place in the person's order (A13).
                if (Model.opensMenuByKey({key: event.key, shift: shift, zone: c.zone, editing: c.editing, selected: c.selected, count: c.items.length, menuKey: Qt.Key_Menu, f10Key: Qt.Key_F10})) {
                    win.openSelectedMenu();
                    return;
                }
                if (c.zone === "grid" && (event.modifiers & Qt.ControlModifier) && c.selected >= 0 && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Home].indexOf(event.key) >= 0) {
                    c.place(c.items[c.selected].id, event.key === Qt.Key_Home ? 0 : c.selected + (event.key === Qt.Key_Left ? -1 : 1));
                    return;
                }
                const pageRows = Model.visibleRows(grid.height, c.grid.cellH);
                switch (event.key) {
                case Qt.Key_Alt:
                    // Alt starts the delete mode, as a press held on an icon does (ADR-0046); again, or Esc, ends it.
                    if (c.editing)
                        c.stopEditing();
                    else
                        c.startEditing();
                    return;
                case Qt.Key_Escape:
                    // In the field, SearchField clears a query first (its own Esc): this one ends the delete mode, then closes.
                    if (c.editing) {
                        c.stopEditing();
                        return;
                    }
                    if (field.text !== "")
                        field.text = "";
                    else if (c.folderId !== "")
                        c.leaveFolder();
                    else
                        c.hide();
                    return;
                case Qt.Key_Tab:
                case Qt.Key_Backtab:
                    // Some injectors (wtype) deliver Shift+Tab as Tab with Shift held.
                    cycleZone(event.key === Qt.Key_Backtab || shift ? -1 : 1);
                    return;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    if (c.zone === "chips")
                        pressChip();
                    else
                        c.activateSelected();
                    return;
                case Qt.Key_Space:
                    if (c.zone === "chips") {
                        pressChip();
                        return;
                    }
                    break;
                case Qt.Key_Left:
                case Qt.Key_Right:
                case Qt.Key_Home:
                case Qt.Key_End:
                    if (c.zone === "search") {
                        // The field handles its own caret; with no text there is nothing to move.
                        event.accepted = field.text === "";
                        return;
                    }
                    if (c.zone === "chips") {
                        if (event.key === Qt.Key_Left)
                            c.moveChip(-1);
                        else if (event.key === Qt.Key_Right)
                            c.moveChip(1);
                        else
                            c.moveChip(event.key === Qt.Key_Home ? -c.chipStops.length : c.chipStops.length);
                        return;
                    }
                    c.move(event.key === Qt.Key_Left ? "left" : (event.key === Qt.Key_Right ? "right" : (event.key === Qt.Key_Home ? "home" : "end")), pageRows);
                    return;
                case Qt.Key_Up:
                case Qt.Key_Down:
                case Qt.Key_PageUp:
                case Qt.Key_PageDown: {
                    const down = event.key === Qt.Key_Down || event.key === Qt.Key_PageDown;
                    if (c.zone === "search") {
                        if (down && c.items.length > 0)
                            focusZone("grid");
                        return;
                    }
                    if (c.zone === "chips") {
                        if (down) {
                            if (c.items.length > 0)
                                focusZone("grid");
                        } else {
                            focusZone("search");
                        }
                        return;
                    }
                    const key = event.key === Qt.Key_Up ? "up" : (event.key === Qt.Key_Down ? "down" : (event.key === Qt.Key_PageUp ? "pageup" : "pagedown"));
                    // Up from the first row leaves the grid: to the chips, or to the field while searching.
                    if (!c.move(key, pageRows))
                        focusZone(c.searching ? "search" : "chips");
                    return;
                }
                default:
                    break;
                }
                // Anything else: typing in the chips or the grid goes to the field.
                if (inField) {
                    event.accepted = false;
                } else if (event.text !== "" && event.text.charCodeAt(0) >= 32 && (event.modifiers & (Qt.ControlModifier | Qt.AltModifier)) === 0) {
                    focusZone("search");
                    field.insert(field.length, event.text);
                } else if (event.key === Qt.Key_Backspace && field.text !== "") {
                    focusZone("search");
                    field.text = field.text.slice(0, -1);
                }
            }

            // Outside the panel: a click closes.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: root.controller.hide()
            }

            FocusScope {
                id: keys
                anchors.fill: parent
                Keys.onPressed: event => host.handleKey(event, false)
            }

            // The panel's footprint: it does not move, so that the blur region does not follow the open animation.
            Item {
                id: frame

                x: host.c.panel.x
                y: host.c.panel.y
                width: host.c.panel.w
                height: host.c.panel.h
                Accessible.role: Accessible.Pane
                Accessible.name: qsTr("Apps")

                Item {
                    id: panel

                    // The heading's row: "Apps" at the start, the search field at the end (Model.headerLayout).
                    readonly property var header: Model.headerLayout(width, ({
                            padding: Tokens.launcherPadding,
                            // The heading, the field and the chips stand on the grid's column: the first icon's edge under the
                            // heading's start, the last icon's under the field's end (UI audit 2026-12-09, 5.7).
                            inset: Model.columnInset(root.controller.tileGrid.cellW, Tokens.launcherIconSize),
                            headingWidth: heading.implicitWidth,
                            headingHeight: heading.implicitHeight,
                            fieldWidth: Tokens.launcherFieldWidth,
                            fieldHeight: field.implicitHeight,
                            gap: Tokens.spacingMd
                        }))

                    readonly property bool inFolder: root.controller.folderId !== "" && !root.controller.searching

                    anchors.fill: parent
                    opacity: win.progress
                    // It rises into place as it clears; Reduce Motion: no rise, the fade alone (R-7.3).
                    transform: Translate {
                        y: Appearance.reduceMotion ? 0 : Tokens.launcherOpenRise * (1 - win.progress)
                    }

                    // Swallows clicks on the panel itself.
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.AllButtons
                        onPressed: keys.forceActiveFocus()
                    }

                    // The Apps panel is a Mist overlay (docs/design-system.md sections 4.3 and 12.15), a panel's corner (R-4.5.1).
                    Material {
                        mistClass: "overlay"
                        anchors.fill: parent
                        radius: Tokens.radiusPanel
                    }

                    // The panel's title (cahier des charges section 6.9, R-5.3.2): the page role, the title of a whole
                    // surface as a Settings pane's is (R-5.3.5, docs/design-system.md section 5), not the large role of a hero.
                    Heading {
                        id: heading
                        role: "page"
                        x: panel.header.headingX
                        y: panel.header.headingY
                        width: panel.header.headingWidth
                        text: qsTr("Apps")
                    }

                    // The search field inside the panel (cahier des charges section 6.9; docs/design-system.md section 12.8): the shared
                    // SearchField (fieldFill, the search field's round corner, its Esc that clears first). The field has the focus while
                    // Apps is open unless a key took it to the chips or the grid; its ring shows for a key's focus only (R-8.3).
                    SearchField {
                        id: field
                        x: panel.header.fieldX
                        y: panel.header.fieldY
                        width: panel.header.fieldWidth
                        focus: true
                        focusRing: fieldFocus.active
                        accessibleName: qsTr("Search")
                        Accessible.description: qsTr("Type to filter apps")

                        KeyFocus {
                            id: fieldFocus
                        }

                        onTextChanged: {
                            if (win.shown)
                                root.controller.setQuery(text);
                        }
                        // A click in the field brings the keyboard zone with it.
                        onActiveFocusChanged: {
                            if (activeFocus && root.controller.zone !== "search")
                                root.controller.setZone("search");
                        }
                        Keys.onPressed: event => host.handleKey(event, true)
                    }

                    // Category chips (scroll sideways when the panel is narrower than the row). The view reaches the focus
                    // ring's width beyond the chips on every side, so its clip no longer cuts the ring outside a chip
                    // (UI audit 2026-11-05 LOW); the chips stay where they were.
                    Flickable {  // focus-ok: a row of chips, which goes to the one chosen
                        id: chipFlick

                        readonly property real ringRoom: PixelGrid.ringRoom(Tokens.controlFocusOutline, Tokens.controlFocusGap, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))

                        x: panel.header.columnX - ringRoom
                        y: panel.header.chipsY - ringRoom
                        width: panel.header.columnWidth - viewButton.width - Tokens.spacingSm + 2 * ringRoom
                        height: Tokens.launcherChipHeight + 2 * ringRoom
                        visible: !panel.inFolder
                        contentWidth: chipRow.width + 2 * ringRoom
                        contentHeight: height
                        clip: true
                        flickableDirection: Flickable.HorizontalFlick
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: contentWidth > width
                        Accessible.role: Accessible.Pane
                        Accessible.name: qsTr("Categories")

                        Row {
                            id: chipRow
                            x: chipFlick.ringRoom
                            y: chipFlick.ringRoom
                            spacing: Tokens.launcherChipGap

                            Repeater {
                                model: root.controller.chips

                                AppsChip {
                                    id: chip

                                    required property string modelData

                                    label: root.controller.categoryLabels[modelData]
                                    // While searching no chip is selected: the results span every category.
                                    active: !root.controller.searching && root.controller.category === modelData
                                    focused: root.controller.zone === "chips" && root.controller.chipFocus === modelData
                                    onClicked: root.controller.selectCategory(modelData)
                                    onFocusedChanged: {
                                        if (focused)
                                            chipFlick.contentX = Math.max(0, Math.min(chipFlick.contentWidth - chipFlick.width, chipRow.x + x + width / 2 - chipFlick.width / 2));
                                    }
                                }
                            }
                        }
                    }

                    // An open folder, in the place of the chips (which browse every app): back to all the apps, and its name, a field like
                    // any other: a click or Return edits it, Return or leaving it keeps it, Esc gives the change up.
                    ToolButton {
                        id: backButton
                        objectName: "appsFolderBack"
                        visible: panel.inFolder
                        x: panel.header.columnX
                        y: panel.header.chipsY + (Tokens.launcherChipHeight - height) / 2
                        navigation: "back"
                        accessibleName: qsTr("All Apps")
                        focusPolicy: Qt.NoFocus
                        onClicked: root.controller.leaveFolder()

                        FocusRing {
                            shapeRadius: Tokens.radiusControl
                            visible: root.controller.zone === "chips" && root.controller.chipFocus === "back"
                        }
                    }

                    TextField {
                        id: nameField
                        objectName: "appsFolderName"

                        // The name as kept: what an edit given up goes back to.
                        readonly property string kept: panel.inFolder ? root.controller.nameOf(root.controller.folderId) : ""

                        visible: panel.inFolder
                        x: backButton.x + backButton.width + Tokens.spacingSm
                        y: panel.header.chipsY + (Tokens.launcherChipHeight - height) / 2
                        width: Math.min(Tokens.launcherFieldWidth, viewButton.x - Tokens.spacingSm - x)
                        focusPolicy: Qt.ClickFocus
                        maximumLength: 60
                        Accessible.name: qsTr("Folder name")
                        onKeptChanged: text = kept
                        onEditingFinished: {
                            root.controller.renameFolder(root.controller.folderId, text);
                            text = kept;
                        }
                        Keys.onPressed: event => {
                            if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Tab, Qt.Key_Down].indexOf(event.key) >= 0) {
                                host.focusZone("grid");
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Escape) {
                                text = kept;
                                host.focusZone("grid");
                                event.accepted = true;
                            }
                        }

                        FocusRing {
                            shapeRadius: Tokens.radiusControl
                            visible: root.controller.zone === "chips" && root.controller.chipFocus === "name" && !nameField.activeFocus
                        }
                    }

                    // The View menu: as icons or as a list, and the way back from an order of one's own to the names (A13).
                    ToolButton {
                        id: viewButton
                        objectName: "appsView"
                        x: panel.header.columnX + panel.header.columnWidth - width
                        y: panel.header.chipsY + (Tokens.launcherChipHeight - height) / 2
                        iconName: root.controller.listView ? "list" : "grid"
                        accessibleName: qsTr("View")
                        menuButton: true
                        focusPolicy: Qt.NoFocus
                        checked: root.controller.menuKey === root.controller.viewChip
                        onClicked: win.openViewMenu()

                        FocusRing {
                            shapeRadius: Tokens.radiusControl
                            visible: root.controller.zone === "chips" && root.controller.chipFocus === root.controller.viewChip
                        }
                    }

                    // Scrolling grid, in the person's arrangement, alphabetical, or ranked while searching.
                    AppsGrid {
                        id: grid

                        x: Tokens.launcherPadding
                        y: panel.header.chipsY + Tokens.launcherChipHeight
                        width: panel.width - 2 * Tokens.launcherPadding
                        // Down to the panel's edge (inside its border): rows scroll out under it, the last one clears it.
                        height: panel.height - y - Tokens.appsBorderWidth
                        // Room for the focus ring above the first row and below the last one; the first row starts launcherGridGap
                        // below the chips (rows scroll up to them).
                        topMargin: Tokens.spacingSm + Tokens.launcherGridGap
                        bottomMargin: Tokens.spacingMd
                        // Whole device pixels, so every cell starts on the grid (PixelGrid, ADR-0073; UI audit of 2026-12-12, P4).
                        cellWidth: PixelGrid.snapDown(root.controller.grid.cellW, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
                        cellHeight: root.controller.grid.cellH
                        items: root.controller.items
                        keepScroll: root.controller.listRefresh
                        selectedIndex: root.controller.selected
                        ringVisible: root.controller.keyNav || root.controller.searching
                        onActivated: item => root.controller.activate(item)
                        editing: root.controller.editing
                        removable: item => root.controller.removableItem(item)
                        onDeleteRequested: item => root.controller.requestDelete(item)
                        onHoldStarted: root.controller.startEditing()
                        list: root.controller.listView
                        movable: root.controller.arranged.length > 1
                        acceptsDrops: root.controller.folderId === ""
                        onMenuRequested: (item, x, y) => win.openMenu(item.id, grid, x, y)
                        onMovedTo: (id, index) => root.controller.place(id, index)
                        onDroppedOnto: (id, target) => root.controller.dropOnto(id, target)
                        onContentYChanged: host.updateView()
                        onHeightChanged: host.updateView()
                    }

                    // A search that matches no app, in the shared state form (StateMessage: body size, the secondary colour of
                    // the panel's Mist), a third of the way down the grid.
                    StateMessage {
                        id: noResults
                        objectName: "appsNoResults"
                        x: grid.x
                        y: grid.y + grid.height * Tokens.launcherEmptyOffsetFraction
                        width: grid.width
                        height: implicitHeight
                        visible: root.controller.items.length === 0
                        glyph: "search"
                        text: qsTr("No results")
                    }

                    // The ways on (audit A13-06; Search offers the same two): the Store, the web.
                    Row {
                        id: elsewhere
                        objectName: "appsElsewhere"

                        // Its two ends, for the arrows.
                        function other(): void {
                            const next = storeButton.activeFocus ? webButton : storeButton.visible ? storeButton : webButton;
                            next.forceActiveFocus(Qt.TabFocusReason);
                        }

                        visible: root.controller.items.length === 0 && root.controller.searching
                        x: grid.x + (grid.width - width) / 2
                        y: grid.y + grid.height * Tokens.launcherEmptyOffsetFraction + noResults.height + Tokens.spacingMd
                        spacing: Tokens.spacingSm

                        Keys.onPressed: event => {
                            const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
                            event.accepted = true;
                            if (event.key === Qt.Key_Left || event.key === Qt.Key_Right)
                                elsewhere.other();
                            else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
                                host.cycleZone(event.key === Qt.Key_Backtab || shift ? -1 : 1);
                            else if (event.key === Qt.Key_Up || event.key === Qt.Key_Escape)
                                host.focusZone("search");
                            else
                                event.accepted = false;
                        }

                        Button {
                            id: storeButton
                            visible: Apps.hasStore()
                            push: true
                            text: qsTr("Search the Store")
                            onClicked: root.controller.searchElsewhere("store")
                        }

                        Button {
                            id: webButton
                            push: true
                            text: qsTr("Search the Web")
                            onClicked: root.controller.searchElsewhere("web")
                        }
                    }

                    // The grid's pages (owner decision Q-53, docs/design-system.md section 12.22): a line of dashes along the panel's
                    // edge, beside the grid, one per screenful of rows (PageUp and PageDown's step), the current page's dash longer
                    // and in the horizon line's colour; told by its length, never by colour alone, and named "Apps 2 of 3" for
                    // assistive technologies. A click on a dash scrolls to its page. Hidden while the apps fit in one screen.
                    HorizonPager {
                        id: pager
                        objectName: "appsPager"

                        readonly property int pageRows: Model.visibleRows(grid.height, root.controller.grid.cellH)
                        readonly property var at: Model.pages(root.controller.items.length, root.controller.grid.cols, pager.pageRows, (grid.contentY - grid.originY + grid.topMargin) / root.controller.grid.cellH, grid.atYEnd)

                        x: PixelGrid.snap(grid.x + grid.width + (Tokens.launcherPadding - width) / 2, pixelRatio)
                        y: PixelGrid.snap(grid.y + (grid.height - height) / 2, pixelRatio)
                        vertical: true
                        count: pager.at.count
                        current: pager.at.current
                        label: qsTr("Apps")
                        onPicked: index => {
                            const top = grid.originY - grid.topMargin;
                            const last = grid.originY + grid.contentHeight + grid.bottomMargin - grid.height;
                            grid.contentY = Math.max(top, Math.min(last, top + Model.pageFirstRow(index, pager.pageRows) * root.controller.grid.cellH));
                        }
                    }
                }
            }

            // The open menu (an item's, or View's), inside this window: it covers the screen and holds the keyboard. A press outside
            // the menu closes it and is swallowed.
            MouseArea {
                anchors.fill: parent
                z: 900
                visible: root.controller.menuKey !== ""
                acceptedButtons: Qt.AllButtons
                onPressed: mouse => {
                    const menu = menuLoader.item as PopupMenu;
                    if (!menu || !menu.containsPoint(mouse.x, mouse.y))
                        root.controller.menuKey = "";
                }
            }

            Loader {
                id: menuLoader

                readonly property real menuWidth: (item as Item)?.width ?? 0
                // The View menu hangs from its right edge, an item's from its top left (the pointer).
                readonly property point placed: MenuPlace.place({x: root.controller.menuKey === root.controller.viewChip ? win.menuAt.x - menuWidth : win.menuAt.x, y: win.menuAt.y}, {w: menuWidth, h: (item as Item)?.height ?? 0}, {w: win.width, h: win.height}, Tokens.panelPopupMargin)

                z: 901
                x: placed.x
                y: placed.y
                active: root.controller.menuKey !== ""
                sourceComponent: PopupMenu {
                    // Over the panel's own icons, which no blur softens: the opaque Mist.
                    opaque: true
                    bounds: win.contentItem
                    model: root.controller.menuModel
                    accessibleName: root.controller.menuItem?.name ?? qsTr("View")
                    onActivated: item => root.controller.runMenu(item.id)
                    onCloseRequested: root.controller.menuKey = ""
                }
                onLoaded: (item as Item).forceActiveFocus()
            }
        }
    }
}
