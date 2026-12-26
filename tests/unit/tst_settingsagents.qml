import QtQuick
import QtTest
import Grassfield.Ui
import "../../ui/Grassfield/Ui/SettingsContract.js" as SettingsContract
import "../../apps/settings/qml" as SettingsQml

// Settings > Privacy & Security > Agents (ADR-0094 D-4, docs/specs/act.md): the switch, off by default, and the lines a person pastes in a
// terminal. The store is a fake; the clipboard is the offscreen platform's own.
TestCase {
    id: testCase
    name: "SettingsAgents"
    width: 700
    height: 900
    visible: true
    when: windowShown

    Component {
        id: storeComponent
        QtObject {
            property var values: Object.assign({}, SettingsContract.ALL_DEFAULTS)
            property var writes: []
            function value(key: string): var {
                return values[key];
            }
            function set(key: string, value: var): void {
                writes = writes.concat([{key: key, value: value}]);
                values = Object.assign({}, values, {[key]: value});
            }
        }
    }

    Component {
        id: pageComponent
        SettingsQml.AgentsPage {
            anchors.fill: parent
        }
    }

    Component {
        id: fieldComponent
        TextEdit {}
    }

    function make() {
        const store = createTemporaryObject(storeComponent, testCase);
        const page = createTemporaryObject(pageComponent, testCase, {store: store});
        verify(page !== null);
        return {store: store, page: page};
    }

    function all(item, test, out) {
        const found = out ?? [];
        if (test(item))
            found.push(item);
        for (const c of item.children)
            all(c, test, found);
        return found;
    }

    function test_offByDefaultAndOneSwitch() {
        const t = make();
        const switches = all(t.page, i => i instanceof Toggle);
        compare(switches.length, 1);
        verify(!switches[0].checked);
        mouseClick(switches[0]);
        compare(t.store.writes, [{key: "agents.enabled", value: true}]);
        verify(switches[0].checked);
    }

    function test_copyALine() {
        const t = make();
        const buttons = all(t.page, i => i instanceof Button && i.visible);
        compare(buttons.map(b => b.text), ["Copy", "Copy"]);
        mouseClick(buttons[1]);
        compare(buttons.map(b => b.text), ["Copy", "Copied"], "the words say it, not a colour alone");
        const field = createTemporaryObject(fieldComponent, testCase);
        field.paste();
        compare(field.text, "codex mcp add grassfield -- grassfield-mcp");
        mouseClick(buttons[0]);
        compare(buttons.map(b => b.text), ["Copied", "Copy"]);
        compare(t.store.writes, [], "copying a line turns nothing on");
    }

    // The lines name the program the package puts on PATH, and nothing a shell would read otherwise.
    function test_theLines() {
        for (const a of make().page.agents) {
            verify(/ -- grassfield-mcp$/.test(a.line), a.line);
            verify(/^[a-z -]+$/.test(a.line), a.line);
        }
    }
}
