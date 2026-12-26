import QtQuick
import QtTest
import "../../shell/services/ConnectLogic.js" as Logic
import "../../shell/platform/Ongoing.js" as Ongoing

// The shell's side of Grassfield Connect's socket (shell/services/ConnectLogic.js, connect/1; ADR-0093, docs/specs/connect.md): what the
// service says, checked again, what is asked of it, and its activities beside the applications' (Ongoing.without). The services
// themselves against a stand-in of the service are tests/shell/connect_link.sh.
TestCase {
    name: "Connect"

    readonly property string phone: "a".repeat(32)

    function device(more: var): var {
        return Object.assign({id: phone, name: "Pixel 9", kind: "phone", reachable: true, battery: 72, charging: true, can: ["ring", "clipboard", "files"]}, more || {});
    }
    function stateOf(devices: var, more: var): var {
        return Logic.parse(JSON.stringify(Object.assign({type: "state", v: "connect/1", devices: devices}, more || {})));
    }

    function test_state() {
        compare(stateOf([device()]).devices[0], device());
        compare(stateOf([]).devices, [], "no device paired");
        compare(stateOf([device()], {v: "connect/2"}), null, "another version");
        compare(stateOf({}), null, "not a list");
        const odd = stateOf([device({battery: 101, kind: "fridge", can: ["ring", "erase", 4], charging: "yes"})]).devices[0];
        compare(odd.battery, -1);
        compare(odd.kind, "phone");
        compare(odd.can, ["ring"], "only what is known here");
        compare(odd.charging, false);
        compare(stateOf([device({reachable: false})]).devices[0].battery, -1, "no battery of a device that is away");
        compare(stateOf([device({id: "../x"}), device({name: ""}), device({name: 4}), null, 7]).devices, [], "what is not a device is left out");
        compare(stateOf([device({name: "Pi\u202exel\n9"})]).devices[0].name.indexOf("\u202e"), -1, "one plain line");
        verify(stateOf([device({name: "x".repeat(900)})]).devices[0].name.length <= Logic.limits.name);
        compare(stateOf(Array.from({length: 90}, (_, i) => device({id: String(i).padStart(32, "0")}))).devices.length, Logic.limits.devices);
    }

    function test_order() {
        const list = stateOf([device({id: "c".repeat(32), name: "Away", reachable: false}), device({id: "b".repeat(32), name: "Tablet"}), device()]).devices;
        compare(list.map(d => d.name), ["Pixel 9", "Tablet", "Away"], "the connected ones first, then by name");
    }

    function test_summary() {
        compare(Logic.summary([]), {count: 0, name: ""});
        compare(Logic.summary([device({reachable: false})]), {count: 0, name: ""});
        compare(Logic.summary([device(), device({reachable: false})]), {count: 1, name: "Pixel 9"});
        compare(Logic.summary([device(), device({name: "Tablet"})]), {count: 2, name: ""});
    }

    function test_can() {
        verify(Logic.can(device(), "files"));
        verify(!Logic.can(device({can: []}), "files"));
        verify(!Logic.can(device({reachable: false}), "ring"));
        verify(!Logic.can(null, "ring"));
    }

    function test_otherLines() {
        compare(Logic.parse('{"type":"answer","seq":4,"error":""}'), {type: "answer", seq: 4, error: ""});
        compare(Logic.parse('{"type":"answer","seq":4}').error, "failed", "an answer that does not say is not a success");
        compare(Logic.parse('{"type":"answer","seq":0,"error":""}'), null);
        compare(Logic.parse('{"type":"ongoing-end","id":"0123456789abcdef"}').id, "0123456789abcdef");
        compare(Logic.parse('{"type":"ongoing-end","id":"x"}'), null);
        compare(Logic.parse('{"type":"ongoing","id":"x"}').type, "ongoing", "checked by Ongoing.parse");
        for (const line of ["", "nonsense", "[]", "null", "4", '{"type":"hello"}', undefined, 4, '"' + "x".repeat(Logic.limits.line) + '"'])
            compare(Logic.parse(line), null, String(line).slice(0, 20));
    }

    function test_lines() {
        compare(JSON.parse(Logic.helloLine()), {type: "hello", v: "connect/1"});
        compare(JSON.parse(Logic.deviceLine("ring", phone, 3)), {type: "ring", device: phone, seq: 3});
        compare(Logic.deviceLine("ring", "x", 3), "", "not a device");
        verify(Logic.line("lock", {locked: true}).endsWith("}\n"), "one line");
        compare(Logic.line("copied", {pid: 4}).indexOf("\n"), Logic.line("copied", {pid: 4}).length - 1);
    }

    // The activities of one source leave; the others stay as they are.
    function test_ongoingWithout() {
        const item = (id, source) => Object.assign(Ongoing.parse({id: id.repeat(16), app: "x", kind: "transfer", title: id, progress: 0.5}), source === "" ? {} : {source: source});
        let all = Ongoing.empty();
        all = Ongoing.apply(all, item("a", ""));
        all = Ongoing.apply(all, item("b", "connect"));
        compare(Object.values(Ongoing.without(all, "connect").items).map(i => i.title), ["a"], "Connect went");
        compare(Object.values(Ongoing.without(all, "").items).map(i => i.title), ["b"], "the menu bridge went");
        verify(Ongoing.find(Ongoing.without(all, "connect"), "b".repeat(16)) === null);
        verify(Ongoing.find(Ongoing.without(all, "connect"), "a".repeat(16)) !== null);
    }
}
