pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.jose
import qs.menubar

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
                break;
            }
            default:
                console.log(root.failures.length === 0 ? "menubar-jose: PASS" : "menubar-jose: FAIL " + root.failures.join("; "));
                Qt.quit();
            }
            root.step++;
        }
    }
}
