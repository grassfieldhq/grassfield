import qs.platform
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import "Why.js" as Logic

// "Why is it slow?" (ADR-0094 D-11; docs/specs/diagnosis.md): the command, the measure, and the findings in words. No
// model and no network: why-measure.sh reads this computer for a moment, Why.js decides, and the text says each measure with the
// limit it passed. It changes nothing; a button opens the app or the page that goes further. Search shows the level.
//
// With a local model, Explain has the findings said in plain words by it, above the measures and told apart from them. Only when the
// person asks: a model at work is no help to a slow computer.
Scope {
    id: root

    // Search opens the level `shown` and changes it with `changed` (Search.openDetail, updateDetail).
    signal shown(level: var)
    signal changed(patch: var)
    // A button left Search for an app or a page.
    signal left
    // Explain: `text` goes to the model of this computer, whose answer comes back through `wording` and `worded`.
    signal asked(text: string)
    // The model's name, "" when there is none.
    property string model: ""
    // Where the measures go when they are explained, in words (Search.localPlace): said before the button is pressed.
    property string place: ""

    readonly property string levelId: "why"
    readonly property int seconds: Math.round(Tokens.searchWhyMeasureMs / 1000)
    readonly property bool running: measure.running

    // Tests give their own.
    property var windows: () => Compositor.knownWindows()
    property var notResponding: () => NotResponding.marks.map(m => m.cls)
    property var context: () => ({
        windows: root.windows().filter(w => w.pid > 0),
        notResponding: Array.from(new Set(root.notResponding().filter(c => c !== ""))),
        lowPower: Battery.lowPower,
        network: !Connectivity.available ? "none" : Connectivity.fullyConnected ? "online" : "offline",
        wifi: Connectivity.available && !Connectivity.wiredConnected && Connectivity.wifiConnected !== null ? Math.round(100 * Connectivity.wifiConnected.signalStrength) : null
    })

    readonly property var entries: [{
        id: "sys.why",
        title: qsTr("Why Is It Slow?"),
        subtitle: qsTr("Measures this computer"),
        keywords: [qsTr("slow"), qsTr("lag"), qsTr("diagnosis"), qsTr("speed")],
        keywordsEn: ["slow", "lag", "diagnosis", "performance", "speed"],
        glyph: "chart-line",
        kind: "system",
        provider: "builtin",
        available: true,
        run: () => {
            if (!SessionState.refuses("search"))
                root.start();
        }
    }]

    function start(): void {
        const level = {id: levelId, title: qsTr("Why Is It Slow?"), subtitle: qsTr("Measured on this computer"), text: "", state: "waiting",
            message: qsTr("Measuring for %n seconds…", "", seconds), actions: []};
        root.shown(level);
        measure.running = false;
        measure.command = ["sh", Quickshell.shellPath("search/why-measure.sh"), String(seconds)];
        measure.running = true;
    }

    // The level closed: nothing goes on being read.
    function stop(): void {
        measure.running = false;
    }

    function action(id: string): void {
        switch (id) {
        case "again":
            root.start();
            return;
        case "explain":
            root.explain();
            return;
        case "activity":
            root.left();
            Apps.launch(Apps.lookup("org.grassfield.Activity"));
            return;
        case "power":
            root.left();
            SettingsApp.openSection(Battery.present ? "battery" : "energy");
            return;
        case "storage":
        case "network":
        case "wifi":
            root.left();
            SettingsApp.openSection(id);
        }
    }

    function finished(text: string): void {
        const sample = Logic.parse(text, seconds);
        const again = {id: "again", text: qsTr("Measure Again")};
        root.list = [];
        if (sample === null) {
            root.changed({state: "failed", message: qsTr("This computer could not be measured"), actions: [again]});
            return;
        }
        const list = Logic.findings(sample, root.context());
        const further = Logic.command(list);
        const names = {activity: qsTr("Open Activity"), storage: qsTr("Open Storage"), power: Battery.present ? qsTr("Open Battery") : qsTr("Open Energy"), network: qsTr("Open Network"), wifi: qsTr("Open Wi-Fi")};
        root.list = list;
        root.measured = root.report(list, sample);
        root.further = further !== "" ? [{id: further, text: names[further]}] : [];
        const explains = root.model !== "" && Logic.explains(list);
        root.changed({state: "done", message: explains ? qsTr("Explain: %1", "the button Explain, then where the text goes, for example On this computer").arg(root.place) : "", text: root.measured,
            actions: root.further.concat([explains ? {id: "explain", text: qsTr("Explain")} : again, {id: "copy", text: qsTr("Copy")}])});
    }

    // ---- in plain words ---------------------------------------------------------------------------------------------------------

    // What the last measure found, its text, and the button that goes further.
    property var list: []
    property string measured: ""
    property var further: []

    function explain(): void {
        if (root.model === "" || !Logic.explains(root.list))
            return;
        // No cause and no measure but these: the model has nothing else to go by.
        const request = Logic.request(root.list.map(f => root.sentence(f)));
        root.changed({state: "waiting", text: root.measured, message: qsTr("José is reading the measures…"), actions: [{id: "stop", text: qsTr("Stop")}]});
        root.asked(request);
    }

    // The words first, then what was measured: a model can be wrong about a cause, a measure is not invented.
    function withWords(text: string): string {
        return qsTr("In plain words, by José, who can be wrong") + "\n" + text + "\n\n" + root.measured;
    }

    function wording(text: string): void {
        root.changed({text: root.withWords(text), message: ""});
    }

    // The words ended: `how` as LocalModel.js says it, `told` in a sentence.
    function worded(how: string, text: string, told: string): void {
        const complete = how === "done" && text !== "";
        root.changed({
            state: complete || how === "stopped" || how === "long" && text !== "" ? "done" : "failed",
            text: text !== "" ? root.withWords(text) : root.measured,
            message: told,
            actions: root.further.concat([complete ? {id: "again", text: qsTr("Measure Again")} : {id: "explain", text: qsTr("Try Again")}, {id: "copy", text: qsTr("Copy")}])
        });
    }

    // ---- the words --------------------------------------------------------------------------------------------------------------

    function percent(value: real): string {
        return qsTr("%1%", "a measure, for example 87%").arg(Math.round(value));
    }

    function size(bytes: real): string {
        return Qt.locale().formattedDataSize(bytes, 1, Locale.DataSizeSIFormat);
    }

    function nameOf(program: var): string {
        return program.kernel === true ? qsTr("The system") : program.app !== undefined ? Apps.nameFor(program.app) : program.name;
    }

    // One finding: what was measured, from where it is a problem, and what takes the most.
    function sentence(f: var): string {
        const who = f.program !== null ? nameOf(f.program) : "";
        const lines = {
            notResponding: () => [qsTr("%1 is not responding.").arg(who)],
            memoryWait: () => [qsTr("Programs wait for memory %1 of the time (a problem from %2).").arg(percent(f.value)).arg(percent(f.limit)), who !== "" ? qsTr("%1 uses the most: about %2.").arg(who).arg(size(f.program.memoryKb * 1024)) : ""],
            memoryFull: () => [qsTr("%1 of the memory is left (a problem below %2).").arg(percent(f.value)).arg(percent(f.limit)), who !== "" ? qsTr("%1 uses the most: about %2.").arg(who).arg(size(f.program.memoryKb * 1024)) : ""],
            cpu: () => [qsTr("The processor is busy at %1 (a problem from %2).").arg(percent(f.value)).arg(percent(f.limit)), who !== "" ? qsTr("%1 takes %2 of it.").arg(who).arg(percent(f.program.cpu)) : ""],
            heat: () => [qsTr("The processor is hot and slows itself down.")],
            diskWait: () => [qsTr("Programs wait for the disk %1 of the time (a problem from %2).").arg(percent(f.value)).arg(percent(f.limit)), who !== "" ? qsTr("%1 reads and writes the most: %2 per second.").arg(who).arg(size(f.program.io)) : ""],
            space: () => [qsTr("The disk is almost full: %1 free of %2 (a problem below %3).").arg(size(f.value * 1024)).arg(size(f.total * 1024)).arg(size(Math.min(Logic.LIMIT.spaceKb, f.total * Logic.LIMIT.spacePercent / 100) * 1024))],
            oneCore: () => [qsTr("%1 keeps one processor core busy at %2 (a problem from %3). It can be slow while the rest is not.").arg(who).arg(percent(Math.min(100, f.value))).arg(percent(f.limit))],
            lowPower: () => [qsTr("Low Power Mode is on: the processor runs slower.")],
            offline: () => [qsTr("This computer is not connected to the internet: pages and downloads wait.")],
            weakWifi: () => [qsTr("The Wi-Fi signal is weak: %1 (a problem below %2). Pages and downloads can be slow.").arg(percent(f.value)).arg(percent(f.limit))],
            crashed: () => [(f.value === 1 ? qsTr("%1 closed unexpectedly in the last hour.") : qsTr("%1 closed unexpectedly %n times in the last hour.", "", f.value)).arg(who)]
        };
        return lines[f.kind]().filter(l => l !== "").join(" ");
    }

    // The findings, then every measure, so that "nothing" can be checked too.
    function report(list: var, sample: var): string {
        const head = list.length === 0 ? qsTr("Nothing that slows this computer down was found.") : list.length === 1 ? qsTr("One thing can slow this computer down:") : qsTr("%n things can slow this computer down:", "", list.length);
        const memory = sample.memory.MemTotal > 0 ? qsTr("Memory used: %1 of %2").arg(size((sample.memory.MemTotal - sample.memory.MemAvailable) * 1024)).arg(size(sample.memory.MemTotal * 1024)) : "";
        const measures = [
            qsTr("Processor: %1").arg(percent(sample.busy)),
            memory,
            sample.pressure.memory !== undefined ? qsTr("Waiting for memory: %1 of the time").arg(percent(sample.pressure.memory)) : "",
            sample.pressure.io !== undefined ? qsTr("Waiting for the disk: %1 of the time").arg(percent(sample.pressure.io)) : ""
        ].concat(sample.space.map(d => qsTr("Free space: %1 of %2").arg(size(d.free * 1024)).arg(size(d.total * 1024)))).filter(l => l !== "");
        return [head].concat(list.map(f => "• " + sentence(f))).join("\n\n") + "\n\n" + qsTr("Measures") + "\n" + measures.join("\n");
    }

    Process {
        id: measure
        stdout: StdioCollector {
            id: out
        }
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            // qmllint enable signal-handler-parameters
            root.finished(exitCode === 0 ? out.text : "");
        }
    }
}
