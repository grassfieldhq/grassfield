import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// Compress As… (apps/files/qml/CompressSheet.qml, docs/specs/files.md "Archives: formats and passwords"): the name that follows the format until
// another is typed, the password typed twice and never kept, what Files refuses said in the sheet, all with the keyboard. The archives themselves:
// tests/unit/files/tst_archive.cpp.
TestCase {
    id: test
    name: "FilesCompressSheet"
    when: windowShown
    width: 640
    height: 480
    visible: true

    QtObject {
        id: fakeApp
        property var asked: []
        property string refusal: ""
        function compressName(urls: var, format: string): string {
            return format === "7z" ? "Voyage 2" : "Voyage";
        }
        function compressAs(urls: var, making: var, folder: var): string {
            fakeApp.asked = fakeApp.asked.concat([making]);
            return fakeApp.refusal;
        }
    }

    CompressSheet {
        id: sheet
        app: fakeApp
    }

    function init(): void {
        fakeApp.asked = [];
        fakeApp.refusal = "";
        findChild(sheet, "archiveFormat").picked("zip");
        sheet.ask(["file:///home/u/Voyage"], null, null);
    }

    function cleanup(): void {
        sheet.close();
    }

    function test_returnMakesTheProposedOne(): void {
        compare(sheet.title, "Compress “Voyage”");
        const name = findChild(sheet, "archiveName");
        verify(name.activeFocus);
        compare(name.selectedText, "Voyage");
        keyClick(Qt.Key_Return);
        verify(!sheet.shown);
        compare(fakeApp.asked, [{name: "Voyage", format: "zip", password: ""}]);
    }

    function test_theNameFollowsTheFormatUntilOneIsTyped(): void {
        const name = findChild(sheet, "archiveName");
        const format = findChild(sheet, "archiveFormat");
        format.picked("7z");
        compare(name.text, "Voyage 2");
        name.text = "Kribi";
        format.picked("tar.zst");
        compare(name.text, "Kribi");
        verify(!findChild(sheet, "archivePassword").visible, "a zip only");
        compare(findChild(sheet, "archiveNote").text, "Not every computer opens this format.");
        name.text = "  ";
        verify(!sheet.confirmEnabled);
    }

    function test_aPasswordIsTypedTwiceAndForgotten(): void {
        const word = findChild(sheet, "archivePassword");
        const again = findChild(sheet, "archivePasswordAgain");
        verify(!again.visible);
        compare(word.echoMode, TextInput.Password);
        compare(again.echoMode, TextInput.Password);
        word.text = "un mot";
        verify(again.visible);
        keyClick(Qt.Key_Return);
        verify(sheet.shown);
        compare(sheet.errorText, "The two passwords aren’t the same.");
        verify(again.activeFocus);
        compare(fakeApp.asked, []);
        again.text = "un mot";
        compare(sheet.errorText, "");
        keyClick(Qt.Key_Return);
        compare(fakeApp.asked, [{name: "Voyage", format: "zip", password: "un mot"}]);
        compare(word.text + again.text, "");
        // Typed, then another format: none is given, and none stays behind.
        sheet.ask(["file:///home/u/Voyage"], null, null);
        word.text = "x";
        findChild(sheet, "archiveFormat").picked("7z");
        keyClick(Qt.Key_Return);
        compare(fakeApp.asked[1], {name: "Voyage 2", format: "7z", password: ""});
        sheet.ask(["file:///home/u/Voyage"], null, null);
        word.text = "x";
        keyClick(Qt.Key_Escape);
        compare(word.text, "");
    }

    function test_whatFilesRefusesIsSaidInTheSheet(): void {
        fakeApp.refusal = "“Voyage.zip” is already here: choose another name.";
        keyClick(Qt.Key_Return);
        verify(sheet.shown);
        compare(sheet.errorText, fakeApp.refusal);
        findChild(sheet, "archiveName").text = "Autre";
        compare(sheet.errorText, "");
    }
}
