import "../desktop/IconsLogic.js" as Icons
import QtQuick
import Grassfield.Ui

// Where a file is given to José by dropping it: her symbol in the menu bar and her panel (ADR-0127 D-9; docs/specs/jose.md section 4). One file at a time, which she reads as one given with
// Ask José… (Jose.askAbout): on this computer, and nothing of it is asked anywhere before Return. The ring is the one drop target's (docs/design-system.md section 12.19). In her panel she looks
// at what is brought; over her symbol, a file that rests opens the panel, as it opens a folder in Files.
Item {
    id: root

    // What the ring goes round, and its corner.
    property Item shape: root
    property real radius: 0
    // A file is over it that she would take, and where.
    readonly property bool offered: area.containsDrag && area.takes
    readonly property point at: Qt.point(area.drag.x, area.drag.y)
    // It rests, until `rested`.
    property bool opens: false
    readonly property bool resting: spring.running

    signal rested

    Timer {
        id: spring
        interval: Tokens.dropSpringDelay
        onTriggered: root.rested()
    }

    DropRing {
        parent: root.shape
        shapeRadius: root.radius
        active: root.offered
        refused: area.containsDrag && !area.takes
    }

    DropArea {
        id: area
        objectName: "joseDrop"
        anchors.fill: parent
        keys: ["text/uri-list"]
        property var paths: []
        // A source may give its list only as it drops: taken until it is known.
        readonly property bool takes: paths.length < 2

        function read(drag: var): void {
            if (area.paths.length === 0)
                area.paths = Icons.draggedPaths(drag);
            drag.accept(area.takes ? Qt.CopyAction : Qt.IgnoreAction);
        }

        onEntered: drag => {
            area.paths = [];
            area.read(drag);
            if (root.opens && area.takes)
                spring.restart();
        }
        onPositionChanged: drag => {
            area.read(drag);
            if (spring.running)
                spring.restart();
        }
        onExited: {
            spring.stop();
            area.paths = [];
        }
        onDropped: drop => area.land(drop)

        function land(drop: var): void {
            spring.stop();
            const dropped = Icons.draggedPaths(drop);
            area.paths = [];
            drop.accept(dropped.length === 1 ? Qt.CopyAction : Qt.IgnoreAction);
            if (dropped.length === 1)
                Jose.askAbout(dropped[0]);
        }
    }
}
