import QtQuick
import QtTest
import "../../shell/search/LocalModel.js" as LocalModel

// Detection of a local Ollama (ADR-0067 D-4, palette A1): the /proc/net/tcp listener check, the answers of /api/version and
// /api/tags, remote models dropped, timeouts, the 60 s cache, and that no URL can be configured.
TestCase {
    name: "SearchLocalModel"

    readonly property string head: "  sl  local_address rem_address   st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode\n"

    function row(addr, st, uid) {
        return "   0: " + addr + " 00000000:0000 " + st + " 00000000:00000000 00:00000000 00000000  " + uid + "        0 12345 1 0000000000000000 100 0 0 10 0\n";
    }

    readonly property string v4Loop: "0100007F:2CAA"
    readonly property string v4Any: "00000000:2CAA"
    readonly property string v6Loop: "00000000000000000000000001000000:2CAA"
    readonly property string v6Any: "00000000000000000000000000000000:2CAA"
    readonly property string passwd: "root:x:0:0::/root:/bin/bash\nollama:x:963:963:Ollama:/var/lib/ollama:/usr/bin/nologin\nchap:x:1000:1000::/home/chap:/bin/bash\n"

    function test_parseProcNet() {
        compare(LocalModel.parseProcNet(head + row(v4Loop, "0A", 1000)).length, 1);
        const r = LocalModel.parseProcNet(head + row(v4Loop, "0A", 963))[0];
        compare(r.uid, 963);
        compare(r.kind, "loopback4");
        compare(LocalModel.parseProcNet(head + row(v6Loop, "0A", 1000))[0].kind, "loopback6");
        compare(LocalModel.parseProcNet(head + row(v6Any, "0A", 1000))[0].kind, "any6");
        compare(LocalModel.parseProcNet(head + row(v4Any, "0A", 1000))[0].kind, "any4");
        // not LISTEN, other port, other address, garbage
        compare(LocalModel.parseProcNet(head + row(v4Loop, "01", 1000)).length, 0);
        compare(LocalModel.parseProcNet(head + row("0100007F:1F90", "0A", 1000)).length, 0);
        compare(LocalModel.parseProcNet(head + row("0200007F:2CAA", "0A", 1000)).length, 0);
        compare(LocalModel.parseProcNet(head + row("0100A8C0:2CAA", "0A", 1000)).length, 0);
        compare(LocalModel.parseProcNet(head + "garbage\n\n   1: zz\n").length, 0);
        compare(LocalModel.parseProcNet(null).length, 0);
        compare(LocalModel.parseProcNet(head + row(v4Loop, "0A", "x")).length, 0);
    }

    function test_serviceUid() {
        compare(LocalModel.serviceUid(passwd), 963);
        compare(LocalModel.serviceUid("ollama:x:0:0::/:/bin/sh\n"), -1);
        compare(LocalModel.serviceUid("ollama:x:1001:1001::/:/bin/sh\n"), -1);
        compare(LocalModel.serviceUid("notollama:x:963:963::/:/bin/sh\n"), -1);
        compare(LocalModel.serviceUid(""), -1);
        compare(LocalModel.serviceUid(undefined), -1);
    }

    function test_checkListener() {
        const tcp = head + row(v4Loop, "0A", 1000);
        verify(LocalModel.checkListener(tcp, head, 1000, passwd).ok);
        verify(LocalModel.checkListener(head + row(v4Loop, "0A", 963), head, 1000, passwd).ok);
        verify(LocalModel.checkListener(head, head + row(v6Loop, "0A", 963), 1000, passwd).ok);
        // another local user
        let c = LocalModel.checkListener(head + row(v4Loop, "0A", 1001), head, 1000, passwd);
        verify(!c.ok);
        compare(c.reason, "bad-uid");
        // the service account name absent, or not a system uid: only the user's own uid passes
        verify(!LocalModel.checkListener(head + row(v4Loop, "0A", 963), head, 1000, "chap:x:1000:1000::/h:/bin/sh\n").ok);
        // nobody listens
        compare(LocalModel.checkListener(head, head, 1000, passwd).reason, "no-listener");
        compare(LocalModel.checkListener(null, undefined, 1000, passwd).reason, "no-listener");
        // IPv4-mapped forms in tcp6: the user's Ollama on [::1], a stranger on ::ffff:127.0.0.1 or ::ffff:0.0.0.0
        const mine = row(v6Loop, "0A", 1000);
        verify(!LocalModel.checkListener(head, head + mine + row("0000000000000000FFFF00000100007F:2CAA", "0A", 4242), 1000, passwd).ok);
        verify(!LocalModel.checkListener(head, head + mine + row("0000000000000000FFFF000000000000:2CAA", "0A", 4242), 1000, passwd).ok);
        compare(LocalModel.parseProcNet(head + row("0000000000000000FFFF00000100007F:2CAA", "0A", 1))[0].kind, "loopback4");
        compare(LocalModel.parseProcNet(head + row("0000000000000000FFFF000000000000:2CAA", "0A", 1))[0].kind, "any4");
        // a second listener (SO_REUSEPORT, a wildcard socket) of a stranger fails the whole check
        c = LocalModel.checkListener(head + row(v4Loop, "0A", 1000) + row(v4Any, "0A", 1001), head, 1000, passwd);
        verify(!c.ok);
        c = LocalModel.checkListener(head + row(v4Loop, "0A", 1000), head + row(v6Any, "0A", 4242), 1000, passwd);
        verify(!c.ok);
        // root squatting is refused too
        verify(!LocalModel.checkListener(head + row(v4Loop, "0A", 0), head, 1000, passwd).ok);
    }

    function model(name, extra) {
        const m = {name: name, model: name, size: 2000000000, digest: "abc"};
        for (const k in extra || {})
            m[k] = extra[k];
        return m;
    }

    function test_remoteModelsDropped() {
        const tags = JSON.stringify({models: [
                model("llama3.2:3b"),
                model("gemma4:cloud", {size: 384}),
                model("gpt-oss:120b-cloud"),
                model("qwen3:8b", {remote_host: "https://ollama.com:443", remote_model: "qwen3:8b"}),
                model("viaother:1b", {remote_host: "http://10.0.0.5:11434"}),
                model("only-model:1b", {remote_model: "x"}),
                model("emptyfield:1b", {remote_host: ""}),
                model("tiny:1b", {size: 10}),
                model("nosize:1b", {size: undefined}),
                model("strsize:1b", {size: "2000000000"}),
                model("Bad Name"),
                {name: "alias:1b", model: "x:cloud", size: 2000000000},
                model("mistral:7b"),
                model("llama3.2:3b")
            ]});
        compare(LocalModel.parseTags(tags), ["llama3.2:3b", "mistral:7b"]);
        // What a model says it can do (Ollama 0.40.25): one that does not write text is no use here.
        compare(LocalModel.parseTags(JSON.stringify({models: [model("embed:1b", {capabilities: ["embedding"]}), model("none:1b", {capabilities: []}),
            model("sees:1b", {capabilities: ["vision", "completion"]})]})), ["sees:1b"]);
        compare(LocalModel.parseTags("{}"), []);
        compare(LocalModel.parseTags("[]"), []);
        compare(LocalModel.parseTags("nope"), []);
        compare(LocalModel.parseTags('{"models": "x"}'), []);
        compare(LocalModel.parseTags('{"models": [null, 3, "a", []]}'), []);
    }

    function test_sizes() {
        const tags = JSON.stringify({models: [model("llama3.2:3b"), model("x:cloud", {size: 384}), model("big:70b", {size: 42000000000}), model("__proto__")]});
        const sizes = LocalModel.parseSizes(tags);
        compare(Object.keys(sizes).sort(), ["big:70b", "llama3.2:3b"], "only the models that are offered");
        compare(sizes["big:70b"], 42000000000);
        compare(LocalModel.parseSizes("nope"), {});
        // Which read pictures: those that say so, and run here.
        const all = {models: [{name: "b:1", size: 2e9, capabilities: ["completion", "vision"]}, {name: "a:1", size: 2e9, capabilities: ["vision", "completion"]}, {name: "c:1", size: 2e9, capabilities: ["completion"]},
                {name: "d:1", size: 2e9}, {name: "e:1", size: 2e9, capabilities: ["vision"]}, {name: "f:cloud", size: 2e9, capabilities: ["completion", "vision"], remote_host: "https://ollama.com"}]};
        compare(LocalModel.parseReaders(JSON.stringify(all)), ["a:1", "b:1"]);
        compare(LocalModel.parseReaders("nope"), []);
    }

    function test_malformedModelFieldDropsEntry() {
        const tags = JSON.stringify({models: [
                model("ok:1b"),
                model("a:1b", {model: 5}),
                model("b:1b", {model: "bad name"}),
                model("c:1b", {model: ""}),
                model("d:1b", {model: null})
            ]});
        compare(LocalModel.parseTags(tags), ["ok:1b"]);
    }

    function test_versionAndChoice() {
        compare(LocalModel.parseVersion('{"version":"0.40.17"}'), "0.40.17");
        compare(LocalModel.parseVersion('{"version":"0.0.0-rc1+x"}'), "0.0.0-rc1+x");
        for (const bad of ['{"version":5}', '{"version":"<b>"}', '{}', '', 'x', '[]', '{"version":""}'])
            compare(LocalModel.parseVersion(bad), "", bad);
        compare(LocalModel.chooseModel(["a", "b"], "b"), "b");
        compare(LocalModel.chooseModel(["a", "b"], "gone"), "a");
        compare(LocalModel.chooseModel(["a", "b"], ""), "a");
        compare(LocalModel.chooseModel([], "a"), "");
    }

    // ---- the detector with a fake responder ----

    property var requests: []
    property var timers: []
    property real clock: 0
    property var routes: ({})        // url -> {status, body} or "hang" or "throw"
    property int identityReads: 0
    property var identity: null
    property var logs: []
    property var streams: []

    function fakeXhr() {
        const x = {readyState: 0, status: 0, responseText: "", onreadystatechange: null, aborted: false, url: ""};
        x.open = (m, u) => {
            x.url = u;
            requests.push(m + " " + u);
        };
        x.abort = () => {
            x.aborted = true;
        };
        x.send = () => {
            const r = routes[x.url];
            if (r === "throw")
                throw new Error("refused");
            if (r === "hang")
                return;
            // an unrouted URL is a refused connection: done, status 0
            x.responseURL = r !== undefined && r.finalUrl !== undefined ? r.finalUrl : x.url;
            x.status = r === undefined ? 0 : r.status;
            x.responseText = r === undefined ? "" : r.body;
            x.readyState = 4;
            x.onreadystatechange();
        };
        return x;
    }

    function detector() {
        return LocalModel.create({
            newRequest: fakeXhr,
            startTimer: (ms, fn) => {
                const t = {ms: ms, fn: fn, live: true};
                timers.push(t);
                return () => {
                    t.live = false;
                };
            },
            now: () => clock,
            readIdentity: cb => {
                identityReads++;
                cb(identity);
            },
            log: m => logs.push(m),
            startStream: (argv, input, line, exit) => {
                const s = {argv: argv, input: input, line: line, exit: exit, live: true};
                streams.push(s);
                return () => {
                    s.live = false;
                };
            },
            // ignored on purpose: nothing can redirect the detector
            url: "http://evil.example:80", baseUrl: "http://10.0.0.1:11434", host: "10.0.0.1", port: 80, proxy: "http://127.0.0.1:3128"
        });
    }

    function init() {
        requests = [];
        timers = [];
        clock = 1000;
        identityReads = 0;
        logs = [];
        streams = [];
        identity = {tcp: head + row(v4Loop, "0A", 1000), tcp6: head, passwd: passwd, uid: 1000};
        routes = {
            "http://127.0.0.1:11434/api/version": {status: 200, body: '{"version":"0.40.17"}'},
            "http://127.0.0.1:11434/api/tags": {status: 200, body: JSON.stringify({models: [model("llama3.2:3b"), model("x:cloud", {size: 400})]})}
        };
    }

    function detectNow(d, force) {
        let r = null;
        d.detect(x => {
            r = x;
        }, force);
        return r;
    }

    function test_presentLocalOnly() {
        const r = detectNow(detector());
        compare(r.state, "present");
        compare(r.version, "0.40.17");
        compare(r.models, ["llama3.2:3b"]);
        compare(r.base, "http://127.0.0.1:11434");
        verify(r.sizes["llama3.2:3b"] > 0);
        compare(requests, ["GET http://127.0.0.1:11434/api/version", "GET http://127.0.0.1:11434/api/tags"]);
        compare(timers.filter(t => t.live).length, 0);
    }

    function test_noUrlCanBeConfigured() {
        // every request, whatever the deps said, goes to a constant loopback URL
        routes = {};
        detectNow(detector());
        verify(requests.length > 0);
        for (const q of requests)
            verify(/^GET http:\/\/(127\.0\.0\.1|\[::1\]):11434\/api\/(version|tags)$/.test(q), q);
        compare(LocalModel.BASES, ["http://127.0.0.1:11434", "http://[::1]:11434"]);
    }

    function test_fallsBackToIpv6() {
        routes = {
            "http://[::1]:11434/api/version": {status: 200, body: '{"version":"1.2.3"}'},
            "http://[::1]:11434/api/tags": {status: 200, body: '{"models":[]}'}
        };
        const r = detectNow(detector());
        compare(r.state, "present");
        compare(r.base, "http://[::1]:11434");
        compare(r.models, []);
        compare(requests[0], "GET http://127.0.0.1:11434/api/version");
    }

    function test_absent() {
        routes = {};
        let r = detectNow(detector());
        compare(r.state, "absent");
        compare(r.reason, "no-answer");
        compare(r.models, []);
        // a wrong body, a wrong status, a throwing open/send
        routes = {"http://127.0.0.1:11434/api/version": {status: 200, body: "<html>"}};
        compare(detectNow(detector()).state, "absent");
        routes = {"http://127.0.0.1:11434/api/version": {status: 404, body: '{"version":"1.0"}'}};
        compare(detectNow(detector()).state, "absent");
        routes = {"http://127.0.0.1:11434/api/version": "throw", "http://[::1]:11434/api/version": "throw"};
        compare(detectNow(detector()).state, "absent");
        // version fine, tags not JSON
        routes = {
            "http://127.0.0.1:11434/api/version": {status: 200, body: '{"version":"1.0"}'},
            "http://127.0.0.1:11434/api/tags": {status: 200, body: "oops"}
        };
        compare(detectNow(detector()).state, "absent");
    }

    function test_strangerOnThePort() {
        identity.tcp = head + row(v4Loop, "0A", 1234);
        const r = detectNow(detector());
        compare(r.state, "absent");
        compare(r.reason, "bad-uid");
        compare(requests.length, 0);          // no request is made to a squatter
        compare(logs.length, 1);
        verify(logs[0].indexOf("1234") >= 0);
    }

    function test_noListenerNoRequest() {
        identity.tcp = head;
        const r = detectNow(detector());
        compare(r.reason, "no-listener");
        compare(requests.length, 0);
        identity = null;
        compare(detectNow(detector(), true).reason, "no-proc");
        compare(requests.length, 0);
    }

    function test_timeout() {
        routes["http://127.0.0.1:11434/api/version"] = "hang";
        routes["http://[::1]:11434/api/version"] = "hang";
        const d = detector();
        let r = null;
        d.detect(x => {
            r = x;
        });
        compare(r, null);
        compare(timers.length, 1);
        compare(timers[0].ms, 2000);
        timers[0].fn();                        // the clock runs out on 127.0.0.1 ...
        compare(requests[1], "GET http://[::1]:11434/api/version");   // ... the next base is tried
        compare(r, null);
        timers[1].fn();
        compare(r.state, "absent");
        compare(r.reason, "no-answer");
    }

    function test_timeoutOnTagsAndLateAnswer() {
        routes["http://127.0.0.1:11434/api/tags"] = "hang";
        routes["http://[::1]:11434/api/version"] = "hang";
        const d = detector();
        let calls = 0;
        let r = null;
        d.detect(x => {
            calls++;
            r = x;
        });
        timers[1].fn();                        // tags timed out
        timers[2].fn();                        // [::1] version timed out
        compare(calls, 1);
        compare(r.state, "absent");
    }

    function test_cacheSixtySeconds() {
        const d = detector();
        compare(detectNow(d).state, "present");
        const n = requests.length;
        clock += 59000;
        compare(detectNow(d).state, "present");
        compare(requests.length, n);
        compare(identityReads, 1);
        compare(d.cached().state, "present");
        clock += 2000;                         // 61 s
        compare(d.cached().state, "absent");   // an expired cache shows nothing
        detectNow(d);
        compare(requests.length, 2 * n);
        compare(identityReads, 2);
        detectNow(d, true);                    // force
        compare(identityReads, 3);
    }

    function test_redirectedAnswerRefused() {
        // a 302 followed by XHR: 200 with the target's JSON, but responseURL names another host
        routes["http://127.0.0.1:11434/api/version"] = {status: 200, body: '{"version":"9.9.9"}', finalUrl: "http://127.0.0.2:11434/api/version"};
        let r = detectNow(detector());
        compare(r.state, "absent");
        // tags redirected (version fine)
        init();
        routes["http://127.0.0.1:11434/api/tags"] = {status: 200, body: '{"models":[]}', finalUrl: "http://127.0.0.2:11434/api/tags"};
        r = detectNow(detector());
        compare(r.state, "absent");
        // an answer without a responseURL is refused too
        init();
        routes["http://127.0.0.1:11434/api/version"] = {status: 200, body: '{"version":"1.0"}', finalUrl: ""};
        compare(detectNow(detector()).state, "absent");
    }

    function test_clockGoingBackExpiresCache() {
        const d = detector();
        detectNow(d);
        const n = requests.length;
        clock -= 5000;
        compare(d.cached().state, "absent");
        detectNow(d);
        compare(requests.length, 2 * n);
    }

    function test_absentIsCachedToo() {
        routes = {};
        const d = detector();
        detectNow(d);
        const n = requests.length;
        clock += 1000;
        compare(detectNow(d).state, "absent");
        compare(requests.length, n);
    }

    // ---- one question ----

    // The detector after a look, and a question to `name`: {handle, text, ends} where text grows with the pieces.
    function asked(name, text, before) {
        const d = detector();
        detectNow(d);
        if (before)
            before();
        const a = {text: "", ends: []};
        a.handle = d.ask({model: name, text: text}, {piece: t => a.text += t, end: why => a.ends.push(why)});
        return a;
    }

    function answer(response, done) {
        return JSON.stringify({model: "llama3.2:3b", created_at: "2026-12-26T08:42:19Z", response: response, done: done === true});
    }

    function test_askSendsTheTextAlone() {
        const text = "what's \"a lake\"?\n$(id) é";
        const a = asked("llama3.2:3b", text);
        compare(streams.length, 1);
        compare(JSON.parse(streams[0].input), {model: "llama3.2:3b", prompt: text, stream: true, truncate: false, shift: false}, "the model, the text, nothing else");
        const argv = streams[0].argv;
        compare(argv[0], "curl");
        compare(argv[1], "-q", "first, or the person's curlrc is read");
        verify(argv.every(w => w.indexOf("lake") < 0), "the text is not in the arguments");
        compare(argv.filter(w => w.indexOf("://") >= 0), ["http://127.0.0.1:11434/api/generate"]);
        compare(argv[argv.indexOf("--noproxy") + 1], "*");
        compare(argv[argv.indexOf("--max-redirs") + 1], "0");
        verify(argv.indexOf("-L") < 0 && argv.indexOf("--location") < 0, "a redirect is never followed");
        streams[0].line(answer("A la"));
        streams[0].line("");
        streams[0].line(answer("ke", false));
        compare(a.text, "A lake");
        compare(a.ends, []);
        streams[0].line(answer("", true));
        compare(a.ends, ["done"]);
        verify(!streams[0].live);
        streams[0].line(answer("late"));
        streams[0].exit(0);
        a.handle.stop();
        compare(a.text, "A lake");
        compare(a.ends, ["done"], "it ends once");
        verify(timers.every(t => !t.live), "no timer is left");
        verify(logs.every(l => l.indexOf("lake") < 0), "nothing of it in the journal");
    }

    // Explain: a model that reasons first is told not to, and that is all that is added.
    function test_askQuick() {
        const d = detector();
        detectNow(d);
        d.ask({model: "llama3.2:3b", text: "hot", quick: true}, {piece: () => {}, end: () => {}});
        compare(JSON.parse(streams[0].input), {model: "llama3.2:3b", prompt: "hot", stream: true, truncate: false, shift: false, think: false});
    }

    // A long text asks for the room it needs; an answer that ran out of it says so, and so does a text that never had it.
    function test_askRoom() {
        const d = detector();
        detectNow(d);
        const ends = [];
        d.ask({model: "llama3.2:3b", text: "long", quick: true, room: 8192}, {piece: () => {}, end: why => ends.push(why)});
        compare(JSON.parse(streams[0].input).options, {num_ctx: 8192});
        streams[0].line(JSON.stringify({response: "", done: true, done_reason: "length"}));
        compare(ends, ["long"]);
        compare(LocalModel.askFailure("request (15204 tokens) exceeds the available context size (512 tokens), try increasing it"), "room");
    }

    function test_askChecksTheListenerAgain() {
        const reads = () => identityReads;
        let a = asked("llama3.2:3b", "hi", () => identity = {tcp: head + row(v4Loop, "0A", 1001), tcp6: head, passwd: passwd, uid: 1000});
        compare(reads(), 2);
        compare(streams.length, 0, "another user's listener gets nothing");
        compare(a.ends, ["absent"]);
        compare(logs.length, 1);
        init();
        a = asked("llama3.2:3b", "hi", () => identity = null);
        compare(streams.length, 0);
        compare(a.ends, ["absent"]);
    }

    function test_askRefusals() {
        compare(asked("other:1b", "hi").ends, ["absent"], "a model that was not found");
        compare(asked("x:cloud", "hi").ends, ["absent"], "a cloud model");
        compare(asked("llama3.2:3b", "").ends, ["absent"]);
        compare(asked("llama3.2:3b", undefined).ends, ["absent"]);
        compare(streams.length, 0);
        const never = [];
        detector().ask({model: "llama3.2:3b", text: "hi"}, {piece: () => {}, end: why => never.push(why)});
        compare(never, ["absent"], "nothing before a look");
        compare(LocalModel.askCommand("http://10.0.0.1:11434"), null);
        compare(LocalModel.askCommand("http://127.0.0.1:11434@evil.example"), null);
        compare(LocalModel.askCommand(undefined), null);
    }

    function test_askEnds_data() {
        const err = m => JSON.stringify({error: m});
        return [
            {tag: "memory", line: err("model requires more system memory (9.1 GiB) than is available (3.2 GiB)"), why: "memory"},
            {tag: "removed", line: err("model 'llama3.2:3b' not found"), why: "model"},
            {tag: "another error", line: err("llama runner process has terminated"), why: "failed"},
            {tag: "an empty error", line: err(""), why: "failed"},
            {tag: "not JSON", line: "<html>", why: "failed"},
            {tag: "not Ollama's", line: '{"hello":1}', why: "failed"},
            {tag: "nothing listens", exit: 7, why: "absent"},
            {tag: "ended before its end", exit: 0, why: "cut"},
            {tag: "broken", exit: 56, why: "cut"}
        ];
    }

    function test_askEnds(data) {
        const a = asked("llama3.2:3b", "hi");
        if (data.line !== undefined)
            streams[0].line(data.line);
        else
            streams[0].exit(data.exit);
        compare(a.ends, [data.why]);
        verify(!streams[0].live);
    }

    function test_askStopsAndStalls() {
        let a = asked("llama3.2:3b", "hi");
        streams[0].line(answer("one"));
        a.handle.stop();
        streams[0].line(answer("two"));
        compare(a.text, "one");
        compare(a.ends, ["stopped"]);
        verify(!streams[0].live);
        init();
        a = asked("llama3.2:3b", "hi");
        const first = timers.filter(t => t.live);
        compare(first.length, 1);
        streams[0].line(answer("one"));
        verify(!first[0].live, "each word starts the wait again");
        timers.filter(t => t.live)[0].fn();
        compare(a.ends, ["silent"]);
        verify(!streams[0].live);
    }

    function test_reasoningIsNotTheAnswer() {
        compare(LocalModel.askLine('{"response":"","thinking":"I wonder","done":false}'), {text: "", done: false, full: false, error: "", bad: false});
    }

    function test_identity() {
        const m = LocalModel.IDENTITY_MARK + "\n";
        compare(LocalModel.parseIdentity("1000\n" + m + "tcp\n" + m + "tcp6\n" + m + "root:x:0\n"), {uid: 1000, tcp: "tcp\n", tcp6: "tcp6\n", passwd: "root:x:0\n"});
        compare(LocalModel.parseIdentity("1000\n" + m + "tcp\n" + m + m + "p\n").tcp6, "", "a machine without IPv6");
        compare(LocalModel.parseIdentity("1000\n" + m + m + m + "p\n"), null);
        compare(LocalModel.parseIdentity(m + "tcp\n" + m + m), null);
        compare(LocalModel.parseIdentity(""), null);
    }

    function test_concurrentCallsShareOne() {
        routes["http://127.0.0.1:11434/api/version"] = "hang";
        const d = detector();
        const got = [];
        d.detect(x => got.push(x.state));
        d.detect(x => got.push(x.state));
        compare(identityReads, 1);
        compare(requests.length, 1);
        timers[0].fn();
        timers[1].fn();
        compare(got, ["absent", "absent"]);
    }
}
