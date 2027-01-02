import QtQuick
import Grassfield.Ui

// A page of the Store: its heading at the height of Settings' pane headings (store.pageHeadingTop, R-5.3.2), then
// its content 40 pt in from both edges, scrolled under the toolbar (a fade of the window's colour there once it moves). The
// keys scroll it: Page Up and Down, Home and End, and the arrows when nothing inside takes them; an item the keyboard
// focuses (Tab, Shift+Tab) is scrolled into view. A page may have an action on its title's line (`titleActions`) and a band of
// colour from the window's top down behind its first content (`bandColor`, `bandHeight`: an app's page).
FocusScope {
    id: root

    property string title: ""
    property alias scroll: flick.contentY
    // A scroll to come back to (Back, Forward, a new snapshot): applied as soon as the page is tall enough for it.
    property real pendingScroll: -1

    function restoreScroll(y: real): void {
        root.pendingScroll = y;
        root.applyPending();
    }

    function applyPending(): void {
        if (root.pendingScroll < 0)
            return;
        const max = Math.max(0, flick.contentHeight - flick.height);
        flick.contentY = Math.min(root.pendingScroll, max);
        if (max >= root.pendingScroll)
            root.pendingScroll = -1;
    }
    // The item with the keyboard focus, when it is in this page's content or on its title's line: shown whole, below the toolbar.
    function reveal(item: Item): void {
        let p = item;
        while (p && p !== column && p !== header)
            p = p.parent;
        if (!p)
            return;
        const r = item.mapToItem(flick.contentItem, 0, 0, item.width, item.height);
        // What shows of the page: below the toolbar, with a margin on both sides.
        const viewTop = Tokens.windowUnifiedHeight + Tokens.storeFocusScrollMargin;
        const viewBottom = flick.height - Math.max(Tokens.storeFocusScrollMargin, root.bottomInset);
        let y = flick.contentY;
        if (r.y + r.height > y + viewBottom)
            y = r.y + r.height - viewBottom;
        if (r.y < y + viewTop)
            y = r.y - viewTop; // an item taller than the view shows its top
        root.pendingScroll = -1;
        flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), y));
    }

    readonly property Item focusedItem: root.Window.activeFocusItem
    onFocusedItemChanged: if (root.focusedItem)
        root.reveal(root.focusedItem)

    // The room the notices over the bottom of the page take (Main.qml): the page's end scrolls clear of them.
    property real bottomInset: 0

    // What stands at the right end of the title's line.
    property alias titleActions: actions.data
    // The band: opaque or a wash over the window's paper; the toolbar's edge takes it while it is under it.
    property color bandColor: "transparent"
    property real bandHeight: 0

    property alias flickable: flick
    default property alias content: column.data
    readonly property real contentWidth: Math.max(0, root.width - 2 * Tokens.storeContentMargin)
    property real spacing: Tokens.storeBlockGap
    // Where the content starts: spacing.xl under the heading (a section title in the small role comes next, one step further
    // than Settings' groups so the two headings read as two levels); at the hero's top on a page without one.
    property real headerHeight: root.title !== "" ? Math.round(pageTitle.y + pageTitle.height + Tokens.spacingXl) : Tokens.storeHeroTop

    Keys.onPressed: event => {
        const page = flick.height - Tokens.windowUnifiedHeight;
        const max = Math.max(0, flick.contentHeight - flick.height);
        let y = null;
        if (event.key === Qt.Key_PageDown || (event.key === Qt.Key_Space && !(event.modifiers & Qt.ShiftModifier)))
            y = flick.contentY + page;
        else if (event.key === Qt.Key_PageUp || (event.key === Qt.Key_Space && (event.modifiers & Qt.ShiftModifier)))
            y = flick.contentY - page;
        else if (event.key === Qt.Key_Down)
            y = flick.contentY + Tokens.storeKeyScrollStep;
        else if (event.key === Qt.Key_Up)
            y = flick.contentY - Tokens.storeKeyScrollStep;
        else if (event.key === Qt.Key_Home)
            y = 0;
        else if (event.key === Qt.Key_End)
            y = max;
        if (y !== null) {
            flick.contentY = Math.max(0, Math.min(max, y));
            event.accepted = true;
        }
    }

    Flickable {  // focus-ok: reveal() above: the page goes under its toolbar
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: header.height + column.implicitHeight + Math.max(Tokens.storePageBottom, root.bottomInset)
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        onContentHeightChanged: root.applyPending()
        // A scroll by the user wins over one still waiting.
        onMovementStarted: root.pendingScroll = -1

        ScrollBar.vertical: ScrollBar {
            // The page fills the window's bottom right: clear its rounded corner (O7).
            windowCorner: true
        }

        Rectangle {
            objectName: "pageBand"
            width: flick.width
            height: root.bandHeight
            visible: root.bandHeight > 0
            color: root.bandColor
        }

        Item {
            id: header
            width: flick.width
            height: root.headerHeight

            PageTitle {
                id: pageTitle
                objectName: "pageHeading"
                visible: root.title !== ""
                x: Tokens.storeContentMargin
                y: Tokens.storePageHeadingTop
                width: root.contentWidth - (actions.width > 0 ? actions.width + Tokens.spacingLg : 0)
                text: root.title
            }

            Row {
                id: actions
                anchors.right: parent.right
                anchors.rightMargin: Tokens.storeContentMargin
                anchors.verticalCenter: pageTitle.verticalCenter
                spacing: Tokens.spacingSm
            }
        }

        Column {
            id: column
            x: Tokens.storeContentMargin
            y: header.height
            width: root.contentWidth
            spacing: root.spacing
        }
    }

    // The scroll edge under the toolbar: the window's colour fading out over what scrolls beneath.
    Rectangle {
        width: parent.width
        height: Tokens.windowUnifiedHeight
        visible: flick.contentY > 0
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Appearance.colors.windowBackground
            }
            GradientStop {
                position: 1
                color: Appearance.withAlpha(Appearance.colors.windowBackground, 0)
            }
        }

        // The band's own colour there, as long as the band is under the toolbar.
        Rectangle {
            objectName: "bandEdge"
            anchors.fill: parent
            opacity: Math.max(0, Math.min(1, (root.bandHeight - flick.contentY) / height))
            visible: opacity > 0
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: root.bandColor
                }
                GradientStop {
                    position: 1
                    color: Appearance.withAlpha(root.bandColor, 0)
                }
            }
        }
    }
}
