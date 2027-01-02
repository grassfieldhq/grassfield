pragma ComponentBehavior: Bound
import QtQuick
import "MenuNav.js" as MenuNav
import "MenuPlace.js" as MenuPlace
import "TypeAhead.js" as TypeAhead

// Menu on the frosted material. The host window supplies the blur region (see Material).
// model: [{id, text, name?, shortcut?, detail?, iconName?, imageSource?, glyph?, enabled?, checked?, destructive?, separator?, header?,
//          submenu?: [...], alternate?: {...}}]
// name: an item's name put in place of text's "%1", shortened in its middle to menu.nameMaxWidth (MenuItem.name).
// glyph: a tiling glyph ({zones, own}, MenuItem) in the icon's place. header: a section title row (text only, never selected).
// alternate: the row shown instead while Alt is held (Option alternates: Window > Move & Resize > Arrange), in this
// menu and in its submenus.
// A row may also be a swatch row (SwatchRow): {id, swatches: [{id, color, name, state}], caption?, enabled?, accessibleName?};
// choosing a swatch activates the swatch object itself (its own id).
// Keyboard: Up/Down/Home/End move, Return/Space activate, Right opens a submenu, Left closes it, Esc closes; on a
// swatch row Left/Right move between the swatches; typing the first letters of a row selects it (TypeAhead).
// Pointer: a pointer on its way to the open submenu does not give the highlight to the rows it crosses (submenu aim,
// MenuNav.aimsAtSubmenu); it stops or turns away, and the row under it takes it (at most Tokens.menuSubmenuAimMs later).
FocusScope {
    id: root

    property var model: []
    property int currentIndex: -1
    // The swatch under the keyboard cursor when the current row is a swatch row.
    property int swatchIndex: 0
    property bool isSubmenu: false
    // Whether Alt (Option) is down, live while the menu has the keyboard (a host shows its Option variants: the Dock menu).
    // A submenu does not accept the Alt events, so they reach the top-level menu through the item tree.
    property bool altHeld: false
    // Alt held in the menu that opened this submenu (a submenu opened by the pointer never has the keyboard).
    property bool inheritedAlt: false
    readonly property bool alternatesShown: root.altHeld || root.inheritedAlt
    // The rows as shown: each row's alternate while Alt is held.
    readonly property var displayModel: (root.model || []).map(item => root.alternatesShown && item && item.alternate ? item.alternate : item)
    property string accessibleName: ""
    // Drawn on the Opaque Mist: a host in a surface with no blur region for the menu.
    property bool opaque: false
    // Index of the row whose submenu is open, -1 if none.
    property int openIndex: -1
    // Optional area that submenus stay inside (an app window's menu layer): a submenu that would cross its right edge
    // opens to the left of the menu, and one that would cross its bottom edge moves up. null: no limit.
    property Item bounds: null
    // The open submenu (null when none): a host sized to its own window (a PopupWindow) grows to include it and gives
    // it a blur region of its own.
    readonly property Item submenuItem: submenuLoader.item as Item
    // Size of the menu together with its open submenus (no bounds: they open to the right and below), for that host.
    // Not childrenRect: reading it inside the host's binding re-enters the binding (binding loop on implicitWidth).
    readonly property size extent: {
        const sub = submenuLoader.item as PopupMenu;
        return Qt.size(Math.max(width, sub ? submenuLoader.x + sub.extent.width : 0), Math.max(height, sub ? submenuLoader.y + sub.extent.height : 0));
    }

    // The pointer came onto this menu (a submenu tells the menu that opened it: the pointer reached it, its aim ends).
    signal pointerArrived
    // A leaf item was chosen; `byPointer`: by a click or a release over its row (false: Return or Space). A host that opens
    // a popup for the item passes it on (the shell's Popups.withPointer), so that a ring shows on open after a key only.
    signal activated(var item, bool byPointer)
    // Esc on the top-level menu.
    signal closeRequested
    // Right on a row without a submenu (also inside a submenu) or Left in the top-level menu: the menu bar opens the
    // next (+1) or previous (-1) title's menu. Other hosts ignore it.
    signal menuStepRequested(int direction)

    readonly property Item surface: material

    // ---- A menu taller than its room (audit of 2026-12-24, D7: the end of a file's menu was cut by a small window, out of reach) ----
    // The most the menu may be tall: its bounds less a margin at each end; a host with no bounds gives its own. Past it the rows
    // scroll between two strips with a chevron: under the wheel, a pointer resting on a strip, and the keyboard, which always keeps its
    // row in view.
    property real maximumHeight: root.bounds ? root.bounds.height - 2 * Tokens.spacingSm : Infinity
    readonly property real contentHeight: column.implicitHeight + 2 * root.padding
    readonly property bool scrolls: root.contentHeight > root.maximumHeight
    readonly property real stripHeight: root.scrolls ? PixelGrid.snap(Tokens.menuScrollStrip, root.pixelRatio) : 0
    readonly property real scrollMax: root.scrolls ? Math.max(0, column.implicitHeight - viewport.height) : 0
    property real scrollY: 0
    onScrollMaxChanged: root.scrollY = Math.min(root.scrollY, root.scrollMax)

    // Moves the rows by `by` px (down: positive); an open submenu closes, its row moves away from it.
    function scrollBy(by: real): void {
        const to = Math.max(0, Math.min(root.scrollMax, root.scrollY + by));
        if (to === root.scrollY)
            return;
        root.scrollY = to;
        root.endAim();
        if (root.openIndex >= 0)
            root.openIndex = -1;
    }

    // Brings row `index` whole into view.
    function reveal(index: int): void {
        const row = root.scrolls ? rows.itemAt(index) : null;
        if (row)
            root.scrollY = Math.max(0, Math.min(root.scrollMax, Math.max(row.y + row.height - viewport.height, Math.min(root.scrollY, row.y))));
    }

    // The least width (a pop-up button's list covers its button: ComboBox sets it).
    property real minimumWidth: Tokens.menuMinWidth
    // Widest row; a Column sizes by width, not implicitWidth, so rows report through measure().
    property real rowsWidth: 0

    // Whole pixels: the menu's right edge, its rim and the right-aligned shortcuts stay sharp. Never wider than menu.maxWidth: a
    // longer label is shortened in its middle (MenuItem; UI audit 2026-11-05 U10).
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073): the menu's size and padding are whole device pixels, so
    // its rows, separators and highlight land on the grid at every scale (UI audit of 2026-12-12, C2 and P5).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real padding: PixelGrid.snap(Tokens.menuPadding, root.pixelRatio)
    width: PixelGrid.snapUp(Math.max(root.minimumWidth, Math.min(Tokens.menuMaxWidth, rowsWidth + 2 * root.padding)), root.pixelRatio)
    height: PixelGrid.snapUp(Math.min(root.contentHeight, Math.max(0, root.maximumHeight)), root.pixelRatio)
    activeFocusOnTab: true
    Accessible.role: Accessible.PopupMenu
    Accessible.name: root.accessibleName

    function measure(): void {
        let widest = 0;
        for (let i = 0; i < rows.count; i++) {
            const row = rows.itemAt(i);
            if (row)
                widest = Math.max(widest, row.implicitWidth);
        }
        rowsWidth = widest;
        // The Column places its rows at the next polish, so until then the menu is only its padding tall: a caller that
        // measures before showing (ComboBox places the list over its value) would place a 10 px menu. Lay out now.
        column.forceLayout();
    }

    onDisplayModelChanged: Qt.callLater(measure)

    // Per row: whether the menu holds a checkable row, so that every label starts after the check column (the check
    // hangs in a fixed leading column). A row is checkable when its model entry has a `checked` field.
    readonly property var checkColumns: {
        // The check sits in a leading column that the whole menu keeps: once any row is checkable, every label of the
        // menu starts after that column, so a checked window title lines up with Minimize, Zoom and the other rows.
        const out = [];
        const m = root.displayModel;
        const any = m.some(item => item && item.checked !== undefined);
        for (let i = 0; i < m.length; i++)
            out[i] = any && !(m[i] && m[i].separator);
        return out;
    }

    function closeSubmenu(): void {
        openIndex = -1;
        root.forceActiveFocus();
    }

    // `byKey`: opened with the keyboard, so its first row is highlighted; opened by the pointer it has no highlight
    // until the pointer or a key selects a row.
    property bool submenuByKey: false

    function openSubmenuAt(index: int, focusIt: bool, byKey: bool): void {
        submenuByKey = byKey;
        openIndex = index;
        if (focusIt)
            Qt.callLater(() => {
                if (submenuLoader.item)
                    (submenuLoader.item as Item).forceActiveFocus();
            });
    }

    // The pointer chose the row (a click, a release over it).
    function activateIndex(index: int): void {
        const item = root.displayModel[index];
        if (!MenuNav.selectable(item))
            return;
        if (MenuNav.hasSubmenu(item))
            openSubmenuAt(index, true, false);
        else if (MenuNav.hasSwatches(item))
            root.activateSwatch(index, root.swatchIndex, true);
        else
            root.activated(item, true);
    }

    function activateSwatch(index: int, swatch: int, byPointer: bool): void {
        const item = root.displayModel[index];
        if (MenuNav.selectable(item) && MenuNav.hasSwatches(item) && swatch >= 0 && swatch < item.swatches.length)
            root.activated(item.swatches[swatch], byPointer);
    }

    // ---- Pointer relay (press, drag, release) ----
    // The pointer is held by another surface (the menu bar: its implicit grab, while the button that opened this menu is
    // down), so the rows get no pointer events of their own. That surface reports the pointer here, in the coordinates of
    // this menu's window (scene), and the menu does what hovering and clicking would do.

    // True when the point is inside this menu or inside its open submenus.
    function containsPoint(x: real, y: real): bool {
        const p = root.mapFromItem(null, x, y);
        if (p.x >= 0 && p.y >= 0 && p.x < root.width && p.y < root.height)
            return true;
        const sub = submenuLoader.item as PopupMenu;
        return sub ? sub.containsPoint(x, y) : false;
    }

    // Index of the selectable row of this menu under the point, -1 for none (a separator, a disabled row, outside).
    function rowAt(x: real, y: real): int {
        const p = root.mapFromItem(null, x, y);
        if (p.y < viewport.y || p.y >= viewport.y + viewport.height)
            return -1;
        for (let i = 0; i < rows.count; i++) {
            const row = rows.itemAt(i);
            if (!row || !MenuNav.selectable(root.displayModel[i]))
                continue;
            const q = row.mapFromItem(root, p.x, p.y);
            if (q.x >= 0 && q.y >= 0 && q.x < row.width && q.y < row.height)
                return i;
        }
        return -1;
    }

    // Highlights the row under the point like a hover (a submenu row opens its submenu, a plain row closes an open one) and
    // follows the pointer into an open submenu. Off every row the highlight clears, except on the row whose submenu is open.
    function trackPointer(x: real, y: real): void {
        const sub = submenuLoader.item as PopupMenu;
        if (sub && sub.containsPoint(x, y)) {
            root.endAim();
            sub.trackPointer(x, y);
            return;
        }
        const p = root.mapFromItem(null, x, y);
        const i = root.rowAt(x, y);
        if (i < 0) {
            root.aimPoint = p;
            root.aimKnown = true;
            if (root.openIndex < 0)
                root.currentIndex = -1;
            return;
        }
        root.hoverRow(i, p);
    }

    // ---- Submenu aim (MenuNav.aimsAtSubmenu) ----
    // The pointer's last place over this menu (its coordinates; aimKnown false: not since it came in), and the row it crossed on
    // its way to the open submenu (-1: none), which takes the highlight when the pointer stops there or turns away.
    property point aimPoint: Qt.point(0, 0)
    property bool aimKnown: false
    property int aimIndex: -1

    // The open submenu's box in this menu's coordinates (null: none open).
    function submenuRect(): var {
        const sub = submenuLoader.item as Item;
        return sub ? {x: submenuLoader.x, y: submenuLoader.y, width: sub.width, height: sub.height} : null;
    }

    // The pointer is over row `index` at `p` (this menu's coordinates): the row takes the highlight, unless the pointer is on
    // its way to the open submenu; then the row waits, for menu.submenuAimMs at most. A disabled row counts as off every row
    // (trackPointer): the highlight clears, except on the row whose submenu is open.
    function hoverRow(index: int, p: point): void {
        if (root.pointerRests(p))
            return;
        // A copy: a point read from a property follows the property (a value type reference), and aimPoint changes below.
        const from = root.aimKnown ? {x: root.aimPoint.x, y: root.aimPoint.y} : null;
        root.aimPoint = p;
        root.aimKnown = true;
        if (!MenuNav.selectable(root.displayModel[index])) {
            // Only a pointer that moved over this menu: a resting one is reported again whenever the rows redraw (and one
            // just arrived has no path yet), and must not take away the highlight the keys gave.
            const moved = from !== null && (from.x !== p.x || from.y !== p.y);
            if (moved && root.openIndex < 0) {
                root.endAim();
                root.currentIndex = -1;
            }
            return;
        }
        if (root.openIndex >= 0 && index !== root.openIndex && MenuNav.aimsAtSubmenu(from, p, root.submenuRect())) {
            root.aimIndex = index;
            aimTimer.restart();
            return;
        }
        root.endAim();
        root.takeHover(index);
    }

    // The keys moved the highlight last. A pointer that rests where it was then never takes it back: the rows that scroll or redraw
    // under it report it again (Home in a long list gave the highlight, and Return, to the row that slid under the pointer).
    property bool keysLed: false

    // Whether the pointer at `p` (this menu's coordinates) only rests there while the keys lead: its place is noted, nothing more.
    // The first report of a pointer the menu had not heard of yet is such a rest too; the next move counts.
    function pointerRests(p: point): bool {
        if (!root.keysLed)
            return false;
        if (root.aimKnown && (Math.abs(root.aimPoint.x - p.x) >= 0.5 || Math.abs(root.aimPoint.y - p.y) >= 0.5)) {
            root.keysLed = false;
            return false;
        }
        root.aimPoint = p;
        root.aimKnown = true;
        return true;
    }

    function endAim(): void {
        aimTimer.stop();
        root.aimIndex = -1;
    }

    // The row takes the highlight: a submenu row opens its submenu, a plain row closes an open one.
    function takeHover(index: int): void {
        root.currentIndex = index;
        if (MenuNav.hasSubmenu(root.displayModel[index])) {
            if (root.openIndex !== index)
                root.openSubmenuAt(index, false, false);
        } else if (root.openIndex !== -1) {
            root.openIndex = -1;
        }
    }

    Timer {
        id: aimTimer
        interval: Tokens.menuSubmenuAimMs
        onTriggered: {
            const i = root.aimIndex;
            root.aimIndex = -1;
            if (i >= 0)
                root.takeHover(i);
        }
    }

    // The pointer on this menu: the menu that opened it ends its aim. Gone: the next path starts afresh.
    HoverHandler {
        id: menuHover
        onHoveredChanged: {
            if (hovered)
                root.pointerArrived();
            else
                root.aimKnown = false;
        }
    }

    // ---- Type to select (TypeAhead) ----
    property var typeState: null

    // The rows as type-ahead reads them: the label of each row that can be selected (its name in its "%1"), null for the others
    // (separators, headers, disabled rows, swatch rows).
    function typeLabels(): var {
        return root.displayModel.map(item => MenuNav.selectable(item) && !MenuNav.hasSwatches(item) && item.text !== undefined
            ? String(item.text).replace("%1", item.name !== undefined ? item.name : "") : null);
    }

    // A printable key: extends the prefix (or starts one after a pause) and selects the first row it begins; true if taken.
    function typeAhead(text: string, chord: bool): bool {
        const t = TypeAhead.key(root.typeState, text, chord, root.typeLabels(), root.currentIndex, Date.now(), Tokens.controlTypeAheadResetMs);
        root.typeState = t;
        if (t.taken && t.index >= 0) {
            root.endAim();
            root.currentIndex = t.index;
            root.reveal(t.index);
        }
        return t.taken;
    }

    // The button was released at the point: the row under it runs (a submenu row opens its submenu and the menu stays open).
    // Returns false, and does nothing, when the point is on no selectable row (or on a swatch row): the menu stays open.
    function releasePointer(x: real, y: real): bool {
        const sub = submenuLoader.item as PopupMenu;
        if (sub && sub.containsPoint(x, y))
            return sub.releasePointer(x, y);
        const i = root.rowAt(x, y);
        if (i < 0 || MenuNav.hasSwatches(root.displayModel[i]))
            return false;
        root.currentIndex = i;
        root.activateIndex(i);
        return true;
    }

    // Entering a row with the keyboard starts on its first swatch.
    onCurrentIndexChanged: root.swatchIndex = 0

    function keyName(key: int): string {
        switch (key) {
        case Qt.Key_Down:
            return "down";
        case Qt.Key_Up:
            return "up";
        case Qt.Key_Left:
            return "left";
        case Qt.Key_Right:
            return "right";
        case Qt.Key_Return:
        case Qt.Key_Enter:
            return "return";
        case Qt.Key_Space:
            return "space";
        case Qt.Key_Escape:
            return "escape";
        case Qt.Key_Home:
            return "home";
        case Qt.Key_End:
            return "end";
        }
        return "";
    }

    // The Alt key itself decides on its own press and release (whether a toolkit counts a modifier's own press in `modifiers`
    // varies); any other key reports the modifiers as they are.
    Keys.onReleased: event => {
        root.altHeld = event.key === Qt.Key_Alt ? false : (event.modifiers & Qt.AltModifier) !== 0;
    }

    Keys.onPressed: event => root.keyPressed(event)

    // A key for the menu; a host whose text keeps the focus while the menu is open passes its own on (TextMenu).
    function keyPressed(event: var): void {
        root.keysLed = true;
        root.altHeld = event.key === Qt.Key_Alt || (event.modifiers & Qt.AltModifier) !== 0;
        root.endAim();
        // Letters select by their first letters; Space too while a prefix is being typed (alone it activates).
        const chord = (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) !== 0;
        if (root.typeAhead(event.text, chord)) {
            event.accepted = true;
            return;
        }
        const name = root.keyName(event.key);
        if (name === "")
            return;
        event.accepted = true;
        const result = MenuNav.handleKey(root.displayModel, root.currentIndex, name, root.isSubmenu);
        root.currentIndex = result.index;
        root.reveal(result.index);
        switch (result.action) {
        case "activate":
            if (MenuNav.hasSwatches(root.displayModel[root.currentIndex]))
                root.activateSwatch(root.currentIndex, root.swatchIndex, false);
            else
                root.activated(root.displayModel[root.currentIndex], false);
            break;
        case "swatchPrevious":
            root.swatchIndex = MenuNav.stepSwatch(root.displayModel[root.currentIndex], root.swatchIndex, -1);
            break;
        case "swatchNext":
            root.swatchIndex = MenuNav.stepSwatch(root.displayModel[root.currentIndex], root.swatchIndex, 1);
            break;
        case "openSubmenu":
            root.openSubmenuAt(root.currentIndex, true, true);
            break;
        case "close":
            root.closeRequested();
            break;
        case "closeSubmenu":
            // Handled by the parent menu through submenuLoader.
            root.closeRequested();
            break;
        case "nextMenu":
            root.menuStepRequested(1);
            break;
        case "previousMenu":
            root.menuStepRequested(-1);
            break;
        }
    }

    // False: the host draws the menu's Mist itself, in one shape with a tail (the Dock's menu).
    property alias surfaceDrawn: material.visible

    // The menu class, radius 12, rows 24 (docs/design-system.md sections 4.3 and 12.6); its shadow by class (section 7).
    Material {
        id: material
        mistClass: "menu"
        transparency: root.opaque ? 0 : Appearance.effectiveTransparency
        anchors.fill: parent
        radius: Tokens.radiusMenu
    }

    // A press on the menu stays the menu's: on a disabled row, a separator, a header or the padding it does nothing, where it
    // used to fall through to the host's click-outside area (the overlay's), which closed the menu.
    MouseArea {
        anchors.fill: parent
        onWheel: wheel => root.scrollBy(-(wheel.pixelDelta.y !== 0 ? wheel.pixelDelta.y : wheel.angleDelta.y / 120 * Tokens.menuItemHeight))
    }

    ScrollStrip {
        objectName: "menuScrollUp"
        y: root.padding
        rotation: 180
        usable: root.scrollY > 0
        onStepped: root.scrollBy(-Tokens.menuItemHeight)
    }

    ScrollStrip {
        objectName: "menuScrollDown"
        y: root.height - root.padding - height
        usable: root.scrollY < root.scrollMax
        onStepped: root.scrollBy(Tokens.menuItemHeight)
    }

    Item {
        id: viewport
        x: root.padding
        y: root.padding + root.stripHeight
        width: root.width - 2 * root.padding
        height: root.height - 2 * (root.padding + root.stripHeight)
        clip: root.scrolls

        Column {
            id: column
            y: -root.scrollY
            width: viewport.width

            Repeater {
                id: rows
                model: root.displayModel
                onItemAdded: root.measure()

                delegate: Item {
                    id: row

                    required property var modelData
                    required property int index

                    width: column.width
                    implicitWidth: loader.item ? (loader.item as Item).implicitWidth : 1
                    onImplicitWidthChanged: root.measure()
                    height: loader.item ? (loader.item as Item).implicitHeight : 0

                    Loader {
                        id: loader
                        width: row.width
                        sourceComponent: row.modelData.separator ? separatorComponent : row.modelData.header ? headerComponent : MenuNav.hasSwatches(row.modelData) ? swatchComponent : itemComponent
                    }

                    Component {
                        id: separatorComponent
                        MenuSeparator {}
                    }

                    // A section title, aligned with the labels of the rows below it.
                    Component {
                        id: headerComponent
                        MenuHeader {
                            text: row.modelData.text !== undefined ? row.modelData.text : ""
                            checkColumn: root.checkColumns[row.index] === true
                        }
                    }

                    Component {
                        id: swatchComponent
                        SwatchRow {
                            model: row.modelData.swatches
                            enabled: row.modelData.enabled !== false
                            caption: row.modelData.caption !== undefined ? row.modelData.caption : ""
                            accessibleName: row.modelData.accessibleName !== undefined ? row.modelData.accessibleName : ""
                            currentIndex: root.currentIndex === row.index ? root.swatchIndex : -1
                            onHoveredSwatch: swatch => {
                                if (root.pointerRests(menuHover.point.position))
                                    return;
                                if (root.openIndex !== -1)
                                    root.openIndex = -1;
                                root.currentIndex = row.index;
                                root.swatchIndex = swatch;
                            }
                            onChosen: swatch => root.activateSwatch(row.index, swatch, true)
                        }
                    }

                    Component {
                        id: itemComponent
                        MenuItem {
                            id: menuItem
                            text: row.modelData.text !== undefined ? row.modelData.text : ""
                            name: row.modelData.name !== undefined ? row.modelData.name : ""
                            shortcut: row.modelData.shortcut !== undefined ? row.modelData.shortcut : ""
                            detail: row.modelData.detail !== undefined ? row.modelData.detail : ""
                            iconName: row.modelData.iconName !== undefined ? row.modelData.iconName : ""
                            imageSource: row.modelData.imageSource !== undefined ? row.modelData.imageSource : ""
                            glyph: row.modelData.glyph !== undefined ? row.modelData.glyph : null
                            checked: row.modelData.checked === true
                            destructive: row.modelData.destructive === true
                            enabled: row.modelData.enabled !== false
                            hasSubmenu: MenuNav.hasSubmenu(row.modelData)
                            checkColumn: root.checkColumns[row.index] === true
                            highlighted: root.currentIndex === row.index
                            onHovered: root.hoverRow(row.index, root.mapFromItem(menuItem, menuItem.pointer.x, menuItem.pointer.y))
                            onClicked: root.activateIndex(row.index)
                        }
                    }
                }
            }
        }
    }

    // A strip at an end of a menu that scrolls: its chevron points where more rows are, and the rows move one at a time while the
    // pointer rests on it or a press holds it. At that end already, it is empty.
    component ScrollStrip: Item {
        id: strip

        property bool usable: false

        signal stepped

        x: root.padding
        width: root.width - 2 * root.padding
        height: root.stripHeight
        visible: root.scrolls
        Accessible.ignored: true

        Icon {
            anchors.centerIn: parent
            visible: strip.usable
            size: Tokens.menuIconSize
            name: "chevron-down"
            color: Appearance.colors.textSecondary
        }

        HoverHandler {
            id: stripHover
        }

        TapHandler {
            longPressThreshold: 0
            onTapped: strip.stepped()
        }

        Timer {
            running: strip.visible && strip.usable && stripHover.hovered
            repeat: true
            interval: Tokens.menuScrollStepMs
            onTriggered: strip.stepped()
        }
    }

    // Submenu position: right of the menu, top aligned with its row; flipped and shifted to stay inside `bounds`.
    // Both read the menu's own place: mapToItem alone never re-runs when the menu moves.
    function submenuX(width: real): real {
        const right = root.width - Tokens.menuSubmenuOverlap;
        if (!root.bounds)
            return right;
        void root.x;
        const origin = root.mapToItem(root.bounds, 0, 0);
        return MenuPlace.submenuX(origin.x, root.width, width, Tokens.menuSubmenuOverlap, root.bounds.width, Tokens.spacingSm);
    }

    function submenuY(rowY: real, height: real): real {
        if (!root.bounds)
            return rowY;
        void root.y;
        const origin = root.mapToItem(root.bounds, 0, 0);
        return MenuPlace.submenuY(origin.y, rowY, height, root.bounds.height, Tokens.spacingSm);
    }

    // Submenu. A Loader by URL: a component cannot instantiate its own type directly.
    Loader {
        id: submenuLoader
        readonly property real rowY: {
            const r = rows.itemAt(root.openIndex);
            return r ? r.y - root.scrollY + root.stripHeight : 0;
        }
        x: root.submenuX(submenuLoader.item ? (submenuLoader.item as Item).width : 0)
        y: root.submenuY(submenuLoader.rowY, submenuLoader.item ? (submenuLoader.item as Item).height : 0)
        // Its rows laid out before its first frame: its place depends on its size (it opened over the window's edge for a moment).
        onLoaded: (submenuLoader.item as PopupMenu).measure()
    }

    Binding {
        target: submenuLoader.item
        property: "inheritedAlt"
        value: root.alternatesShown
        when: submenuLoader.item !== null
    }

    Connections {
        target: submenuLoader.item
        ignoreUnknownSignals: true

        function onActivated(item: var, byPointer: bool): void {
            root.activated(item, byPointer);
        }

        function onMenuStepRequested(direction: int): void {
            root.menuStepRequested(direction);
        }

        function onCloseRequested(): void {
            root.closeSubmenu();
        }

        function onPointerArrived(): void {
            root.endAim();
        }
    }

    onOpenIndexChanged: {
        const item = root.displayModel[root.openIndex];
        if (root.openIndex >= 0 && MenuNav.hasSubmenu(item))
            submenuLoader.setSource("PopupMenu.qml", {model: item.submenu, isSubmenu: true, currentIndex: root.submenuByKey ? MenuNav.first(item.submenu) : -1, bounds: root.bounds});
        else
            submenuLoader.source = "";
    }
}
