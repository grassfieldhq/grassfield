import QtQuick
import Grassfield.Ui
import "DraggedFiles.js" as Dragged

// The resting drag's spring (drop.springDelay, design-system 12.19): it runs out once the drag has rested on its target. A hand that holds a file is never quite
// still: only a move further than drop.springSlack starts it again.
Timer {
    id: root

    // Where the drag came to rest, null for none.
    property var at: null

    interval: Tokens.dropSpringDelay

    function move(x: real, y: real): void {
        if (!Dragged.movedOn(root.at, x, y, Tokens.dropSpringSlack))
            return;
        root.at = Qt.point(x, y);
        root.restart();
    }

    function leave(): void {
        root.stop();
        root.at = null;
    }
}
