pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.lib
import qs.services
import qs.overlay

// The real AgentUsage singleton (docs/specs/menubar.md, "Agent Usage") against Omarchy-style records in a dev session's
// scratch folder (scripts/dev/test.sh: `qs -p tests/shell/agent_usage`, offscreen, `dev-session` marker; prints
// "agent-usage: PASS" or the failures). Records are replaced the way omarchy-agent-usage-update writes them (a temporary
// file moved over the record). Checks, in order:
// - dev session: the scratch folder under GRASSFIELD_STATE_HOME, and the updater never runs;
// - the records are listed and read, normalized into providers, rows and the summary;
// - a changed record is read again; a timestamp-only rewrite moves updatedAtMs without rebuilding the providers;
// - a new record file, picked up by a rescan, joins without the others dropping out (no empty or shorter providers or
//   rows on the way, the item stays shown), and the files are still watched after it;
// - a removed record leaves after a rescan;
// - the item warns (alarming) when a window reaches 90%, and a dev session never starts an agent;
// - the popover: a model-scoped allowance rides its window's row in words, a row with a coding agent has its play button,
//   the arrows and 1 to 9 move the row.
ShellRoot {
    id: root

    readonly property string stateHome: Quickshell.env("GRASSFIELD_STATE_HOME") || ""
    readonly property string agentsDir: Mode.stateDir + "/omarchy/agents"
    readonly property string usageDir: root.agentsDir + "/usage"

    property var failures: []
    property var svc: null
    property string step: "guard"
    property double stepStarted: Date.now()
    property var heldProviders: null
    property int heldRevision: -1
    // While a record file is added: the fewest providers and rows, and whether the item ever had nothing to show.
    property bool watching: false
    property int minProviders: 1000
    property int minLines: 1000
    property bool lostData: false
    property bool updaterRan: false
    // The step asked for its one rescan.
    property bool rescanned: false

    readonly property string stamp1: "2026-12-17T00:00:00Z"
    readonly property string stamp2: "2026-12-17T00:05:00Z"

    // The visible texts and accessible names under an item, depth first.
    function collect(item: Item, texts: var, names: var): void {
        if (!item || !item.visible)
            return;
        const t = item as Text;
        if (t && t.text !== "")
            texts.push(t.text);
        if (item.Accessible.name !== "")
            names.push(item.Accessible.name);
        for (let i = 0; i < item.children.length; i++)
            root.collect(item.children[i], texts, names);
    }

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    function claude(percent: real, stamp: string): string {
        return JSON.stringify({
            id: "claude",
            name: "Claude",
            ready: true,
            tierLabel: "Max 5x",
            limits: [{label: "Weekly (7-day)", percent: percent, resetsAt: "2099-01-01T00:00:00Z"}, {label: "Fable Weekly", title: "Fable Weekly", percent: 0.26}],
            todayPrompts: 4,
            todaySessions: 2,
            todayTotalTokens: 1000,
            recentDays: [{date: "2026-12-16", messageCount: 500}],
            modelUsage: {"claude-opus-4-8": {inputTokens: 10, outputTokens: 5}},
            updatedAt: stamp
        });
    }

    readonly property string local: JSON.stringify({
        id: "local",
        name: "Local models",
        ready: true,
        totalPrompts: 3,
        todayTotalTokens: 100,
        recentDays: [{date: "2026-12-15", messageCount: 50}],
        updatedAt: "2026-12-16T00:00:00Z"
    })

    readonly property string codex: JSON.stringify({
        id: "codex",
        name: "Codex",
        ready: true,
        tierLabel: "Plus",
        limits: [{label: "5h window", percent: 0.1}],
        updatedAt: "2026-12-16T12:00:00Z"
    })

    // Writes name/text pairs as <usageDir>/<name>.json through a temporary file and mv, like the updater; "" removes.
    function write(pairs: var): void {
        const args = ["sh", "-c", 'd=$1; shift; mkdir -p "$d" || exit 1; while [ $# -gt 1 ]; do if [ -z "$2" ]; then rm -f "$d/$1.json"; else printf "%s" "$2" > "$d/.$1.tmp" && mv -f "$d/.$1.tmp" "$d/$1.json" || exit 1; fi; shift 2; done', "sh", root.usageDir];
        writer.command = args.concat(pairs);
        writer.running = true;
    }

    function go(next: string): void {
        root.step = next;
        root.stepStarted = Date.now();
    }

    function finish(): void {
        root.check("the updater never ran in a dev session", !root.updaterRan);
        if (root.failures.length === 0) {
            console.log("agent-usage: PASS");
            Qt.exit(0);
        } else {
            console.log("agent-usage: FAIL " + root.failures.join(", "));
            Qt.exit(1);
        }
    }

    function fail(name: string): void {
        root.failures.push(name);
        root.finish();
    }

    function percentOf(id: string): real {
        const lines = root.svc ? root.svc.lines : [];
        for (const line of lines)
            if (line.providerId === id && line.limits.length > 0)
                return line.limits[0].percent;
        return -1;
    }

    function tick(): void {
        const s = root.svc;
        if (s && s.busy)
            root.updaterRan = true;
        const waited = Date.now() - root.stepStarted;
        switch (root.step) {
        case "guard":
            // Never touch anything but the runner's scratch state: a dev session whose state home is set.
            if (!Mode.dev || root.stateHome === "" || Mode.stateDir !== root.stateHome || Mode.devValue("AGENT_USAGE_DIR") !== "")
                return root.fail("needs a dev session with GRASSFIELD_STATE_HOME set and GRASSFIELD_AGENT_USAGE_DIR unset");
            root.go("seed");
            root.write(["claude", root.claude(0.4, root.stamp1), "local", root.local, "codex", ""]);
            return;
        case "seed":
            if (writer.running)
                return;
            // First use of the singleton: it lists the folder the records are already in.
            root.svc = AgentUsage;
            root.go("read");
            return;
        case "read":
            if (s.providers.length < 2) {
                if (waited > 5000)
                    root.fail("records listed and read (providers " + s.providers.length + ", ids " + JSON.stringify(s.agentIds) + ")");
                return;
            }
            root.check("dev reads the scratch folder", s.agentsDir === root.agentsDir && s.usageDir === root.usageDir);
            root.check("dev never updates", s.canUpdate === false && s.busy === false);
            root.check("listed ids", JSON.stringify(s.agentIds) === JSON.stringify(["claude", "local"]));
            root.check("providers sorted by name", s.providers.map(p => p.providerId).join(",") === "claude,local");
            root.check("normalized provider", s.providers[0].providerName === "Claude" && s.providers[0].tierLabel === "Max 5x" && s.providers[0].limits.length === 2);
            root.check("history-only record gets no row", s.lines.length === 1 && s.lines[0].providerId === "claude");
            root.check("limit percent read", root.percentOf("claude") === 0.4);
            root.check("summary tokens", s.summary.weekTokens === 550 && s.summary.todayTokens === 1100);
            root.check("summary prompts and model", s.summary.todayPrompts === 4 && s.summary.todaySessions === 2 && s.summary.topModel === "Opus 4.8");
            root.check("summary busiest day", s.summary.busiestDate === "2026-12-16" && s.summary.busiestTokens === 500);
            root.check("item shown", s.hasData === true);
            root.check("latest updatedAt", s.updatedAtMs === Date.parse(root.stamp1));
            root.check("no alarm at 40%", s.alarming === false);
            root.check("a dev session never starts an agent", s.canLaunch === false);
            popoverLoader.active = true;
            root.go("popover");
            return;
        case "popover": {
            const pop = popoverLoader.item as AgentUsagePopover;
            if (!pop || pop.height <= 0) {
                if (waited > 5000)
                    root.fail("the popover opens");
                return;
            }
            const texts = [];
            const names = [];
            root.collect(pop, texts, names);
            root.check("the scoped allowance rides the Weekly row (" + JSON.stringify(texts) + ")", texts.indexOf("Fable: 26% of its weekly allowance") >= 0);
            root.check("the scoped allowance has no meter of its own", texts.indexOf("Fable weekly") < 0);
            root.check("a row with a coding agent has its play button", names.indexOf("Open Claude") >= 0);
            pop.select(5);
            root.check("the arrows stop at the last row", pop.current === 0 && pop.keyNav);
            popoverLoader.active = false;
            root.go("change");
            root.write(["claude", root.claude(0.95, root.stamp1)]);
            return;
        }
        case "change":
            if (writer.running)
                return;
            if (root.percentOf("claude") !== 0.95) {
                if (waited > 5000)
                    root.fail("a changed record is read again (percent " + root.percentOf("claude") + ")");
                return;
            }
            root.check("a window at 95% warns", s.alarming === true);
            root.heldProviders = s.providers;
            root.heldRevision = s.dataRevision;
            root.go("touch");
            root.write(["claude", root.claude(0.95, root.stamp2)]);
            return;
        case "touch":
            if (writer.running)
                return;
            if (s.updatedAtMs !== Date.parse(root.stamp2)) {
                if (waited > 5000)
                    root.fail("a timestamp-only rewrite moves updatedAtMs");
                return;
            }
            root.check("a timestamp-only rewrite keeps the providers", s.dataRevision === root.heldRevision && s.providers === root.heldProviders);
            root.watching = true;
            root.minProviders = s.providers.length;
            root.minLines = s.lines.length;
            root.go("add");
            root.write(["codex", root.codex]);
            return;
        case "add":
            if (writer.running)
                return;
            if (s.agentIds.length < 3) {
                if (!root.rescanned) {
                    root.rescanned = true;
                    s.rescanAgents();
                }
                if (waited > 5000)
                    root.fail("a new record file is listed after a rescan");
                return;
            }
            if (s.providers.length < 3) {
                if (waited > 5000)
                    root.fail("a new record is read (providers " + s.providers.length + ")");
                return;
            }
            // Let the replaced record watchers and their deferred prune run before judging.
            if (waited < 2000)
                return;
            root.watching = false;
            root.check("ids after adding", JSON.stringify(s.agentIds) === JSON.stringify(["claude", "codex", "local"]));
            root.check("no provider dropped while a record was added (fewest " + root.minProviders + ")", root.minProviders >= 2);
            root.check("no row dropped while a record was added (fewest " + root.minLines + ")", root.minLines >= 1);
            root.check("the item stayed shown while a record was added", !root.lostData && s.hasData);
            root.check("rows after adding", s.lines.map(l => l.providerId).join(",") === "claude,codex");
            root.check("existing record kept its value", root.percentOf("claude") === 0.95);
            root.go("rewatch");
            root.write(["claude", root.claude(0.9, root.stamp2)]);
            return;
        case "rewatch":
            if (writer.running)
                return;
            if (root.percentOf("claude") !== 0.9) {
                if (waited > 5000)
                    root.fail("records are still watched after a record was added (percent " + root.percentOf("claude") + ")");
                return;
            }
            root.go("remove");
            root.rescanned = false;
            root.write(["local", ""]);
            return;
        case "remove":
            if (writer.running)
                return;
            if (!root.rescanned) {
                root.rescanned = true;
                s.rescanAgents();
            }
            // The removed file's own watcher drops its record at once; the listing follows with the rescan.
            if (s.providers.length !== 2 || s.summary.todayTokens !== 1000 || s.agentIds.length !== 2) {
                if (waited > 5000)
                    root.fail("a removed record leaves after a rescan (providers " + s.providers.length + ", ids " + JSON.stringify(s.agentIds) + ")");
                return;
            }
            root.check("ids after removing", JSON.stringify(s.agentIds) === JSON.stringify(["claude", "codex"]));
            root.check("rows after removing", s.lines.map(l => l.providerId).join(",") === "claude,codex");
            root.finish();
            return;
        }
    }

    Connections {
        target: root.svc
        enabled: root.watching

        function onProvidersChanged(): void {
            root.minProviders = Math.min(root.minProviders, root.svc.providers.length);
        }
        function onLinesChanged(): void {
            root.minLines = Math.min(root.minLines, root.svc.lines.length);
        }
        function onHasDataChanged(): void {
            if (!root.svc.hasData)
                root.lostData = true;
        }
    }

    FloatingWindow {
        implicitWidth: 400
        implicitHeight: 600
        visible: popoverLoader.active

        Loader {
            id: popoverLoader
            active: false
            sourceComponent: AgentUsagePopover {}
        }
    }

    Process {
        id: writer
        running: false
        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: if (text.trim() !== "") console.warn("agent-usage writer:", text.trim())
        }
    }

    Timer {
        interval: 50
        running: true
        repeat: true
        onTriggered: root.tick()
    }

    Timer {
        interval: 40000
        running: true
        onTriggered: root.fail("timed out at step " + root.step)
    }
}
