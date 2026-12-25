pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import qs.lib
import qs.platform
import qs.services
import "Model.js" as Model
import "../dock/DockModel.js" as DockModel

// Apps overlay: ONE transparent full-screen layer-shell window (a click outside the panel closes it), on the controller's screen,
// holding the Apps panel (cahier des charges section 6.9; docs/design-system.md section 12.15): one Mist overlay (R-5.2.1) with,
// inside it, the heading "Apps" in Fraunces and the search field on one row, the category chips and the scrolling grid. Keyboard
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
        }

        Region {
            id: passThrough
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

        // Idle time: fills the cell pool while nothing is shown (the first query would pay for it otherwise).
        Connections {
            target: root.controller

            function onItemsChanged(): void {
                if (!win.shown)
                    Qt.callLater(grid.warmPool);
            }
        }

        Component.onCompleted: {
            if (!shown)
                Qt.callLater(grid.warmPool);
        }

        onShownChanged: {
            if (shown) {
                grid.warmPool();
                field.text = "";
                grid.toBeginning();
                host.focusZone("search");
                // The field takes the focus as Apps opens, for typing at once: the caret marks it, and its ring waits for a key
                // that moves the focus (R-8.3; ADR-0039 step 8: a surface that gives an item the focus when it opens).
                fieldFocus.pointer = true;
                host.updateView();
                firstFrame.done = false;
            }
        }

        // Logs IPC call -> first rendered frame once per opening (P3).
        Connections {
            id: firstFrame

            property bool done: true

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
                if (root.controller.selected >= 0)
                    grid.positionViewAtIndex(root.controller.selected, GridView.Contain);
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
                else
                    keys.forceActiveFocus();
            }

            // An app's menu (A13): the record it is for and where it opens (window coordinates); null while closed.
            property var menuItem: null
            property point menuAt: Qt.point(0, 0)

            function lookup(id: string): var {
                return Apps.lookup(id);
            }

            function pinned(item: var): bool {
                return !!item && Settings.dockPinned.some(p => DockModel.sameApp(p, item.id, host.lookup, true));
            }

            function openMenu(item: var, at: point): void {
                menuAt = at;
                menuItem = item;
            }

            function closeMenu(): void {
                menuItem = null;
                keys.forceActiveFocus();
            }

            function menuModel(): var {
                const item = host.menuItem;
                const entry = item && item.rec ? item.rec.entry : null;
                const texts = {open: qsTr("Open"), keep: qsTr("Keep in Dock"), reveal: qsTr("Show in Files"), removeApps: qsTr("Remove Apps…")};
                return Model.menuRows({pinned: host.pinned(item), hasEntry: !!entry && !!entry.command && entry.command.length > 0}).map(r => r.separator ? r : Object.assign({text: texts[r.id]}, r));
            }

            function applyMenu(id: string): void {
                const item = host.menuItem;
                host.closeMenu();
                if (!item)
                    return;
                switch (id) {
                case "open":
                    c.activate(item);
                    break;
                case "keep":
                    Settings.setDockPinned(host.pinned(item) ? DockModel.unpinKey(Settings.dockPinned, item.id, host.lookup) : DockModel.pin(Settings.dockPinned, item.id, host.lookup));
                    break;
                case "reveal":
                    c.hide();
                    Apps.revealExecutable(item.rec.entry.command[0]);
                    break;
                case "removeApps":
                    c.startEditing();
                    break;
                }
            }

            // Tab order: search, chips, grid (the grid is skipped while it is empty).
            function cycleZone(dir: int): void {
                const order = c.items.length > 0 ? zones : ["search", "chips"];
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

            // The selected app's menu from the keyboard (A13): under its icon, the keyboard focus in the menu.
            function openSelectedMenu(): void {
                grid.positionViewAtIndex(c.selected, GridView.Contain);
                const cell = grid.itemAtIndex(c.selected) as AppsCell;
                if (!cell)
                    return;
                host.openMenu(c.items[c.selected], cell.mapToItem(null, cell.width / 2, cell.iconTop + Tokens.launcherIconSize));
            }

            function handleKey(event: var, inField: bool): void {
                event.accepted = true;
                const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
                const pageRows = Model.visibleRows(grid.height, c.grid.cellH);
                if (Model.opensMenuByKey({key: event.key, shift: shift, zone: c.zone, editing: c.editing, selected: c.selected, count: c.items.length, menuKey: Qt.Key_Menu, f10Key: Qt.Key_F10})) {
                    host.openSelectedMenu();
                    return;
                }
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
                        c.selectCategory(c.chipFocus);
                    else
                        c.activateSelected();
                    return;
                case Qt.Key_Space:
                    if (c.zone === "chips") {
                        c.selectCategory(c.chipFocus);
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
                            c.moveChip(event.key === Qt.Key_Home ? -c.chips.length : c.chips.length);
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
                            inset: Model.columnInset(root.controller.grid.cellW, Tokens.launcherIconSize),
                            headingWidth: heading.implicitWidth,
                            headingHeight: heading.implicitHeight,
                            fieldWidth: Tokens.launcherFieldWidth,
                            fieldHeight: field.implicitHeight,
                            gap: Tokens.spacingMd
                        }))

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

                    // The panel's title, in Fraunces (cahier des charges section 6.9, R-5.3.2): the page role, the title of a whole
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
                        Accessible.description: qsTr("Type to filter applications")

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
                    Flickable {
                        id: chipFlick

                        readonly property real ringRoom: Tokens.controlFocusOutline

                        x: panel.header.columnX - ringRoom
                        y: panel.header.chipsY - ringRoom
                        width: panel.header.columnWidth + 2 * ringRoom
                        height: Tokens.launcherChipHeight + 2 * ringRoom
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

                    // Scrolling grid, alphabetical (or ranked while searching).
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
                        onMenuRequested: (item, at) => host.openMenu(item, at)
                        onContentYChanged: host.updateView()
                        onHeightChanged: host.updateView()
                    }

                    // A search that matches no app, in the shared state form (StateMessage: body size, the secondary colour of
                    // the panel's Mist), a third of the way down the grid.
                    StateMessage {
                        objectName: "appsNoResults"
                        x: grid.x
                        y: grid.y + grid.height * Tokens.launcherEmptyOffsetFraction
                        width: grid.width
                        height: implicitHeight
                        visible: root.controller.items.length === 0
                        glyph: "search"
                        text: qsTr("No results")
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

            // A click outside the app's menu closes it and does nothing else (A13).
            MouseArea {
                anchors.fill: parent
                z: 900
                enabled: host.menuItem !== null
                visible: enabled
                acceptedButtons: Qt.AllButtons
                onPressed: host.closeMenu()
            }

            // The app's menu (A13), at the pointer, kept inside the display (MenuPlace).
            Loader {
                id: menuLoader

                readonly property real menuWidth: (item as Item)?.width ?? 0
                readonly property real menuHeight: (item as Item)?.height ?? 0
                readonly property point placed: MenuPlace.place({x: host.menuAt.x, y: host.menuAt.y}, {w: menuWidth, h: menuHeight}, {w: host.width, h: host.height}, Tokens.panelPopupMargin)

                z: 901
                x: placed.x
                y: placed.y
                active: host.menuItem !== null
                sourceComponent: PopupMenu {
                    bounds: host
                    model: host.menuModel()
                    accessibleName: host.menuItem ? host.menuItem.name : ""
                    onActivated: item => host.applyMenu(item.id)
                    onCloseRequested: host.closeMenu()
                }
                onLoaded: (item as Item).forceActiveFocus()
            }
        }
    }
}
