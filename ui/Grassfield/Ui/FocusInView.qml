import QtQuick

// What takes the keyboard comes into view, whole, with a margin round it (WCAG 2.2, 2.4.11; docs/design-system.md section 11): Tab went on below the window's
// edge, and nothing showed where it was. One inside each view that scrolls controls (tests/ci/focus_in_view.py). A list or a grid that keeps
// the focus itself shows its current item. Nothing moves under a press: the control would leave the pointer before the button is let go.
Item {
    id: root

    required property Flickable view
    property real margin: Tokens.spacingLg

    readonly property Item focused: root.view.Window.activeFocusItem
    readonly property Item shown: root.partOf(root.focused)
    readonly property real place: root.shown !== root.focused ? root.shown.y : 0

    function partOf(item: var): Item {
        return item ? item.currentItem ?? item : null;
    }

    function follow(): void {
        const item = root.shown;
        if (press.active || item === null)
            return;
        let up = item;
        while (up !== null && up !== root.view.contentItem)
            up = up.parent;
        if (up === null)
            return;
        const top = item.mapToItem(up, 0, 0).y;
        const least = root.view.originY - root.view.topMargin;
        const most = Math.max(least, root.view.originY + root.view.contentHeight + root.view.bottomMargin - root.view.height);
        // Taller than the view: its top.
        root.view.contentY = Math.max(least, Math.min(most, top - root.margin, Math.max(root.view.contentY, top + item.height + root.margin - root.view.height)));
    }

    // Over the controls, as KeyFocus: the press is seen before one of them takes it.
    parent: root.view
    anchors.fill: parent
    z: Number.MAX_SAFE_INTEGER
    Accessible.ignored: true
    onShownChanged: Qt.callLater(root.follow)
    onPlaceChanged: Qt.callLater(root.follow)

    PointHandler {
        id: press
        acceptedButtons: Qt.AllButtons
    }
}
