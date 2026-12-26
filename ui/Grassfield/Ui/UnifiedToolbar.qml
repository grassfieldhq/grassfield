pragma ComponentBehavior: Bound
import QtQuick
import "WindowActions.js" as Actions

// The toolbar row of a Grassfield app window (ADR-0015): the window controls (the capsule, cahier des charges R-4.1), the
// window title and the app's toolbar items in one bar. The app declares the style and places its items; it never draws or wires
// the controls. Place it at the top of the window; it takes the width of its parent.
//
// style "unified": a 52 px row, the capsule centred in it, the title left-aligned and bold after the leading items.
// style "titlebar": a 32 px row with the capsule and a centred title (Show Card, Customize Folder).
// The capsule sits on the side `Appearance.controlsSide` says (left by default, right as a setting: R-4.1.5). A window with a
// sidebar puts one toolbar over the sidebar (`edges: "left"`, no title, no items) and one over the content (`edges: "right"`):
// the capsule is in the one that touches its side of the window.
//
// No line runs along the window's top edge: the key window's horizon line was retired (owner decision Q-44, R-4.1.8 as
// amended); the key window reads by its shadow, its filled capsule and its title.
//
// Items: `leading` (after the lights and before the title), `trailing` (right-aligned) and, for a layout of its own, the
// default property (a layer over the whole toolbar). Empty
// space is the window's drag area: a drag starts the compositor's interactive move (xdg_toplevel.move) and a double-click
// does what `doubleClickAction` says (`windows.titlebarDoubleClick`: fill, the default, or zoom: the zoom request, which the
// compositor plugin turns into Fill, ADR-0036 D78; minimize or none). The other button there opens the window's menu (A11-41).
Item {
    id: root

    // The QtQuick Window the toolbar belongs to.
    property var window: null
    // "unified" or "titlebar".
    property string style: "unified"
    property string title: ""
    property bool showTitle: true
    // This toolbar may hold the capsule (false for a toolbar that never does: an inner panel, Glance).
    property bool showControls: true
    // Which edges of the window this toolbar touches: "both" (the default), "left" (over a sidebar) or "right" (beside one). It
    // holds the capsule when it touches the capsule's side.
    property string edges: "both"
    // windows.titlebarDoubleClick of grassfield.json: "fill" (the settings default) or "zoom" (both the zoom request),
    // "minimize" or "none"; the apps start from "zoom" until they read the file.
    property string doubleClickAction: "zoom"
    property bool canMinimize: true
    property string accessibleName: qsTr("Toolbar")
    // `leading` (after the lights, before the title) and `trailing` (right-aligned) are rows of items; anything else a host
    // declares goes in `content`, a layer over the whole toolbar for a layout of its own (Preview's two-line title).
    property alias leading: leadingRow.data
    property alias trailing: trailingRow.data
    default property alias content: freeArea.data

    readonly property bool titlebarStyle: root.style === "titlebar"
    readonly property alias controls: lights
    readonly property string controlsSide: Appearance.controlsSide
    // The capsule is drawn here: this toolbar may hold it and touches its side of the window.
    readonly property bool holdsControls: root.showControls && (root.edges === "both" || root.edges === root.controlsSide)
    // Left edge of the leading items: after the capsule when it is on the left here, else the item inset.
    readonly property real contentStart: root.holdsControls && root.controlsSide === "left" ? Math.max(lights.reserve, Tokens.windowItemsInset) : Tokens.windowItemsInset
    // The room kept free at the right end for the capsule when it is on the right here, else the item inset: the trailing items
    // end there (a host that places items of its own keeps them left of `root.width - contentEnd`).
    readonly property real contentEnd: root.holdsControls && root.controlsSide === "right" ? Math.max(lights.reserve, Tokens.windowItemsInset) : Tokens.windowItemsInset
    // Where the title may start and end (the host reads them to place extra content).
    readonly property real titleStart: leadingRow.x + (leadingRow.children.length > 0 ? leadingRow.width + Tokens.windowItemsGap : 0)
    readonly property real titleEnd: trailingRow.children.length > 0 ? trailingRow.x - Tokens.windowItemsGap : root.width - root.contentEnd

    // What a double-click on empty space did last (tests read it; "" before any).
    property string lastDoubleClick: ""

    // The window's device pixels per logical pixel (PixelGrid, ADR-0073): the rows of items sit on the device grid, centred.
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    implicitHeight: root.titlebarStyle ? Tokens.windowTitlebarHeight : Tokens.windowUnifiedHeight
    height: implicitHeight
    Accessible.role: Accessible.ToolBar
    Accessible.name: root.accessibleName

    // A point of the drag area (its coordinates) is on the capsule: a press that starts there belongs to the controls, so a
    // drag from a button never moves the window and a double-click on them is not the toolbar's (client_chrome.sh 7).
    function onControls(x: real, y: real): bool {
        if (!root.holdsControls || !lights.visible)
            return false;
        const p = lights.mapFromItem(dragArea, x, y);
        return lights.overControls(p.x, p.y);
    }

    // A double-click on the empty space, before the action `doubleClickAction` names runs (a host with an action of its own,
    // a memo's collapse, sets "none" and acts on this).
    signal emptyDoubleClicked

    // The double-click, also callable by a host (a keyboard route to the same action).
    function doubleClicked(): void {
        root.emptyDoubleClicked();
        root.lastDoubleClick = Actions.doubleClick(root.window, root.doubleClickAction, root.canMinimize);
    }

    // Drag and double-click on the empty space: behind every item, so a press on a control never moves the window.
    Item {
        id: dragArea
        anchors.fill: parent
        z: -1

        DragHandler {
            id: dragHandler
            target: null
            acceptedButtons: Qt.LeftButton
            // Never from a control: a press on a button, a field or the capsule is that item's (it holds the grab), and a drag
            // that starts there must not take it over and move the window (a toolbar button tracks the pointer, its
            // click is not lost to a move). Qt's default lets a drag handler take over from items; only empty space moves.
            grabPermissions: PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
            // The threshold is Qt's own drag distance; the compositor then follows the pointer (ADR-0015, step 3). A drag
            // that started on the capsule is the capsule's (its press, then its release elsewhere: nothing).
            onActiveChanged: {
                if (active && root.window && !root.onControls(dragHandler.centroid.pressPosition.x, dragHandler.centroid.pressPosition.y))
                    root.window.startSystemMove();
            }
        }

        TapHandler {
            acceptedButtons: Qt.LeftButton
            onDoubleTapped: eventPoint => {
                if (!root.onControls(eventPoint.position.x, eventPoint.position.y))
                    root.doubleClicked();
            }
        }

        // The other button on the empty space: the window's menu, as on a titlebar the compositor plugin draws (docs/specs/compositor.md FR4d).
        TapHandler {
            acceptedButtons: Qt.RightButton
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: eventPoint => root.openWindowMenu(eventPoint.position.x, eventPoint.position.y)
        }
    }

    // What the window can do from its own bar; made when it is first asked for.
    readonly property bool resizable: !!root.window && (root.window.maximumWidth ?? 0) > (root.window.minimumWidth ?? 0)
    readonly property alias windowMenu: menuLoader.item
    function openWindowMenu(x: real, y: real): void {
        if (!root.window)
            return;
        menuLoader.active = true;
        const menu = menuLoader.item as MenuPopup;
        if (!menu)
            return;
        menu.items = Actions.menuRows(root.canMinimize, root.resizable, {minimize: qsTr("Minimize"), zoom: qsTr("Fill the Screen or Go Back"), fullScreen: qsTr("Enter Full Screen"), close: qsTr("Close Window")});
        // The keyboard goes back to what had it.
        menu.focusBack = root.Window.activeFocusItem;
        menu.openAt(x, y);
    }

    Loader {
        id: menuLoader
        active: false
        sourceComponent: MenuPopup {
            objectName: "windowMenu"
            parent: root
            accessibleName: qsTr("Window menu")
            onChosen: id => Actions.runMenu(root.window, id)
        }
    }

    WindowControls {
        id: lights
        x: root.controlsSide === "right" ? root.width - lights.implicitWidth : 0
        visible: root.holdsControls && !lights.fullScreen
        window: root.window
        style: root.style
        side: root.controlsSide
        canMinimize: root.canMinimize
    }

    Item {
        id: freeArea
        anchors.fill: parent
    }

    Row {
        id: leadingRow
        x: PixelGrid.snap(root.contentStart, root.pixelRatio)
        // Centred on the device grid, not on the logical one (anchors round a centre to whole logical pixels: 16.25 device px at
        // 1.25; UI audit of 2026-12-12, P9).
        y: PixelGrid.snap((root.height - leadingRow.height) / 2, root.pixelRatio)
        spacing: Tokens.windowItemsGap
    }

    ElidedText {
        id: titleText
        textFormat: Text.PlainText
        visible: root.showTitle
        anchors.verticalCenter: parent.verticalCenter
        x: root.titlebarStyle ? Math.max(root.titleStart, (root.width - Math.min(titleText.implicitWidth, root.titleEnd - root.titleStart)) / 2) : root.titleStart
        width: Math.max(0, Math.min(titleText.implicitWidth, root.titleEnd - titleText.x))
        text: root.title
        // Dimmed while the window is not key (ADR-0039 step 17).
        color: Appearance.looksKey(root.Window.window, root.Window.active) ? Appearance.colors.text : Appearance.withAlpha(Appearance.colors.text, Appearance.inactiveTextOpacity)
        font.family: Appearance.fontFamily
        font.pixelSize: root.titlebarStyle ? Tokens.typographyBodySize : Tokens.windowTitleSize
        font.weight: Tokens.typographyTitleWeight
        Accessible.role: Accessible.Heading
        Accessible.name: text
    }

    Row {
        id: trailingRow
        x: PixelGrid.snap(root.width - root.contentEnd - trailingRow.width, root.pixelRatio)
        y: PixelGrid.snap((root.height - trailingRow.height) / 2, root.pixelRatio)
        spacing: Tokens.windowItemsGap
    }
}
