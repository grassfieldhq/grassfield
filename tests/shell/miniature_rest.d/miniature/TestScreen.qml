pragma Singleton
import QtQuick

// The display and its compositor, for tests/shell/miniature_rest.sh: a frame is shown one refresh after something was drawn, and every
// picture asked for before it is copied then (Hyprland's toplevel export: no check that the window changed).
QtObject {
    id: root

    // What the window shows, a number the harness changes, and the pictures copied of it.
    property int content: 0
    property int frames: 0
    property int copies: 0
    signal copied

    // Something was drawn: one frame at the next refresh, whatever the number of drawings.
    function drawn(): void {
        refresh.start();
    }

    readonly property Timer refresh: Timer {
        interval: 16
        onTriggered: {
            root.frames++;
            root.copied();
        }
    }
}
