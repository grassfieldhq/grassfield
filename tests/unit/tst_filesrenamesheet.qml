pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// The sheet that renames several items (apps/files/qml/RenameSheet.qml, docs/specs/files.md "Renaming several items"): what it asks of the
// batch at each option, the list, and what it says before Rename. The batch is a stand-in; the names are tst_renamebatch.cpp's.
TestCase {
    id: test
    name: "FilesRenameSheet"
    when: windowShown
    width: 920
    height: 560
    visible: true

    Component {
        id: batchComponent
        ListModel {
            property var options: ({})
            property var urls: []
            property var names: []
            property int changes: 0
            property int extensions: 0
            property int modified: 0
            property string problem: ""
            property bool ready: true
        }
    }

    QtObject {
        id: fakeApp
        property var batch: null
        property var renamed: null
        property string answer: ""
        function renameBatch(urls: var, folder: var): var {
            fakeApp.batch = batchComponent.createObject(test, {urls: urls});
            for (const url of urls)
                fakeApp.batch.append({from: url, to: url, changes: false, problem: ""});
            return fakeApp.batch;
        }
        function renameTo(urls: var, names: var, folder: var): string {
            fakeApp.renamed = {urls: urls, names: names, folder: folder};
            return fakeApp.answer;
        }
    }

    Component {
        id: sheetComponent
        RenameSheet {
            app: fakeApp
        }
    }

    function open(urls: var): var {
        fakeApp.renamed = null;
        fakeApp.answer = "";
        const sheet = createTemporaryObject(sheetComponent, test, {width: test.width, height: test.height});
        sheet.start(urls, "the folder");
        verify(sheet.shown);
        verify(waitForRendering(sheet));
        return sheet;
    }

    function type(text: string): void {
        for (const letter of text)
            keyClick(letter);
    }

    function cleanup() {
        if (fakeApp.batch)
            fakeApp.batch.destroy();
        fakeApp.batch = null;
    }

    function test_theOptionsAreTheBatchs() {
        const sheet = test.open(["a.txt", "b.txt"]);
        compare(sheet.title, "Rename 2 Items");
        test.type("img");
        compare(fakeApp.batch.options.find, "img", "the keyboard is in Find");
        compare(fakeApp.batch.options.mode, 0);
        compare(fakeApp.batch.options.matchCase, true);
        compare(fakeApp.batch.options.expression, false);
        keyClick(Qt.Key_Tab);
        test.type("x");
        compare(fakeApp.batch.options.replaceWith, "x");
    }

    function test_nothingGoesBeforeItIsRight() {
        const sheet = test.open(["a.txt", "b.txt"]);
        const summary = findChild(sheet, "summary");
        verify(!sheet.confirmEnabled);
        compare(summary.text, "No name changes.");
        fakeApp.batch.changes = 2;
        fakeApp.batch.names = ["c.txt", "d.txt"];
        verify(sheet.confirmEnabled);
        compare(summary.text, "2 names change.");
        fakeApp.batch.extensions = 1;
        verify(summary.text.indexOf("another application") > 0);
        fakeApp.batch.problem = "Two items would both be named “c.txt”.";
        verify(!sheet.confirmEnabled);
        compare(summary.text, fakeApp.batch.problem);
        keyClick(Qt.Key_Return);
        compare(fakeApp.renamed, null);
        fakeApp.batch.problem = "";
        fakeApp.batch.ready = false;
        verify(!sheet.confirmEnabled, "the dates are being read");
        fakeApp.batch.ready = true;
        fakeApp.answer = "The name “c.txt” is already taken.";
        keyClick(Qt.Key_Return);
        compare(fakeApp.renamed.names, ["c.txt", "d.txt"]);
        compare(fakeApp.renamed.folder, "the folder");
        verify(sheet.shown, "refused: the sheet stays");
        fakeApp.answer = "";
        keyClick(Qt.Key_Return);
        tryVerify(() => !sheet.shown);
        compare(sheet.batch, null);
    }

    function test_theListWithTheKeyboard() {
        const urls = [];
        for (let i = 0; i < 30; ++i)
            urls.push("item " + i);
        const sheet = test.open(urls);
        const list = findChild(sheet, "names");
        compare(list.count, 30);
        fakeApp.batch.setProperty(0, "to", "photo 0");
        fakeApp.batch.setProperty(0, "changes", true);
        fakeApp.batch.setProperty(1, "problem", "Two items would both be named “x”.");
        compare(list.itemAtIndex(0).Accessible.name, "item 0 becomes photo 0");
        compare(list.itemAtIndex(1).Accessible.name, "Two items would both be named “x”.");
        compare(list.itemAtIndex(2).Accessible.name, "item 2 keeps its name");
        list.forceActiveFocus(Qt.TabFocusReason);
        compare(list.currentIndex, 0);
        keyClick(Qt.Key_End);
        compare(list.currentIndex, 29);
        verify(list.atYEnd);
        // It fits the usual window, and one name is as wide as the other.
        verify(list.mapToItem(sheet, 0, list.height).y < test.height);
    }
}
