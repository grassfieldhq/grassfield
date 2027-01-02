pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.jose
import qs.menubar
import qs.services

// `barInstances`, and a `phase` that can be written, are the staging's own (tests/shell/menubar_jose.sh): qmllint reads the shipped modules.
// qmllint disable unqualified missing-property

// The real menu bar, with José at rest, waiting and ready. Prints "menubar-jose: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var win: null
    property int step: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }
    function find(item: Item, test: var): Item {
        for (const c of item.children) {
            if (test(c))
                return c;
            const inside = root.find(c, test);
            if (inside !== null)
                return inside;
        }
        return null;
    }
    function button(): Item {
        return root.find(root.win.contentItem, c => c.objectName === "menubar-jose");
    }
    function symbol(): Item {
        return root.find(root.button(), c => c.name === "jose" && c.heavy !== undefined);
    }
    function words(): Item {
        return root.find(root.button(), c => c.font !== undefined && c.text === qsTranslate("MenuBar", "Answer ready", "in the menu bar, beside José's symbol"));
    }
    function line(): Item {
        return root.find(root.button(), c => c.indeterminate !== undefined);
    }

    // What is under the pointer of a drag of files. (Its list is given by the source of a real one: `landed`.)
    Item {
        id: held
        width: 1
        height: 1
        Drag.active: false
        Drag.keys: ["text/uri-list"]
    }
    // The move has reached what is under it by then (Drag says it in an event of its own).
    Timer {
        id: later
        interval: 50
        onTriggered: {
            root.check("over her symbol: the line fills under it", root.line().visible && root.line().waiting && Popups.kind === "");
            root.check("it is hers, not the bar's", !root.win.dropping);
        }
    }

    function drop(): Item {
        return root.find(root.win.contentItem, c => c.objectName === "joseDrop");
    }
    property var said: []
    Connections {
        target: Failures

        function onReported(title: string): void {
            root.said.push(title);
        }
    }
    function landed(list: string): var {
        const seen = {action: -1};
        root.drop().land({formats: ["text/uri-list"], getDataAsString: () => list, accept: action => seen.action = action});
        return seen.action;
    }

    MenuBar {
        id: bar
    }

    Timer {
        interval: 60000
        running: true
        onTriggered: {
            console.log("menubar-jose: FAIL not finished in time (step " + root.step + ")");
            Qt.quit();
        }
    }

    Timer {
        interval: 400
        repeat: true
        running: true
        onTriggered: {
            switch (root.step) {
            case 0: {
                const list = bar.barInstances ?? [];
                if (list.length === 0)
                    return;
                root.win = list[0];
                break;
            }
            case 1:
                root.check("she is in the bar as shipped", root.button() !== null && root.button().visible);
                root.check("by her symbol", root.symbol() !== null && root.symbol().visible);
                root.check("alone, as wide as a status glyph", !root.words().visible && Math.abs(root.button().width - root.win.statusIconWidth) < 0.5);
                root.check("no line at rest", !root.line().visible);
                root.check("said by her name (" + root.button().accessibleName + ")", root.button().accessibleName === "José");
                break;
            case 2:
                // Writable on the staged shell (menubar_jose.sh).
                // qmllint disable read-only-property
                Jose.phase = "waiting";
                // qmllint enable read-only-property
                break;
            case 3:
                root.check("waiting: the line moves under the symbol", root.line().visible && root.line().indeterminate && root.line().width === root.symbol().width);
                root.check("waiting: the item keeps its place", !root.words().visible && Math.abs(root.button().width - root.win.statusIconWidth) < 0.5);
                root.check("waiting: said (" + root.button().accessibleName + ")", root.button().accessibleName === "José, waiting for an answer");
                break;
            case 4:
                // qmllint disable read-only-property
                Jose.phase = "ready";
                // qmllint enable read-only-property
                break;
            case 5: {
                root.check("ready: the line is whole", root.line().visible && !root.line().indeterminate && root.line().value === 1);
                root.check("ready: the words are beside the symbol", root.words().visible && root.words().x > root.symbol().width);
                const items = root.win.statusItems.filter(i => i.key === "jose" || i.key === "joseready");
                const counted = items.reduce((sum, i) => sum + i.width, 0);
                root.check("ready: the bar counts the width they take (" + counted + ", " + root.button().width + ")", items.length === 2 && Math.abs(counted - root.button().width) < 1);
                root.check("ready: said (" + root.button().accessibleName + ")", root.button().accessibleName === "José, answer ready");
                // qmllint disable read-only-property
                Jose.phase = "";
                // qmllint enable read-only-property
                const at = root.button().mapToItem(root.win.contentItem, root.button().width / 2, root.button().height / 2);
                held.parent = root.win.contentItem;
                // Beside her, it is for the bar, which keeps files (HeldFiles).
                held.x = at.x - root.button().width;
                held.y = at.y;
                held.Drag.active = true;
                root.check("beside her, a file is the bar's", root.win.dropping && !root.line().visible);
                held.x = at.x;
                later.start();
                break;
            }
            case 6:
                break;
            case 7:
                root.check("a file that rests there opens her panel (" + Popups.kind + ")", Popups.kind === "jose" && !root.line().visible);
                held.Drag.active = false;
                Popups.close();
                break;
            case 8:
                root.check("two files are not taken", root.landed("file:///tmp/a.txt\r\nfile:///tmp/b.txt\r\n") === Qt.IgnoreAction && Jose.given === null && Popups.kind === "");
                root.check("and said, when the mark could not (" + root.said.join(", ") + ")", root.said.length === 1 && root.said[0] === "José takes one file at a time");
                root.check("one is given to her", root.landed("file:///tmp/une%20note.txt\r\n") === Qt.CopyAction && Jose.given?.name === "une note.txt" && Popups.kind === "jose");
                break;
            default:
                console.log(root.failures.length === 0 ? "menubar-jose: PASS" : "menubar-jose: FAIL " + root.failures.join("; "));
                Qt.quit();
            }
            root.step++;
        }
    }
}
