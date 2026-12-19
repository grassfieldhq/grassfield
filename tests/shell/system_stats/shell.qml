pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import Quickshell
import qs.services
import qs.overlay

// The real StatsSampler singleton and the System Stats popover (docs/specs/menubar.md item 6, "System Stats"), offscreen
// (scripts/dev/test.sh: `qs -p tests/shell/system_stats`, `dev-session` marker; prints "system-stats: PASS" or the failures).
// Checks, in order:
// - nothing is read while no bar shows the item;
// - with a user, the processor share, memory and their histories come from /proc, in range;
// - with the popover open (a detail user), the busiest processes come from top;
// - the popover loads with its sections and a height;
// - with no user left, sampling stops and the histories are emptied.
ShellRoot {
    id: root

    property var failures: []
    property string step: "idle"
    property double stepStarted: Date.now()

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    function go(next: string): void {
        root.step = next;
        root.stepStarted = Date.now();
    }

    function finish(): void {
        tick.stop();
        if (root.failures.length === 0)
            console.info("system-stats: PASS");
        else
            console.info("system-stats: FAIL " + root.failures.join("; "));
        Qt.quit();
    }

    FloatingWindow {
        id: host
        implicitWidth: 400
        implicitHeight: 900
        visible: popoverLoader.active

        Loader {
            id: popoverLoader
            active: false
            sourceComponent: SystemStatsPopover {}
        }
    }

    Timer {
        id: tick
        interval: 100
        repeat: true
        running: true
        onTriggered: {
            const s = StatsSampler;
            const waited = Date.now() - root.stepStarted;
            switch (root.step) {
            case "idle":
                if (waited < 500)
                    return;
                root.check("nothing sampled without a user", !s.sampling && !s.haveSample && s.cpuUserHistory.length === 0 && s.memory === null);
                s.users = 1;
                root.go("sampling");
                return;
            case "sampling":
                if (!(s.haveSample && s.memoryHistory.length >= 2) && waited < 10000)
                    return;
                root.check("a processor sample came", s.haveSample);
                root.check("the processor share is in range", s.cpu >= 0 && s.cpu <= 1 && s.cpuUser >= 0 && s.cpuSystem >= 0);
                root.check("memory was read", s.memory !== null && s.memory.total > 0 && s.memory.used <= s.memory.total);
                root.check("the memory share is in range", s.memoryShare > 0 && s.memoryShare <= 1);
                root.check("the histories grow", s.cpuUserHistory.length >= 1 && s.memoryHistory.length >= 2);
                root.check("rates are never negative", s.netIn >= 0 && s.netOut >= 0 && s.diskRead >= 0 && s.diskWrite >= 0);
                root.check("the load averages were read", s.loadAverage.length === 3);
                root.check("the uptime was read", s.uptimeSeconds > 0);
                popoverLoader.active = true;
                root.go("popover");
                return;
            case "popover":
                if ((s.processes.length === 0 || (s.gpu !== null && s.gpuByPid === null)) && waited < 12000)
                    return;
                root.check("with a card, each process has its share of it", s.gpu === null || (s.processes.length > 0 && s.processes.every(p => p.gpu !== null && p.gpu >= 0)));
                root.check("the popover counts as a detail user", s.detailUsers === 1);
                root.check("the busiest processes came from top", s.processes.length > 0 && s.processes.length <= Tokens.statsProcessRows);
                root.check("a process row has a name and a share", s.processes.length > 0 && s.processes[0].name !== "" && s.processes[0].cpu >= 0);
                const popoverHeight = (popoverLoader.item as SystemStatsPopover)?.height ?? 0;
                root.check("the popover has a height", popoverHeight > 0);
                // A full list still fits under the bar on the smallest screen kept in view (1366 x 768, CLAUDE.md section 4).
                console.info("system-stats: popover height " + popoverHeight + " with " + s.processes.length + " processes");
                root.check("the popover fits at 768 (" + popoverHeight + ")", s.processes.length < Tokens.statsProcessRows || popoverHeight + Tokens.menubarHeight <= 768);
                popoverLoader.active = false;
                root.go("closed");
                return;
            case "closed":
                if (waited < 300)
                    return;
                root.check("closing the popover ends its detail use", s.detailUsers === 0 && s.processes.length === 0);
                s.users = 0;
                root.go("stopped");
                return;
            case "stopped":
                if (waited < 300)
                    return;
                root.check("with no user left the sampler stops and forgets", !s.sampling && !s.haveSample && s.cpuUserHistory.length === 0 && s.memoryHistory.length === 0);
                root.finish();
                return;
            }
        }
    }
}
