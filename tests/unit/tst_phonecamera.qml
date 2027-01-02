import QtQuick
import QtTest
import "../../shell/platform/Ongoing.js" as Ongoing
import "../../shell/services/PhoneCameraLogic.js" as Logic

// The phone as a camera, the shell's side (docs/specs/phone-camera.md, ADR-0119): what grassfield-phone-camera says as the state of the panel and
// of In Progress, and whether the firewall lets a phone in. The service and its panel against a pretend program are tests/shell/phone_camera.sh.
TestCase {
    id: testCase
    name: "PhoneCamera"

    readonly property string token: "Abc-_012".repeat(4)

    function code(host: string, size: int): var {
        return {address: "https://" + host + ":1764/" + token, wireless: true, fingerprint: "3F:A2:00:" + host.slice(0, 2), rows: Array(size).fill("01".repeat(size).slice(0, size))};
    }
    // The state after these lines, from the start of `use`.
    function told(use: string, lines: var): var {
        return lines.reduce((state, line) => Logic.after(state, typeof line === "string" ? line : JSON.stringify(line)), Logic.begun(use, "/home/me/Downloads"));
    }
    readonly property var waiting: ({state: "waiting", codes: [code("192.168.1.20", 37), code("10.0.0.4", 37)], port: 1764, camera: "Phone Camera"})
    readonly property var joined: ({state: "joined", phone: "android"})

    function test_theCode() {
        const s = told("camera", [waiting]);
        compare([s.phase, s.use, s.codes.length, s.port, s.camera], ["waiting", "camera", 2, 1764, "Phone Camera"]);
        compare(s.codes.map(c => c.fingerprint), ["3F:A2:00:19", "3F:A2:00:10"], "each address has its certificate");
        compare(s.codes[0].code.size, 37);
        compare(Logic.hostOf(s.codes[1].address), "10.0.0.4");
        compare(told("documents", [waiting]).use, "documents");
        compare(told("anything", []).use, "camera");
    }

    // The action ends the row, as in every sheet (docs/specs/phone-camera.md, "The panel"; visual audit 2027-01, VQ-037).
    function test_theActionEndsTheRow() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/overlay/PhoneCameraPanel.qml"), false);
        xhr.send();
        const buttons = xhr.responseText.slice(xhr.responseText.indexOf("    buttons: [")).split("Button {").slice(1);
        // What the file says of a button, in a state of the panel.
        const said = (button, name, absent, root) => {
            const line = new RegExp("\\n\\s*" + name + ": (.*)").exec(button);
            if (line === null)
                return absent;
            const bound = Qt.createQmlObject("import QtQuick\nQtObject { property var root: (" + JSON.stringify(root) + "); property var says: " + line[1] + " }", testCase);
            const says = bound.says;
            bound.destroy();
            return says;
        };
        const rows = {ended: "close again", closed: "close connect", joined: "stop done", starting: "close", waiting: "close again"};
        for (const phase in rows) {
            const root = {now: {phase: phase, files: [], camera: ""}, scans: false, joined: phase === "joined", waiting: phase === "waiting"};
            const shown = buttons.filter(b => said(b, "visible", true, root));
            compare(shown.map(b => said(b, "objectName", "", root)).join(" "), rows[phase], phase);
            const plain = shown.map(b => !said(b, "primary", false, root));
            verify(plain.indexOf(false) < 0 || plain.lastIndexOf(true) < plain.indexOf(false), phase + ": no plain button after an action");
        }
    }

    function test_whatIsNoCode() {
        for (const address of ["http://192.168.1.20:1764/" + token, "https://example.org/" + token, "https://192.168.1.20:1764/short", "https://192.168.1.20:1764/" + token + "?x", 4, null])
            compare(Logic.codeOf({address: address, rows: []}), null, String(address));
        // Without qrencode: the address, and nothing to draw.
        const plain = Object.assign(code("192.168.1.20", 37), {rows: []});
        compare(Logic.codeOf(plain).code, null);
        compare(Logic.codeOf(Object.assign(plain, {rows: Array(37).fill("012")})).code, null, "not square");
        compare(told("camera", [Object.assign({}, waiting, {codes: [{address: "x"}]})]).phase, "starting");
        compare(told("camera", ["", "nonsense", "null", "[]", "{\"state\":\"nothing\"}", "{}"]).phase, "starting");
    }

    // The program speaks with a phone: what it says counts only where it is expected, and never becomes a command or a place.
    function test_whatItMayNotSay() {
        const elsewhere = Object.assign({}, waiting, {codes: [code("6.6.6.6", 37)], camera: "", setup: "rm -rf ~"});
        const before = told("camera", [waiting]), after = told("camera", [waiting, joined]);
        compare(told("camera", [waiting, elsewhere]), before, "the code is said once");
        compare(told("camera", [waiting, joined, elsewhere]), after, "nor after a phone came");
        verify(JSON.stringify(told("camera", [elsewhere])).indexOf("rm -rf") < 0, "a command of its own goes nowhere");
        compare(told("camera", [waiting, joined, {state: "joined", phone: "iphone"}]), after);
        for (const early of [joined, {state: "camera", camera: "live", name: "x"}, {state: "pages", pages: 2}, {state: "written", files: ["Scan 2026-12-30 09.05.07.pdf"]}])
            compare(told("camera", [early]).phase, "starting", early.state);
        for (const early of [{state: "camera", camera: "live", name: "x"}, {state: "pages", pages: 2}, {state: "written", files: ["Scan 2026-12-30 09.05.07.pdf"]}])
            compare(told("camera", [waiting, early]), before, early.state);
    }

    function test_itsDocuments_data() {
        return ["Scan 2026-12-30 09.05.07.pdf", "Document numérisé 2026-12-30 09.05.07.pdf", "Scan 2026-12-30 09.05.07 02.jpg", "Scan 2026-12-30 09.05.07 (2).pdf", "Scan 2026-12-30 09.05.07 02 (13).jpg"].map(name => ({tag: name, name: name, taken: true}))
            .concat(["/etc/passwd", "/home/me/Downloads/Scan 2026-12-30 09.05.07.pdf", "../Scan 2026-12-30 09.05.07.pdf", "a/Scan 2026-12-30 09.05.07.pdf", ".Scan 2026-12-30 09.05.07.pdf", "Scan 2026-12-30 09.05.07.desktop",
                    "Scan 2026-12-30 09.05.07.pdf.sh", "Scan 2026-12-30 09.05.07.pdf\n", "Bank.pdf", "Scan\n 2026-12-30 09.05.07.pdf", "", 4, null].map(name => ({tag: "not " + JSON.stringify(name), name: name, taken: false})));
    }
    function test_itsDocuments(data) {
        compare(told("documents", [waiting, joined, {state: "written", files: [data.name]}]).files, data.taken ? ["/home/me/Downloads/" + data.name] : []);
    }

    function test_theCommandIsOurs_data() {
        const line = packages => "sudo pacman -S --needed " + packages + " && sudo cp -r /usr/share/grassfield/phone-camera/etc / && sudo modprobe v4l2loopback";
        return [
            {tag: "linux-omarchy", want: line("linux-omarchy-v4l2loopback")},
            {tag: "linux-omarchy-eevdf", want: line("linux-omarchy-eevdf-v4l2loopback")},
            {tag: "linux-lts", want: line("v4l2loopback-dkms linux-lts-headers")},
            {tag: "", want: line("v4l2loopback-dkms linux-headers")},
            // Nothing of a file reaches a command as it is.
            {tag: "linux; rm -rf ~", want: line("v4l2loopback-dkms linux-headers")},
            {tag: "linux\nlinux-lts", want: line("v4l2loopback-dkms linux-headers")}
        ];
    }
    function test_theCommandIsOurs(data) {
        compare(Logic.setup(data.tag), data.want);
    }

    function test_theCamera() {
        let s = told("camera", [waiting, {state: "opened"}, {state: "joined", phone: "iphone"}]);
        compare([s.phase, s.phone, s.codes, s.live], ["joined", "iphone", [], ""]);
        s = Logic.after(s, JSON.stringify({state: "camera", camera: "live", name: "Phone\nCamera", everywhere: true}));
        compare([s.live, s.shown, s.everywhere], ["live", "Phone Camera", true]);
        compare(Logic.after(s, "{\"state\":\"camera\",\"camera\":\"paused\"}").live, "paused");
        compare(Logic.after(s, "{\"state\":\"camera\",\"camera\":\"stopped\"}").live, "");
        compare(Logic.after(s, "{\"state\":\"camera\",\"camera\":\"else\"}").live, "live");
        compare(told("camera", [waiting, {state: "joined", phone: "<b>"}]).phone, "other");
        // It went by itself: said. The person's own end is not.
        for (const why of ["silent", "long", "broken"])
            verify(Logic.lost(s, Logic.over(s, why)), why);
        verify(!Logic.lost(s, Logic.over(s, "left")));
        verify(!Logic.lost(told("camera", [waiting]), Logic.over(s, "late")), "no app saw it");
    }

    function test_theDocuments() {
        let s = told("camera", [waiting, {state: "joined", phone: "android"}, {state: "pages", pages: 2}]);
        compare([s.use, s.pages], ["documents", 2], "chosen on the phone");
        s = Logic.after(s, JSON.stringify({state: "written", files: ["Scan 2026-12-30 09.05.07.pdf", "else", 4]}));
        compare(s.files, ["/home/me/Downloads/Scan 2026-12-30 09.05.07.pdf"]);
        compare(Logic.after(s, "{\"state\":\"pages\",\"pages\":0}").pages, 0);
        compare(Logic.after(s, "{\"state\":\"pages\",\"pages\":-3}").pages, 2);
        const over = Logic.after(s, "{\"state\":\"ended\",\"why\":\"left\"}");
        compare([over.phase, over.why, over.files.length, over.use], ["ended", "left", 1, "documents"], "the panel still says where they are");
        compare(Logic.nameOf(over.files[0]), "Scan 2026-12-30 09.05.07.pdf");
    }

    function test_itsEnd() {
        compare(told("camera", [{state: "ended", why: "network"}]).why, "network");
        compare(told("camera", [{state: "ended", why: "<script>"}]).why, "broken");
        const over = told("camera", [waiting, {state: "ended", why: "late"}]);
        compare([over.phase, over.codes], ["ended", []]);
        compare(Logic.after(over, JSON.stringify(waiting)).phase, "ended", "nothing follows it");
        compare(Logic.after(Logic.off(), JSON.stringify(waiting)).phase, "", "nor comes before");
    }

    function test_theFirewall_data() {
        const on = "# ufw\nENABLED=yes\nLOGLEVEL=low\n", off = "ENABLED=no\n";
        return [
            {tag: "Connect is on", answer: "on open\n", ufw: on, want: "open"},
            {tag: "Connect is off", answer: "off closed\n", ufw: on, want: "closed"},
            {tag: "no firewall", answer: "off none\n", ufw: off, want: "open"},
            {tag: "another one", answer: "off other\n", ufw: "", want: "other"},
            {tag: "no engine, ufw on", answer: "off missing\n", ufw: on, want: "closed"},
            {tag: "no engine, ufw off", answer: "off missing\n", ufw: off, want: "open"},
            {tag: "no engine, no ufw", answer: "off missing\n", ufw: "", want: "open"},
            {tag: "no answer, ufw on", answer: "", ufw: on, want: "closed"}
        ];
    }
    function test_theFirewall(data) {
        compare(Logic.firewall(data.answer, data.ufw), data.want);
    }

    function test_whoTakesThePage() {
        const device = more => Object.assign({id: "a", name: "Pixel 9", kind: "phone", reachable: true, can: ["files"]}, more);
        const all = [device({}), device({id: "b", kind: "laptop"}), device({id: "c", reachable: false}), device({id: "d", can: []}), device({id: "e", kind: "tablet"}), device({id: "f"})];
        compare(Logic.takers(all).map(d => d.id), ["a", "e"]);
    }

    function test_theEntryOfInProgress() {
        const item = Ongoing.agreementItem({n: 3, kind: "camera", title: "The phone’s camera is on", subtitle: "Phone Camera", actions: [{id: "stop", label: "Stop"}]});
        compare([item.kind, item.own, item.stays, Ongoing.symbolOf(item.kind), Ongoing.agreementNumber(item.id)], ["camera", true, true, "camera", 3]);
        compare(Ongoing.agreementItem({n: 3, kind: "call", title: "", subtitle: "", actions: []}).kind, "progress");
    }
}
