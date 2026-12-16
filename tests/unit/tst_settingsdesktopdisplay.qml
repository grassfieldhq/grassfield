import QtQuick
import QtTest
import Grassfield.Ui

// Settings > Desktop & Dock asked for a display (the Dock's own menu, Dock Settings…: `--section=desktop --display=<output>`,
// docs/specs/dock.md item 30): the Dock settings open on that display when it has Dock settings of its own, else on All
// Displays, which that Dock follows. The backend and the store are fakes: nothing is read from the machine.
TestCase {
    id: testCase
    name: "SettingsDesktopDisplay"
    width: 600
    height: 800
    visible: true
    when: windowShown

    Component {
        id: backendComponent
        QtObject {
            property bool devSession: true
            function screens(): var {
                return [{name: "eDP-1", model: "Panel", serial: "1"}, {name: "DP-2", model: "Monitor", serial: "2"}];
            }
            function readText(p: string): var {
                return {exists: false, ok: true, text: ""};
            }
            function watch(p: string): bool {
                return true;
            }
        }
    }

    Component {
        id: storeComponent
        QtObject {
            property var values: ({
                    "dock.outputs": [{display: {name: "DP-2", model: "Monitor", serial: "2"}, autohide: true}]
                })
            function value(key: string): var {
                return values[key] !== undefined ? values[key] : SettingsContract.ALL_DEFAULTS[key];
            }
            function set(key: string, v: var): bool {
                values[key] = v;
                return true;
            }
            function setSoon(key: string, v: var): bool {
                return set(key, v);
            }
            function setMany(entries: var): bool {
                return true;
            }
            function setManySoon(entries: var): bool {
                return true;
            }
            function flush(): void {
            }
        }
    }

    function make(requested) {
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/DesktopPage.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        return createTemporaryObject(comp, testCase, {store: storeComponent.createObject(testCase), backend: backendComponent.createObject(testCase), requestedDisplay: requested});
    }

    function test_requestedDisplay_data() {
        return [{tag: "a display with Dock settings of its own opens on it", requested: "DP-2", shown: "DP-2"},
            {tag: "a display that follows All Displays opens on All Displays", requested: "eDP-1", shown: "all"},
            {tag: "an unknown output opens on All Displays", requested: "HDMI-A-9", shown: "all"},
            {tag: "no request opens on All Displays", requested: "", shown: "all"}];
    }
    function test_requestedDisplay(data) {
        const page = make(data.requested);
        verify(page);
        const shown = page.displayId === "all" ? "all" : page.displays.find(d => d.key === page.displayId).name;
        compare(shown, data.shown);
    }

    // A request that arrives while the page is open (a running Settings asked again) moves the scope too.
    function test_laterRequest() {
        const page = make("");
        compare(page.displayId, "all");
        page.requestedDisplay = "DP-2";
        compare(page.displays.find(d => d.key === page.displayId).name, "DP-2");
    }
}
