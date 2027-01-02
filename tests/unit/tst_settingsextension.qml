import QtQuick
import QtTest
import "../../apps/settings/qml" as SettingsQml
import "../../apps/settings/qml/Extension.js" as Extension

// Settings > Windows > Compositor Extension (usage audit of 2026-12-24, U12): the state grassfield-compositor-rebuild gives, and the
// Repair button from the click to the end, on a Backend that records what it is asked.
TestCase {
    id: testCase
    name: "SettingsExtension"
    when: windowShown
    width: 800
    height: 1200
    visible: true

    Component {
        id: fakeBackend
        QtObject {
            property bool devSession: false
            property var pendingActions: ({})
            property var queries: []
            property var actions: []
            property var launches: []
            signal finished(string tag, bool ok, string output)
            signal failed(string tag, string reason)
            signal failureDetail(string tag, string detail)
            function query(argv: var, tag: string): void {
                queries.push(argv);
            }
            function act(what: string, argv: var, tag: string): bool {
                actions.push(argv);
                const p = {};
                p[tag] = what;
                pendingActions = p;
                return true;
            }
            function launch(what: string, argv: var): bool {
                launches.push(argv);
                return true;
            }
        }
    }

    Component {
        id: fakeStore
        QtObject {
            function value(key: string): var {
                if (key === "windows.groups.apps")
                    return [];
                return key === "windows.titlebarDoubleClick" ? "fill" : key === "windows.controlsSide" ? "left" : key === "windows.dockEffect" ? "drop" : false;
            }
            function set(key: string, v: var): bool {
                return true;
            }
        }
    }

    Component {
        id: service
        SettingsQml.SystemService {}
    }

    Component {
        id: pageComponent
        SettingsQml.WindowsPage {
            width: 700
            height: 1100
        }
    }

    function make(status) {
        const backend = createTemporaryObject(fakeBackend, testCase);
        const system = createTemporaryObject(service, testCase, {backend: backend});
        const page = createTemporaryObject(pageComponent, testCase, {store: createTemporaryObject(fakeStore, testCase), system: system});
        backend.finished("extension.status", true, status);
        return {backend: backend, page: page};
    }

    function find(item, name) {
        for (const c of item.children) {
            if (c.objectName === name)
                return c;
            const f = find(c, name);
            if (f)
                return f;
        }
        return null;
    }

    function test_values() {
        const v = Extension.values("state=mismatch\nversion=v0.57.2\nabi=x\ntools=missing\nstate=match\nreason=a b\n<b>=1\n");
        compare([v.state, v.version, v.tools, v.reason], ["mismatch", "v0.57.2", "missing", ""]);
        compare(Extension.hyprland(v), "0.57.2");
        compare(Extension.stateOf(v), "mismatch");
        compare(Extension.stateOf(Extension.values("state=mismatch\nreason=stale-build")), "stale");
        compare(Extension.stateOf(Extension.values("state=match")), "ready");
        compare(Extension.stateOf(Extension.values("state=unknown\nreason=not-installed")), "missing");
        for (const none of ["", null, "state=unknown\nreason=no-headers", "nonsense"])
            compare(Extension.stateOf(Extension.values(none)), "unknown");
        compare(["result=loaded", "result=built", "result=failed\nreason=cannot-build", ""].map(t => Extension.outcomeOf(Extension.values(t))), ["loaded", "built", "failed", "failed"]);
    }

    // After a Hyprland update: Repair builds and loads it, as the shell's own notice does; the row follows it to the end.
    function test_repair() {
        const t = make("state=mismatch\nversion=v0.57.2\n");
        compare(t.backend.queries, [[Extension.TOOL, "--status"]]);
        const row = find(t.page, "extensionState"), repair = find(t.page, "extensionRepair");
        verify(row.visible && repair.visible);
        compare(row.title, "The extension is not built for Hyprland 0.57.2");
        verify(!find(t.page, "extensionTools").visible);
        repair.clicked();
        compare(t.backend.actions, [[Extension.TOOL, "--session"]]);
        verify(t.page.repairing);
        verify(!repair.visible, "one repair at a time");
        t.backend.pendingActions = {};
        t.backend.finished(t.page.repairTag, true, "result=built\npath=/x\n");
        t.backend.finished("extension.status", true, "state=match\nversion=v0.57.2\n");
        compare(row.title, "The extension is repaired: log out to use it");
        let asked = 0;
        t.page.logOutRequested.connect(() => asked++);
        find(t.page, "extensionLogOut").clicked();
        compare(asked, 1);
    }

    // Without the compiler: the tools are installed first, in Omarchy's terminal behind its sheet.
    function test_missingTools() {
        const t = make("state=mismatch\nversion=v0.57.2\ntools=missing\n");
        t.page.repair();
        t.backend.pendingActions = {};
        t.backend.failed(t.page.repairTag, "");
        t.backend.finished(t.page.repairTag, false, "");
        t.backend.finished("extension.status", true, "state=mismatch\nversion=v0.57.2\ntools=missing\n");
        verify(find(t.page, "extensionState").subtitle.indexOf("Install them") > 0);
        const tools = find(t.page, "extensionTools");
        verify(tools.visible);
        const asked = [];
        t.page.setupRequested.connect(setup => asked.push(setup));
        tools.clicked();
        compare(asked, ["extension-tools"], "the sheet that says why a terminal opens (VQ-101)");
        compare(t.backend.launches, [], "nothing starts before it");
        verify(find(t.page, "extensionRepair").visible, "then the repair");
    }

    function test_readyAndUnknown() {
        const t = make("state=match\nversion=v0.57.2\n");
        compare(find(t.page, "extensionState").title, "The extension works with Hyprland 0.57.2");
        verify(!find(t.page, "extensionRepair").visible);
        const u = make("state=unknown\nreason=no-headers\n");
        verify(!find(u.page, "extensionState").visible, "nothing is claimed without an answer");
    }
}
