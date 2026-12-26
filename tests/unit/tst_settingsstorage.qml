import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml

// Settings > Storage, its sheets, Date & Time's city field and About's licences (audit 2: A2a-36 to A2a-40): a folder's row opens it in
// Files, the Trash is emptied and counted again, nothing is cut in a narrow window; the arrows choose a city.
TestCase {
    id: testCase
    name: "SettingsStorage"
    width: 700
    height: 900
    visible: true
    when: windowShown

    Component {
        id: fakeBackend
        QtObject {
            property bool devSession: false
            property string homeDir: "/home/u"
            property var userFolders: ({documents: "/home/u/Documents", downloads: "/home/u/Téléchargements", trash: "/home/u/.local/share/Trash"})
            property var disk: ({root: "/", name: "", device: "/dev/vda2", type: "btrfs", total: 31590000000, available: 21550000000, isRoot: true, readOnly: false})
            property var queries: []
            property var actions: []
            property var launched: []
            property var files: ({})
            signal finished(string tag, bool ok, string output)
            signal failed(string tag, string reason)
            signal failureDetail(string tag, string detail)
            function volumes(): var {
                return [disk];
            }
            function query(argv: var, tag: string): void {
                queries.push({argv: argv, tag: tag});
            }
            function act(what: string, argv: var, tag: string): bool {
                actions.push(argv);
                return true;
            }
            function launch(what: string, argv: var): bool {
                launched.push(argv);
                return true;
            }
            function readText(path: string): var {
                return {exists: files[path] !== undefined, ok: true, text: files[path] ?? ""};
            }
            function zoneInfo(zone: string): var {
                return zone === "" ? {} : {territory: ({"Europe/Paris": "France", "Africa/Douala": "Cameroun"})[zone] ?? ""};
            }
        }
    }

    Component {
        id: serviceComp
        SettingsQml.SystemService {}
    }

    Component {
        id: pageComp
        SettingsQml.StoragePage {}
    }

    Component {
        id: volumesComp
        SettingsQml.VolumesSheet {}
    }

    Component {
        id: licencesComp
        SettingsQml.LicencesSheet {}
    }

    Component {
        id: cityComp
        Item {
            property alias field: city
            property var picked: []
            property var backend: null
            width: 500
            height: 500
            SettingsQml.CityField {
                id: city
                zones: ["Africa/Douala", "Europe/Paris", "America/Paramaribo", "Asia/Paro"]
                current: "Africa/Douala"
                backend: parent.backend
                onPicked: zone => parent.picked.push(zone)
            }
        }
    }

    function all(item, pred, out) {
        const found = out ?? [];
        for (const c of item.children) {
            if (pred(c))
                found.push(c);
            all(c, pred, found);
        }
        return found;
    }

    function make(width) {
        const backend = createTemporaryObject(fakeBackend, testCase);
        const system = createTemporaryObject(serviceComp, testCase, {backend: backend});
        const page = createTemporaryObject(pageComp, testCase, {backend: backend, system: system, width: width, height: 900});
        backend.finished("storage.du", true, "5000000000\t/home/u/Téléchargements\n12000\t/home/u/.local/share/Trash\n");
        backend.finished("storage.packages", true, "Installed Size  : 1.50 GiB\n");
        return {backend: backend, page: page, system: system};
    }

    // A2a-39: the rows of folders and the Trash open Files; the Trash is emptied after its sheet, then counted again.
    function test_rowsOpenAndTheTrashIsEmptied() {
        const t = make(600);
        const row = title => all(t.page, i => i.title === title && i.navigation !== undefined)[0];
        verify(row("Downloads").navigation && row("Trash").navigation);
        verify(!row("Installed Software").navigation && !row("Other").navigation);
        row("Downloads").clicked();
        row("Trash").clicked();
        compare(t.backend.launched, [["/usr/bin/grassfield-files", "--", "/home/u/Téléchargements"], ["/usr/bin/grassfield-files", "--", "trash:/"]]);
        let asked = 0;
        t.page.emptyTrashRequested.connect(() => asked++);
        const empty = all(row("Trash"), i => i.text === "Empty…" && typeof i.clicked === "function")[0];
        verify(empty.visible);
        verify(all(row("Downloads"), i => i.text === "Empty…" && i.visible).length === 0);
        empty.clicked();
        compare(asked, 1);
        compare(t.backend.actions, []);
        t.page.emptyTrash();
        compare(t.backend.actions, [["gio", "trash", "--empty"]]);
        verify(!empty.enabled);
        const reads = t.backend.queries.length;
        t.backend.finished("storage.act", true, "");
        compare(t.backend.queries.length, reads + 1);
        t.backend.finished("storage.du", true, "5000000000\t/home/u/Téléchargements\n");
        compare(row("Trash"), undefined);
        compare(t.page.counting, 0);
    }

    // A2a-38: the disk's name and what is used are whole: side by side when both fit, else one under the other.
    function test_nothingIsCutInANarrowWindow() {
        for (const width of [700, 420]) {
            const t = make(width);
            const card = all(t.page, i => i.stacked !== undefined && i.drop !== undefined)[0];
            compare(card.stacked, width === 420);
            const texts = all(card, i => i.text !== undefined && i.visible && i.truncated !== undefined);
            verify(texts.length > 2);
            for (const text of texts)
                verify(!text.truncated, text.text);
        }
        const backend = createTemporaryObject(fakeBackend, testCase);
        const sheet = createTemporaryObject(volumesComp, testCase, {backend: backend, width: 420, height: 700});
        sheet.open();
        const row = all(sheet, i => i.title === "Start-up Disk")[0];
        compare(row.valueText, "");
        verify(row.subtitle.indexOf("21.55 GB available of 31.59 GB\n/ · /dev/vda2 · btrfs") === 0, row.subtitle);
    }

    // A2a-37: the arrows move the highlight while the field keeps the keyboard, Return picks the highlighted city; A2a-40: its country.
    function test_cityByTheKeyboard() {
        const host = createTemporaryObject(cityComp, testCase, {backend: createTemporaryObject(fakeBackend, testCase)});
        const field = host.field;
        compare(field.text, "Douala, Cameroun");
        field.forceActiveFocus();
        field.text = "par";
        compare(field.matches, ["Europe/Paris", "America/Paramaribo", "Asia/Paro"]);
        keyClick(Qt.Key_Down);
        verify(field.activeFocus, "the field keeps the keyboard");
        compare(field.matches.length, 3, "the list stays");
        keyClick(Qt.Key_Return);
        compare(host.picked, ["America/Paramaribo"]);
        field.forceActiveFocus();
        field.text = "par";
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Return);
        compare(host.picked[1], "Asia/Paro", "up from the first goes to the last");
        field.forceActiveFocus();
        field.text = "par";
        keyClick(Qt.Key_Return);
        compare(host.picked[2], "Europe/Paris");
        field.forceActiveFocus();
        field.text = "par";
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Escape);
        compare(host.picked.length, 3);
        compare(field.text, "Douala, Cameroun");
    }

    // A2a-36: the licences, whole, one after the other.
    function test_licences() {
        const backend = createTemporaryObject(fakeBackend, testCase, {files: {"/usr/share/licenses/grassfield-desktop/LICENSE": "MIT License",
            "/usr/share/licenses/grassfield-desktop/THIRD_PARTY.md": "# Third-party components"}});
        const sheet = createTemporaryObject(licencesComp, testCase, {backend: backend, width: 600, height: 800});
        sheet.open();
        const words = all(sheet, i => i.objectName === "licenceText")[0];
        compare(words.text, "MIT License");
        sheet.file = "THIRD_PARTY.md";
        compare(words.text, "# Third-party components");
        sheet.file = "BRANDING.md";
        compare(words.text, "This file is not installed on this computer.");
        words.selectAll();
        verify(words.selectedText !== "", "it can be copied");
    }
}
