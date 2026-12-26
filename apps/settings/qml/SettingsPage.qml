import QtQuick
import Grassfield.Ui

// Scrolling detail pane: the pane's heading, then the groups stacked with groupGap, contentMargin from the pane's sides and
// contentTop below the toolbar.
//
// The heading is the pane's title in the heading face (cahier des charges R-5.3.2, docs/design-system.md section 5: Settings
// titles its panes in Fraunces 34/500; the UI audit of 2026-12-09, section 4 T2), with the pane's state under it when it has
// one (Battery's charge, `headingDetail`). The window toolbar shows the title only once the heading has scrolled under it
// (Main.qml headingInView), so the title is never shown twice.
Flickable {
    id: root

    property string title: ""
    // The heading's text: the title, or what the pane leads with instead (About: "Grassfield", the brand first; the toolbar, the
    // sidebar and the search keep the title).
    property string heading: root.title
    // A mark before the heading, in its colour (About: the Grassfield mark in the brand green); "" for none.
    property string headingMark: ""
    property color headingMarkColor: Appearance.colors.text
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
    // already does.
    function reveal(item: Item): void {
        const top = item.mapToItem(root.contentItem, 0, 0).y;
        const bottom = top + item.height + Tokens.spacingMd;
        if (bottom > root.contentY + root.height)
            root.contentY = Math.max(0, Math.min(root.contentHeight - root.height, bottom - root.height));
        if (top < root.contentY)
            root.contentY = Math.max(0, top - Tokens.spacingMd);
    }

    // The row a search asked for (SettingsRow.place): scrolled to and marked for a moment. False when the pane has none of that name to
    // show (a row this computer does not have, or not yet).
    function showPlace(place: string): bool {
        const row = root.rowOf(column, place);
        if (row === null)
            return false;
        root.reveal(row);
        root.followed = row;
        followTimer.restart();
        if (markTimer.row !== null)
            markTimer.row.marked = false;
        row.marked = true;
        markTimer.row = row;
        markTimer.restart();
        return true;
    }

    // A pane still being read grows above the row asked for (Updates: its status, the firmware): the row stays in sight until the person
    // scrolls, or for a few seconds.
    property SettingsRow followed: null
    onContentHeightChanged: {
        if (root.followed !== null)
            Qt.callLater(root.follow);
    }
    onMovingChanged: root.followed = null

    function follow(): void {
        if (root.followed !== null)
            root.reveal(root.followed);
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

    Column {
        id: headingBlock
        visible: root.showHeading
        x: column.x
        y: Tokens.settingsContentTop
        width: column.width
        spacing: Tokens.spacingXs

        Item {
            width: parent.width
            height: paneHeading.height

            Icon {
                id: headingMark
                objectName: "paneHeadingMark"
                visible: root.headingMark !== ""
                anchors.verticalCenter: parent.verticalCenter
                name: root.headingMark
                size: Tokens.settingsHeadingMarkSize
                color: root.headingMarkColor
            }

            Heading {
                id: paneHeading
                objectName: "paneHeading"
                x: headingMark.visible ? headingMark.width + Tokens.spacingSm : 0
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
        // Whole pixels: the groups' edges stay sharp when the pane is wider than the groups.
        x: Math.max(Tokens.settingsContentMargin, Math.round((root.width - width) / 2))
        y: root.showHeading ? Math.round(headingBlock.y + headingBlock.height + Tokens.spacingLg) : Tokens.settingsContentTop
        width: Math.min(Tokens.settingsContentMaxWidth, root.width - 2 * Tokens.settingsContentMargin)
        spacing: Tokens.settingsGroupGap
    }

    RestoreFoot {
        id: restoreFoot
        x: column.x
        y: column.y + column.height + (restoreFoot.shown ? Tokens.settingsGroupGap : 0)
        width: column.width
    }
}
