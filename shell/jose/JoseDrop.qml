import qs.lib.drag
import qs.services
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

    RestSpring {
        id: spring
        onTriggered: root.rested()
    }

    DragReader {
        id: reader
        portal: PortalFiles.ask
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
        // A source may give its list only as it drops: taken until it is known.
        readonly property bool takes: reader.paths.length < 2 && !reader.elsewhere

        function answer(drag: var): void {
            drag.accept(area.takes ? Qt.CopyAction : Qt.IgnoreAction);
        }

        onEntered: drag => {
            reader.enter(area, drag);
            area.answer(drag);
            if (root.opens && area.takes)
                spring.move(drag.x, drag.y);
        }
        onPositionChanged: drag => {
            area.answer(drag);
            if (spring.running)
                spring.move(drag.x, drag.y);
        }
        onExited: {
            spring.leave();
            reader.leave(area);
        }
        onDropped: drop => area.land(drop)

        function land(drop: var): void {
            spring.leave();
            const marked = !area.takes; // the no-entry mark has said no already
            let taken = !marked;
            reader.drop(drop, (dropped, elsewhere) => {
                taken = dropped.length === 1;
                if (taken)
                    Jose.askAbout(dropped[0]);
                else if (!marked)
                    Failures.report(dropped.length > 1 ? "dropMany" : elsewhere ? "dropElsewhere" : "dropUnread", "", dropped.length > 1 ? "a drop on José named several files" : "a drop on José named no file");
            });
            // By what was read, when it could be read at once.
            drop.accept(taken ? Qt.CopyAction : Qt.IgnoreAction);
        }
    }
}
