import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml/Connect.js" as Connect
import "../../apps/settings/qml" as SettingsQml

// Settings > Connect (ADR-0093; docs/specs/connect.md): what the two sources answer (Connect.js), what the pane shows and sends, and
// the pairing sheet's stages, over a fake backend.
TestCase {
    id: testCase
    name: "ConnectPage"
    width: 760
    height: 1100
    visible: true
    when: windowShown

    readonly property string phone: "a1b2c3d4_e5f6_4789_8abc_def012345678"
    readonly property string desk: "d1b2c3d4_e5f6_4789_8abc_def012345678"

    Component {
        id: fakeBackend
        QtObject {
            property bool devSession: false
            property bool connectSignals: true
            property var pendingActions: ({})
            property var queries: []
            property var acts: []
            property var ops: []
            property var followed: []
            signal finished(string tag, bool ok, string output)
            signal failed(string tag, string reason)
            signal failureDetail(string tag, string detail)
            signal busChanged(string what)
            function followBus(what: string): void {
                followed.push(what);
            }
            function query(argv: var, tag: string): void {
                queries.push(argv);
            }
            function busQuery(what: string, tag: string): void {
                queries.push(what);
            }
            function act(what: string, argv: var, tag: string): bool {
                acts.push(argv);
                return true;
            }
            function busAct(what: string, op: var, tag: string): bool {
                ops.push(op);
                return true;
            }
        }
    }

    Component {
        id: serviceComp
        SettingsQml.SystemService {}
    }
    Component {
        id: pageComp
        SettingsQml.ConnectPage {
            width: 700
            height: 1000
        }
    }
    Component {
        id: pairComp
        SettingsQml.ConnectPairSheet {}
    }
    Component {
        id: deviceComp
        SettingsQml.ConnectDeviceSheet {}
    }
    Component {
        id: clipboardComp
        SettingsQml.ConnectClipboardSheet {}
    }
    Component {
        id: phoneComp
        SettingsQml.ConnectPhoneSheet {}
    }
    Component {
        id: spyComp
        SignalSpy {}
    }

    function device(id: string, name: string, extra: var): var {
        return Object.assign({id: id, name: name, kind: "phone", pairing: "none", reachable: true, code: "", failure: "", battery: -1, charging: false, lastSeen: 0,
            canRing: true, usable: ["notifications", "files"], allowed: {notifications: true, files: true}}, extra ?? {});
    }

    function stateOf(devices: var): string {
        return JSON.stringify({version: 1, running: true, engine: true, name: "desk", addresses: [], devices: devices});
    }

    function make(way: string, devices: var): var {
        const backend = createTemporaryObject(fakeBackend, testCase);
        const system = createTemporaryObject(serviceComp, testCase, {backend: backend});
        const page = createTemporaryObject(pageComp, testCase, {backend: backend, system: system});
        verify(page);
        backend.finished("connect.set", way !== "", way);
        if (devices !== null)
            backend.finished("connect.state", true, stateOf(devices));
        return {backend: backend, system: system, page: page};
    }

    function lastOp(t: var): var {
        return t.backend.ops[t.backend.ops.length - 1];
    }

    function texts(item: Item, out: var): var {
        if (!item.visible)
            return out;
        const label = item as Text;
        if (label && label.text !== "")
            out.push(label.text);
        for (const c of item.children)
            texts(c, out);
        return out;
    }

    function says(page: Item, words: string): bool {
        return texts(page, []).some(t => t.indexOf(words) >= 0);
    }

    // ---- Connect.js ----

    function test_waysOfTheCommand() {
        compare(Connect.parseWay("on open\n"), {on: true, way: "open"});
        compare(Connect.parseWay("off missing"), {on: false, way: "missing"});
        for (const bad of ["", "on", "on ajar", "maybe open", "on open now", undefined])
            compare(Connect.parseWay(bad), null);
        compare(Connect.turn(true), ["/usr/lib/grassfield/grassfield-connect-set", "on"]);
        compare(Connect.turn(false), ["/usr/lib/grassfield/grassfield-connect-set", "off"]);
    }

    function test_stateIsCheckedFieldByField() {
        compare(Connect.parseState("nonsense"), null);
        compare(Connect.parseState("{\"version\":2,\"devices\":[]}"), null);
        compare(Connect.parseState("{\"running\":false}").running, false);
        const s = Connect.parseState(stateOf([
            device(phone, "", {battery: 140, kind: "toaster", code: "D8A6", failure: "bored", usable: ["files", "sorcery"], allowed: {files: "yes"}}),
            device("../../etc", "bad id"), {id: desk, pairing: "married"}, null]));
        compare(s.devices.length, 1);
        const d = s.devices[0];
        compare([d.name, d.battery, d.kind, d.code, d.failure, d.usable, d.allowed.files], [phone, -1, "other", "", "", ["files"], false]);
    }

    function test_rowsAreSortedAndSplit() {
        const s = Connect.parseState(stateOf([
            device(phone, "zed", {pairing: "paired", reachable: false}), device(desk, "bee", {pairing: "paired"}),
            device("e1b2c3d4_e5f6_4789_8abc_def012345678", "ann"), device("f1b2c3d4_e5f6_4789_8abc_def012345678", "zoe", {pairing: "asking"}),
            device("91b2c3d4_e5f6_4789_8abc_def012345678", "gone", {reachable: false})]));
        compare(Connect.paired(s.devices).map(d => d.name), ["bee", "zed"]);
        compare(Connect.nearby(s.devices).map(d => d.name), ["zoe", "ann"]);
    }

    function test_actionsRefuseWhatIsNotOne() {
        compare(Connect.pair("x"), null);
        compare(Connect.allow(phone, "clipboard", true), {op: "connect.allow", id: phone, permission: "clipboard", on: true});
        compare(Connect.allow(phone, "pointer", true), null);
        compare(Connect.allow(phone, "files", 1), {op: "connect.allow", id: phone, permission: "files", on: false});
        compare(Connect.address(" 10.0.0.7 ", true), {op: "connect.address", address: "10.0.0.7", on: true});
        for (const bad of ["", "a b", "a\nb", "x".repeat(254)])
            compare(Connect.address(bad, true), null);
    }

    // ---- the pane ----

    function test_offItSaysWhatTurningItOnDoes_data() {
        return [{tag: "missing", way: "off missing", words: "installs KDE Connect"}, {tag: "closed", way: "off closed", words: "opens the firewall"},
            {tag: "none", way: "off none", words: ""}, {tag: "no command", way: "", words: "is not available"}];
    }
    function test_offItSaysWhatTurningItOnDoes(data) {
        const t = make(data.way, null);
        if (data.words !== "")
            verify(says(t.page, data.words), data.words);
        else
            compare(t.page.about, "");
        verify(!says(t.page, "Nearby Devices"));
        verify(!says(t.page, "My Devices"));
        compare(t.backend.followed, ["connect"]);
    }

    function test_theSwitchRunsTheCommandAndWaitsForIt() {
        const t = make("off closed", null);
        t.page.turn(true);
        compare(t.backend.acts, [["/usr/lib/grassfield/grassfield-connect-set", "on"]]);
        t.backend.pendingActions = {"connect.turn.act": "connect on"};
        verify(t.page.turning);
        verify(says(t.page, "Setting up Connect"));
        t.backend.pendingActions = {};
        t.backend.queries = [];
        t.backend.finished("connect.turn.act", true, "");
        compare(t.backend.queries, [Connect.QUERY, "connect.state"]);
    }

    function test_aFailureToTurnOnIsSaid() {
        const t = make("off closed", null);
        t.backend.failed("connect.turn.act", "another installation is running");
        verify(says(t.page, "another installation is running"));
    }

    function test_onItListsTheDevicesAndAsksThemToShowThemselves() {
        const t = make("on open", [device(phone, "Pixel", {pairing: "paired", battery: 64}), device(desk, "bureau")]);
        verify(says(t.page, "Pixel"));
        verify(says(t.page, "Battery 64 %"));
        verify(says(t.page, "bureau"));
        verify(says(t.page, "“desk”"));
        compare(t.backend.ops, [{op: "connect.refresh"}]);
        verify(!says(t.page, "firewall"));
    }

    function test_aClosedFirewallCanBeOpenedAgain() {
        const t = make("on closed", []);
        verify(says(t.page, "The firewall is closed"));
        t.backend.finished("connect.set", true, "on other");
        verify(says(t.page, "not managed here"));
        verify(!says(t.page, "The firewall is closed"));
    }

    function test_aChangeDuringAReadingIsReadAfterIt() {
        const t = make("on open", []);
        t.backend.queries = [];
        t.backend.busChanged("connect");
        t.backend.busChanged("connect");
        t.backend.busChanged("nm");
        compare(t.backend.queries, ["connect.state"]);
        t.backend.finished("connect.state", true, stateOf([]));
        compare(t.backend.queries, ["connect.state", "connect.state"]);
        t.backend.finished("connect.state", false, "");
        compare(t.page.reading.running, true, "one late answer empties nothing");
    }

    function test_aDeviceThatAsksIsShownOnce() {
        const t = make("on open", []);
        const spy = createTemporaryObject(spyComp, testCase, {target: t.page, signalName: "pairRequested"});
        const asks = stateOf([device(phone, "Pixel", {pairing: "asking", code: "D8A69204"})]);
        t.backend.finished("connect.state", true, asks);
        t.backend.finished("connect.state", true, asks);
        compare(spy.count, 1);
        compare(spy.signalArguments[0][0], phone);
        t.backend.finished("connect.state", true, stateOf([device(phone, "Pixel")]));
        t.backend.finished("connect.state", true, asks);
        compare(spy.count, 2, "a new question is a new one");
    }

    // The phones connected over Bluetooth, whose calls come here (R-6.14.1).
    function test_theCallsOfAPhone() {
        const t = make("on open", []);
        const spy = createTemporaryObject(spyComp, testCase, {target: t.page, signalName: "bluetoothRequested"});
        verify(says(t.page, "No phone connected in Bluetooth"));
        const read = phones => t.backend.finished("connect.state", true, JSON.stringify(Object.assign(JSON.parse(stateOf([])), {phones: phones})));
        read([{address: "AA:BB:CC:DD:EE:0F", name: "Pixel", calls: true}, {address: "aa", name: "x", calls: true}, null]);
        compare(t.page.phones, [{address: "AA:BB:CC:DD:EE:0F", name: "Pixel", calls: true}]);
        verify(says(t.page, "Calls of “Pixel”"));
        verify(!says(t.page, "No phone connected"));
        const toggle = findChild(t.page, "calls-AA:BB:CC:DD:EE:0F");
        verify(toggle.checked);
        toggle.toggled(false);
        compare(lastOp(t), {op: "connect.calls", address: "AA:BB:CC:DD:EE:0F", on: false});
        // The answer moves the switch in place: the keyboard stays on it.
        toggle.forceActiveFocus();
        read([{address: "AA:BB:CC:DD:EE:0F", name: "Pixel", calls: false}]);
        verify(!toggle.checked && toggle.activeFocus);
        compare(Connect.calls("AA:BB", true), null);
        compare(spy.count, 0);
        t.backend.finished("connect.state", true, JSON.stringify({running: false}));
        verify(!says(t.page, "in Bluetooth"));
    }

    // ---- the notifications of a phone without an app (lot C5) ----

    readonly property string other: "AA:BB:CC:DD:EE:0F"

    function readAlerts(t: var, alerts: var): void {
        t.backend.finished("connect.state", true, JSON.stringify(Object.assign(JSON.parse(stateOf([])), {alerts: alerts})));
    }

    function test_alertsAreCheckedFieldByField() {
        compare(Connect.parseAlerts(null), {available: false, name: "", inviting: false, phones: []});
        const parsed = Connect.parseAlerts({available: 1, name: "atelier", inviting: true, phones: [{address: other, name: "Ewa’s phone", on: true, state: "live"}, {address: other, state: "here"},
                {address: "x", state: "live"}, null]});
        compare(parsed, {available: false, name: "atelier", inviting: true, phones: [{address: other, name: "Ewa’s phone", on: true, state: "live", messages: false, messagesState: "away"}]});
        compare(Connect.parseAlertPhone({address: other, state: "live", messages: "yes", messagesState: "refused"}), {address: other, name: "", on: false, state: "live", messages: false, messagesState: "refused"});
        compare(Connect.alerts("x", true), null);
        compare(Connect.texts("x", true), null);
    }

    function test_theNotificationsOfAPhoneWithoutAnApp() {
        const t = make("on open", []);
        const spy = createTemporaryObject(spyComp, testCase, {target: t.page, signalName: "phoneRequested"});
        verify(says(t.page, "No iPhone added"));
        verify(says(t.page, "it cannot show itself to an iPhone"));
        readAlerts(t, {available: true, name: "atelier", inviting: false, phones: [{address: other, name: "Ewa’s phone", on: true, state: "waiting"}]});
        verify(says(t.page, "Notifications of “Ewa’s phone”"));
        verify(says(t.page, "nothing received yet"));
        verify(!says(t.page, "it cannot show itself to an iPhone"));
        const toggle = findChild(t.page, "alerts-" + other);
        verify(toggle.checked);
        toggle.forceActiveFocus();
        toggle.toggled(false);
        compare(lastOp(t), {op: "connect.alerts", address: other, on: false});
        readAlerts(t, {available: true, name: "atelier", inviting: false, phones: [{address: other, name: "Ewa’s phone", on: false, state: "away"}]});
        verify(!toggle.checked && toggle.activeFocus);
        verify(!says(t.page, "Not Connected"));
        t.page.phoneRequested();
        compare(spy.count, 1);
    }

    // Its messages (lot C7): a switch of their own, and what to do on the iPhone when it does not give them.
    function test_theMessagesOfAPhoneWithoutAnApp() {
        const t = make("on open", []);
        const read = (messages, state) => readAlerts(t, {available: true, name: "atelier", inviting: false, phones: [{address: other, name: "Ewa’s phone", on: true, state: "live", messages: messages, messagesState: state}]});
        read(false, "away");
        verify(says(t.page, "Messages of “Ewa’s phone”"));
        const toggle = findChild(t.page, "texts-" + other);
        verify(!toggle.checked);
        toggle.forceActiveFocus();
        toggle.toggled(true);
        compare(lastOp(t), {op: "connect.texts", address: other, on: true});
        read(true, "waiting");
        verify(toggle.checked && toggle.activeFocus);
        verify(says(t.page, "Asking the iPhone"));
        read(true, "refused");
        verify(says(t.page, "next to “atelier” and allow messages and contacts"));
        read(true, "ready");
        verify(says(t.page, "Read and answered in Messages"));
        verify(!says(t.page, "allow messages and contacts"));
    }

    function test_thisComputerShowsItselfWhileTheSheetIsOpen() {
        const t = make("on open", []);
        const idle = {available: true, name: "atelier", inviting: false, phones: []};
        readAlerts(t, idle);
        const sheet = createTemporaryObject(phoneComp, testCase, {page: t.page});
        sheet.open();
        compare(lastOp(t), {op: "connect.invite", on: true});
        verify(says(sheet, "choose “atelier”"));
        verify(says(sheet, "Waiting for an iPhone"));
        compare(sheet.extraButtons.length, 0);
        readAlerts(t, Object.assign({}, idle, {inviting: true}));
        readAlerts(t, Object.assign({}, idle, {inviting: true, phones: [{address: other, name: "Ewa’s phone", on: true, state: "live"}]}));
        verify(!says(sheet, "Waiting for an iPhone"));
        verify(says(sheet, "Notifications of “Ewa’s phone”"));
        findChild(sheet, "texts-" + other).toggled(true);
        compare(lastOp(t), {op: "connect.texts", address: other, on: true});
        // The service stopped by itself.
        readAlerts(t, idle);
        verify(says(sheet, "no longer shows itself"));
        sheet.extra("again");
        compare(lastOp(t), {op: "connect.invite", on: true});
        verify(!says(sheet, "no longer shows itself"));
        sheet.close();
        tryVerify(() => !sheet.shown);
        compare(lastOp(t), {op: "connect.invite", on: false});
    }

    // ---- the pairing sheet ----

    function test_pairingFromHere() {
        const t = make("on open", [device(phone, "Pixel", {failure: "refused"})]);
        const sheet = createTemporaryObject(pairComp, testCase, {page: t.page});
        t.backend.ops = [];
        sheet.openFor(phone);
        verify(sheet.shown);
        compare(lastOp(t), {op: "connect.pair", id: phone});
        compare(sheet.stage, "asked", "the refusal of an earlier question is not this one's");
        // An answer that was on its way when the service took the question says nothing about it.
        t.page.refresh();
        t.backend.finished("connect.act", true, "");
        t.backend.finished("connect.state", true, stateOf([device(phone, "Pixel", {failure: "refused"})]));
        compare(sheet.stage, "asked");
        t.backend.finished("connect.state", true, stateOf([device(phone, "Pixel", {pairing: "asked", code: "D8A69204"})]));
        compare([sheet.stage, sheet.code, sheet.showCancel], ["asked", "D8A69204", false]);
        verify(says(sheet, "D8A69204"));
        t.backend.finished("connect.state", true, stateOf([device(phone, "Pixel", {failure: "timeout"})]));
        compare(sheet.stage, "timeout");
        verify(says(sheet, "did not answer in time"));
        verify(!says(sheet, "D8A69204"));
        sheet.extra("again");
        compare(lastOp(t), {op: "connect.pair", id: phone});
        compare(sheet.stage, "asked");
        t.backend.finished("connect.act", true, "");
        t.backend.finished("connect.state", true, stateOf([device(phone, "Pixel", {pairing: "paired"})]));
        verify(!sheet.shown, "paired: nothing is left to say");
    }

    function test_cancelCallsOffAQuestionAskedFromHere() {
        const t = make("on open", [device(phone, "Pixel", {pairing: "asked", code: "D8A69204"})]);
        const sheet = createTemporaryObject(pairComp, testCase, {page: t.page});
        t.backend.ops = [];
        sheet.openFor(phone);
        compare(t.backend.ops, [], "the question under way is not asked twice");
        sheet.confirm();
        compare(lastOp(t), {op: "connect.answer", id: phone, on: false});
        verify(!sheet.shown);
    }

    function test_answeringADeviceThatAsks() {
        const t = make("on open", [device(phone, "Pixel", {pairing: "asking", code: "D8A69204"})]);
        const sheet = createTemporaryObject(pairComp, testCase, {page: t.page});
        sheet.openFor(phone);
        verify(sheet.showCancel);
        sheet.handleKey(Qt.Key_Return, false);
        compare(lastOp(t), {op: "connect.answer", id: phone, on: false}, "Return never pairs");
        sheet.openFor(phone);
        sheet.confirm();
        compare(lastOp(t), {op: "connect.answer", id: phone, on: true});
        // The device takes its question back while the sheet is up.
        sheet.openFor(phone);
        t.backend.finished("connect.state", true, stateOf([device(phone, "Pixel")]));
        verify(!sheet.shown);
    }

    function test_aQuestionThatCannotBeAskedIsSaid() {
        const t = make("on open", [device(phone, "Pixel")]);
        const sheet = createTemporaryObject(pairComp, testCase, {page: t.page});
        sheet.openFor(phone);
        t.backend.failed("connect.act", "the device is no longer there");
        t.backend.finished("connect.act", false, "");
        compare(sheet.stage, "failed");
        t.backend.finished("connect.state", true, stateOf([]));
        compare(sheet.stage, "gone");
        verify(says(sheet, "“Pixel” is no longer in reach"));
    }

    // ---- a device's sheet ----

    function test_aDevicesPermissions() {
        const t = make("on open", [device(phone, "Pixel", {pairing: "paired", battery: 64, charging: true, allowed: {notifications: true, files: false}})]);
        const sheet = createTemporaryObject(deviceComp, testCase, {page: t.page});
        sheet.openFor(phone);
        verify(says(sheet, "64 %, charging"));
        verify(says(sheet, "Send files and links here"));
        verify(!says(sheet, "Change this computer’s volume"), "only what the device can use");
        t.page.allow(phone, "files", true);
        compare(lastOp(t), {op: "connect.allow", id: phone, permission: "files", on: true});
        t.backend.finished("connect.state", true, stateOf([device(phone, "Pixel")]));
        verify(!sheet.shown, "unpaired from the other side");
    }

    // R-6.14.6: what a device has not is said, once it is known what it has.
    function test_aDeviceSaysWhatItHasNot() {
        const paired = more => [device(phone, "Pixel", Object.assign({pairing: "paired"}, more))];
        const t = make("on open", paired({usable: ["notifications", "calls", "files", "clipboard", "media", "volume"], allowed: {}}));
        const sheet = createTemporaryObject(deviceComp, testCase, {page: t.page});
        sheet.openFor(phone);
        verify(says(sheet, "Its app does not offer: this computer’s notifications, its pointer and keyboard, its text messages, its files."));
        verify(says(sheet, "sent from its KDE Connect app"), "a phone's own copies need a tap there");
        t.backend.finished("connect.state", true, stateOf(paired({kind: "laptop", usable: ["files", "clipboard", "media", "volume", "mirror", "control"]})));
        verify(says(sheet, "Its app does not offer: its notifications."));
        verify(!says(sheet, "sent from its KDE Connect app"));
        t.backend.finished("connect.state", true, stateOf(paired({usable: []})));
        verify(says(sheet, "shown once it is connected"));
        verify(!says(sheet, "does not offer"));
    }

    // Between two Grassfield computers (CN-15): a switch of its own, off, that says what it lets the other one read; never missing elsewhere.
    function test_aComputerMayAskWhatIsOpen() {
        const paired = more => [device(phone, "Study", Object.assign({pairing: "paired", kind: "desktop"}, more))];
        const t = make("on open", paired({usable: ["files", "clipboard", "session", "media", "volume", "mirror", "control"], allowed: {files: true}}));
        const sheet = createTemporaryObject(deviceComp, testCase, {page: t.page});
        sheet.openFor(phone);
        verify(says(sheet, "Ask what is open here"));
        verify(says(sheet, "the names of your desktops, apps and documents"));
        t.page.allow(phone, "session", true);
        compare(lastOp(t), {op: "connect.allow", id: phone, permission: "session", on: true});
        t.backend.finished("connect.state", true, stateOf(paired({usable: ["files", "clipboard", "media", "volume", "mirror", "control"]})));
        verify(!says(sheet, "Ask what is open here"));
        verify(says(sheet, "Its app does not offer: its notifications."), "not named where there is no Grassfield");
    }

    // Lot C6: a phone's messages and files (CN-18, CN-19) and one mouse for both (CN-20) are what this computer may do with it.
    function test_whatThisComputerMayDoWithIt() {
        const paired = more => [device(phone, "Study", Object.assign({pairing: "paired", kind: "desktop", usable: ["files", "control", "input"]}, more))];
        const t = make("on open", paired({allowed: {input: false}, edge: "sideways"}));
        const sheet = createTemporaryObject(deviceComp, testCase, {page: t.page});
        sheet.openFor(phone);
        compare(sheet.switches, [["files", "control"], ["input"]]);
        verify(says(sheet, "This device may") && says(sheet, "This computer may"));
        verify(says(sheet, "Move the pointer and type here") && says(sheet, "Only while this computer is unlocked."));
        verify(says(sheet, "Use this mouse and keyboard on it"));
        const edge = findChild(sheet, "edge");
        verify(!edge.visible, "nowhere to go while it is off");
        compare(edge.value, "");
        t.page.allow(phone, "input", true);
        compare(lastOp(t), {op: "connect.allow", id: phone, permission: "input", on: true});
        t.backend.finished("connect.state", true, stateOf(paired({allowed: {input: true}, edge: "right"})));
        verify(edge.visible);
        compare(edge.displayText, "To the Right");
        edge.picked("above");
        compare(lastOp(t), {op: "connect.edge", id: phone, edge: "above"});
        t.backend.finished("connect.state", true, stateOf(paired({kind: "phone", usable: ["messages", "browse"]})));
        compare(sheet.switches, [[], ["messages", "browse"]]);
        verify(!says(sheet, "This device may"));
        verify(says(sheet, "Read and send its text messages") && says(sheet, "Open its files"));
        verify(!edge.visible);
    }

    // CN-7: the clipboard is asked about once, right after a pairing, whoever asked for it.
    function test_theClipboardIsAskedAboutAfterAPairing() {
        const all = {usable: ["files", "clipboard"], allowed: {files: true}};
        const now = (id, more) => device(id, id === phone ? "Pixel" : "Desk", Object.assign({}, all, more));
        const t = make("on open", [now(phone, {}), now(desk, {pairing: "paired"})]);
        const spy = createTemporaryObject(spyComp, testCase, {target: t.page, signalName: "clipboardRequested"});
        const read = devices => t.backend.finished("connect.state", true, stateOf(devices));
        read([now(phone, {}), now(desk, {pairing: "paired"})]);
        compare(spy.count, 0, "a device paired before is not asked about");
        // From here, the other device accepting before the question was even read back.
        t.page.pair(phone);
        t.backend.finished("connect.act", true, "");
        read([now(phone, {pairing: "paired"}), now(desk, {pairing: "paired"})]);
        compare(spy.count, 1);
        compare(spy.signalArguments[0][0], phone);
        compare(spy.signalArguments[0][1], "Pixel");
        read([now(phone, {pairing: "paired"}), now(desk, {pairing: "paired"})]);
        compare(spy.count, 1, "once");
        // The device asked, and was answered here.
        read([now(phone, {pairing: "asking"})]);
        read([now(phone, {pairing: "paired"})]);
        compare(spy.count, 2);
        // A question refused, then one of a device that has no clipboard, or that is allowed already.
        read([now(phone, {pairing: "asking"})]);
        read([now(phone, {})]);
        read([now(phone, {pairing: "asking"})]);
        read([now(phone, {pairing: "paired", usable: ["files"]})]);
        read([now(phone, {pairing: "asking"})]);
        read([now(phone, {pairing: "paired", allowed: {files: true, clipboard: true}})]);
        compare(spy.count, 2);

        const sheet = createTemporaryObject(clipboardComp, testCase);
        const yes = createTemporaryObject(spyComp, testCase, {target: sheet, signalName: "share"});
        sheet.openFor(phone, "Pixel");
        verify(says(sheet, "Share the clipboard with “Pixel”?"));
        sheet.cancel();
        compare(yes.count, 0);
        sheet.openFor(phone, "Pixel");
        sheet.confirm();
        compare(yes.signalArguments[0][0], phone);
    }
}
