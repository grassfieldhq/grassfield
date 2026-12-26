import QtQuick
import QtTest
import "../../apps/settings/qml" as SettingsQml
import "../../apps/settings/qml/System.js" as System

// Settings > Sharing > Share the Connection (audit 2, A11-41): what the switch does the first time and after, what the row says for each
// state, and the sheet with the name and the password.
TestCase {
    id: testCase
    name: "SettingsHotspot"
    width: 508
    height: 900
    visible: true
    when: windowShown

    Component {
        id: backendComponent
        QtObject {
            property var commands: ["dnsmasq", "iw"]
            property var asked: []
            property var queries: []
            property var acts: []
            property string ufw: "ENABLED=yes\n"
            property var pendingActions: ({})
            readonly property bool devSession: false
            signal finished(string tag, bool ok, string output)
            signal failed(string tag, string reason)
            signal failureDetail(string tag, string detail)
            function hasCommand(name: string): bool {
                return commands.indexOf(name) >= 0;
            }
            function readText(path: string): var {
                return {exists: true, ok: true, text: path === "/etc/ufw/ufw.conf" ? ufw : ""};
            }
            function busQuery(what: string, tag: string): void {
                asked.push(what);
            }
            function readOnlyQuery(argv: var, tag: string): void {
                queries.push(argv);
            }
            function busAct(what: string, op: var, tag: string): bool {
                acts.push(op);
                return true;
            }
            function newPassword(): string {
                return "abcd-efgh-jkmn";
            }
        }
    }
    Component {
        id: systemComponent
        SettingsQml.SystemService {}
    }
    Component {
        id: groupComponent
        SettingsQml.HotspotGroup {
            width: 508
        }
    }
    Component {
        id: sheetComponent
        SettingsQml.HotspotSheet {}
    }

    function stateWith(changes) {
        return JSON.stringify(Object.assign({available: true, interface: "wlan0", uuid: "", ssid: "", state: "disconnected", source: {name: "Filaire", type: "802-3-ethernet"}, sameCard: false,
            firewall: {name: "ufw", active: true}}, changes));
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
        const group = createTemporaryObject(groupComponent, testCase, {backend: backend, system: system});
        return {backend: backend, system: system, group: group, row: find(group, i => i.place === "hotspot"), toggle: find(group, i => i.accessibleName === "Share the connection")};
    }

    function test_firstUse() {
        const t = make();
        const setups = [], names = [];
        t.group.setupRequested.connect(id => setups.push(id));
        t.group.nameRequested.connect((spot, start) => names.push(start));
        verify(!t.toggle.enabled, "nothing to switch before it was read");
        t.backend.finished("hotspot.state", true, stateWith({}));
        verify(t.toggle.enabled);
        // What it needs is missing: Omarchy installs it.
        t.backend.commands = [];
        t.toggle.toggled(true);
        compare(setups, ["hotspot-setup"]);
        // Never made: the name and the password first.
        t.backend.commands = ["dnsmasq", "iw"];
        t.toggle.toggled(true);
        compare(names, [true]);
        compare(t.backend.acts, []);
        t.group.save("Awa partagé", "abcd-efgh-jkmn", true);
        compare(t.backend.acts, [{op: "hotspot.set", hex: "41776120706172746167C3A9", psk: "abcd-efgh-jkmn", on: true}]);
    }

    function test_states() {
        const t = make();
        const firewall = find(t.group, i => i.title === "The devices join but have no internet?");
        t.backend.finished("hotspot.state", true, stateWith({available: false}));
        verify(t.row.subtitle.indexOf("no Wi-Fi card that can share") > 0);
        verify(!t.toggle.visible, "no switch that would do nothing");
        t.backend.finished("hotspot.state", true, stateWith({source: {name: "Maison", type: "802-11-wireless"}, sameCard: true}));
        verify(t.row.subtitle.indexOf("leaves “Maison” when it shares") > 0, "said before it happens");
        verify(!firewall.visible);
        // Made: the switch turns it on and off, nothing is asked.
        t.backend.finished("hotspot.state", true, stateWith({uuid: "u", ssid: "Awa"}));
        t.toggle.toggled(true);
        compare(t.backend.acts, [{op: "hotspot.on", on: true}]);
        t.backend.finished("hotspot.state", true, stateWith({uuid: "u", ssid: "Awa", state: "connected"}));
        verify(t.toggle.checked);
        verify(t.row.subtitle.indexOf("“Awa”") > 0);
        compare(t.backend.queries.pop(), ["iw", "dev", "wlan0", "station", "dump"]);
        t.backend.finished("hotspot.guests", true, "Station 02:00:00:00:01:00 (on wlan0)\n\tauthorized:\tyes\nStation 02:00:00:00:02:00 (on wlan0)\n");
        verify(t.row.subtitle.indexOf("devices are joined") > 0);
        verify(firewall.visible, "the way through the firewall while it is on");
        t.backend.ufw = "ENABLED=no\n";
        t.backend.finished("hotspot.state", true, stateWith({uuid: "u", ssid: "Awa", state: "connected", source: {name: "", type: ""}}));
        verify(!firewall.visible);
        verify(t.row.subtitle.indexOf("no internet to share") > 0);
        t.toggle.toggled(false);
        compare(t.backend.acts.pop(), {op: "hotspot.on", on: false});
        t.backend.finished("hotspot.state", false, "");
        compare(t.row.subtitle, "The network service does not answer.");
    }

    function test_sheet() {
        const t = make();
        const sheet = createTemporaryObject(sheetComponent, testCase, {backend: t.backend, system: t.system});
        const answers = [];
        sheet.answered.connect((n, p, s) => answers.push([n, p, s]));
        sheet.openFor({made: false, name: ""}, true, "ordinateur-awa");
        compare(sheet.form.nameField.text, "ordinateur-awa");
        compare(sheet.form.passwordField.text, "abcd-efgh-jkmn");
        sheet.form.passwordField.text = "court";
        sheet.confirm();
        verify(sheet.shown && sheet.errorText.indexOf("8 to 63") > 0);
        sheet.form.passwordField.text = "douala2026";
        sheet.form.nameField.text = "x".repeat(33);
        sheet.confirm();
        verify(sheet.errorText.indexOf("1 to 32") > 0);
        sheet.form.nameField.text = "Awa";
        sheet.confirm();
        compare(answers, [["Awa", "douala2026", true]]);
        compare(sheet.form.passwordField.text, "", "not kept here");
        tryVerify(() => !sheet.shown);
        // Changing: the password NetworkManager keeps is shown.
        t.backend.asked = [];
        sheet.openFor({made: true, name: "Awa"}, false, "x");
        compare(t.backend.asked, ["hotspot.secret"]);
        t.backend.finished("hotspot.secret", true, "{\"password\":\"douala2026\"}");
        compare(sheet.form.passwordField.text, "douala2026");
        sheet.cancel();
        compare(sheet.form.passwordField.text, "");
    }

    function test_words() {
        compare(System.stationQuery("wlan0 x"), null);
        compare(System.hotspotSet("", "abcd-efgh", true), null);
        compare(System.hotspotSet("é".repeat(17), "abcd-efgh", true), null, "34 bytes");
        compare(System.parseHotspot("{}"), null);
    }
}
