import QtQuick
import QtTest
import "../../apps/settings/qml" as SettingsQml
import "../../apps/settings/qml/Fonts.js" as Fonts

// Settings > General > Fonts (audit 2, A11-41): what fc-scan and Omarchy say, read; the page's rows; the sheet that shows a font before it
// is installed.
TestCase {
    id: testCase
    name: "SettingsFonts"
    width: 508
    height: 900
    visible: true
    when: windowShown

    readonly property string scan: "/h/fonts/b.ttf\tLobster\tRegular\n/h/fonts/A.otf\tAbril\tBold\n/h/fonts/c.ttc\tNoto\tRegular\n/h/fonts/c.ttc\tNoto\tBold\nbroken line\n\tno path\tx\n"

    Component {
        id: backendComponent
        QtObject {
            property var commands: ["omarchy-font-set"]
            property var queries: []
            property var acts: []
            property var installs: []
            property var removals: []
            property string answer: ""
            property var pendingActions: ({})
            readonly property bool devSession: false
            signal finished(string tag, bool ok, string output)
            signal failed(string tag, string reason)
            signal failureDetail(string tag, string detail)
            function hasCommand(name: string): bool {
                return commands.indexOf(name) >= 0;
            }
            function readOnlyQuery(argv: var, tag: string): void {
                queries.push(argv);
            }
            function readFonts(path: string, tag: string): void {
                queries.push([path, tag]);
            }
            function act(what: string, argv: var, tag: string): bool {
                acts.push(argv);
                return true;
            }
            function installFont(path: string): string {
                installs.push(path);
                return answer;
            }
            function removeFont(path: string): string {
                removals.push(path);
                return answer;
            }
        }
    }
    Component {
        id: systemComponent
        SettingsQml.SystemService {}
    }
    Component {
        id: pageComponent
        SettingsQml.FontsPage {
            width: 508
            height: 900
        }
    }
    Component {
        id: sheetComponent
        SettingsQml.FontSheet {}
    }

    function find(item, pred) {
        if (pred(item))
            return item;
        for (const c of item.children || []) {
            const hit = find(c, pred);
            if (hit)
                return hit;
        }
        return null;
    }

    function make() {
        const backend = createTemporaryObject(backendComponent, testCase);
        const system = createTemporaryObject(systemComponent, testCase, {backend: backend});
        return {backend: backend, page: createTemporaryObject(pageComponent, testCase, {backend: backend, system: system})};
    }

    function test_parse() {
        compare(Fonts.parseFiles(scan).map(f => [f.name, f.file]), [["Abril Bold", "A.otf"], ["Lobster", "b.ttf"], ["Noto", "c.ttc"]]);
        compare(Fonts.parseFiles(""), []);
        compare(Fonts.parseFamilies("Hack\nHack\n\nFira Code\n"), ["Hack", "Fira Code"]);
        compare(Fonts.setMono("Fira Code"), ["omarchy-font-set", "Fira Code"]);
        for (const bad of ["", "--x", "a\"b", "a/b", " a", undefined])
            compare(Fonts.setMono(bad), null);
    }

    function test_page() {
        const t = make();
        const root = t.page.contentItem;
        t.backend.finished("fonts.own", true, "");
        verify(find(root, i => i.text === "You have not added any font" && i.visible));
        t.backend.finished("fonts.own", true, scan);
        verify(find(root, i => i.title === "Lobster"), "a row for each file");
        // The font of the terminal: the one in use, and another chosen.
        t.backend.finished("fonts.mono", true, "Hack\nFira Code\n");
        t.backend.finished("fonts.monoNow", true, "Hack\n");
        const mono = find(root, i => i.accessibleName === "Font of the terminal and of code");
        compare(mono.value, "Hack");
        mono.picked("Fira Code");
        compare(t.backend.acts, [["omarchy-font-set", "Fira Code"]]);
        // Remove: the file named, then read again; a failure is said.
        find(root, i => i.Accessible?.name === "Remove Lobster" && i.clicked !== undefined).clicked();
        compare(t.backend.removals, ["/h/fonts/b.ttf"]);
        verify(find(root, i => String(i.text).indexOf("is in the Trash") > 0 && i.visible));
        t.backend.answer = "the Trash did not take it";
        find(root, i => i.Accessible?.name === "Remove Lobster" && i.clicked !== undefined).clicked();
        verify(find(root, i => String(i.text).indexOf("could not be removed: the Trash did not take it.") > 0 && i.visible));
    }

    function test_sheet() {
        const backend = createTemporaryObject(backendComponent, testCase);
        const sheet = createTemporaryObject(sheetComponent, testCase, {backend: backend});
        let done = 0;
        sheet.installed.connect(() => done++);
        sheet.openFor("/h/Downloads/Lobster.ttf");
        verify(!sheet.confirmEnabled, "not before the file is read");
        backend.finished("fonts.one", true, "/h/Downloads/Lobster.ttf\tLobster\tRegular\n");
        compare(sheet.title, "Install “Lobster”?");
        backend.answer = "your fonts folder cannot be written";
        sheet.confirm();
        verify(sheet.shown, "the reason keeps it open");
        compare(done, 0);
        backend.answer = "";
        sheet.confirm();
        compare(backend.installs.length, 2);
        compare(done, 1);
        tryVerify(() => !sheet.shown);
        // Not a font: said, and nothing to confirm.
        sheet.openFor("/h/x.ttf");
        backend.finished("fonts.one", false, "");
        verify(!sheet.confirmEnabled);
        verify(sheet.message.indexOf("“x.ttf” is not a font") === 0);
        sheet.cancel();
    }
}
