import QtQuick
import QtTest
import Grassfield.Ui

// The context menu of a text (TextMenu; audit of 2026-12-24, U4): every Grassfield text field has one, on a right click and on the
// Menu key; the field keeps the focus and its selection; a password's characters never leave it; a read-only text offers Copy.
TestCase {
    id: testCase
    name: "TextMenu"
    width: 500
    height: 420
    visible: true
    when: windowShown

    Component {
        id: component
        Item {
            property alias field: input
            property alias other: second
            property int commits: 0
            anchors.fill: parent

            TextField {
                id: input
                x: 40
                y: 40
                width: 200
                text: "Marché de Bafoussam"
                onActiveFocusChanged: if (!activeFocus)
                    parent.commits++
            }

            TextField {
                id: second
                x: 40
                y: 100
                width: 200
            }
        }
    }

    function menuOf(field: Item): TextMenu {
        for (let i = 0; i < field.children.length; i++) {
            if (field.children[i] instanceof TextMenu)
                return field.children[i] as TextMenu;
        }
        return null;
    }

    function labels(field: Item): var {
        return menuOf(field).items().filter(i => !i.separator).map(i => (i.enabled ? "" : "-") + i.id);
    }

    function find(item: Item, test: var): Item {
        if (test(item))
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const hit = find(item.children[i], test);
            if (hit)
                return hit;
        }
        return null;
    }

    function row(text: string): Item {
        return find(testCase.Window.contentItem, i => i instanceof MenuItem && i.text === text && i.visible);
    }

    function test_rightClickKeepsTheFocusAndTheSelection() {
        const host = createTemporaryObject(component, testCase);
        const f = host.field;
        f.forceActiveFocus();
        f.select(0, 6);
        mouseClick(f, 14, f.height / 2, Qt.RightButton);
        verify(menuOf(f).open, "the menu opens");
        verify(f.activeFocus, "the field keeps the keyboard");
        compare(host.commits, 0, "an edit that ends when the focus leaves goes on");
        compare(f.selectedText, "Marché", "a click in the selection keeps it");
        tryVerify(() => row("Cut") !== null);
        mouseClick(row("Cut"));
        verify(!menuOf(f).open);
        compare(f.text, " de Bafoussam");
        host.other.forceActiveFocus();
        mouseClick(host.other, 60, f.height / 2, Qt.RightButton);
        tryVerify(() => row("Paste") !== null);
        mouseClick(row("Paste"));
        compare(host.other.text, "Marché");
        // Undo brings it back.
        mouseClick(f, 60, f.height / 2, Qt.RightButton);
        tryVerify(() => row("Undo") !== null);
        mouseClick(row("Undo"));
        compare(f.text, "Marché de Bafoussam");
    }

    function test_theClickMovesTheCursorOutsideTheSelection() {
        const f = createTemporaryObject(component, testCase).field;
        f.forceActiveFocus();
        f.select(0, 3);
        mouseClick(f, f.width - 20, f.height / 2, Qt.RightButton);
        compare(f.selectedText, "");
        compare(f.cursorPosition, f.length);
        keyClick(Qt.Key_Escape);
        verify(!menuOf(f).open);
        verify(f.activeFocus);
        compare(f.text, "Marché de Bafoussam");
    }

    function test_theKeyboardOpensAndChooses() {
        const f = createTemporaryObject(component, testCase).field;
        f.forceActiveFocus();
        keyClick(Qt.Key_Menu);
        verify(menuOf(f).open);
        // A letter chooses a row, it is not typed.
        keyClick(Qt.Key_S);
        compare(f.text, "Marché de Bafoussam");
        keyClick(Qt.Key_Return);
        compare(f.selectedText, f.text, "Select All");
        verify(!menuOf(f).open);
        keyClick(Qt.Key_F10, Qt.ShiftModifier);
        verify(menuOf(f).open);
        keyClick(Qt.Key_Escape);
        keyClick(Qt.Key_X);
        compare(f.text, "x", "the next key is the field's again");
    }

    function test_secretsAndReadOnlyTexts() {
        const f = createTemporaryObject(component, testCase).field;
        f.selectAll();
        verify(labels(f).indexOf("copy") >= 0 && labels(f).indexOf("cut") >= 0);
        f.echoMode = TextInput.Password;
        verify(labels(f).indexOf("-copy") >= 0 && labels(f).indexOf("-cut") >= 0, labels(f).join(" "));
        f.echoMode = TextInput.Normal;
        f.readOnly = true;
        f.select(0, 2);
        compare(labels(f), ["copy", "selectAll"]);
    }

    // A host's own command stands for the text's (Memos' plain paste, the Viewer's copy of a text in pieces).
    function test_aHostsCommandIsRunInstead() {
        const f = createTemporaryObject(component, testCase).field;
        const menu = createTemporaryQmlObject("import Grassfield.Ui; TextMenu {}", f);
        let ran = 0;
        menu.commands = {paste: () => ran++};
        const before = f.text;
        menu.run("paste");
        compare(ran, 1);
        compare(f.text, before);
        menu.run("selectAll");
        compare(f.selectedText, before, "the others are the text's");
    }

    function test_staysInsideTheWindow() {
        const f = createTemporaryObject(component, testCase).field;
        f.y = testCase.height - 40;
        f.x = testCase.width - 60;
        mouseClick(f, 30, f.height / 2, Qt.RightButton);
        tryVerify(() => row("Select All") !== null);
        const menu = find(testCase.Window.contentItem, i => i instanceof PopupMenu) as PopupMenu;
        const p = menu.mapToItem(testCase.Window.contentItem, 0, 0);
        verify(p.x >= 0 && p.y >= 0 && p.x + menu.width <= testCase.width && p.y + menu.height <= testCase.height, p.x + " " + p.y);
    }
}
