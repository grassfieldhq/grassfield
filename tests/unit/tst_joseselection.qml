import QtQuick
import QtTest
import Grassfield.Ui

// José's capsule beside what is selected in an application (ui/Grassfield/Ui/JoseSelection.qml, ADR-0127 D-7): when it is there, what it offers, where it stands, and that nothing of the text leaves
// before a button is pressed.
TestCase {
    id: testCase
    name: "JoseSelection"
    width: 600
    height: 400
    visible: true
    when: windowShown

    Component {
        id: pageComponent
        Item {
            id: page
            property alias editor: editor
            property alias reader: reader
            property alias jose: jose
            width: 600
            height: 400

            TextEdit {
                id: editor
                x: 40
                y: 60
                width: 400
                persistentSelection: true
                text: "slt jarive en retar\npardon"
            }
            TextEdit {
                id: reader
                x: 40
                y: 340
                width: 400
                readOnly: true
                persistentSelection: true
                text: "Un lac est une eau calme."
            }
            JoseSelection {
                id: jose
                anchors.fill: parent
            }
            SignalSpy {
                objectName: "asked"
                target: jose
                signalName: "asked"
            }
        }
    }

    function init(): void {
        Appearance.joseBeside = "green";
    }
    function cleanup(): void {
        Appearance.joseBeside = "";
    }

    function make(): var {
        const page = createTemporaryObject(pageComponent, testCase);
        testCase.Window.window.requestActivate();
        tryVerify(() => page.Window.active);
        return page;
    }

    function offered(page: var): string {
        return page.jose.capsule.actions.map(a => a.id).join();
    }

    function test_aTextToWriteInIsCorrected(): void {
        const page = make(), asked = findChild(page, "asked");
        page.editor.forceActiveFocus();
        page.editor.select(0, 10);
        verify(!page.jose.shown, "not while the selection is being made");
        tryVerify(() => page.jose.shown);
        compare(offered(page), "correct,soften");
        compare(page.jose.capsule.scarf, "green");
        // Under it, and out of the way of the keys.
        const line = page.editor.positionToRectangle(0);
        verify(page.jose.capsule.y >= 60 + line.height, page.jose.capsule.y);
        verify(page.editor.activeFocus);
        compare(asked.count, 0, "nothing of the text has left");
        mouseClick(findChild(page, "capsule_correct"));
        compare(asked.count, 1);
        const [what, text, x, y, top, writes] = Array.from(asked.signalArguments[0]);
        compare([what, text, writes], ["correct", "slt jarive", true]);
        const at = page.jose.capsule.mapToItem(null, 0, 0);
        compare([x, y], [at.x, at.y]);
        verify(top < y && top >= 60);
        verify(!page.jose.shown, "the shell has it from there");
        compare(page.editor.selectedText, "slt jarive", "and the selection stays, for the answer to take its place");
    }

    // Two lines: her text has line ends, not the signs of the editor.
    function test_severalLines(): void {
        const page = make(), asked = findChild(page, "asked");
        page.editor.forceActiveFocus();
        page.editor.selectAll();
        tryVerify(() => page.jose.shown);
        page.jose.capsule.pressed("soften");
        compare(asked.signalArguments[0][1], "slt jarive en retar\npardon");
    }

    function test_aTextToReadIsExplained(): void {
        const page = make();
        page.reader.forceActiveFocus();
        page.reader.selectAll();
        tryVerify(() => page.jose.shown);
        compare(offered(page), "explain,translate");
        // No room under it: over it, inside the window.
        verify(page.jose.capsule.y + page.jose.capsule.height <= 340, page.jose.capsule.y);
        verify(page.jose.capsule.x >= 0 && page.jose.capsule.x + page.jose.capsule.width <= 600);
        // An English text on a computer in English has no language to go to.
        page.reader.deselect();
        page.reader.text = "The lake is in the hills.";
        page.reader.selectAll();
        tryVerify(() => page.jose.shown);
        compare(offered(page), Qt.locale().name.startsWith("en") ? "explain" : "explain,translate");
    }

    function test_itGoes_data(): var {
        return [
            {tag: "the selection", act: page => page.editor.deselect()},
            {tag: "another selection", act: page => page.editor.select(4, 10)},
            {tag: "the page scrolls", act: page => mouseWheel(page, 300, 200, 0, -120)},
            {tag: "the window changes", act: page => page.width = 500},
            {tag: "turned off", act: () => Appearance.joseBeside = ""}
        ];
    }
    function test_itGoes(row): void {
        const page = make();
        page.editor.forceActiveFocus();
        page.editor.select(0, 10);
        tryVerify(() => page.jose.shown);
        row.act(page);
        verify(!page.jose.shown);
    }

    function test_nothingToSay_data(): var {
        return [
            {tag: "nobody can answer", scarf: "", from: 0, to: 10},
            {tag: "one letter", scarf: "pink", from: 0, to: 1},
            {tag: "a space", scarf: "pink", from: 3, to: 4}
        ];
    }
    function test_nothingToSay(row): void {
        Appearance.joseBeside = row.scarf;
        const page = make();
        page.editor.forceActiveFocus();
        page.editor.select(row.from, row.to);
        wait(Tokens.joseBesideRestMs + 60);
        verify(!page.jose.shown);
    }

    // A PDF or a picture: the view says what is selected, and the capsule stands at the pointer.
    function test_whereThereIsNoEditor(): void {
        const page = make(), asked = findChild(page, "asked");
        mouseMove(page, 300, 200);
        page.jose.text = "Bail de location";
        tryVerify(() => page.jose.shown);
        compare(offered(page), "explain,translate");
        const c = page.jose.capsule;
        verify(Math.abs(c.x + c.width / 2 - 300) <= 1 && c.y > 200 && c.y < 240, [c.x, c.y]);
        c.pressed("explain");
        compare(asked.signalArguments[0][1], "Bail de location");
        compare(asked.signalArguments[0][5], false);
    }
}
