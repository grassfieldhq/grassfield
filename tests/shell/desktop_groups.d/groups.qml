pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.desktop
import qs.services
// The copy beside the shell (desktop_groups.sh) resolves it; the linter sees this folder only.
// qmllint disable import
import "desktop/IconsLogic.js" as Logic
// qmllint enable import

// Group by Kind on the real IconsView and DesktopFiles, on a temporary desktop folder (docs/specs/desktop.md): the tiles and what they
// say, a group opened in place and closed, one at a time, a file renamed in a closed group, the plate, the stored slots left alone, and
// the desktop as it was once the groups are off. Prints "desktop-groups: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int phase: 0
    property int waited: 0
    property string slots: ""

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    function tiles(): var {
        return view.groupTiles.map(t => t.kind + ":" + t.count).join();
    }

    function shown(): var {
        return Logic.visualOrder(view.lay).join();
    }

    function done(): void {
        step.running = false;
        console.log("desktop-groups: " + (failures.length === 0 ? "PASS" : "FAIL " + failures.join("; ")));
        Qt.exit(failures.length === 0 ? 0 : 1);
    }

    // The tile of a group, for what a screen reader is told.
    function tileOf(key: string): var {
        const all = [];
        const walk = item => {
            all.push(item);
            for (const c of item.children)
                walk(c);
        };
        walk(view);
        return all.find(i => i.objectName === "desktopGroup" && i.name === key) ?? null;
    }

    FloatingWindow {
        id: win
        visible: true
        implicitWidth: 1280
        implicitHeight: 720
        color: "black"

        DesktopFiles {
            id: files
        }

        IconsView {
            id: view
            anchors.fill: parent
            screen: Quickshell.screens[0]
            hostWindow: win
            files: files
            keysActive: true
        }
    }

    Timer {
        id: step
        interval: 100
        repeat: true
        running: true
        onTriggered: {
            if (++root.waited > 250) {
                root.check("phase " + root.phase + " in time (" + root.shown() + ")", false);
                root.done();
                return;
            }
            const images = "/group/image";
            const texts = "/group/document";
            if (root.phase === 0) {
                // Not grouped: every item has its slot, and the slots are stored.
                if (!view.ready || files.names.length !== 7 || Object.keys(files.positions).length !== 7)
                    return;
                root.check("ungrouped at first", !view.grouped && view.groupTiles.length === 0 && root.shown().indexOf("/") < 0);
                root.slots = JSON.stringify(files.positions);
                Settings.setDesktopGroupKinds(true);
            } else if (root.phase === 1) {
                if (!view.grouped || view.groupTiles.length !== 2)
                    return;
                root.check("the tiles and their counts: " + root.tiles(), root.tiles() === "document:3,image:2");
                root.check("folder, groups, the file alone of its kind: " + root.shown(), root.shown() === "Dossier," + texts + ",Table.csv," + images);
                root.check("no plate while closed", view.openColumns.length === 0);
                view.selectOnly(texts);
                root.check("a group is no file to act on", view.selectedPaths.length === 0 && view.selectedVolumes.length === 0);
                view.toggleGroup(texts);
            } else if (root.phase === 2) {
                root.check("opened in place: " + root.shown(), root.shown() === ["Dossier", texts, "Été.md", "Notes 2.txt", "Notes 10.txt", "Table.csv", images].join());
                const column = view.openColumns[0];
                root.check("the plate covers the tile and its files", view.openColumns.reduce((n, c) => n + c.rows, 0) === 4 && column.row === view.lay[texts].row);
                root.check("the cursor stays on the tile", view.current === texts);
                const tile = root.tileOf(texts);
                root.check("a screen reader hears the kind and the count: " + (tile ? tile.Accessible.name : "no tile"), tile !== null && tile.Accessible.name === "Documents, 3 files");
                root.check("and that it is open", tile !== null && tile.Accessible.expandable && tile.Accessible.expanded);
                view.toggleGroup(images);
            } else if (root.phase === 3) {
                root.check("one group open at a time: " + root.shown(), view.openGroup === images && root.shown() === ["Dossier", texts, "Table.csv", images, "a.png", "b.png"].join());
                // A file to be named is in sight, even in a closed group.
                view.beginRename("Notes 2.txt");
                root.check("renaming opens the group of the file", view.renaming === "Notes 2.txt" && view.openGroup === texts);
                view.endRename();
                view.toggleGroup(texts);
            } else if (root.phase === 4) {
                root.check("closed again: " + root.shown(), view.openGroup === "" && root.shown() === "Dossier," + texts + ",Table.csv," + images);
                root.check("the stored slots are left alone", JSON.stringify(files.positions) === root.slots);
                // An order chosen while grouped is kept, and sorts the files inside.
                view.cleanUpBy("size");
            } else if (root.phase === 5) {
                if (Settings.desktopSortBy !== "size")
                    return;
                root.check("the largest first inside the group: " + view.parts.groups[texts].join(), view.parts.groups[texts][0] === "Été.md");
                Settings.setDesktopSortBy("none");
                Settings.setDesktopGroupKinds(false);
            } else if (root.phase === 6) {
                if (view.arranged)
                    return;
                root.check("as it was before the groups", JSON.stringify(Logic.layout(files.names, JSON.parse(root.slots), view.grid.cols, view.grid.rows, view.blocked)) === JSON.stringify(view.lay));
                root.done();
                return;
            }
            root.phase++;
        }
    }
}
