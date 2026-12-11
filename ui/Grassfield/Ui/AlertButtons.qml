pragma ComponentBehavior: Bound
import QtQuick
import QtQml

// The buttons of an alert (docs/design-system.md section 12.10; the UI audit of 2026-12-09, section 10.5): capsules of one width
// filling the row, never narrower than the widest label. When they do not fit side by side (long labels, French, text size 1.3)
// they stack at the row's width, the default button (the last one) on top, or in the order given where no button is the default
// (a permission alert for the camera). One rule for every alert: the shell's, the system prompts (polkit, the secret sheets,
// safe mode) and the portal's permission alerts, so a long label never pushes a button out of an alert.
// The buttons are the host's own (labels, focus, keys and actions); this only gives them the capsule shape, a width and a place,
// laid out by hand (a stack may reverse their order) whenever a label, a button's visibility, the row's width or the text size
// changes. The host sets the row's width; its height follows the layout. While the row itself is hidden (a permission alert's
// hint in its place) it keeps the layout of all its buttons, so the alert keeps one size.
Item {
    id: root

    // Stacked, the last button (the default) goes on top; false: the order given.
    property bool defaultOnTop: true
    readonly property real gap: Tokens.controlAlertButtonGap
    readonly property bool stacked: priv.stacked

    implicitHeight: priv.rowHeight
    height: implicitHeight

    QtObject {
        id: priv

        property bool stacked: false
        property real rowHeight: 0
        property bool busy: false
        property bool again: false
        property var watched: []
    }

    // The buttons laid out now. Called from change signals, never from a binding: reading a label's size can update it, which a
    // binding would take for a loop. A change that comes while it runs (a button turned into a capsule changes its height) runs
    // it once more.
    function relayout(): void {
        if (priv.busy) {
            priv.again = true;
            return;
        }
        priv.busy = true;
        for (let pass = 0; pass < 3; pass++) {
            priv.again = false;
            root.layOut();
            if (!priv.again)
                break;
        }
        priv.busy = false;
    }

    function layOut(): void {
        const kids = root.children;
        const shown = [];
        let widest = 0;
        let tallest = 0;
        for (let i = 0; i < kids.length; i++) {
            const kid = kids[i];
            if (!("capsule" in kid))
                continue;
            if (!kid.capsule)
                kid.capsule = true;
            // A button the host hides leaves the row; all of them count while the row itself is hidden.
            if (root.visible && !kid.visible)
                continue;
            widest = Math.max(widest, kid.implicitWidth);
            tallest = Math.max(tallest, kid.implicitHeight);
            shown.push(kid);
        }
        const count = shown.length;
        const room = root.width;
        if (count > 1 && count * widest + (count - 1) * root.gap > room) {
            const order = root.defaultOnTop ? shown.slice().reverse() : shown;
            let y = 0;
            for (const kid of order) {
                kid.x = 0;
                kid.y = y;
                kid.width = room;
                y += kid.implicitHeight + root.gap;
            }
            priv.stacked = true;
            priv.rowHeight = y - root.gap;
            return;
        }
        const each = count === 1 ? room : count > 0 ? Math.max(widest, (room - (count - 1) * root.gap) / count) : 0;
        let x = 0;
        for (const kid of shown) {
            kid.x = x;
            kid.y = 0;
            kid.width = each;
            x += each + root.gap;
        }
        priv.stacked = false;
        priv.rowHeight = tallest;
    }

    // The buttons watched: their labels' widths, their heights and whether each is shown. Through Connections the row owns,
    // which go with it (a button that changes as the row is torn down calls nothing).
    function watch(): void {
        const kids = root.children;
        const buttons = [];
        for (let i = 0; i < kids.length; i++) {
            if ("capsule" in kids[i])
                buttons.push(kids[i]);
        }
        priv.watched = buttons;
        root.relayout();
    }

    Instantiator {
        model: priv.watched

        delegate: Connections {
            required property var modelData

            target: modelData

            function onImplicitWidthChanged(): void {
                root.relayout();
            }

            function onImplicitHeightChanged(): void {
                root.relayout();
            }

            function onVisibleChanged(): void {
                root.relayout();
            }
        }
    }

    onChildrenChanged: root.watch()
    onWidthChanged: root.relayout()
    onVisibleChanged: root.relayout()
    onDefaultOnTopChanged: root.relayout()
    Component.onCompleted: root.watch()
}
