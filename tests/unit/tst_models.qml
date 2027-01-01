import QtQuick
import QtTest
import "../../shell/search/Models.js" as Models

// Models.js (ADR-0123 D-2; docs/specs/jose.md): the one table of what may go where, for Search, José and the apps.
TestCase {
    name: "Models"

    function test_allows_data() {
        // `here`: Ollama itself; `held`: a program of the person's holds its port (Q-184); `service`: Claude or Codex, turned on.
        return [
            {tag: "typed", here: true, held: true, service: true},
            {tag: "given", here: true, held: true, service: true},
            {tag: "picture", here: true, held: true, service: false},
            {tag: "menus", here: true, held: false, service: false},
            {tag: "measures", here: true, held: true, service: false},
            {tag: "day", here: true, held: true, service: false},
            {tag: "own", here: true, held: false, service: false}
        ];
    }
    function test_allows(d) {
        compare(Models.allows(d.tag, "", ""), d.here);
        compare(Models.allows(d.tag, "", "ssh"), d.held);
        compare(Models.allows(d.tag, "claude", ""), d.service);
        compare(Models.allows(d.tag, "codex", "ssh"), d.service);
    }

    // The table is whole: a kind without its three answers would be read as "no" here and as something else there.
    function test_table() {
        compare(Object.keys(Models.KINDS), ["typed", "given", "picture", "measures", "day", "menus", "own"]);
        for (const kind of Object.keys(Models.KINDS)) {
            for (const key of ["service", "shown", "direct"])
                compare(typeof Models.KINDS[kind][key], "boolean", kind + "." + key);
        }
    }

    function test_unnamedKindGoesNowhere() {
        for (const kind of ["", "Typed", "toString", "constructor", "__proto__", undefined, null]) {
            compare(Models.allows(kind, "", ""), false, String(kind));
            compare(Models.allows(kind, "claude", ""), false, String(kind));
            compare(Models.shownFirst(kind, "", "", true), true, String(kind));
        }
    }

    function test_shownFirst() {
        // On this computer nothing has to be read before.
        compare(Models.shownFirst("typed", "", "", false), false);
        compare(Models.shownFirst("given", "", "", false), false);
        // To a service: what was typed goes when all of it stands beside its destination; a given text is read whole, always (Q-183).
        compare(Models.shownFirst("typed", "claude", "", true), false);
        compare(Models.shownFirst("typed", "claude", "", false), true);
        compare(Models.shownFirst("given", "claude", "", true), true);
        compare(Models.shownFirst("given", "codex", "ssh", true), true);
        // Through a program that holds Ollama's port: as for a service, but what is already in view is enough.
        compare(Models.shownFirst("typed", "", "ssh", false), true);
        compare(Models.shownFirst("given", "", "ssh", false), true);
        compare(Models.shownFirst("given", "", "ssh", true), false);
    }

    // Who answers (Q-193): the service chosen in Settings, for what may go there, and this computer for the rest. Nobody else, ever.
    function test_goes() {
        for (const kind of Object.keys(Models.KINDS)) {
            compare(Models.goes(kind, ""), "", kind + ": nothing was chosen, nothing leaves");
            compare(Models.goes(kind, "claude"), Models.KINDS[kind].service ? "claude" : "", kind);
        }
        for (const kind of ["", "Typed", "toString", undefined, null])
            compare(Models.goes(kind, "claude"), "", String(kind));
    }

    // What Settings says how to put right, and what it cannot.
    function test_settled() {
        for (const why of ["absent", "model", "shim", "signed-out", "old", "unbounded", "elsewhere", "account"])
            verify(Models.settled(why), why);
        for (const why of ["done", "stopped", "long", "moved", "room", "memory", "silent", "cut", "limit", "network", "timeout", "refused", "failed", ""])
            verify(!Models.settled(why), why);
    }

    function test_destination() {
        compare(Models.destination("", ""), "local");
        compare(Models.destination("", "ssh"), "local through ssh");
        compare(Models.destination("claude", ""), "claude");
        compare(Models.destination("claude", "ssh"), "claude", "who holds Ollama's port is nothing to a service");
    }
}
