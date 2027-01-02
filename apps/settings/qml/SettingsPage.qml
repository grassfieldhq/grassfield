import QtQuick
import Grassfield.Ui

// Scrolling detail pane: the pane's heading, then the groups stacked with groupGap, contentMargin from the pane's sides and
// contentTop below the toolbar.
//
// The heading is the pane's title in the heading face (cahier des charges R-5.3.2, docs/design-system.md section 5: Settings
// titles its panes at 34/500; the UI audit of 2026-12-09, section 4 T2), with the pane's state under it when it has
// one (Battery's charge, `headingDetail`). The window toolbar shows the title only once the heading has scrolled under it
// (Main.qml headingInView), so the title is never shown twice.
Flickable {
    id: root

    property string title: ""
    // The heading's text: the title, or what the pane leads with instead (About: "Grassfield", the brand first; the toolbar, the
    // sidebar and the search keep the title).
    property string heading: root.title
    // A mark before the heading, declared by the pane (About: the Grassfield mark in the brand green, a GrassfieldMark); null
    // for none. Centred beside the heading.
    property Component headingMark: null
    // A pane may go without the heading (none does today); its toolbar then shows the title at once.
    property bool showHeading: root.title !== ""
    // The pane header's one other part, under the heading in the secondary colour: the pane's state (Battery: "Fully Charged") or
    // what it holds (General, Accessibility, Notifications); it wraps. The header cards are retired (UI audit of 2026-12-09, 5.10:
    // one pane header form).
    property string headingDetail: ""
    default property alias groups: column.data
    // The groups' left edge in the pane (a block that spans the whole pane, Wallpaper's line, starts this far to the left).
    readonly property real columnX: column.x
    // Where the heading ends in the content (0 without one): scrolled past it, the toolbar shows the title.
    readonly property real headingBottom: root.showHeading ? headingBlock.y + headingBlock.height : 0
    // Where the first group starts: under the heading, or at the content top when the pane shows none.
    readonly property real groupsTop: column.y

    // Scrolls just enough for `item`, one of the pane's own, to show whole (a note that says why an action failed); nothing when it
    // already does. `below`: what hangs under it (Here).
    function reveal(item: Item, below = 0): void {
        const top = item.mapToItem(root.contentItem, 0, 0).y;
        const bottom = top + item.height + below + Tokens.spacingMd;
        if (bottom > root.contentY + root.height)
            root.contentY = Math.max(0, Math.min(root.contentHeight - root.height, bottom - root.height));
        if (top < root.contentY)
            root.contentY = Math.max(0, top - Tokens.spacingMd);
    }

    // The row a search asked for (SettingsRow.place): scrolled to and marked for a moment. False when the pane has none of that name to
    // show (a row this computer does not have, or not yet).
    // `told`: José leads there (ADR-0127 D-6): she says "Here" beside it until the person has used it, instead of the mark.
    function showPlace(place: string, told = false): bool {
        const row = root.rowOf(column, place);
        here.row = null;
        if (row === null)
            return false;
        if (told)
            here.row = row;
        root.reveal(row, here.row !== null ? here.plateHeight + Tokens.spacingXs : 0);
        root.followed = row;
        followTimer.restart();
        if (markTimer.row !== null)
            markTimer.row.marked = false;
        if (told)
            return true;
        row.marked = true;
        markTimer.row = row;
        markTimer.restart();
        return true;
    }

    // A pane still being read grows above the row asked for (Updates: its status, the firmware): the row stays in sight until the person
    // scrolls, or for a few seconds.
    property SettingsRow followed: null
    onContentHeightChanged: {
        Qt.callLater(here.follow);
        if (root.followed !== null)
            Qt.callLater(root.follow);
    }
    onMovingChanged: root.followed = null

    function follow(): void {
        if (root.followed !== null)
            root.reveal(root.followed, here.row !== null ? here.plateHeight + Tokens.spacingXs : 0);
    }

    Timer {
        id: followTimer
        interval: 3 * Tokens.settingsRowMarkMs
        onTriggered: root.followed = null
    }

    function rowOf(item: Item, place: string): SettingsRow {
        for (const child of item.children) {
            if (!child.visible)
                continue;
            const row = child as SettingsRow;
            if (row !== null && row.place === place)
                return row;
            const inside = root.rowOf(child, place);
            if (inside !== null)
                return inside;
        }
        return null;
    }

    Timer {
        id: markTimer
        property SettingsRow row: null
        interval: Tokens.settingsRowMarkMs
        onTriggered: {
            if (markTimer.row !== null)
                markTimer.row.marked = false;
            markTimer.row = null;
        }
    }

    Here {
        id: here
        objectName: "josesHere"
        z: 1
        scarf: root.scarf
    }
    // The colour of José's headscarf, from the window.
    property string scarf: ""

    contentWidth: width
    contentHeight: restoreFoot.y + restoreFoot.height + Tokens.settingsContentMargin
    // The way back to the pane's original settings (Main.qml binds it to Restore.js; a pane with none shows nothing).
    readonly property alias foot: restoreFoot
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    // The pane's overlay scroll bar, shown while it scrolls or under the pointer (UI audit 2026-11-05 U30).
    ScrollBar.vertical: ScrollBar {
        // The pane fills the window's bottom right: clear its rounded corner (O7).
        windowCorner: true
    }
    Accessible.role: Accessible.Pane
    Accessible.name: root.title

    FocusInView {
        view: root
    }

    Column {
        id: headingBlock
        visible: root.showHeading
        x: column.x
        y: Tokens.settingsContentTop
        width: column.width
        // A mark taller than the heading (José's portrait) sets the line's height: the heading stands at its middle, and both keep their distance.
        readonly property bool tall: headingMark.visible && headingMark.height > paneHeading.implicitHeight
        spacing: headingBlock.tall ? Tokens.spacingMd : Tokens.spacingXs

        Item {
            width: parent.width
            height: headingBlock.tall ? headingMark.height : paneHeading.height

            Loader {
                id: headingMark
                objectName: "paneHeadingMark"
                active: root.headingMark !== null
                visible: headingMark.active
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: root.headingMark
            }

            Heading {
                id: paneHeading
                objectName: "paneHeading"
                x: headingMark.visible ? headingMark.width + (headingBlock.tall ? Tokens.spacingLg : Tokens.spacingSm) : 0
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x
                role: "page"
                text: root.heading
                // A narrow pane (fluid layout, R-8.5) breaks a long name over two lines before it ends in an ellipsis.
                wrapMode: Text.Wrap
                maximumLineCount: 2
            }
        }

        // Prose that wraps, never cut: a Text, not an ElidedText.
        Text {
            objectName: "paneHeadingDetail"
            visible: root.headingDetail !== ""
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCalloutLineHeight
            text: root.headingDetail
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCalloutSize
        }
    }

    Column {
        id: column
        objectName: "paneGroups"
        // Whole device pixels (PixelGrid, ADR-0073; GF-RQ-301): the groups' edges stay sharp when the pane is wider than the groups, and
        // every group of the page starts on the grid.
        readonly property real pixelRatio: PixelGrid.ratio(root.Window.window, Screen.devicePixelRatio)
        x: PixelGrid.snap(Math.max(Tokens.settingsContentMargin, (root.width - width) / 2), column.pixelRatio)
        y: PixelGrid.snap(root.showHeading ? headingBlock.y + headingBlock.height + Tokens.spacingLg : Tokens.settingsContentTop, column.pixelRatio)
        width: Math.min(Tokens.settingsContentMaxWidth, root.width - 2 * Tokens.settingsContentMargin)
        spacing: PixelGrid.snap(Tokens.settingsGroupGap, column.pixelRatio)
    }

    RestoreFoot {
        id: restoreFoot
        x: column.x
        y: column.y + column.height + (restoreFoot.shown ? column.spacing : 0)
        width: column.width
    }
}
