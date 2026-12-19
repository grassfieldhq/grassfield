pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import "StatsLogic.js" as Logic

// The System Stats status item's sampler (docs/specs/menubar.md item 6, "System Stats"): one for every bar. While a bar shows
// the item (`users` > 0) it reads /proc/stat, /proc/meminfo, /proc/net/dev and /proc/diskstats every stats.sampleMs and keeps
// stats.historySamples of each; an NVIDIA card is read by one `nvidia-smi --loop` that streams a line per sample. While the
// popover is open (`detailUsers` > 0), one `top` streams the busiest processes and `df` reads the disks' space every
// stats.processSeconds. Nothing runs with no user: a new user starts
// fresh deltas and empty graphs.
Singleton {
    id: root

    // Bars showing the item; open popovers.
    property int users: 0
    property int detailUsers: 0

    readonly property bool sampling: root.users > 0 || root.detailUsers > 0
    readonly property int historyMax: Tokens.statsHistorySamples

    // Whether a first delta came, so a figure means something.
    property bool haveSample: false
    // The processor: the last sample's shares, and their histories.
    property real cpuUser: 0
    property real cpuSystem: 0
    readonly property real cpu: Math.min(1, root.cpuUser + root.cpuSystem)
    property var cpuUserHistory: []
    property var cpuSystemHistory: []
    // Memory in kB (StatsLogic.parseMemory) and the used share's history.
    property var memory: null
    readonly property real memoryShare: root.memory ? root.memory.used / root.memory.total : 0
    property var memoryHistory: []
    // Bytes per second over the last interval, and their histories.
    property real netIn: 0
    property real netOut: 0
    property var netInHistory: []
    property var netOutHistory: []
    property real diskRead: 0
    property real diskWrite: 0
    property var diskReadHistory: []
    property var diskWriteHistory: []
    // The graphics card (StatsLogic.parseGpu), null without an NVIDIA card or before its first line.
    property var gpu: null
    property var gpuHistory: []
    // Whether nvidia-smi ran and gave up (no card, no driver): it is not started again while the shell runs.
    property bool gpuAbsent: false
    // The space of the machine's own disks (StatsLogic.parseDf), read while the popover is open.
    property var diskSpace: []
    // The busiest processes by `sortBy` (StatsLogic.parseTop, topBy), while the popover is open, each with the card's share
    // (`gpu`, null without a card reading).
    readonly property var processes: Logic.topBy(Logic.withGpu(root.topProcesses, root.gpuByPid), root.sortBy, Tokens.statsProcessRows, !root.sortDescending)
    // The column the popover's process list is sorted by ("cpu", "gpu" or "memory") and its direction; kept while the shell runs.
    property string sortBy: "cpu"
    property bool sortDescending: true

    // A click on a column's header: sorts by it, highest first; again on the same column, reversed.
    function sortOn(key: string): void {
        root.sortDescending = root.sortBy === key ? !root.sortDescending : true;
        root.sortBy = key;
    }
    property var topProcesses: []
    // The card's share of each process (pid -> percent, StatsLogic.parsePmon), null until pmon's first line.
    property var gpuByPid: null
    // /proc/loadavg's three averages and the seconds since boot, read with the rest.
    property var loadAverage: []
    property real uptimeSeconds: 0

    // The previous counters and when they were read.
    property var lastCpu: null
    property var lastNet: null
    property var lastDisks: null
    property real lastAt: 0

    function reset(): void {
        root.haveSample = false;
        root.lastCpu = null;
        root.lastNet = null;
        root.lastDisks = null;
        root.lastAt = 0;
        root.cpuUserHistory = [];
        root.cpuSystemHistory = [];
        root.memoryHistory = [];
        root.netInHistory = [];
        root.netOutHistory = [];
        root.diskReadHistory = [];
        root.diskWriteHistory = [];
        root.gpuHistory = [];
        root.gpu = null;
        root.topProcesses = [];
        root.gpuByPid = null;
        root.memory = null;
        root.cpuUser = 0;
        root.cpuSystem = 0;
        root.netIn = 0;
        root.netOut = 0;
        root.diskRead = 0;
        root.diskWrite = 0;
        root.loadAverage = [];
        root.uptimeSeconds = 0;
    }

    onSamplingChanged: {
        if (!root.sampling)
            root.reset();
    }
    onDetailUsersChanged: {
        if (root.detailUsers <= 0) {
            root.topProcesses = [];
            root.diskSpace = [];
            root.gpuByPid = null;
        }
    }

    function sample(): void {
        statFile.reload();
        memFile.reload();
        netFile.reload();
        diskFile.reload();
        loadFile.reload();
        uptimeFile.reload();
    }

    // The seconds since the network and disk counters were last read (the disks set the clock, read after the network).
    function elapsed(): real {
        const now = Date.now();
        const seconds = root.lastAt > 0 ? (now - root.lastAt) / 1000 : 0;
        return seconds;
    }

    Timer {
        interval: Tokens.statsSampleMs
        running: root.sampling
        repeat: true
        onTriggered: root.sample()
    }

    FileView {
        id: statFile
        path: root.sampling ? "/proc/stat" : ""
        printErrors: false
        onLoaded: {
            const now = Logic.parseCpu(statFile.text());
            if (now === null)
                return;
            if (root.lastCpu !== null) {
                const s = Logic.cpuShares(root.lastCpu, now);
                root.cpuUser = s.user;
                root.cpuSystem = s.system;
                root.cpuUserHistory = Logic.push(root.cpuUserHistory, s.user, root.historyMax);
                root.cpuSystemHistory = Logic.push(root.cpuSystemHistory, s.system, root.historyMax);
                root.haveSample = true;
            }
            root.lastCpu = now;
        }
    }

    FileView {
        id: memFile
        path: root.sampling ? "/proc/meminfo" : ""
        printErrors: false
        onLoaded: {
            const m = Logic.parseMemory(memFile.text());
            if (m === null)
                return;
            root.memory = m;
            root.memoryHistory = Logic.push(root.memoryHistory, m.used / m.total, root.historyMax);
        }
    }

    // Network and disks share one clock: /proc/net/dev is read first, /proc/diskstats right after, a few microseconds apart.
    FileView {
        id: netFile
        path: root.sampling ? "/proc/net/dev" : ""
        printErrors: false
        onLoaded: {
            const now = Logic.parseNet(netFile.text());
            const seconds = root.elapsed();
            if (now !== null && root.lastNet !== null && seconds > 0) {
                root.netIn = Logic.rate(root.lastNet.rx, now.rx, seconds);
                root.netOut = Logic.rate(root.lastNet.tx, now.tx, seconds);
                root.netInHistory = Logic.push(root.netInHistory, root.netIn, root.historyMax);
                root.netOutHistory = Logic.push(root.netOutHistory, root.netOut, root.historyMax);
            }
            root.lastNet = now;
        }
    }

    FileView {
        id: diskFile
        path: root.sampling ? "/proc/diskstats" : ""
        printErrors: false
        onLoaded: {
            const now = Logic.parseDisks(diskFile.text());
            const seconds = root.elapsed();
            if (now !== null && root.lastDisks !== null && seconds > 0) {
                root.diskRead = Logic.rate(root.lastDisks.read, now.read, seconds);
                root.diskWrite = Logic.rate(root.lastDisks.written, now.written, seconds);
                root.diskReadHistory = Logic.push(root.diskReadHistory, root.diskRead, root.historyMax);
                root.diskWriteHistory = Logic.push(root.diskWriteHistory, root.diskWrite, root.historyMax);
            }
            root.lastDisks = now;
            root.lastAt = Date.now();
        }
    }

    FileView {
        id: loadFile
        path: root.sampling ? "/proc/loadavg" : ""
        printErrors: false
        onLoaded: {
            const f = loadFile.text().trim().split(/\s+/).slice(0, 3).map(Number);
            if (f.length === 3 && f.every(n => isFinite(n)))
                root.loadAverage = f;
        }
    }

    FileView {
        id: uptimeFile
        path: root.sampling ? "/proc/uptime" : ""
        printErrors: false
        onLoaded: {
            const s = Number(uptimeFile.text().trim().split(/\s+/)[0]);
            if (isFinite(s))
                root.uptimeSeconds = s;
        }
    }

    // NVIDIA's card: one line per sample from a process that stays (a call per sample would start the driver's client each
    // time). An exit before any line means no card or no driver: it is not tried again.
    Process {
        id: gpuReader
        property bool gotLine: false
        command: ["nvidia-smi", "--query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw,name",
            "--format=csv,noheader,nounits", "--loop-ms=" + Tokens.statsSampleMs]
        running: root.sampling && !root.gpuAbsent
        stdout: SplitParser {
            onRead: data => {
                // The first card only: a second card's line, in the same sample, would make the graph jump between them.
                const g = Logic.parseGpu(data);
                if (g === null)
                    return;
                gpuReader.gotLine = true;
                if (root.gpu !== null && root.gpu.name !== g.name)
                    return;
                root.gpu = g;
                root.gpuHistory = Logic.push(root.gpuHistory, g.load, root.historyMax);
            }
        }
        // Quickshell's qmltypes name QProcess::ExitStatus without exporting it (metadata quirk).
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            // qmllint enable signal-handler-parameters
            if (!gpuReader.gotLine)
                root.gpuAbsent = true;
            gpuReader.gotLine = false;
        }
    }

    // The card's share of each process, from one `nvidia-smi pmon` over the same interval as top, only while the popover is
    // open and a card was read (no card: nothing starts).
    Process {
        id: pmonReader
        command: ["nvidia-smi", "pmon", "-s", "u", "-d", String(Tokens.statsProcessSeconds)]
        running: root.detailUsers > 0 && root.gpu !== null
        stdout: SplitParser {
            onRead: data => {
                const p = Logic.parsePmon(data);
                if (p === null)
                    return;
                const next = Object.assign({}, root.gpuByPid || {});
                next[p.pid] = p.load;
                root.gpuByPid = next;
            }
        }
    }

    // The processes, measured by top over stats.processSeconds, only while the popover is open; every row is kept, so the
    // list can be sorted by any column (topBy). top's first frame counts since each process started: it is skipped. Rows
    // are kept from a frame's column header to the next frame.
    Process {
        id: topReader
        property var rows: []
        property bool inRows: false
        property int frames: 0
        command: ["env", "LC_ALL=C", "top", "-b", "-w", "512", "-o", "%CPU", "-d", String(Tokens.statsProcessSeconds)]
        running: root.detailUsers > 0
        stdout: SplitParser {
            onRead: data => {
                // A frame's blank line comes glued to the front of the next line: headers are matched after any leading space.
                if (/^\s*top - /.test(data)) {
                    if (topReader.frames > 1)
                        root.topProcesses = Logic.parseTop(topReader.rows, topReader.rows.length);
                    topReader.frames++;
                    topReader.rows = [];
                    topReader.inRows = false;
                } else if (/^\s*PID\s/.test(data)) {
                    topReader.inRows = true;
                } else if (topReader.inRows) {
                    topReader.rows.push(data);
                }
            }
        }
        onRunningChanged: {
            if (!running) {
                topReader.frames = 0;
                topReader.rows = [];
                topReader.inRows = false;
            }
        }
    }

    // The disks' space: one `df` when the popover opens, then every stats.processSeconds while it stays open.
    Timer {
        interval: Tokens.statsProcessSeconds * 1000
        repeat: true
        triggeredOnStart: true
        running: root.detailUsers > 0
        onTriggered: dfReader.running = true
    }

    Process {
        id: dfReader
        property var rows: []
        command: ["env", "LC_ALL=C", "df", "-B1", "-P", "-l"]
        stdout: SplitParser {
            onRead: data => dfReader.rows.push(data)
        }
        // Quickshell's qmltypes name QProcess::ExitStatus without exporting it (metadata quirk).
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            // qmllint enable signal-handler-parameters
            if (root.detailUsers > 0)
                root.diskSpace = Logic.parseDf(dfReader.rows);
            dfReader.rows = [];
        }
    }

}
