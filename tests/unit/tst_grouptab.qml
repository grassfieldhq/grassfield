import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/layouts"

// The tab of a joined group (shell/layouts/GroupTab.qml, docs/specs/tiling.md TL44): each of its controls says its own thing once, the
// layouts take the place of the actions and give it back, and every control has a name.
Item {
    id: root
    width: 600
    height: 120

    Component {
        id: component
        GroupTab {
            x: 100
            y: 30
            count: 3
            form: "main"
        }
    }

    TestCase {
        name: "GroupTab"
        when: windowShown

        property var said: []

        function make(props: var): var {
            const tab = createTemporaryObject(component, root, props || {});
            verify(tab);
            said = [];
            tab.moved.connect(() => said.push("moved"));
            tab.saved.connect(() => said.push("saved"));
            tab.minimized.connect(() => said.push("minimized"));
            tab.formed.connect(form => said.push("formed " + form));
            waitForRendering(tab);
            return tab;
        }

        function find(item: Item, name: string): var {
            for (const c of item.children) {
                if (c.accessibleName === name)
                    return c;
                const inner = find(c, name);
                if (inner)
                    return inner;
            }
            return null;
        }

        function test_eachControlSaysItsOwnThing() {
            const tab = make();
            mousePress(find(tab, "Move the Group"));
            compare(said, ["moved"], "from the press: the compositor follows the pointer from there");
            mouseRelease(find(tab, "Move the Group"));
            mouseClick(find(tab, "Save Mise en Place…"));
            mouseClick(find(tab, "Minimize the Group"));
            compare(said, ["moved", "saved", "minimized"]);
        }

        function test_theLayoutsTakeThePlaceOfTheActions() {
            const tab = make(), grip = find(tab, "Move the Group"), columns = find(tab, "Columns");
            verify(grip.visible && !columns.visible);
            const wide = tab.width, button = find(tab, "Group Layout");
            const at = button.mapToItem(root, button.width - 2, button.height / 2);
            mouseMove(root, at.x, at.y);
            mouseClick(root, at.x, at.y);
            verify(tab.choosing && !grip.visible && columns.visible);
            verify(find(tab, "Main Window and Column").checked);
            verify(!columns.checked && !find(tab, "Grid").checked);
            wait(Tokens.motionFast + 60);
            verify(tab.choosing && tab.width === wide, "the plate stays under the pointer that asked for them");
            mouseClick(find(tab, "Grid"));
            compare(said, ["formed grid"]);
            verify(!tab.choosing && grip.visible);
        }

        // A grid of two is two columns: not offered twice.
        function test_twoWindowsHaveTwoLayouts() {
            const tab = make({count: 2, form: "columns"});
            tab.choosing = true;
            verify(find(tab, "Columns").checked && find(tab, "Main Window and Column") !== null);
            compare(find(tab, "Grid"), null);
        }

        function test_whatCannotBeKeptIsNotOffered() {
            const tab = make({canSave: false});
            mouseClick(find(tab, "Save Mise en Place…"));
            compare(said, []);
        }

        // As high as a compact tool button with its margins, whatever it shows.
        function test_itsHeight() {
            const tab = make();
            compare(tab.height, Tokens.controlToolButtonCompactSize + 2 * Tokens.spacingXs);
            tab.choosing = true;
            compare(tab.height, Tokens.controlToolButtonCompactSize + 2 * Tokens.spacingXs);
        }
    }
}
