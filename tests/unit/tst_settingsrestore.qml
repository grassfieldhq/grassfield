pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml/Restore.js" as Restore

// Settings' ways back (audit 2): the original settings of a pane or of all of them, asked first and undone (Restore.js, Main.qml; A2b-29),
// and a damaged settings file, whose last good settings come back, or a fresh start, with the damaged file kept aside (ConfigStore.repair;
// A1-19). The backend is a fake: files in memory.
TestCase {
    id: testCase
    name: "SettingsRestore"
    width: 900
    height: 700
    visible: true
    when: windowShown

    readonly property string configPath: "/home/u/.config/grassfield/grassfield.json"
    readonly property string lastPath: "/home/u/.local/state/grassfield/settings-last.json"

    Component {
        id: fakeBackend
        QtObject {
            property bool devSession: true
            readonly property string configFile: testCase.configPath
            readonly property string grassfieldStateDir: "/home/u/.local/state/grassfield"
            readonly property string capabilitiesFile: "/run/user/1000/grassfield/capabilities.json"
            readonly property string bindingsFile: "/b.lua"
            readonly property string stateDir: "/home/u/.local/state"
            readonly property string homeDir: "/home/u"
            readonly property string softwareUpdateFile: "/u.json"
            readonly property string softwareUpdateRunFile: "/r.json"
            readonly property bool omarchyUpdate: true
            readonly property bool updateRunner: false
            readonly property var applicationDirs: []
            property var files: ({})
            // Paths that cannot be written.
            property var refused: []
            signal finished(string tag, bool ok, string output)
            signal failed(string tag, string reason)
            signal fileChanged(string path)
            function hasCommand(name: string): bool {
                return false;
            }
            function readOnlyQuery(argv: var, tag: string): void {
            }
            function stopEnroll(): void {
            }
            function readText(path: string): var {
                return {exists: files[path] !== undefined, ok: files[path] !== undefined, text: files[path] ?? ""};
            }
            function writeText(path: string, text: string): string {
                if (refused.some(r => path.indexOf(r) >= 0))
                    return "Permission denied";
                files[path] = text;
                return "";
            }
            function watch(path: string): void {
            }
            function query(argv: var, tag: string): void {
            }
            function busQuery(what: string, tag: string): void {
            }
            function act(what: string, argv: var, tag: string): bool {
                return true;
            }
            function busAct(what: string, op: var, tag: string): bool {
                return true;
            }
            function askShellToCheck(tag: string): void {
            }
            function runUpdateChecker(tag: string): void {
            }
        }
    }

    function make(config, files, section) {
        const all = Object.assign({}, files || {});
        if (config !== null)
            all[testCase.configPath] = typeof config === "string" ? config : JSON.stringify(Object.assign({version: 1}, config));
        const backend = fakeBackend.createObject(testCase, {files: all});
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/Main.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const win = createTemporaryObject(comp, testCase, {backend: backend, globalMenu: false, startSection: section});
        verify(win);
        return {backend: backend, win: win};
    }

    function find(item, name) {
        if (!item)
            return null;
        if (item.objectName === name)
            return item;
        for (const kid of item.children || []) {
            const hit = find(kid, name);
            if (hit)
                return hit;
        }
        return null;
    }

    function stored(t) {
        return JSON.parse(t.backend.files[testCase.configPath]);
    }

    function shownSheet(win) {
        return win.sheets.find(x => x.shown)?.sheet ?? null;
    }

    // Every key named is a setting that can be written, and its original value too; nothing of what the person put there, nor what a
    // switch would delete for good.
    function test_theKeys() {
        const all = Restore.keysOf("general");
        verify(all.length > 100, "every pane's: " + all.length);
        for (const key of all) {
            verify(SettingsContract.DEFAULTS[key] !== undefined, key + " is a setting");
            compare(SettingsContract.validate(key, Restore.originals([key])[key]), "", key + ": its original value can be written");
        }
        for (const key of ["dock.pinned", "dock.recent", "dock.folders", "dock.stackOptions", "search.clipboard.enabled", "search.clipboard.keepOnDisk", "search.historyResetAt"])
            verify(all.indexOf(key) < 0, key + " stays");
        compare(Restore.keysOf("wifi"), []);
        // What sends a question away, or lets a program act, is off after it.
        compare(Restore.originals(all)["jose.answersWith"], "computer");
        compare(Restore.originals(all)["agents.enabled"], false);
    }

    function test_aPaneGoesBackAndTheUndoToo() {
        const t = make({density: "dense", dock: {size: 96, pinned: ["a"], folders: ["/x"]}, appearance: "light"}, null, "desktop");
        const page = t.win.pageItem;
        const button = find(page, "restoreButton");
        verify(button.visible);
        compare(button.text, "Restore Original Settings…");
        button.clicked();
        const sheet = shownSheet(t.win);
        verify(sheet, "asked first");
        compare(sheet.title, "Restore the original settings of “Desktop & Dock”?");
        verify(sheet.message.indexOf("The apps and folders in the Dock stay.") > 0);
        compare(stored(t).dock.size, 96, "nothing before the answer");
        sheet.confirm();
        compare(stored(t).dock.size, 48);
        compare(stored(t).dock.pinned, ["a"]);
        compare(stored(t).dock.folders, ["/x"]);
        compare(stored(t).density, "dense", "another pane's");
        compare(button.text, "Undo");
        verify(find(page, "restoredNote").visible);
        button.clicked();
        compare(stored(t).dock.size, 96);
        compare(button.text, "Restore Original Settings…");
        // Nothing to bring back: nothing at the pane's end.
        const plain = make({}, null, "desktop");
        verify(!plain.win.pageItem.foot.visible);
        const none = make({density: "dense"}, null, "accessibility");
        verify(!none.win.pageItem.foot.visible, "a pane that sets nothing of Grassfield's");
    }

    function test_generalBringsEverythingBack() {
        const t = make({density: "dense", dock: {size: 96}, search: {clipboard: {enabled: true}}}, null, "general");
        const button = find(t.win.pageItem, "restoreButton");
        compare(button.text, "Restore All Original Settings…");
        button.clicked();
        shownSheet(t.win).confirm();
        compare([stored(t).density, stored(t).dock.size, stored(t).search.clipboard.enabled], ["comfort", 48, true]);
        button.clicked();
        compare([stored(t).density, stored(t).dock.size], ["dense", 96]);
    }

    // A damaged file (cut in the middle): what the page shows is what the session still does; the last good settings come back, the
    // damaged file is kept.
    function test_aDamagedFileCanBeRepaired() {
        const last = {};
        last[testCase.lastPath] = JSON.stringify({version: 1, density: "dense", dock: {size: 96}});
        const t = make('{"version": 1, "density": "den', last, "appearance");
        verify(t.win.bannerText.indexOf("Your settings file is damaged") === 0);
        verify(t.win.bannerText.indexOf("JSON") < 0, "no programmer's words");
        const back = find(t.win.contentItem, "repairLast");
        const reset = find(t.win.contentItem, "repairAll");
        verify(back.visible && reset.visible);
        verify(!find(t.win.contentItem, "repairDetails").visible);
        verify(!t.win.pageItem.enabled);
        back.clicked();
        compare(stored(t), {version: 1, density: "dense", dock: {size: 96}});
        compare(t.win.bannerText, "");
        verify(t.win.pageItem.enabled);
        const aside = Object.keys(t.backend.files).filter(p => /grassfield-damaged-\d{14}\.json$/.test(p));
        compare(aside.length, 1);
        compare(t.backend.files[aside[0]], '{"version": 1, "density": "den');
    }

    function test_withoutAnyGoodCopyEverythingCanBeReset() {
        const t = make("{", null, "appearance");
        verify(!find(t.win.contentItem, "repairLast").visible, "nothing to go back to");
        find(t.win.contentItem, "repairAll").clicked();
        const sheet = shownSheet(t.win);
        verify(sheet.destructive);
        compare(t.backend.files[testCase.configPath], "{", "asked first");
        sheet.confirm();
        compare(stored(t), {version: 1});
        compare(t.win.bannerText, "");
    }

    // The damaged file cannot be kept aside (a full disk): it is not replaced, and the reason is said.
    function test_nothingIsReplacedWithoutACopy() {
        const last = {};
        last[testCase.lastPath] = JSON.stringify({version: 1});
        const t = make("{", last, "appearance");
        t.backend.refused = ["damaged"];
        find(t.win.contentItem, "repairLast").clicked();
        compare(t.backend.files[testCase.configPath], "{");
        verify(find(t.win.contentItem, "repairLast").visible, "to try again");
    }
}
