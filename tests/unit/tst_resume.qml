import QtQuick
import QtTest
import "../../shell/services/ResumeLogic.js" as Logic
import "../../shell/services/ConnectLogic.js" as Link

// Continue on <computer> and Resume Its Session (docs/specs/connect.md CN-14, CN-15; ADR-0093 lot C4): what is told of the session here, the list of
// another computer's, where each thing opens, and the lines of the socket that carry them. SessionResume and its panel against a
// stand-in of the service are tests/shell/connect_resume.sh.
TestCase {
    name: "Resume"

    readonly property string other: "b".repeat(32)
    readonly property string session: "0123456789abcdef"

    function item(more: var): var {
        return Object.assign({app: "org.grassfield.Preview", name: "Preview", title: "report.pdf", kind: "file", size: 2048, standing: "copy"}, more || {});
    }
    function parsed(desktops: var, more: var): var {
        return Link.parse(JSON.stringify(Object.assign({type: "session", device: other, id: session, desktops: desktops}, more || {})));
    }

    function test_theSessionIsReadAgain() {
        const told = parsed([{name: "Work", items: [item(), item({kind: "app", app: "org.mozilla.firefox", name: "Firefox", title: "", size: 0, standing: "here"})]}, {name: "", items: []}]);
        compare(told.id, session);
        compare(told.desktops.map(d => d.name), ["Work", ""]);
        compare(told.desktops[0].items[0], item());
        compare(parsed([]).desktops, [], "nothing open there");
        const odd = parsed([{name: "W\u202ex\n1", items: [item({title: "a\u202eb\nc", size: -4, app: "../../x"})]}]).desktops[0];
        compare(odd.name, "Wx 1", "one plain line");
        compare(odd.items[0].title, "ab c");
        compare(odd.items[0].size, 0);
        compare(odd.items[0].app, "", "not an application's id");
        // The items are known by their number: one that is not understood makes the whole list wrong.
        compare(parsed([{name: "", items: [item(), item({kind: "program"})]}]), null);
        compare(parsed([{name: "", items: [item({standing: "maybe"})]}]), null);
        compare(parsed([{name: "", items: Array.from({length: Link.limits.items + 1}, () => item())}]), null);
        compare(parsed(Array.from({length: Link.limits.desktops + 1}, () => ({name: "", items: []}))), null);
        compare(parsed({}), null);
        compare(parsed([], {device: "x"}), null);
        compare(parsed([], {id: "x"}), null);
        compare(Link.parse(JSON.stringify({type: "windows", id: session})), {type: "windows", id: session});
        compare(Link.parse('{"type":"windows","id":"../"}'), null);
    }

    function test_whatOpensIsReadAgain() {
        const line = more => {
            const msg = Link.parse(JSON.stringify(Object.assign({type: "open", device: other, id: session, item: 2, kind: "file", app: "org.grassfield.Preview", path: "/home/a/Downloads/report.pdf", url: "", page: 7, safe: true}, more)));
            return msg ? msg.opening : null;
        };
        compare(line({}).path, "/home/a/Downloads/report.pdf");
        compare(line({}).page, 7);
        compare(line({}).item, 2);
        compare(line({safe: "yes"}).safe, false, "only what the service calls safe");
        const offer = line({id: "", item: -1, kind: "url", path: "", url: "https://grassfield.org/a?b=c"});
        compare(offer.id, "");
        compare(offer.item, -1);
        compare(line({path: "Downloads/report.pdf"}), null, "not a whole path");
        compare(line({path: "-rf"}), null);
        for (const url of ["javascript:x", "file:///etc/passwd", "https://", "http://a b", "-h", ""])
            compare(line({kind: "url", url: url}), null, url);
        compare(line({kind: "app", app: "-x"}), null);
        compare(line({kind: "app", app: ""}), null);
        compare(line({kind: "run"}), null);
        compare(line({device: "x"}), null);
    }

    function test_theLines() {
        compare(JSON.parse(Link.deviceLine("take", other, 0, {id: session, items: [0, 3]})), {type: "take", device: other, seq: 0, id: session, items: [0, 3]});
        compare(Link.deviceLine("continue", "x", 0, {window: {}}), "");
        verify(Link.can({id: other, reachable: true, can: ["session"]}, "session"));
    }

    // Only an app that can say what it shows goes on elsewhere.
    function test_whatCanGoOn() {
        verify(Logic.canContinue("org.grassfield.Files", ""));
        verify(Logic.canContinue("org.grassfield.Preview", ""));
        verify(!Logic.canContinue("org.mozilla.firefox", ""));
        verify(Logic.canContinue("org.mozilla.firefox", "https://example.org/watch?v=1"));
        verify(Logic.canContinue("mpv", "file:///home/a/film.mkv"));
        for (const url of ["about:blank", "smb://server/x", "", undefined, 4])
            verify(!Logic.canContinue("mpv", url), String(url));
    }

    function test_whatIsTold() {
        const w = (desktop, app, url) => ({desktop: desktop, app: app, name: app, title: "t", pid: 4, url: url || ""});
        const told = Logic.told([{id: 1, name: ""}, {id: 4, name: "Work"}, {id: 7, name: "Empty"}], [w(4, "a"), w(1, "b"), w(0, "minimized"), w(4, "web", "https://x.org"), w(1, "web", "https://x.org")]);
        compare(told.map(d => d.name), ["", "Work"], "in order, without the empty one");
        compare(told[0].windows.map(x => x.app), ["b", "minimized", "web"], "a window without a desktop goes with the first");
        compare(told[1].windows.map(x => x.app), ["a", "web"]);
        compare(told[1].windows[1].url, "https://x.org");
        compare(told[0].windows[2].url, "", "what plays is told once");
        verify(told[0].windows.every(x => x.desktop === undefined), "the compositor's numbers stay here");
        compare(Logic.told([], [w(1, "a")]), []);
        compare(Logic.told([{id: 1, name: ""}], []), []);
    }

    readonly property var there: [{name: "Work", items: [item(), item({kind: "app", app: "org.mozilla.firefox", standing: "here"}), item({kind: "app", app: "com.other", standing: "here"})]}, {name: "", items: [item({kind: "folder", standing: "absent"}), item({kind: "folder", standing: "here"})]}]

    function test_theRows() {
        const rows = Logic.rows(there, app => app !== "com.other");
        compare(rows.map(r => r.heading), [true, false, false, false, true, false, false]);
        compare(rows.map(r => r.index), [-1, 0, 1, 2, -1, 3, 4], "numbered through the whole session");
        compare(rows.filter(r => !r.heading).map(r => r.why), ["copy", "", "missing", "absent", ""]);
        compare(Logic.firstChoice(rows), [0, 1, 4], "all that opens");
        compare(Logic.toggled([0, 1, 4], 1), [0, 4]);
        compare(Logic.toggled([0, 4], 1), [0, 1, 4]);
        compare(Logic.nextRow(rows, -1, 1), 1);
        compare(Logic.nextRow(rows, 2, 1), 6, "over what does not open and the heading");
        compare(Logic.nextRow(rows, 6, 1), 6, "the last one stays");
        compare(Logic.nextRow(rows, 1, -1), 1);
        compare(Logic.nextRow([], -1, 1), -1);
    }

    function test_thePlaces() {
        const rows = Logic.rows(there.concat([{name: "", items: [item()]}, {name: "Mail", items: [item()]}]), () => true);
        const here = [{id: 1, name: "", active: false}, {id: 5, name: "Mail", active: false}, {id: 3, name: "", active: true}];
        const places = Logic.places(rows, [0, 4, 5, 6], here);
        compare(places[0], {id: 0, name: "Work"}, "a desktop of that name is made");
        compare(places[1], {id: 3, name: ""}, "the first without a name: the one shown now");
        compare(places[2], {id: 0, name: ""}, "the next one: a new one");
        compare(places[3], {id: 5, name: ""}, "the one of that name here");
        compare(Object.keys(Logic.places(rows, [4], here)), ["1"], "only for what is chosen");
        compare(Logic.places(rows, [4], [])[1], {id: 0, name: ""});
    }

    function test_theWindowsThatCome() {
        const expected = [{app: "a", desktop: 0, until: 100}, {app: "b", desktop: 1, until: 100}, {app: "a", desktop: 2, until: 100}];
        compare(Logic.expectedAt(expected, "a", 50), 0);
        compare(Logic.expectedAt(expected.slice(1), "a", 50), 1);
        compare(Logic.expectedAt(expected, "c", 50), -1);
        compare(Logic.expectedAt(expected, "a", 100), -1, "too late");
    }
}
