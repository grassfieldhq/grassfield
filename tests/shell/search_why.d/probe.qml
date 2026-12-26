pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.search

// "Why is it slow?" on the REAL Search, its Why.qml and why-measure.sh, over a machine made of files (tests/shell/search_why.sh, which
// gives GRASSFIELD_PROC_ROOT). Prints "search-why: PASS" or the failures.
ShellRoot {
    id: root

    readonly property string change: Quickshell.env("WHY_CHANGE")
    property var failures: []
    property int measures: -1

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name + " [" + JSON.stringify(search.detail) + "]");
    }

    function first(q: string): string {
        search.setQuery(q);
        return search.items.length > 0 ? search.items[0].command ?? "" : "";
    }

    Search {
        id: search
    }

    // The machine works between the two samples.
    Process {
        id: work
        command: ["bash", root.change]
    }

    // How many measures this shell still runs.
    Process {
        id: count
        command: ["sh", "-c", "pgrep -c -P $PPID -f why-measure.sh"]
        stdout: StdioCollector {
            onStreamFinished: root.measures = Number(text)
        }
    }

    readonly property var steps: [
        {wait: 50, run: () => {
            search.show("");
            check("one word finds it", first("slow") === "sys.why" || search.items.some(i => i.command === "sys.why"));
            check("a question puts it first", first("why is my computer so slow?") === "sys.why");
            check("in the other language too", first("pourquoi ça rame ?") === "sys.why");
            check("a file's name does not", first("slowmotion") !== "sys.why");
            first("why is it slow");
            work.running = true;
            search.activateSelected(false);
            check("Search stays open and waits", search.open && search.detail !== null && search.detail.id === "why" && search.detail.state === "waiting" && search.detail.actions.length === 0);
        }},
        {wait: 3000, run: () => {
            const t = search.detail?.text ?? "";
            check("measured", search.detail?.state === "done");
            check("the processor and who takes it", t.indexOf("• The processor is busy at 95% (a problem from 85%). blender takes 71% of it.") >= 0);
            check("the disk", t.indexOf("• Programs wait for the disk 31% of the time (a problem from 20%). blender reads and writes the most: 40.0 MB per second.") >= 0);
            check("the crash", t.indexOf("• Inkscape closed unexpectedly 2 times in the last hour.") >= 0);
            check("three things", t.indexOf("3 things can slow this computer down:") === 0);
            check("every measure", t.indexOf("Processor: 95%\nMemory used: 8.2 GB of 16.4 GB\nWaiting for memory: 0% of the time\nWaiting for the disk: 31% of the time\nFree space: ") > 0);
            check("its buttons", search.detail?.actions.map(a => a.id).join() === "activity,again,copy");
            // Again, then a new query: the measure ends with its level.
            search.runDetailAction("again");
            check("measured again", search.detail?.state === "waiting" && search.details.length === 1);
            count.running = true;
        }},
        {wait: 400, run: () => {
            check("one measure runs", root.measures === 1);
            search.setQuery("something else");
            check("a new query closes it", search.detail === null);
        }},
        {wait: 300, run: () => count.running = true},
        {wait: 400, run: () => {
            check("and nothing is measured any more", root.measures === 0);
            first("why is it slow");
            search.activateSelected(false);
        }},
        {wait: 2600, run: () => {
            // The same machine, at rest now.
            check("nothing but the crash", (search.detail?.text ?? "").indexOf("One thing can slow this computer down:") === 0);
            check("Return measures again", search.detail?.actions[0]?.id === "again");
            search.updateDetail("why", {actions: [{id: "activity", text: "Open Activity"}]});
            search.runDetailAction("activity");
            check("Activity leaves Search", !search.open);
        }}
    ]
    property int at: 0

    Timer {
        id: pace
        interval: root.steps[0].wait
        running: true
        onTriggered: {
            root.steps[root.at].run();
            root.at++;
            if (root.at < root.steps.length) {
                pace.interval = root.steps[root.at].wait;
                pace.start();
                return;
            }
            console.log(root.failures.length === 0 ? "search-why: PASS" : "search-why: FAIL: " + root.failures.join("; "));
            Qt.exit(root.failures.length === 0 ? 0 : 1);
        }
    }
}
