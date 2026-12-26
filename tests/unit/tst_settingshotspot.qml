import QtQuick
import QtTest
import "../../apps/settings/qml" as SettingsQml
import "../../apps/settings/qml/Setups.js" as Setups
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
            property string rules: ""
            property var pendingActions: ({})
            readonly property bool devSession: false
            signal finished(string tag, bool ok, string output)
            signal failed(string tag, string reason)
            signal failureDetail(string tag, string detail)
            function hasCommand(name: string): bool {
                return commands.indexOf(name) >= 0;
            }
            function readText(path: string): var {
                return {exists: true, ok: true, text: path === "/etc/ufw/ufw.conf" ? ufw : path === "/etc/ufw/user.rules" ? rules : ""};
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
        return JSON.stringify(Object.assign({available: true, interface: "wlan0", uuid: "", ssid: "", state: "disconnected", source: {name: "Filaire", type: "802-3-ethernet", interface: "enp3s0"}, sameCard: false,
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

    // The switch keeps its place for the keyboard while the change runs, and a second flip waits for the first.
    function test_whileItChanges() {
        const t = make();
        t.backend.finished("hotspot.state", true, stateWith({uuid: "u", ssid: "Awa"}));
        t.toggle.forceActiveFocus();
        t.toggle.toggled(true);
        t.backend.pendingActions = {"hotspot.act": 1};
        verify(t.toggle.enabled && t.toggle.activeFocus);
        compare(t.row.subtitle, "Changing…");
        t.toggle.toggled(true);
        compare(t.backend.acts.length, 1);
        t.backend.pendingActions = {};
        t.toggle.toggled(false);
        compare(t.backend.acts.length, 2);
    }

    // What ufw 0.36.2 writes for the three rules (read in a machine).
    readonly property string mark: " comment=" + "grassfield-shared-connection".split("").map(c => c.charCodeAt(0).toString(16)).join("")
    function rulesFor(card, out) {
        return "### tuple ### allow udp 67 0.0.0.0/0 any 0.0.0.0/0 in_" + card + mark + "\n-A ufw-user-input -i " + card + " -p udp --dport 67 -j ACCEPT\n\n### tuple ### allow any 53 0.0.0.0/0 any 10.42.0.0/16 in_" + card + mark
            + "\n\n### tuple ### route:allow any any 0.0.0.0/0 any 10.42.0.0/16 in_" + card + "!out_" + out + mark + "\n";
    }

    // The way through ufw names the card that shares and the interface that has the internet, is offered while it is needed, and is said, and
    // taken away, as long as it is there: sharing on or off.
    function test_firewall() {
        const t = make(), asked = [], L = "omarchy-launch-floating-terminal-with-presentation";
        t.group.firewallRequested.connect((id, shared) => asked.push([id, shared]));
        const row = title => find(t.group, i => i.title === title);
        const open = row("The devices join but have no internet?"), close = row("The firewall lets the shared connection through");
        const press = r => find(r, i => i.push === true).clicked();
        const on = {uuid: "u", ssid: "Awa", state: "connected"};
        t.backend.finished("hotspot.state", true, stateWith(on));
        verify(open.visible && !close.visible);
        press(open);
        compare(asked[0][0], "hotspot-firewall");
        compare(Setups.sharedArgv(asked[0][1].away, asked[0][1].way), [L, "sudo ufw allow in on wlan0 proto udp to any port 67 comment grassfield-shared-connection"
            + " && sudo ufw allow in on wlan0 from 10.42.0.0/16 to any port 53 comment grassfield-shared-connection"
            + " && sudo ufw route allow in on wlan0 out on enp3s0 from 10.42.0.0/16 comment grassfield-shared-connection"]);
        // Done: the page reads ufw's file. A rule of the person's own is not ours.
        t.backend.rules = "### tuple ### allow tcp 22 0.0.0.0/0 any 0.0.0.0/0 in\n### tuple ### route:allow any any 0.0.0.0/0 any 10.0.0.0/8 in_wlan0!out_tun0 comment=6d696e65\n" + rulesFor("wlan0", "enp3s0");
        t.backend.finished("hotspot.state", true, stateWith(on));
        verify(!open.visible && close.visible);
        verify(close.subtitle.indexOf("wlan0 to enp3s0") > 0 && close.subtitle.indexOf("tun0") < 0, close.subtitle);
        // The internet comes by another way now: that one is closed as the new one opens.
        t.backend.finished("hotspot.state", true, stateWith(Object.assign({source: {name: "Téléphone", type: "802-3-ethernet", interface: "usb0"}}, on)));
        verify(open.visible && close.visible);
        press(open);
        const both = Setups.sharedArgv(asked[1][1].away, asked[1][1].way)[1].split(" && ");
        compare(both.length, 6);
        compare(both[2], "sudo ufw route delete allow in on wlan0 out on enp3s0 from 10.42.0.0/16");
        compare(both[5], "sudo ufw route allow in on wlan0 out on usb0 from 10.42.0.0/16 comment grassfield-shared-connection");
        // Sharing off, the firewall off, no internet: the rules are still there, and so is the way to take them away.
        t.backend.ufw = "ENABLED=no\n";
        t.backend.finished("hotspot.state", true, stateWith({uuid: "u", ssid: "Awa", source: {name: "", type: "", interface: ""}}));
        verify(!open.visible && close.visible);
        verify(close.subtitle.indexOf("though sharing is off") > 0);
        press(close);
        compare(asked[2][0], "hotspot-firewall-off");
        compare(Setups.sharedArgv(asked[2][1].away, asked[2][1].way), [L, "sudo ufw delete allow in on wlan0 proto udp to any port 67 && sudo ufw delete allow in on wlan0 from 10.42.0.0/16 to any port 53"
            + " && sudo ufw route delete allow in on wlan0 out on enp3s0 from 10.42.0.0/16"]);
        t.backend.rules = "";
        t.backend.finished("hotspot.state", true, stateWith({}));
        verify(!close.visible);
    }

    function test_firewallWords() {
        const way = (card, out) => ({card: card, out: out});
        for (const bad of ["", "eth0;reboot", "eth 0", "-f", "a".repeat(16), "$(x)", "eth0\nx"]) {
            compare(Setups.sharedArgv([], way("wlan0", bad)), null, bad);
            compare(Setups.sharedArgv([], way(bad, "eth0")), null, bad);
            if (bad !== "")
                compare(Setups.sharedArgv([way("wlan0", bad)], null), null, bad);
        }
        compare(Setups.sharedArgv([], way("wlan0", "wlan0")), null);
        compare(Setups.sharedArgv([], null), null);
        // Half a way: what is there is taken away, and the way is not said to be open.
        compare(Setups.sharedWays(rulesFor("wlan0", "eth0").split("\n\n")[1]), [{card: "wlan0", out: "", whole: false}]);
        compare(Setups.sharedWays(rulesFor("wlan0", "eth0").split("\n\n")[2])[0].whole, false);
        compare(Setups.sharedWays("not ufw's"), []);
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
