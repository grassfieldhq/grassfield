pragma ComponentBehavior: Bound
import qs.platform
import qs.widgets
import qs.notifications
import qs.services
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import "../widgets/Placements.js" as Placements
import "IconsLogic.js" as Logic

// Desktop icons (docs/specs/desktop.md): the files of the desktop folder as a grid of icons on the
// wallpaper surface, so a click between icons simply lands on the wallpaper and the widgets (a
// layer above) keep their own input. Selection, rubber band, keyboard navigation, inline rename,
// context menus, drops from applications and drags out. Files are only touched by the explicit
// actions of this item, through files.
FocusScope {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    // Screen and window of the hosting surface (the context menu is a PopupWindow anchored to it).
    required property ShellScreen screen
    required property var hostWindow
    // The desktop folder, shared by the views of every screen (DesktopIcons.qml).
    required property DesktopFiles files
    // This screen shows the icons (the primary screen, Show Desktop Items on). Another screen only has the empty-desktop
    // menu and the rubber band: no icon, no slot, nothing to arrange.
    property bool iconsHere: true
    // The desktop surface holds the keyboard (KeyboardFocus.js "held"): the desktop keyboard actions below
    // (arrows, Return, Ctrl+O, Ctrl+Backspace, Ctrl+A, Space, Esc) run only then.
    property bool keysActive: false
    // The desktop is the key surface (it holds the keyboard or its menu, or a press on it is getting the keyboard): a selection
    // is drawn emphasized (the accent label) only then, grey otherwise, as Files' views (UI audit 2026-11-05 U25).
    property bool isKey: false
    // An icon drag (real drag-and-drop) is in progress.
    property bool dragging: false

    // The keyboard is on the "N more" tile, or on a group's (its key, "" for none): it alone is selected then.
    readonly property bool moreCurrent: more !== null && current === moreKey && selected[moreKey] === true
    readonly property string currentGroup: Logic.isGroup(current) && selected[current] === true ? current : ""
    // The wallpaper under the open group is bright rather than dark: the plate behind it, one tone for all its columns, is a wash of the
    // other one.
    readonly property bool brightUnderGroup: {
        const name = screen ? screen.name : "";
        const last = openColumns[openColumns.length - 1];
        if (!last)
            return false;
        const left = Logic.slotPos(last.col, 0, areaW, cellW, cellH).x;
        const right = Logic.slotPos(openColumns[0].col, 0, areaW, cellW, cellH).x + cellW;
        const grid = Backdrop.grids[name] ?? null;
        const under = (grid ? GlassTint.gridRange(grid, Qt.rect(leftInset + left, topInset, right - left, areaH), 0) : null) ?? Backdrop.wallpapers[name] ?? null;
        return under !== null && (under.lumMin + under.lumMax) / 2 >= Tokens.menubarToneLightBelow;
    }
    // Selected names ({name: true}) and the keyboard cursor.
    property var selected: ({})
    property string current: ""
    property string renaming: ""
    // The text typed in the rename field so far.
    property string renameDraft: ""
    property string renameError: ""
    // Rubber band in item coordinates, or null.
    property var band: null
    property var bandBase: ({})
    // Context menu: kind "icon" | "desktop", position in window coordinates.
    property string menuKind: ""
    property point menuAt: Qt.point(0, 0)
    // "About This Wallpaper" (the online daily picture's attribution, or a shipped photograph's) is open: a card anchored where
    // the menu was.
    property bool aboutOpen: false

    readonly property real margin: Tokens.desktopIconMargin
    readonly property real topInset: Tokens.menubarHeight + margin
    // The Dock sits on one edge (bottom, left or right): keep the grid clear of it.
    readonly property var dockSpace: Settings.dockFootprintFor(screen ? screen.name : "", false)
    readonly property real bottomInset: margin + dockSpace.bottom
    readonly property real leftInset: margin + dockSpace.left
    readonly property real areaW: Math.max(0, width - leftInset - margin - dockSpace.right)
    readonly property real areaH: Math.max(0, height - topInset - bottomInset)
    // The icons' size (Icon Size ▸, desktop.iconSize) and their slot: a slot grows and shrinks with the icon, and is always tall enough
    // for the icon, its two lines at the person's Text Size, and room before the next icon (audit of 2026-12-25: at 130 % a name
    // touched the icon under it).
    readonly property int iconSize: ({small: Tokens.desktopIconSizeSmall, large: Tokens.desktopIconSizeLarge})[Settings.desktopIconSize] ?? Tokens.desktopIconSize
    readonly property real cellW: Tokens.desktopIconCellWidth + root.iconSize - Tokens.desktopIconSize
    readonly property real cellH: Math.max(Tokens.desktopIconCellHeight + root.iconSize - Tokens.desktopIconSize,
        Math.ceil(2 * Tokens.spacingXs + root.iconSize + Tokens.spacingXs / 2 + Tokens.desktopIconLabelMaxLines * labelMetrics.lineSpacing + Tokens.spacingMd))

    FontMetrics {
        id: labelMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.desktopIconLabelSize
        font.weight: Tokens.typographyMenuWeight
    }

    readonly property var grid: Logic.gridSize(areaW, areaH, root.cellW, root.cellH)
    // Nothing is exposed before every input of the first layout is final (Logic.settledOn): no default layout that then moves,
    // no partial or placeholder listing that then goes.
    readonly property bool ready: files.dir !== "" && Logic.settledOn({
        width: width,
        height: height,
        settings: Settings.loaded,
        widgets: Widgets.loaded,
        positions: files.positionsLoaded,
        listed: files.entriesListed,
        kinds: !Settings.desktopGroupKinds || Apps.mimeRead
    })
    // Widgets of this screen are never overlapped: slots under a widget tile are not available to
    // icons (widgets win; the icons move to the next free slot).
    readonly property var widgetRects: {
        if (!screen) // the display was just unplugged; its surface is going away
            return [];
        const g = Widgets.gridFor(screen);
        const out = [];
        for (const e of Widgets.shown) {
            if (e.screen !== screen.name)
                continue;
            const s = Placements.px(e.size, g.cell, g.gap);
            out.push({
                x: g.x0 + e.col * (g.cell + g.gap),
                y: g.y0 + e.row * (g.cell + g.gap),
                w: s.w,
                h: s.h
            });
        }
        return out;
    }
    readonly property var blocked: Logic.blockedSlots(widgetRects, leftInset, topInset, areaW, root.cellW, root.cellH, grid.cols, grid.rows)
    // The order the icons keep by themselves ("none", or a key of Align By; desktop.sortBy), and what it needs to know of each item.
    readonly property string keptOrder: Settings.desktopSortBy
    readonly property bool kept: keptOrder !== "none"
    readonly property var volumeKeys: files.shownVolumes.map(v => v.key)
    readonly property var orderMeta: {
        const out = {};
        for (const e of kept ? files.entries : [])
            Logic.put(out, e.name, {isDir: e.isDir, size: e.size, modified: e.modified, created: Logic.own(files.created, e.name) || 0});
        return out;
    }
    // The files are grouped by kind (Group by Kind, desktop.groupKinds): the folders, then one tile for each kind that has several
    // files, which opens in place. Without the types' database nothing can be told of a file, and they stay as they are.
    readonly property bool grouped: Settings.desktopGroupKinds && Apps.mimeData.ready
    // The desktop places its icons itself: a kept order, or groups. No slot is stored then; those of before come back afterwards.
    readonly property bool arranged: kept || grouped
    readonly property var ordered: kept ? Logic.orderBy(files.names, keptOrder, orderMeta) : grouped ? Logic.sortNames(files.names) : files.names
    readonly property var parts: grouped ? Logic.groupItems(ordered, n => Logic.kindOf(Apps.mimeTypes(files.path(n))), n => files.isDir(n)) : ({items: ordered, groups: {}})
    // The open group, "" for none: one at a time, closed when the desktop starts.
    property string openGroup: ""
    onPartsChanged: {
        if (openGroup !== "" && !Logic.placed(parts.groups, openGroup))
            openGroup = "";
    }
    // Every item the desktop has, the drives first; in the kept order when there is one.
    readonly property var allNames: volumeKeys.concat(parts.items)
    readonly property var laid: !ready || !iconsHere ? ({lay: {}, more: null, run: []}) : grouped ? Logic.layoutGrouped(allNames, parts.groups, openGroup, grid.cols, grid.rows, blocked)
        : Logic.layoutAll(allNames, files.positions, grid.cols, grid.rows, blocked, kept)
    readonly property var lay: laid.lay
    // The tile that leads to the items that have no slot, {col, row, count}, or null (Logic.layoutAll).
    readonly property var more: laid.more
    readonly property string moreKey: Logic.MORE
    // The groups' tiles: {key, kind, count}, and the columns of slots the open one covers ({col, row, rows}).
    readonly property var groupTiles: Object.keys(parts.groups).filter(k => Logic.placed(lay, k)).map(k => ({key: k, kind: k.slice(Logic.GROUP.length), count: parts.groups[k].length}))
    readonly property var openColumns: Logic.runColumns(laid.run ?? [])
    readonly property var layWithMore: more === null ? lay : Logic.merged(lay, {[moreKey]: more})
    readonly property var shown: files.shownVolumes.map(v => ({name: v.key, path: v.path, isDir: true, label: v.label, stamp: ""})).concat(files.entries.map(e => ({name: e.name, path: e.path, isDir: e.isDir, label: "", stamp: e.modified + ":" + e.size}))).filter(e => Logic.placed(lay, e.name))
    // The selected files and folders (what the operations act on), and the selected drives, which only open and eject.
    readonly property var selectedNames: Object.keys(selected).filter(n => selected[n] === true && Logic.placed(lay, n) && Logic.isFile(n))
    readonly property var selectedVolumes: Object.keys(selected).filter(n => selected[n] === true && Logic.placed(lay, n) && Logic.isVolume(n))
    readonly property var selectedPaths: selectedNames.map(n => files.path(n))
    // The key of the last Align By, what Keep This Order keeps.
    property string lastOrder: "name"

    // The creation dates, which the folder's listing does not give: read when the kept order needs them, and again for new names.
    readonly property string createdKey: keptOrder === "created" ? files.names.join("/") : ""
    onCreatedKeyChanged: {
        if (createdKey !== "")
            files.readCreated();
    }

    // Keyboard focus events for the host's state machine (KeyboardFocus.js): {type: "menuOpened"},
    // {type: "menuClosed", how: "esc" | "item"}.
    signal focusEvent(var event)

    // Dedicated key sink: the focus item of this scope whenever no rename field is open, so that a
    // finished rename can never hand focus back to its (hidden) field. (No keyboard reaches it in
    // safe mode.)
    Item {
        id: keySink
        focus: true
        activeFocusOnTab: false
    }

    // The key sink becomes the scope's focus item: at a user press on the desktop and at the end of a
    // rename or menu.
    function restoreFocus(): void {
        keySink.forceActiveFocus();
    }

    activeFocusOnTab: false
    Accessible.role: Accessible.List
    Accessible.name: qsTr("Desktop")

    // ---- the entrance (ADR-0040 step 6, ID-20): the icons appear with the menu bar and the Dock, in one fade, once their
    // first layout is final (`ready`) ----
    // Taken once, at creation (the screen is gone when a removed output destroys the view).
    property string entranceKey: ""
    property real entrance: Entrance.revealed ? 1 : 0
    Behavior on entrance {
        NumberAnimation {
            duration: Appearance.duration(Tokens.sessionRevealMs)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }
    opacity: entrance
    // Final: the first layout is, or the icons are turned off in Settings (nothing to wait for).
    readonly property bool entranceFinal: ready || (Settings.loaded && MainDisplay.ready && !iconsHere)
    onEntranceFinalChanged: {
        if (entranceFinal && root.entranceKey !== "")
            Entrance.ready(root.entranceKey);
    }
    Component.onCompleted: {
        root.entranceKey = "icons:" + (screen ? screen.name : "");
        Entrance.expect(root.entranceKey);
        if (entranceFinal)
            Entrance.ready(root.entranceKey);
    }
    Component.onDestruction: {
        if (!Entrance.revealed)
            Entrance.forget(root.entranceKey);
    }

    // No pointer input before the entrance: the icons are not visible yet (opacity does not stop clicks or drags).
    MouseArea {
        anchors.fill: parent
        z: 1000
        enabled: !Entrance.revealed
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: wheel => wheel.accepted = true
    }

    // Persist the slots handed out to icons that had none (new files). An icon whose stored slot does not fit the grid now keeps
    // it stored (Logic.newSlots, audit A-19): the arrangement comes back when the larger grid does.
    onLayChanged: syncTimer.restart()

    Timer {
        id: syncTimer
        interval: 0
        onTriggered: {
            // A kept order and groups write no slot: those of before come back when they end.
            if (!root.ready || root.arranged)
                return;
            const pos = root.files.positions;
            const add = Logic.newSlots(root.lay, pos);
            if (Object.keys(add).length > 0)
                root.files.setPositions(Logic.merged(pos, add));
        }
    }

    // Cell of an icon; empty for a name without a slot (a delegate can be re-evaluated while a rename
    // swaps the old name for the new one in the folder model).
    function rectOf(name: string): rect {
        if (!Logic.placed(layWithMore, name))
            return Qt.rect(0, 0, 0, 0);
        const s = Logic.slotPos(layWithMore[name].col, layWithMore[name].row, areaW, root.cellW, root.cellH);
        // On whole device pixels: the icons and labels stay crisp at a fractional scale (UI audit 2026-11-05, LOW).
        const dpr = root.pixelRatio;
        return Qt.rect(PixelGrid.snap(leftInset + s.x, dpr), PixelGrid.snap(topInset + s.y, dpr), root.cellW, root.cellH);
    }

    // The name of a kind's group: the words of Files (View > Group By > Kind).
    function kindName(kind: string): string {
        switch (kind) {
        case "pdf":
            return qsTr("PDF Documents");
        case "document":
            return qsTr("Documents");
        case "spreadsheet":
            return qsTr("Spreadsheets");
        case "presentation":
            return qsTr("Presentations");
        case "image":
            return qsTr("Images");
        case "movie":
            return qsTr("Videos");
        case "music":
            return qsTr("Music");
        case "application":
            return qsTr("Apps");
        case "archive":
            return qsTr("Archives");
        }
        return qsTranslate("IconsView", "Other");
    }

    // Opens a group in place, or closes it; the cursor stays on its tile. The files that were selected in it are no longer.
    function toggleGroup(key: string): void {
        openGroup = openGroup === key ? "" : key;
        selectOnly(key);
    }

    // Opens the group that holds `name`: a file about to be renamed is in sight.
    function reveal(name: string): void {
        const key = Object.keys(parts.groups).find(k => parts.groups[k].indexOf(name) >= 0);
        if (key !== undefined)
            openGroup = key;
    }

    // A press on a tile that is no file (a group, "N more"): it alone is selected.
    function pressTile(key: string): void {
        restoreFocus();
        commitRenameOnPress();
        selectOnly(key);
    }

    function openMore(): void {
        announce(moreKey);
        Apps.openDetached(["gio", "open", files.dir]);
    }

    function iconAt(x: real, y: real): string {
        for (const n of Object.keys(lay)) {
            const r = rectOf(n);
            if (x >= r.x && x < r.x + r.width && y >= r.y && y < r.y + r.height)
                return n;
        }
        return "";
    }

    function selectOnly(name: string): void {
        const next = {};
        if (name !== "")
            next[name] = true;
        selected = next;
        current = name;
    }

    function clearSelection(): void {
        selected = ({});
        current = "";
    }

    function endRename(): void {
        renaming = "";
        renameError = "";
        renameDraft = "";
        restoreFocus();
    }

    // Commits the rename field. A refused name keeps the field open with the reason, unless `endOnError`
    // (the field lost the keyboard and cannot stay open): then the rename is cancelled.
    function commitRename(name: string, text: string, endOnError: bool): void {
        if (root.renaming !== name)
            return;
        const why = files.rename(name, text);
        if (why === "" || why === "same") {
            root.endRename();
            root.selectOnly(why === "" ? text : name);
        } else if (endOnError) {
            root.endRename();
        } else {
            root.renameError = why;
        }
    }

    // The rename field lost the keyboard (a click elsewhere, the pointer left for a window): commit what was typed,
    // so nothing typed is lost. Deferred one turn so that a rename ended by the same event is not committed twice.
    function renameFocusLost(name: string): void {
        Qt.callLater(() => {
            if (root.renaming === name)
                root.commitRename(name, root.renameDraft, true);
        });
    }

    // Opens the rename field of one icon.
    function beginRename(name: string): void {
        if (!Logic.isFile(name))
            return;
        reveal(name);
        if (!Logic.placed(lay, name))
            return;
        selectOnly(name);
        renameError = "";
        renameDraft = name;
        renaming = name;
    }

    // A folder's window in Files grows from its icon (owner decision Q-54, R-7.2; docs/specs/compositor.md, Sprout): the first one of
    // several, for the compositor keeps one source per app. Another app that opens the folders fades in, as any window without a source.
    function openNames(names: var): void {
        const first = names.find(n => Logic.isVolume(n) || files.isDir(n));
        if (first !== undefined)
            announce(first);
        for (const n of names)
            files.open(n);
    }

    function announce(name: string): void {
        const mon = root.screen ? Compositor.monitorByName(root.screen.name) : null;
        const box = Logic.placed(layWithMore, name) ? Logic.iconBox(rectOf(name), root.iconSize, 2 * Tokens.spacingXs) : null;
        if (mon && box)
            Compositor.announceFrom("org.grassfield.Files", "", {x: mon.x + box.x, y: mon.y + box.y, w: box.w, h: box.h});
    }

    // Context menu: a PopupWindow anchored to the desktop surface with a grab (ADR-0012). The compositor
    // dismisses it on a click elsewhere and swallows that click.
    readonly property bool menuOpen: menuKind !== ""

    function openMenu(kind: string, x: real, y: real): void {
        // Nothing opens over the lock screen (GF-116).
        if (SessionState.refuses("desktop menu"))
            return;
        menuAt = Qt.point(x, y);
        // What the menu offers beyond the fixed items is read now: the clipboard's files (Paste) or the apps that open
        // the selection (Open With ▸); the rows appear as soon as the answer is in.
        if (kind === "desktop")
            files.refreshClipboard();
        else if (kind === "icon")
            files.resolveOpenWith(selectedPaths);
        menuKind = kind;
        menuPopup.visible = true;
        focusEvent({
            type: "menuOpened"
        });
    }

    // Closes the menu on the user's action ("esc" or "item"): the keyboard is back on the desktop.
    function closeMenu(how: string): void {
        if (!menuOpen)
            return;
        menuKind = "";
        menuPopup.visible = false;
        focusEvent({
            type: "menuClosed",
            how: how
        });
    }

    // The attribution card: like the menu, a PopupWindow with a grab; the keyboard state machine sees it as a menu.
    function openAbout(): void {
        if (SessionState.refuses("desktop attribution card"))
            return;
        aboutOpen = true;
        aboutPopup.visible = true;
        focusEvent({
            type: "menuOpened"
        });
    }

    function closeAbout(how: string): void {
        if (!aboutOpen)
            return;
        aboutOpen = false;
        aboutPopup.visible = false;
        focusEvent({
            type: "menuClosed",
            how: how
        });
    }

    // The session locks: the context menu and the attribution card close, and the desktop lets the keyboard go ("outside",
    // as a dismissal by a click elsewhere) (GF-116, review of 1d2c856).
    Connections {
        target: SessionState

        function onLockedChanged(): void {
            if (!SessionState.locked)
                return;
            root.closeMenu("outside");
            root.closeAbout("outside");
        }
    }

    // New Folder from the menu bar's Desktop menu.
    Connections {
        target: DesktopState
        enabled: root.iconsHere

        function onNewFolderRequested(): void {
            root.files.newFolder();
        }
    }

    function applyMenu(action: string): void {
        const names = selectedNames;
        const paths = selectedPaths;
        const kind = menuKind;
        const volumes = selectedVolumes;
        const tile = current;
        closeMenu("item");
        if (action === "groupKinds") {
            Settings.setDesktopGroupKinds(!Settings.desktopGroupKinds);
            return;
        }
        if (kind === "group") {
            if (action === "open")
                toggleGroup(tile);
            return;
        }
        if (kind === "volume") {
            if (action === "open")
                openNames(volumes);
            else if (action === "eject")
                volumes.forEach(v => files.eject(v));
            return;
        }
        if (kind === "desktop") {
            if (action === "newFolder")
                files.newFolder();
            else if (action === "undo")
                files.undo();
            else if (action === "paste")
                files.paste();
            else if (action === "getInfo")
                files.showInfo([files.dir]);
            else if (action === "wallpaper")
                // SINGLE CALL SITE for "Change Wallpaper…" on a display: Settings opens Wallpaper on `root.screen.name`, the
                // output the right click happened on (`--section=wallpaper --display=<output>`, ADR-0044 D-5).
                SettingsApp.openSection("wallpaper", root.screen ? root.screen.name : "");
            else if (action === "editWidgets")
                Notifications.openWidgetGallery(root.screen ? root.screen.name : "");
            else if (action.startsWith("cleanUp") && !root.ready)
                return;
            else if (action === "cleanUp")
                files.setPositions(Logic.arrange(Logic.visualOrder(lay), grid.cols, grid.rows, blocked));
            else if (action.startsWith("cleanUpBy:"))
                cleanUpBy(action.substring(10));
            else if (action === "keepOrder")
                Settings.setDesktopSortBy(root.kept ? "none" : root.lastOrder);
            else if (action.startsWith("iconSize:"))
                Settings.setDesktopIconSize(action.substring(9));
            else if (action === "aboutWallpaper")
                openAbout();
            return;
        }
        if (action === "rename" && names.length === 1)
            beginRename(names[0]);
        else if (action === "open")
            openNames(names);
        else if (action.startsWith("openWith:"))
            files.openWith(action.substring(9), paths);
        else if (action === "getInfo")
            files.showInfo(paths);
        else if (action === "compress")
            files.compress(names);
        else if (action === "duplicate")
            files.duplicate(names);
        else if (action === "alias")
            files.makeAlias(names);
        else if (action === "quickLook")
            GlanceApp.toggle(paths);
        else if (action === "copy")
            files.copy(paths);
        else if (action === "trash")
            files.trash(paths);
    }

    // Clean Up By: every icon in the chosen order (name, kind, size, dates), packed from the top-right corner, the drives first. When an
    // order is kept, or the files are grouped (each group then has its files in it), the chosen one is kept instead.
    function cleanUpBy(key: string): void {
        root.lastOrder = key;
        if (root.arranged) {
            Settings.setDesktopSortBy(key);
            return;
        }
        files.readMeta(meta => files.setPositions(Logic.arrange(root.volumeKeys.concat(Logic.orderBy(files.names, key, meta)), grid.cols, grid.rows, blocked)));
    }

    // A press elsewhere ends the rename: it commits what was typed. The press goes on with its own action.
    function commitRenameOnPress(): void {
        if (renaming !== "")
            commitRename(renaming, renameDraft, true);
    }

    // Select by press: Ctrl toggles, Shift adds, otherwise the icon alone (kept as is when it is
    // already part of the selection, so that a drag carries the whole selection).
    function press(name: string, modifiers: int, right: bool): void {
        root.restoreFocus();
        commitRenameOnPress();
        if (modifiers & Qt.ControlModifier) {
            const next = Object.assign({}, selected);
            if (next[name])
                delete next[name];
            else
                next[name] = true;
            selected = next;
            current = name;
        } else if (modifiers & Qt.ShiftModifier) {
            selected = Object.assign({}, selected, {
                [name]: true
            });
            current = name;
        } else if (!selected[name]) {
            selectOnly(name);
        } else {
            current = name;
        }
    }

    // A click (release without drag) on an icon: without Ctrl or Shift it leaves that icon alone
    // selected, also when it was part of a larger selection (kept on press for a group drag).
    function tap(name: string, modifiers: int): void {
        if (!(modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) && Logic.placed(lay, name))
            selectOnly(name);
    }

    function rects(): var {
        const out = {};
        for (const n of Object.keys(lay)) {
            const r = rectOf(n);
            out[n] = {
                x: r.x,
                y: r.y,
                w: r.width,
                h: r.height
            };
        }
        return out;
    }

    function updateBand(x: real, y: real, x0: real, y0: real): void {
        const b = {
            x: Math.min(x, x0),
            y: Math.min(y, y0),
            w: Math.abs(x - x0),
            h: Math.abs(y - y0)
        };
        band = b;
        const next = Object.assign({}, bandBase);
        for (const n of Logic.inRect(rects(), b).filter(n => !Logic.isGroup(n)))
            next[n] = true;
        selected = next;
    }

    // The desktop folder a drag over the desktop would land in ("" for none): a folder icon under the pointer that is not
    // one of the icons being dragged (audit 10.6: folders on the desktop take a drop, as in Files).
    property string dropFolder: ""

    // What the desktop's own drag carries ({names, paths, anchor, hx, hy}), null for any other drag. Taken from the shell's memory
    // (DesktopState.cargo), never through the drag's data: that is a pipe to this very process, and reading it here stopped the
    // whole shell for two seconds when Qt had already ended its side of the drag (audit of 2026-12-25).
    function cargoOf(drop: var): var {
        return drop.formats.indexOf("application/x-grassfield-desktop-icons") >= 0 ? DesktopState.cargo : null;
    }

    function draggedNames(drop: var): var {
        return cargoOf(drop)?.names ?? [];
    }

    // Hyprland says that a drag enters a surface at its very middle, whatever the pointer's place, and the next movement says the true
    // one. A drop that comes before any movement (a quick gesture on a busy computer) has no known place.
    function placeKnown(drop: var): bool {
        return drop.x !== width / 2 || drop.y !== height / 2;
    }

    function folderUnder(drop: var): string {
        if (!placeKnown(drop))
            return "";
        const n = iconAt(drop.x, drop.y);
        return Logic.isFile(n) && files.isDir(n) && draggedNames(drop).indexOf(n) < 0 ? n : "";
    }

    // A drop on the desktop. On a folder icon, the items go into it (desktop icons move, anything else is copied). Elsewhere,
    // internal drags (marker format) rearrange; everything else is copied in.
    function dropped(drop: var): void {
        const dir = files.dir;
        const folder = folderUnder(drop);
        const cargo = cargoOf(drop);
        dropFolder = "";
        if (folder !== "") {
            const internal = cargo !== null ? cargo.names : [];
            const paths = internal.length > 0 ? internal.filter(n => Logic.placed(lay, n) && Logic.isFile(n)).map(n => files.path(n))
                : (drop.hasUrls ? Logic.draggedPaths(drop) : []);
            if (paths.length === 0) {
                drop.accept(Qt.IgnoreAction);
                return;
            }
            files.importInto(folder, paths, internal.length > 0);
            drop.accept(internal.length > 0 ? Qt.MoveAction : Qt.CopyAction);
            return;
        }
        if (cargo !== null && Logic.placed(lay, cargo.anchor)) {
            // A kept order and groups are the desktop's own: the icons go back to their place; so do they without a known place to go to.
            if (!root.arranged && placeKnown(drop)) {
                const want = Logic.slotAt(drop.x - cargo.hx - leftInset, drop.y - cargo.hy - topInset, areaW, root.cellW, root.cellH, grid.cols, grid.rows);
                const names = cargo.names.filter(n => Logic.placed(lay, n));
                // Only the moved icons' slots are stored: an icon shown out of its stored slot for now keeps it (audit A-19).
                files.setPositions(Logic.merged(files.positions, Logic.pick(Logic.moveGroup(lay, names, cargo.anchor, want, grid.cols, grid.rows), names)));
            }
            drop.accept(Qt.MoveAction);
            return;
        }
        if (!drop.hasUrls) {
            drop.accept(Qt.IgnoreAction);
            return;
        }
        const paths = Logic.draggedPaths(drop);
        drop.accept(Qt.CopyAction);
        if (paths.length === 0 || dir === "")
            return;
        const want = Logic.slotAt(drop.x - root.cellW / 2 - leftInset, drop.y - root.cellH / 2 - topInset, areaW, root.cellW, root.cellH, grid.cols, grid.rows);
        const added = files.importPaths(paths, false, null);
        if (root.arranged || !placeKnown(drop))
            return;
        // Reserve slots for the new names next to the drop point.
        const taken = {};
        for (const n of Object.keys(lay))
            taken[Logic.key(lay[n].col, lay[n].row)] = true;
        const pos = Logic.merged(files.positions, null);
        for (const n of added) {
            const spot = Logic.nearestFree(taken, want, grid.cols, grid.rows);
            if (!spot)
                break;
            Logic.put(pos, n, spot);
            taken[Logic.key(spot.col, spot.row)] = true;
        }
        files.setPositions(pos);
    }

    // ---- keyboard --------------------------------------------------------------------------------

    // Active only while the desktop surface holds the keyboard (keysActive).
    // Keyboard actions that change or open files (Return/F2 rename, Ctrl+O, Ctrl+Backspace, and the file keys Ctrl+I Get
    // Info, Ctrl+D Duplicate, Ctrl+C Copy, Ctrl+V Paste, Ctrl+Z Undo) are on only while the
    // compositor enforces the desktop focus policy (ADR-0012, "desktop-focus-v2" capability), set by the host: without
    // it the desktop can keep the keyboard after a click on Hyprland's active window, which the shell cannot observe.
    // Arrows, Ctrl+A, Space (Glance) and Esc only change the selection or a preview.
    property bool fileKeyActions: false
    Keys.enabled: root.keysActive
    Keys.onPressed: event => {
        if (root.renaming !== "")
            return;
        // Held keys walk the icons; a command runs once for one press (audit of 2026-12-25: Ctrl+D held a little long made four copies).
        if (event.isAutoRepeat && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Tab, Qt.Key_Backtab].indexOf(event.key) < 0) {
            event.accepted = true;
            return;
        }
        const ctrl = (event.modifiers & (Qt.ControlModifier | Qt.MetaModifier)) !== 0;
        let dir = "";
        switch (event.key) {
        case Qt.Key_Left:
            dir = "left";
            break;
        case Qt.Key_Right:
            dir = "right";
            break;
        case Qt.Key_Up:
            dir = "up";
            break;
        case Qt.Key_Down:
            dir = "down";
            break;
        }
        if (dir !== "") {
            root.selectOnly(Logic.navigate(root.layWithMore, root.current, dir));
            event.accepted = true;
        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            // Tab and Shift+Tab walk through the icons, so the keyboard alone reaches every one.
            root.selectOnly(Logic.cycle(root.layWithMore, root.current, event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) !== 0));
            event.accepted = true;
        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !ctrl && root.fileKeyActions) {
            // Return renames the selected file (the habit kept); opening is Ctrl+O or a double click. The "N more" tile only opens.
            if (root.moreCurrent)
                root.openMore();
            else if (root.currentGroup !== "")
                root.toggleGroup(root.currentGroup);
            else if (root.selectedNames.length === 1)
                root.beginRename(root.selectedNames[0]);
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_O && root.fileKeyActions) {
            if (root.moreCurrent)
                root.openMore();
            else if (root.currentGroup !== "")
                root.toggleGroup(root.currentGroup);
            root.openNames(root.selectedVolumes.concat(root.selectedNames));
            event.accepted = true;
        } else if (event.key === Qt.Key_Space && !ctrl) {
            // Glance at the selected files (Space again closes it).
            if (root.currentGroup !== "")
                root.toggleGroup(root.currentGroup);
            else if (root.selectedPaths.length > 0)
                GlanceApp.toggle(root.selectedPaths);
            event.accepted = true;
        } else if (event.key === Qt.Key_F2 && root.fileKeyActions) {
            if (root.selectedNames.length === 1)
                root.beginRename(root.selectedNames[0]);
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_I && root.fileKeyActions) {
            // Get Info of the selection, or of the desktop folder when nothing is selected.
            files.showInfo(root.selectedPaths.length > 0 ? root.selectedPaths : [files.dir]);
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_D && root.fileKeyActions) {
            if (root.selectedNames.length > 0)
                files.duplicate(root.selectedNames);
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_C && root.fileKeyActions) {
            if (root.selectedPaths.length > 0)
                files.copy(root.selectedPaths);
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_V && root.fileKeyActions) {
            files.pasteFromClipboard();
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_Z && !(event.modifiers & Qt.ShiftModifier) && root.fileKeyActions) {
            files.undo();
            event.accepted = true;
        } else if (((ctrl && event.key === Qt.Key_Backspace) || (event.key === Qt.Key_Delete && event.modifiers === Qt.NoModifier)) && root.fileKeyActions) {
            // Delete, Ctrl+Backspace and Super+Backspace, as in Files (config/hypr/grassfield/forwarding.lua sends the last).
            if (root.selectedPaths.length > 0)
                files.trash(root.selectedPaths);
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_A) {
            const all = {};
            for (const n of Object.keys(root.lay).filter(n => !Logic.isGroup(n)))
                all[n] = true;
            root.selected = all;
            event.accepted = true;
        } else if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
            // The context menu from the keyboard, as everywhere (the Menu key or Shift+F10; audit 10.6): the selection's menu
            // under its current icon, the desktop's menu at the top left of the icon area when nothing is selected.
            if (root.current !== "" && root.selected[root.current] && !root.moreCurrent) {
                const r = root.rectOf(root.current);
                root.openMenu(Logic.isGroup(root.current) ? "group" : Logic.isVolume(root.current) ? "volume" : "icon", r.x + r.width / 2, r.y + r.height / 2);
            } else {
                root.openMenu("desktop", root.leftInset, root.topInset);
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape) {
            // Esc closes Glance first (Glance before the selection); the next one clears the selection.
            if (GlanceApp.open)
                GlanceApp.close();
            else
                root.clearSelection();
            event.accepted = true;
        }
    }

    Connections {
        target: root.files

        // New Folder (a user action) opens the rename field of the folder it created.
        function onRenameWanted(name: string): void {
            Qt.callLater(() => root.beginRename(name));
        }

        // The file system refused an accepted rename: reopen the field with the reason inline.
        function onRenameFailed(name: string, reason: string): void {
            root.beginRename(name);
            root.renameError = "failed";
        }
    }

    // ---- empty space: rubber band, focus, context menu ---------------------------------------------

    MouseArea {
        id: background
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property real x0: 0
        property real y0: 0
        property bool banding: false

        onPressed: mouse => {
            if (root.iconAt(mouse.x, mouse.y) !== "") {
                mouse.accepted = false;
                return;
            }
            root.restoreFocus();
            root.commitRenameOnPress();
            if (mouse.button === Qt.RightButton) {
                root.clearSelection();
                root.openMenu("desktop", mouse.x, mouse.y);
                return;
            }
            x0 = mouse.x;
            y0 = mouse.y;
            banding = false;
            root.bandBase = (mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) ? root.selected : ({});
            if (!(mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)))
                root.clearSelection();
        }
        onPositionChanged: mouse => {
            if (!pressed || mouse.buttons !== Qt.LeftButton)
                return;
            if (!banding && Math.abs(mouse.x - x0) + Math.abs(mouse.y - y0) < Tokens.desktopIconDragThreshold)
                return;
            banding = true;
            root.updateBand(Math.max(0, Math.min(root.width, mouse.x)), Math.max(0, Math.min(root.height, mouse.y)), x0, y0);
        }
        onReleased: {
            banding = false;
            root.band = null;
        }
        onCanceled: {
            banding = false;
            root.band = null;
        }
    }

    // drop-ring-exempt: the bare desktop; the folder under the drag wears the ring (DesktopIcon.dropTarget, DropRing)
    DropArea {
        anchors.fill: parent
        enabled: root.iconsHere
        keys: ["text/uri-list", "application/x-grassfield-desktop-icons"]
        onPositionChanged: drag => root.dropFolder = root.folderUnder(drag)
        onExited: root.dropFolder = ""
        onDropped: drop => root.dropped(drop)
    }

    // ---- icons -------------------------------------------------------------------------------------

    // Hide Desktop Icons: the frames this surface presents after the icons are hidden (the capture's acknowledgement waits for them).
    Connections {
        target: CaptureState.hidesDesktopIcons && root.iconsHere ? root.Window.window : null
        ignoreUnknownSignals: true

        function onFrameSwapped(): void {
            CaptureState.noteIconFrame();
        }
    }

    // The plate behind an open group, its tile and its files, column by column.
    Repeater {
        model: CaptureState.hidesDesktopIcons ? [] : root.openColumns

        Rectangle {
            id: plate

            required property var modelData
            readonly property point at: {
                const s = Logic.slotPos(modelData.col, modelData.row, root.areaW, root.cellW, root.cellH);
                return Qt.point(PixelGrid.snap(root.leftInset + s.x, root.pixelRatio), PixelGrid.snap(root.topInset + s.y, root.pixelRatio));
            }

            objectName: "groupPlate"
            // Two columns are two plates, a little apart.
            x: at.x + Tokens.spacingXs / 2
            y: at.y
            width: root.cellW - Tokens.spacingXs
            height: modelData.rows * root.cellH - Tokens.spacingXs
            radius: Tokens.radiusControl
            color: Appearance.withAlpha((root.brightUnderGroup ? Appearance.lightColors : Appearance.darkColors).text, Tokens.desktopIconGroupPlateOpacity)
        }
    }

    // The groups' tiles.
    Repeater {
        model: ScriptModel {
            values: root.groupTiles
            objectProp: "key"
        }

        delegate: DesktopIcon {
            id: groupTile

            required property var modelData

            objectName: "desktopGroup"
            visible: !CaptureState.hidesDesktopIcons
            name: modelData.key
            isDir: false
            filePath: ""
            volumeLabel: root.kindName(modelData.kind)
            count: modelData.count
            note: qsTr("%n files", "", modelData.count)
            kindIcon: Logic.KIND_ICONS[modelData.kind]
            open: root.openGroup === modelData.key
            iconSize: root.iconSize
            width: root.cellW
            height: root.cellH
            x: root.rectOf(modelData.key).x
            y: root.rectOf(modelData.key).y
            selected: root.currentGroup === modelData.key
            key: root.isKey
            movable: false
            onPressedIcon: (modifiers, right) => root.pressTile(modelData.key)
            onActivated: root.toggleGroup(modelData.key)
            onMenuRequested: (px, py) => root.openMenu("group", px, py)
        }
    }

    Repeater {
        model: ScriptModel {
            values: root.shown
            objectProp: "name"
        }

        delegate: DesktopIcon {
            id: icon

            required property var modelData

            // Hide Desktop Icons (capture): hidden while a capture is made; the layout and the selection stay.
            visible: !CaptureState.hidesDesktopIcons
            name: modelData.name
            isDir: modelData.isDir
            filePath: modelData.path
            stamp: modelData.stamp
            volumeLabel: modelData.label
            launcherLook: text => root.files.launcherLook(modelData.name, text)
            launchersRead: root.files.launchersRead
            iconSize: root.iconSize
            width: root.cellW
            height: root.cellH
            folderColor: root.files.folderStyle(modelData.name).color
            folderGlyph: root.files.folderStyle(modelData.name).glyph
            x: root.rectOf(modelData.name).x
            y: root.rectOf(modelData.name).y
            selected: root.selected[modelData.name] === true
            // The keyboard stays on the desktop: a screen reader says the icon the arrows reach from this (R-8.2).
            Accessible.focused: root.activeFocus && root.current === modelData.name
            dropTarget: root.dropFolder === modelData.name
            key: root.isKey
            renaming: root.renaming === modelData.name
            renameError: root.renameError
            dragPaths: root.selectedPaths
            dragNames: root.selectedVolumes.concat(root.selectedNames)
            onPressedIcon: (modifiers, right) => root.press(modelData.name, modifiers, right)
            onTappedIcon: modifiers => root.tap(modelData.name, modifiers)
            onDragActiveChanged: root.dragging = icon.dragActive
            onActivated: root.openNames([modelData.name])
            onMenuRequested: (px, py) => root.openMenu(Logic.isVolume(modelData.name) ? "volume" : "icon", px, py)
            onRenameEdited: text => root.renameDraft = text
            onRenameAccepted: text => root.commitRename(modelData.name, text, false)
            onRenameCancelled: root.endRename()
            onRenameFocusLost: root.renameFocusLost(modelData.name)
        }
    }

    // More items than slots: the last slot says how many are not shown, and opens the desktop's folder, which has them all.
    DesktopIcon {
        objectName: "desktopMore"
        visible: root.more !== null && !CaptureState.hidesDesktopIcons
        name: root.moreKey
        isDir: true
        filePath: root.files.dir
        volumeLabel: root.more !== null ? qsTr("%n more items", "", root.more.count) : ""
        symbol: "ellipsis-circle"
        iconSize: root.iconSize
        width: root.cellW
        height: root.cellH
        readonly property var at: root.more !== null ? Logic.slotPos(root.more.col, root.more.row, root.areaW, root.cellW, root.cellH) : ({x: 0, y: 0})
        x: PixelGrid.snap(root.leftInset + at.x, root.pixelRatio)
        y: PixelGrid.snap(root.topInset + at.y, root.pixelRatio)
        selected: root.moreCurrent
        key: root.isKey
        movable: false
        onPressedIcon: (modifiers, right) => root.pressTile(root.moreKey)
        onActivated: root.openMore()
        onMenuRequested: (px, py) => root.openMenu("desktop", px, py)
    }

    // Rubber band.
    Rectangle {
        visible: root.band !== null
        x: root.band ? root.band.x : 0
        y: root.band ? root.band.y : 0
        width: root.band ? root.band.w : 0
        height: root.band ? root.band.h : 0
        radius: Tokens.desktopIconSelectionRadius / 2
        color: Appearance.withAlpha(Appearance.colors.accent, Tokens.desktopIconRubberBandOpacity)
        // One device pixel (UI audit 2026-11-05, LOW).
        border.width: PixelGrid.hairline(PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
        border.color: Appearance.withAlpha(Appearance.colors.accent, Tokens.desktopIconSelectionOpacity)
    }

    // Context menu: a PopupWindow with a grab, anchored to the desktop surface. It draws above windows and gets
    // the keyboard; Esc and an item hand it back to the desktop, a click elsewhere dismisses it (swallowed).
    // qmllint disable uncreatable-type
    PopupWindow {
        // qmllint enable uncreatable-type
        id: menuPopup

        // The popup covers the whole desktop surface and never resizes or repositions: the menu is placed inside it by
        // MenuPlace.place (pure) and a submenu opens inside it too (PopupMenu.bounds), so nothing the compositor does to fit
        // a growing popup (flip, slide) can move the menu once it is open (a context menu stays where it opened).
        // qmllint disable missing-type incompatible-type
        anchor.window: root.hostWindow
        anchor.rect: Qt.rect(0, 0, root.hostWindow.width, root.hostWindow.height)
        anchor.edges: Edges.Top | Edges.Left
        anchor.gravity: Edges.Bottom | Edges.Right
        anchor.adjustment: PopupAdjustment.None
        // qmllint enable missing-type incompatible-type
        implicitWidth: Math.max(1, root.hostWindow.width)
        implicitHeight: Math.max(1, root.hostWindow.height)
        color: "transparent"
        grabFocus: true
        // qmllint disable missing-type incompatible-type
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && visible ? menuBlur : null
        // qmllint enable missing-type incompatible-type

        // A new surface at each opening, sometimes drawn before the compositor has told it its scale: the menu then stayed small, away
        // from the pointer (audit of 2026-12-25).
        RepaintOnResize {}

        // Dismissed by the compositor (a click elsewhere): the grab ended, the click was swallowed.
        onVisibleChanged: {
            if (visible) {
                (menuLoader.item as Item)?.forceActiveFocus();
                return;
            }
            if (root.menuOpen) {
                root.menuKind = "";
                root.focusEvent({
                    type: "menuClosed",
                    how: "outside"
                });
            }
        }

        Region {
            id: menuBlur
            item: menuLoader
            radius: Tokens.radiusMenu

            Region {
                item: (menuLoader.item as PopupMenu)?.submenuItem ?? null
                radius: Tokens.radiusMenu
            }
        }

        // A click anywhere outside the menu and its open submenu dismisses it, and is swallowed (the compositor did this
        // when the popup was only as large as the menu; the popup now covers the screen, so the shell does).
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                const menu = menuLoader.item as PopupMenu;
                if (!menu || !menu.containsPoint(mouse.x, mouse.y))
                    menuPopup.visible = false;
            }
        }

        Loader {
            id: menuLoader
            // Where the menu opens: right of and below the pointer, flipped or slid to stay on the screen (MenuPlace.place). It
            // reads the menu's own size only, never an open submenu's.
            readonly property point placed: MenuPlace.place({x: root.menuAt.x, y: root.menuAt.y}, {w: (item as Item)?.width ?? 0, h: (item as Item)?.height ?? 0}, {w: menuPopup.width, h: menuPopup.height}, Tokens.panelPopupMargin)
            x: placed.x
            y: placed.y
            active: root.menuKind !== ""
            sourceComponent: IconMenu {
                bounds: menuPopup.contentItem
                kind: root.menuKind
                showKeyHints: root.fileKeyActions
                undoable: root.files.lastChange
                itemsHere: root.iconsHere
                aboutWallpaper: root.screen !== null && WallpaperState.aboutEntry(root.screen.name) !== null
                count: root.selectedNames.length
                singleName: root.menuKind === "volume" ? (root.files.volume(root.selectedVolumes[0] ?? "")?.label ?? "") : root.selectedNames.length === 1 ? root.selectedNames[0] : ""
                pasteCount: root.files.clipboardPaths.length
                pasteContent: root.files.clipboardContent
                openWithApps: root.files.openWithApps
                openWithReady: root.files.openWithReady
                iconSize: Settings.desktopIconSize
                keptOrder: root.keptOrder
                groupKinds: Settings.desktopGroupKinds
                groupOpen: root.openGroup === root.current
                onChoose: action => root.applyMenu(action)
                onCloseRequested: root.closeMenu("esc")
            }
            onLoaded: (item as Item).forceActiveFocus()
        }
    }

    // "About This Wallpaper": the attribution card. Esc, Return, Space and Close dismiss it; a click elsewhere too (swallowed).
    // qmllint disable uncreatable-type
    PopupWindow {
        // qmllint enable uncreatable-type
        id: aboutPopup

        // qmllint disable missing-type incompatible-type
        anchor.window: root.hostWindow
        anchor.rect: Qt.rect(root.menuAt.x, root.menuAt.y, 1, 1)
        anchor.edges: Edges.Top | Edges.Left
        anchor.gravity: Edges.Bottom | Edges.Right
        anchor.adjustment: PopupAdjustment.All
        // qmllint enable missing-type incompatible-type
        implicitWidth: (aboutLoader.item as Item)?.width ?? 1
        implicitHeight: (aboutLoader.item as Item)?.height ?? 1
        color: "transparent"
        grabFocus: true
        // qmllint disable missing-type incompatible-type
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && visible ? aboutBlur : null
        // qmllint enable missing-type incompatible-type

        onVisibleChanged: {
            if (visible) {
                (aboutLoader.item as Item)?.forceActiveFocus();
                return;
            }
            if (root.aboutOpen) {
                root.aboutOpen = false;
                root.focusEvent({
                    type: "menuClosed",
                    how: "outside"
                });
            }
        }

        Region {
            id: aboutBlur
            item: aboutLoader
            // The card is the one popover (AttributionCard, Popover): its corner.
            radius: Tokens.radiusPopover
        }

        RepaintOnResize {}

        Loader {
            id: aboutLoader
            active: root.aboutOpen
            sourceComponent: AttributionCard {
                entry: (root.screen && WallpaperState.aboutEntry(root.screen.name)) || ({})
                onCloseRequested: root.closeAbout("esc")
            }
            onLoaded: (item as Item).forceActiveFocus()
        }
    }
}
