import QtQuick
import QtTest
import "../../shell/services/ConnectLogic.js" as Logic
import "../../shell/platform/Ongoing.js" as Ongoing

// The shell's side of Grassfield Connect's socket (shell/services/ConnectLogic.js, connect/1; ADR-0103, docs/specs/connect.md): what the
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

    // Who can be called, and with which phone (ADR-0111).
    function test_calls() {
        const pixel = "AA:BB:CC:DD:EE:0F";
        compare(stateOf([]).callers, [], "an older service says nothing of them");
        compare(stateOf([], {callers: [{phone: pixel, name: "Pi\u202Exel"}, {phone: "x", name: "x"}, {phone: pixel, name: ""}, null]}).callers, [{phone: pixel, name: "Pixel", contacts: 0}]);
        compare(stateOf([], {callers: [{phone: pixel, name: "Pixel", contacts: 7}]}).callers[0].contacts, 7);
        const people = (list, seq = 3) => Logic.parse(JSON.stringify({type: "people", seq: seq, people: list}));
        const ewa = {name: "Ewa", number: "+237699123456", phone: pixel};
        compare(people([ewa, {name: "Code", number: "*21*1#", phone: pixel}, {name: "", number: "112", phone: pixel}, {name: "Nobody", number: "112", phone: ""}, null]), {type: "people", seq: 3, people: [ewa]});
        compare(people(Array(9).fill(ewa)).people.length, 5);
        compare(people([], 0), null);
        compare(people("ewa"), null);
        compare(JSON.parse(Logic.callLine(pixel, "112", 0)), {type: "call", phone: pixel, number: "112", seq: 0});
        for (const bad of ["", "*#06#", "1", "21", "112\n", "+", "112;113", "123456789012345678"])
            compare(Logic.callLine(pixel, bad, 0), "", bad);
        verify(Logic.callLine(pixel, "15", 0) !== "", "an emergency number");
        compare(Logic.callLine("pixel", "112", 0), "");
    }

    // Who can be written to, and the message: to a phone of the engine's or an iPhone, by the number as the contacts write it (ADR-0127 D-8).
    function test_a_message(): void {
        const pixel = "AA:BB:CC:DD:EE:0F";
        const contacts = (people, more) => Logic.parse(JSON.stringify(Object.assign({type: "contacts", seq: 3, phones: 2, people: people}, more)));
        const ana = {name: "Ana", number: "699 12 34 56", device: pixel, phone: "Pixel"};
        compare(contacts([ana, {name: "", number: "112", device: pixel, phone: ""}, {name: "Nobody", number: "112", device: "../x", phone: ""}, {name: "Line", number: "1\n12", device: pixel, phone: ""}, null]),
            {type: "contacts", seq: 3, phones: 2, people: [ana], more: false});
        compare([contacts([ana], {more: true}).more, contacts([ana], {more: "yes"}).more], [true, false]);
        compare(contacts(Array(9).fill(ana)).people.length, 5);
        compare(contacts([], {seq: 0}), null);
        compare(contacts([], {phones: "2"}), null);
        compare(JSON.parse(Logic.writeLine(pixel, "ana@example.org", "On my way\nten minutes", 4)), {type: "write", device: pixel, number: "ana@example.org", text: "On my way\nten minutes", seq: 4});
        for (const bad of [["../x", "112", "Hi"], [pixel, "", "Hi"], [pixel, "1\n12", "Hi"], [pixel, "112", " \n"], [pixel, "112", null]])
            compare(Logic.writeLine(bad[0], bad[1], bad[2], 4), "", JSON.stringify(bad));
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

    // Stability audit ST-C12: what waits for an answer does not wait for good, and a lost link is tried again, less and less often.
    function test_answersHaveAnEnd() {
        verify(Logic.answerSeconds > 12, "longer than the service's own limit for an answer (Calls.h kAnswerMs)");
        let now = Logic.tick({}, ["3", "4"], 3);
        compare(now, {ages: {"3": 1, "4": 1}, late: []});
        // 3 was answered meanwhile, 5 was asked.
        now = Logic.tick(now.ages, ["4", "5"], 3);
        compare(now, {ages: {"4": 2, "5": 1}, late: []});
        now = Logic.tick(now.ages, ["4", "5"], 3);
        compare(now, {ages: {"5": 2}, late: [4]}, "its time is over: a number, as `answered` takes it");
        compare(Logic.tick(now.ages, [], 3), {ages: {}, late: []}, "nothing waits");
        compare(Logic.tick(undefined, ["7"], 1), {ages: {}, late: [7]});
    }

    function test_reconnectPauses() {
        let ms = Logic.reconnectFirstMs;
        const pauses = [];
        for (let i = 0; i < 8; i++) {
            ms = Logic.reconnectAfter(ms);
            pauses.push(ms);
        }
        compare(pauses, [4000, 8000, 16000, 32000, 60000, 60000, 60000, 60000]);
        compare(Logic.reconnectAfter(0), Logic.reconnectFirstMs, "never a busy loop");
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
