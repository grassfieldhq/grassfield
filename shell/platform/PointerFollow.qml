import QtQuick
import Quickshell.Hyprland
import "HyprReplies.js" as HyprReplies

// The pointer in layout coordinates, frame by frame, while `active`: what moves a layer surface that is itself dragged (a live
// miniature). Its own pointer positions are relative to it and so to a place that the last frame moved: following them makes it
// tremble. Hyprland is asked once per frame, one question at a time, on its request socket.
QtObject {
    id: root

    property bool active: false

    signal moved(real x, real y)

    property var query: null
    function ask(): void {
        if (root.query !== null)
            return;
        const query = root.queryComponent.createObject(root, {line: "cursorpos", path: Hyprland.requestSocketPath || ""});
        root.query = query;
        query.answered.connect(reply => {
            root.query = null;
            const at = HyprReplies.pointerOf(reply);
            if (at && root.active)
                root.moved(at.x, at.y);
        });
    }

    readonly property Component queryComponent: Component {
        HyprQuery {}
    }

    readonly property FrameAnimation frames: FrameAnimation {
        running: root.active
        onTriggered: root.ask()
    }
}
