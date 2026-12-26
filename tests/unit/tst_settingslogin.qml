import QtQuick
import QtTest
import "../../apps/settings/qml" as SettingsQml

// Settings > General > Login Items (LoginItemsPage.qml), the services of "Allow in the Background" (audit 2, A2b-11): a list that could
// not be read says so, with a button that reads it again, and is never shown as an empty one; a switch asks for its service at once.
TestCase {
    id: testCase
    name: "SettingsLogin"
    width: 560
    height: 700
    visible: true
    when: windowShown

    Component {
        id: fakeBackend
        QtObject {
            property var systemAutostartDirs: []
            property string autostartDir: "/cfg/autostart"
            property var applicationDirs: []
            property var currentDesktops: ["Hyprland"]
            signal finished(string tag, bool ok, string output)
            signal desktopEntriesRead(string tag, var entries)
            function desktopEntries(dir: string): var {
                return [];
            }
            function readText(path: string): var {
                return {exists: true, ok: true, text: "[Unit]\nDescription=Keeps the notes in order\n"};
            }
        }
    }

    Component {
        id: fakeSystem
        QtObject {
            property var errors: ({})
            property bool suppressedNote: false
            property int reads: 0
            property var acts: []
            function queryBus(what: string, tag: string): void {
                reads++;
            }
            function act(what: string, op: var, tag: string): bool {
                acts.push(op);
                return true;
            }
        }
    }

    Component {
        id: pageComp
        SettingsQml.LoginItemsPage {
            anchors.fill: parent
        }
    }

    function find(item, pred) {
        if (pred(item))
            return item;
        for (const child of item.children) {
            const hit = find(child, pred);
            if (hit)
                return hit;
        }
        return null;
    }

    function shows(page, text) {
        return find(page, i => i.visible && i.text === text) !== null;
    }

    function test_theServices() {
        const backend = createTemporaryObject(fakeBackend, testCase);
        const system = createTemporaryObject(fakeSystem, testCase);
        const page = createTemporaryObject(pageComp, testCase, {backend: backend, system: system});
        compare(system.reads, 1);
        verify(!shows(page, "No background items") && !shows(page, "The list could not be read."), "nothing is said before the answer");
        backend.finished("user.units", false, "");
        verify(shows(page, "The list could not be read."));
        verify(!shows(page, "No background items"));
        const again = find(page, i => i.objectName === "stateAction" && i.text === "Try Again");
        verify(again.visible && again.width > 0, "the button is there");
        again.clicked();
        compare(system.reads, 2);
        verify(!shows(page, "The list could not be read."));
        backend.finished("user.units", true, '{"units":[{"unit":"notes.service","path":"/home/u/.config/systemd/user/notes.service","state":"disabled"}]}');
        verify(shows(page, "Keeps the notes in order"));
        page.toggleUnit(page.units[0], true);
        compare(system.acts.length, 1);
        compare(system.acts[0].op, "user.enable");
        compare(page.pendingUnit, "notes.service");
        backend.finished("user.units", true, '{"units":[]}');
        verify(shows(page, "No background items"));
    }
}
