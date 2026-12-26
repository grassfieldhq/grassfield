pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.services
import "Arrangement.js" as Arrangement

// The scrolling grid of the Apps panel: one AppsCell per item, virtualised (only the rows in view and a
// small buffer exist, pooled and reused). `items` is a list of display items {key, id, name, detail, rec, folder, apps}. As a list, one
// item a row. While the person's own arrangement is shown (`movable`) an item is dragged to another place: between two items a line says
// where it goes, on a folder or an app a ring says which takes it.
GridView {
    id: root

    property var items: []
    property int selectedIndex: -1
    // True while the keyboard (or a search) owns the selection ring.
    property bool ringVisible: false

    // Keep the scroll position when `items` is replaced (the installed apps changed), otherwise the view
    // returns to the top (a filter).
    property bool keepScroll: false
    // True once the cell pool has been filled by warmPool().
    property bool warmed: false

    // Deleting apps (ADR-0046), a static mode: while `editing` the removable apps stand on their plates with their Remove
    // buttons; `removable` is the controller's check of one item.
    property bool editing: false
    property var removable: item => false

    property bool list: false
    property bool movable: false

    signal activated(var item)
    signal deleteRequested(var item)
    signal holdStarted
    // The right button on an item, at a point of the grid.
    signal menuRequested(var item, real x, real y)
    // The drag's end: the item goes to place `index` of the order, or onto another one.
    signal movedTo(string id, int index)
    signal droppedOnto(string id, string target)

    // The drag: the item (null for none), the pointer in the content, and where it would land (Arrangement.dropAt).
    property var dragItem: null
    property point dragAt: Qt.point(0, 0)
    readonly property var landing: dragItem === null ? null : Arrangement.dropAt(dragAt.x, dragAt.y, count, list ? 1 : Math.max(1, Math.round(width / cellWidth)), cellWidth, cellHeight, list)
    readonly property int dragFrom: dragItem === null ? -1 : items.findIndex(i => i.id === dragItem.id)
    // The item that would take the one dragged: never itself, and a folder goes into nothing.
    readonly property int ontoIndex: landing !== null && landing.onto >= 0 && landing.onto !== dragFrom && !dragItem.folder && acceptsDrops ? landing.onto : -1
    // False in an open folder: a folder holds apps only.
    property bool acceptsDrops: true

    function endDrag(dropped: bool): void {
        const item = dragItem;
        const to = landing;
        const onto = ontoIndex;
        const from = dragFrom;
        dragItem = null;
        if (!dropped || item === null || to === null || from < 0)
            return;
        if (onto >= 0)
            root.droppedOnto(item.id, items[onto].id);
        else
            // The place among the others, itself taken out.
            root.movedTo(item.id, to.index > from ? to.index - 1 : to.index);
    }

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    keyNavigationEnabled: false
    // Delegates leaving the view are pooled and reused: a keystroke that brings back many rows
    // (clearing the field) rebinds cells instead of creating them.
    reuseItems: true
    // One row beyond the view is enough to scroll smoothly; the default buffer creates several more rows on every restore. While an item is
    // dragged every row stays: the cell that holds the pointer must not be reused as the grid scrolls.
    cacheBuffer: dragItem !== null ? Math.max(cellHeight, contentHeight) : cellHeight
    Accessible.role: Accessible.List
    Accessible.name: qsTr("Applications")

    model: ScriptModel {
        id: scriptModel
    }

    // The list is replaced in two steps (empty, then the new items): a filter reorders and drops most rows,
    // and rebinding the few pooled cells in view is much cheaper than diffing and moving every row.
    onItemsChanged: {
        const y = contentY;
        scriptModel.values = [];
        scriptModel.values = items;
        if (keepScroll) {
            forceLayout();
            // The margin above the first row is part of the way: a grid at its top stays there.
            contentY = Math.max(originY - topMargin, Math.min(y, originY + contentHeight + bottomMargin - height));
        }
    }

    // Scrolls to the first row, with its margin above it. positionViewAtBeginning() alone leaves a view that has never been
    // shown at contentY 0 (the first row 38 px under the chips' bottom, i.e. against them) until a later layout; laying out first
    // and setting the place ourselves is in place on the first opening already, before its first frame.
    function toBeginning(): void {
        forceLayout();
        positionViewAtBeginning();
        contentY = originY - topMargin;
    }

    // Fills the pool of cells without painting anything. The first change of a freshly built view destroys the
    // cells of the first layout and creates a second screenful (about 55 ms for 200 entries, offscreen), which
    // the first keystroke would pay. forceLayout() does that now: the owner calls it while the window is not
    // yet shown (idle time after the list is built), so neither the opening nor a keystroke pays. Once per view.
    function warmPool(): void {
        if (warmed || items.length < 2)
            return;
        warmed = true;
        scriptModel.values = items;
        forceLayout();
        scriptModel.values = [];
        scriptModel.values = items.slice().reverse();
        forceLayout();
        scriptModel.values = items;
        forceLayout();
    }

    // Near its top or its foot the grid scrolls under the drag.
    Timer {
        interval: Tokens.motionFast
        repeat: true
        running: root.dragItem !== null && root.interactive
        onTriggered: {
            const y = root.dragAt.y - root.contentY;
            const step = y < root.cellHeight / 2 ? -root.cellHeight / 2 : y > root.height - root.cellHeight / 2 ? root.cellHeight / 2 : 0;
            const next = Math.max(root.originY - root.topMargin, Math.min(root.originY + root.contentHeight + root.bottomMargin - root.height, root.contentY + step));
            if (step === 0 || next === root.contentY)
                return;
            root.dragAt = Qt.point(root.dragAt.x, root.dragAt.y + next - root.contentY);
            root.contentY = next;
        }
    }

    // Where the item goes, between two others.
    Rectangle {
        id: line
        objectName: "appsDropLine"
        parent: root.contentItem
        z: 2
        readonly property int cols: root.list ? 1 : Math.max(1, Math.round(root.width / root.cellWidth))
        readonly property int at: root.landing !== null ? root.landing.index : 0
        // The end of a row is said there, not at the start of the next one.
        readonly property bool rowEnd: !root.list && line.at > 0 && line.at % line.cols === 0 && root.dragAt.x > root.cellWidth * line.cols / 2
        visible: root.landing !== null && root.ontoIndex < 0 && line.at !== root.dragFrom && line.at !== root.dragFrom + 1
        color: Appearance.focusRingColor
        radius: Math.min(width, height) / 2
        x: root.list ? 0 : (line.rowEnd ? line.cols * root.cellWidth : (line.at % line.cols) * root.cellWidth) - width / 2
        y: root.list ? line.at * root.cellHeight - height / 2 : (Math.floor(line.at / line.cols) - (line.rowEnd ? 1 : 0)) * root.cellHeight + Tokens.spacingSm
        width: root.list ? root.cellWidth : Tokens.dropRingWidth
        height: root.list ? Tokens.dropRingWidth : Tokens.launcherIconSize
    }

    // The item under the pointer.
    TintedIcon {
        objectName: "appsDragged"
        parent: root.contentItem
        z: 3
        visible: root.dragItem !== null
        size: Tokens.launcherListIconSize
        x: root.dragAt.x - size / 2
        y: root.dragAt.y - size / 2
        source: root.dragItem === null ? "" : root.dragItem.folder ? ThemeIcons.appIcon("folder", "folder") : ThemeIcons.appIcon(root.dragItem.rec.icon, "application-x-executable")
        fallback: "app"
        fallbackLabel: root.dragItem?.name ?? ""
    }

    delegate: AppsCell {
        id: cell

        required property var modelData
        required property int index

        info: modelData
        cellW: root.cellWidth
        cellH: root.cellHeight
        selected: root.selectedIndex === index && root.ringVisible
        editing: root.editing
        removable: root.editing && root.removable(modelData)
        onActivated: root.activated(modelData)
        onDeleteRequested: root.deleteRequested(modelData)
        onHoldStarted: root.holdStarted()
        list: root.list
        movable: root.movable
        dragged: root.dragItem !== null && root.dragItem.id === modelData.id
        dropTarget: root.ontoIndex === index
        onMenuRequested: (x, y) => {
            const at = cell.mapToItem(root, x, y);
            root.menuRequested(modelData, at.x, at.y);
        }
        onDragMoved: (x, y) => {
            root.dragItem = modelData;
            root.dragAt = cell.mapToItem(root.contentItem, x, y);
        }
        onDragEnded: dropped => root.endDrag(dropped)
    }
}
