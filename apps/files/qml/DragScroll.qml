import QtQuick
import Grassfield.Ui

// A listing scrolls while files are held near its edge, so a drag reaches what is above, below or beside what is shown (audit
// of 25 December 2026, E1.8). The nearer the edge, the faster. The drag comes from this window, another one or another
// application: FilesApp tells where it is (dragMoved). A pointer that rests sends no move: after each step the drag is told
// again where it is, so the drop goes to the folder now under it. Reduce Motion: a page at a time, at once.
Item {
    id: root

    // The Flickable that scrolls, and the tab it belongs to.
    required property var view
    required property var tab
    // The columns and the gallery's strip scroll sideways.
    property bool sideways: false

    // How deep in an edge zone the drag is held: -1 (the start) to 1 (the end), 0 outside both.
    property real push: 0
    readonly property real length: !root.view ? 0 : root.sideways ? root.view.width : root.view.height
    // At most a quarter of the listing: a small one keeps a middle where a drag rests.
    readonly property real zone: Math.min(Tokens.filesDragScrollZone, root.length / 4)

    // `at`: along the listing, from its start.
    function pushAt(at: real): real {
        if (root.zone <= 0 || at < 0 || at > root.length)
            return 0;
        if (at < root.zone)
            return at / root.zone - 1;
        if (at > root.length - root.zone)
            return 1 - (root.length - at) / root.zone;
        return 0;
    }

    // The drag is at (x, y) of the window.
    function follow(x: real, y: real): void {
        if (!root.view || !root.view.visible) {
            root.push = 0;
            return;
        }
        const p = root.view.mapFromItem(null, x, y);
        const inside = p.x >= 0 && p.x <= root.view.width && p.y >= 0 && p.y <= root.view.height;
        root.push = inside ? root.pushAt(root.sideways ? p.x : p.y) : 0;
    }

    function scrollBy(distance: real): void {
        const v = root.view;
        if (!v)
            return;
        const start = root.sideways ? v.originX : v.originY;
        const end = Math.max(start, start + (root.sideways ? v.contentWidth : v.contentHeight) - root.length);
        const from = root.sideways ? v.contentX : v.contentY;
        const to = Math.max(start, Math.min(end, from + distance));
        if (to === from)
            return;
        if (root.sideways)
            v.contentX = to;
        else
            v.contentY = to;
        root.tab.app.refreshDrag(root.tab.win);
    }

    Connections {
        target: root.tab.app
        // A stand-in FilesApp of a test may not tell.
        ignoreUnknownSignals: true
        function onDragMoved(window: var, x: real, y: real): void {
            if (window === root.tab.win)
                root.follow(x, y);
        }
        function onDragGone(window: var): void {
            if (window === root.tab.win)
                root.push = 0;
        }
    }

    FrameAnimation {
        running: root.push !== 0 && !Appearance.reduceMotion
        onTriggered: root.scrollBy(root.push * Tokens.filesDragScrollSpeed * frameTime)
    }

    Timer {
        interval: Tokens.filesSpringDelay
        repeat: true
        running: root.push !== 0 && Appearance.reduceMotion
        onTriggered: root.scrollBy(Math.sign(root.push) * (root.length - 2 * root.zone))
    }
}
