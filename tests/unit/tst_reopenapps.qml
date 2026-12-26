import QtQuick
import QtTest
import "../../shell/services/ReopenApps.js" as Logic

// The apps of last time, reopened at login (audit 2, A11-41): what the file holds, and when it is an answer.
TestCase {
    name: "ReopenApps"

    function test_theFileHoldsAppsAndNothingElse() {
        const text = Logic.serialize("s1", ["sanaga", "org.grassfield.Files", "sanaga", "a b", "", "../x", "--help", null]);
        compare(JSON.parse(text), {v: 1, session: "s1", apps: ["sanaga", "org.grassfield.Files"]});
        const many = [];
        for (let i = 0; i < 60; i++)
            many.push("app" + i);
        compare(JSON.parse(Logic.serialize("s1", many)).apps.length, Logic.MAX_APPS);
    }

    function test_onlyAnotherSessionsAppsAreStarted() {
        const text = Logic.serialize("s1", ["sanaga", "foot"]);
        compare(Logic.toReopen(text, "s2"), ["sanaga", "foot"]);
        compare(Logic.toReopen(text, "s1"), [], "the shell only restarted");
        compare(Logic.toReopen(text, ""), [], "a session that cannot be told from another");
        compare(Logic.toReopen(Logic.serialize("s1", []), "s2"), []);
        for (const bad of ["", "null", "[]", "{", "{\"v\":2,\"session\":\"s1\",\"apps\":[\"a\"]}", "{\"v\":1,\"apps\":[\"a\"]}", "{\"v\":1,\"session\":\"s1\",\"apps\":\"rm\"}"])
            compare(Logic.toReopen(bad, "s2"), [], bad);
        compare(Logic.toReopen("{\"v\":1,\"session\":\"s1\",\"apps\":[\"ok\",\"/bin/sh -c x\",7]}", "s2"), ["ok"]);
    }
}
