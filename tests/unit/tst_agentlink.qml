import QtQuick
import QtTest
import "../../shell/agent/AgentLink.js" as Link

// AgentLink.js (ADR-0094 D-6, docs/specs/act.md): what the shell accepts on the channel of Act.
TestCase {
    name: "AgentLink"

    readonly property string id: "0123456789abcdef0123456789abcdef"
    readonly property string sock: "/run/user/1000/grassfield/agent/fedcba9876543210fedcba9876543210.sock"

    function test_open() {
        verify(Link.validOpen(id, sock, "/run/user/1000"));
        verify(Link.validOpen(id, sock, "/run/user/1000/"));
        verify(!Link.validOpen(id.toUpperCase(), sock, "/run/user/1000"));
        verify(!Link.validOpen(id + "0", sock, "/run/user/1000"));
        verify(!Link.validOpen(id, sock.replace("agent", "picker"), "/run/user/1000"));
        verify(!Link.validOpen(id, sock.replace("agent/", "agent/../agent/"), "/run/user/1000"));
        verify(!Link.validOpen(id, sock.replace(".sock", ""), "/run/user/1000"));
        verify(!Link.validOpen(id, sock, ""));
        verify(!Link.validOpen(id, sock, "run/user/1000"));
        verify(!Link.validOpen(undefined, sock, "/run/user/1000"));
    }

    function test_name() {
        compare(Link.cleanName("Claude Code"), "Claude Code");
        compare(Link.cleanName("  a\n\tb\u202ec\u200bd\u0007 "), "a b c d");
        compare(Link.cleanName("é".repeat(100)).length, 64);
        compare(Link.cleanName("a" + "😀".repeat(100)), "a" + "😀".repeat(31), "never half a character");
        compare(Link.cleanName({}), "");
        compare(Link.cleanName(undefined), "");
    }

    function test_hello() {
        compare(Link.hello(JSON.stringify({hello: id, name: " Codex\n"}), id), {name: "Codex"});
        compare(Link.hello(JSON.stringify({hello: id}), id), {name: ""});
        compare(Link.hello(JSON.stringify({hello: "x", name: "Codex"}), id), null);
        compare(Link.hello(JSON.stringify({hello: id, name: "Codex", more: 1}), id), null);
        compare(Link.hello(id, id), null);
        compare(Link.hello("null", id), null);
    }

    function test_request() {
        compare(Link.request('{"n": 1, "tool": "get_state"}'), {n: 1, tool: "get_state", args: {}});
        compare(Link.request('{"n": 2, "tool": "set", "args": {"a": "b"}}'), {n: 2, tool: "set", args: {a: "b"}});
        for (const bad of ["", "[]", "1", "null", '{"n": 1}', '{"n": 0, "tool": "a"}', '{"n": 1.5, "tool": "a"}', '{"n": "1", "tool": "a"}', '{"n": 1, "tool": "A b"}', '{"n": 1, "tool": "a", "args": []}', '{"n": 1, "tool": "a", "args": null}', '{"n": 1, "tool": "a", "also": 1}', '{"n": 1, "tool": "' + "a".repeat(41) + '"}'])
            compare(Link.request(bad), null, bad);
    }

    function test_cancelled() {
        compare(Link.cancelled('{"cancel": 3}'), 3);
        for (const no of ["", "3", '{"cancel": 0}', '{"cancel": "3"}', '{"cancel": 1.5}', '{"cancel": 3, "n": 3}', '{"n": 1, "tool": "a"}'])
            compare(Link.cancelled(no), 0, no);
        compare(Link.request('{"cancel": 3}'), null);
    }

    function test_split() {
        compare(Link.split("a\nb\nc"), {lines: ["a", "b"], rest: "c"});
        compare(Link.split("a"), {lines: [], rest: "a"});
        compare(Link.split("a\n"), {lines: ["a"], rest: ""});
        verify(Link.split("a".repeat(Link.MAX_LINE)) !== null);
        compare(Link.split("a".repeat(Link.MAX_LINE + 1)), null);
        compare(Link.split("a".repeat(Link.MAX_LINE + 1) + "\nb"), null);
    }

    function test_answers() {
        compare(JSON.parse(Link.ready()), {ready: 1});
        compare(JSON.parse(Link.result(3, {a: 1})), {n: 3, result: {a: 1}});
        compare(JSON.parse(Link.error(3, "off")), {n: 3, error: "off"});
    }
}
