import QtQuick
import QtQuick.Window
import Quickshell

// The screen zoom follows the keyboard in a surface of the shell (Zoom.qml): the control that takes the focus, or the text cursor while a
// name is typed, comes into the picture. One in the content of each surface that can hold the keyboard. Nothing runs while the zoom is
// off, nor for a surface without the keyboard.
Item {
    id: root

    required property ShellScreen screen
    // Where the surface starts on its screen.
    property point origin: Qt.point(0, 0)
    // False: the pointer opened what has the focus, and is on it already.
    property bool follows: true
    // What to show in the place of the focused item ({x, y, w, h}, surface coordinates), or null: a key holder that draws nothing (the
    // menu bar's ring).
    property var place: null

    readonly property Item target: root.follows && Zoom.factor > 1 && root.Window.active ? root.Window.activeFocusItem : null
    readonly property var field: root.target as TextInput
    readonly property rect cursor: root.field ? root.field.cursorRectangle : Qt.rect(0, 0, 0, 0)

    visible: false
    onTargetChanged: later.restart()
    onCursorChanged: later.restart()
    onPlaceChanged: later.restart()

    HoverHandler {
        id: pointer
        parent: root.parent
        enabled: Zoom.factor > 1
    }

    // A moment after the change: the item has its place by then, and keys typed fast move the picture once.
    Timer {
        id: later
        interval: Zoom.settleMs
        onTriggered: {
            const item = root.target;
            if (item === null || !root.screen)
                return;
            let box = root.place;
            if (box === null) {
                const inner = root.field ? root.cursor : Qt.rect(0, 0, item.width, item.height);
                const p = item.mapToItem(null, inner.x, inner.y);
                box = {x: p.x, y: p.y, w: inner.width, h: inner.height};
            }
            const at = pointer.hovered ? {x: root.origin.x + pointer.point.position.x, y: root.origin.y + pointer.point.position.y} : null;
            Zoom.show(root.screen, {x: root.origin.x + box.x, y: root.origin.y + box.y, w: box.w, h: box.h}, at);
        }
    }
}
