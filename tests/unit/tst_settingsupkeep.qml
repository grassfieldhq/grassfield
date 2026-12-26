import QtQuick
import QtTest
import "../../apps/settings/qml" as SettingsQml
import "../../apps/settings/qml/Firmware.js" as Firmware

// Settings > Updates: Firmware and System Snapshots (audit 2, A11-41). fwupd's answer read, the rows for each state, and what each
// button asks for.
TestCase {
    id: testCase
    name: "SettingsUpkeep"
    width: 508
    height: 900
    visible: true
    when: windowShown

    readonly property string webcam: JSON.stringify({Devices: [{Name: "Integrated Webcam", Vendor: "ACME Corp.", Version: "1.2.2", Releases: [{Version: "1.2.4"}, {Version: "1.2.3"}]},
        {Name: "No news", Version: "1"}, {Name: "", Vendor: "Dock Maker", Version: "", Releases: [{Version: "7"}]}]})

    Component {
        id: backendComponent
        QtObject {
            property var commands: []
            property var queries: []
            property var pendingActions: ({})
            readonly property bool devSession: false
            property var acts: []
            signal finished(string tag, bool ok, string output)
            signal failed(string tag, string reason)
            signal failureDetail(string tag, string detail)
            function hasCommand(name: string): bool {
                return commands.indexOf(name) >= 0;
            }
            function readOnlyQuery(argv: var, tag: string, timeoutMs: int): void {
                queries.push({argv: argv, tag: tag});
            }
            function act(what: string, argv: var, tag: string): bool {
                acts.push(argv);
                return true;
            }
        }
    }
    Component {
        id: systemComponent
        SettingsQml.SystemService {}
    }
    Component {
        id: firmwareComponent
        SettingsQml.FirmwareGroup {
            width: 508
        }
    }
    Component {
        id: snapshotComponent
        SettingsQml.SnapshotGroup {
            width: 508
        }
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
    function row(group, place) {
        return find(group, i => i.place === place);
    }
    function button(group, text) {
        return find(group, i => i.text === text && i.visible && i.clicked !== undefined && i.push !== undefined);
    }

    function test_answer() {
        compare(Firmware.parseUpdates(webcam), [{name: "Integrated Webcam", vendor: "ACME Corp.", from: "1.2.2", to: "1.2.4"},
            {name: "Dock Maker", vendor: "Dock Maker", from: "", to: "7"}]);
        compare(Firmware.parseUpdates("{\"Devices\": []}"), []);
        compare(Firmware.parseUpdates("{\"Error\": {\"Code\": 10}}"), null);
        compare(Firmware.parseUpdates("nonsense"), null);
        compare(Firmware.parseUpdates(""), null);
    }

    function test_firmware() {
        const backend = createTemporaryObject(backendComponent, testCase, {commands: ["omarchy-update-firmware"]});
        const system = createTemporaryObject(systemComponent, testCase, {backend: backend});
        const group = createTemporaryObject(firmwareComponent, testCase, {backend: backend, system: system});
        const asked = [];
        group.setupRequested.connect(id => asked.push(id));
        // Without fwupd: nothing is asked of it, and the check opens the sheet that installs it.
        compare(backend.queries.length, 0);
        compare(row(group, "firmware").title, "Firmware updates");
        button(group, "Check…").clicked();
        compare(asked, ["firmware"]);
        // With it: read, then what waits.
        backend.commands = ["omarchy-update-firmware", "fwupdmgr"];
        group.read();
        compare(backend.queries[0].argv, Firmware.READ);
        compare(row(group, "firmware").title, "Looking for firmware updates…");
        backend.finished("firmware.updates", true, "{\"Devices\": []}");
        compare(row(group, "firmware").title, "No firmware update is waiting");
        verify(button(group, "Install…") === null, "nothing to install, no button for it");
        button(group, "Check Now").clicked();
        compare(backend.acts, [Firmware.REFRESH]);
        backend.finished("firmware.act", true, "");
        compare(backend.queries.length, 2, "read again after a check");
        backend.finished("firmware.updates", true, webcam);
        compare(row(group, "firmware").title.indexOf("waiting") > 0, true);
        const part = find(group, i => i.title === "Integrated Webcam");
        verify(part, "the part is listed");
        compare(part.valueText, "1.2.2 → 1.2.4");
        button(group, "Install…").clicked();
        compare(asked, ["firmware", "firmware"]);
        // fwupd did not start: said, not "nothing waits".
        backend.finished("firmware.updates", false, "");
        compare(row(group, "firmware").title, "Firmware updates could not be read");
        // An Omarchy without its command: no group at all.
        backend.commands = [];
        verify(!createTemporaryObject(firmwareComponent, testCase, {backend: backend, system: system}).visible);
    }

    function test_snapshots() {
        const backend = createTemporaryObject(backendComponent, testCase, {commands: ["omarchy-snapshot", "snapper"]});
        const group = createTemporaryObject(snapshotComponent, testCase, {backend: backend, configured: true});
        const asked = [];
        group.setupRequested.connect(id => asked.push(id));
        for (const text of ["Show…", "Make One…", "Restore…"])
            button(group, text).clicked();
        compare(asked, ["snapshot-list", "snapshot-create", "snapshot-restore"]);
        // A disk that cannot: one sentence, no button that would do nothing.
        group.configured = false;
        for (const text of ["Show…", "Make One…", "Restore…"])
            verify(button(group, text) === null, text);
        verify(row(group, "snapshots").subtitle.indexOf("saves no snapshots") > 0);
    }
}
