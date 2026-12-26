pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.search

// Explain on the REAL Search, its diagnosis, its LocalModel and curl, over a machine made of files and a stand-in for Ollama
// (tests/shell/search_explain.sh). Prints "search-explain: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0
    property string report: ""

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name + " [" + JSON.stringify(search.detail) + "]");
    }

    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    function finish(): void {
        console.log(failures.length === 0 ? "search-explain: PASS" : "search-explain: FAIL " + failures.join("; "));
        Qt.exit(failures.length === 0 ? 0 : 1);
    }

    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            const u = root.until;
            if (u === null)
                return;
            if (++root.ticks > 400) {
                root.until = null;
                root.check("waited in vain for " + root.waited, false);
                root.finish();
            } else if (u.cond()) {
                root.until = null;
                u.then();
            }
        }
    }

    Search {
        id: search
    }

    // What the machine is while the next measure goes on.
    Process {
        id: machine
        property string how: ""
        command: ["sh", "-c", "cp \"$1/$2.json\" \"$1/crashes.json\"; echo \"some avg10=$3 avg60=0.00 avg300=0.00 total=1\" >\"$1/pressure/memory\"", "sh", Quickshell.env("GRASSFIELD_PROC_ROOT"), how, how === "short" ? "40.00" : "0.00"]
    }

    function ids(): string {
        return search.detail.actions.map(a => a.id).join(" ");
    }

    // Measures the machine `how` and goes on once it is done.
    function measure(how: string, then: var): void {
        machine.how = how;
        machine.running = true;
        when("the machine " + how, () => !machine.running, () => {
            search.show("");
            search.setQuery("why is it slow");
            search.activateSelected(false);
            when("the measure of " + how, () => search.detail !== null && search.detail.state === "done", then);
        });
    }

    Component.onCompleted: {
        search.show("");
        when("the model", () => search.localModel.model !== "", () => measure("quiet", () => {
            check("nothing found, nothing to explain", ids() === "again copy");
            measure("crash", explained);
        }));
    }

    function explained(): void {
        report = search.detail.text;
        check("something found: Explain", ids() === "explain copy");
        search.runDetailAction("explain");
        check("it waits, over the measures", search.detail.state === "waiting" && ids() === "stop" && search.detail.text === report && search.detail.message.indexOf("test:1b") >= 0);
        when("the words", () => search.detail.state === "done", () => {
            check("the words, whose they are, then every measure", search.detail.text === "In plain words, by test:1b (a model can be wrong)\nUn lac est une étendue d’eau.\n\n" + report);
            check("measure again", ids() === "again copy" && search.detail.message === "");
            measure("snail", stopped);
        });
    }

    function stopped(): void {
        report = search.detail.text;
        search.runDetailAction("explain");
        when("the first words", () => search.detail.text !== report, () => {
            check("shown while they come", search.detail.state === "waiting" && search.detail.text.endsWith("Un lac\n\n" + report));
            search.runDetailAction("stop");
            check("Stop keeps them", search.detail.state === "done" && search.detail.message !== "" && ids() === "explain copy" && search.detail.actions[0].text === "Try Again");
            search.runDetailAction("explain");
            when("the first words again", () => search.detail.text !== report, () => {
                search.setQuery("something else");
                check("a new query ends it", search.question === null && search.detail === null);
                measure("snail", () => {
                    report = search.detail.text;
                    search.runDetailAction("explain");
                    when("words before Search closes", () => search.detail.text !== report, () => {
                        search.hide();
                        check("closing Search ends it", search.question === null);
                        measure("short", () => {
                            check("no model on a computer that lacks memory", search.detail.text.indexOf("wait for memory 40%") > 0 && ids().indexOf("explain") < 0);
                            search.localModel.enabled = false;
                            measure("crash", () => {
                                check("no model, no Explain", ids() === "again copy");
                                finish();
                            });
                        });
                    });
                });
            });
        });
    }
}
