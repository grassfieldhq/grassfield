.pragma library

// The commands that run in the open terminals (pure logic), for the question before a restart, a shutdown or a log out
// (ConfirmDialog.qml): a terminal closes at once when it is asked to, whatever runs in it, where an app may refuse. Unit-tested in
// tests/unit/tst_terminaljobs.qml.

// The most names said; the rest is an ellipsis.
const MAX_NAMES = 3;

// Programs that run another one: the name to say is the first word after them that is not an option.
const RUNNERS = ["sudo", "doas", "env", "nice", "time", "bash", "sh", "zsh", "fish", "dash", "python", "python3", "node", "perl", "ruby"];

// The rows of `ps -eo pid=,ppid=,pgid=,tpgid=,sid=,args=`.
function parse(text) {
    const rows = [];
    for (const line of String(text).split("\n")) {
        const m = /^\s*(\d+)\s+(\d+)\s+(\d+)\s+(-?\d+)\s+(\d+)\s+(.*)$/.exec(line);
        if (m)
            rows.push({pid: Number(m[1]), ppid: Number(m[2]), pgid: Number(m[3]), tpgid: Number(m[4]), sid: Number(m[5]), args: m[6].trim()});
    }
    return rows;
}

// What a command line is called: its program's name, or that of the script or program it runs.
function nameOf(args) {
    const words = String(args).split(/\s+/).filter(w => w !== "");
    const base = w => w.replace(/^-/, "").replace(/^.*\//, "").replace(/:$/, "");
    if (words.length === 0)
        return "";
    let at = 0;
    while (at < words.length - 1 && RUNNERS.indexOf(base(words[at])) >= 0) {
        let next = at + 1;
        while (next < words.length && (words[next].startsWith("-") || /^[A-Za-z_]\w*=/.test(words[next])))
            next++;
        if (next >= words.length)
            break;
        at = next;
    }
    return base(words[at]);
}

// The commands in the foreground of the terminals of `windowPids` (the processes of the open windows), each name once, in the
// order of the process list. A terminal's shell leads its session (pid = sid) and gives the terminal to the command it runs: the
// terminal's foreground group (tpgid) is then another than the shell's own. A shell at its prompt, and a program that is the
// terminal's only one (it is the window: btop, a file manager), run nothing that would be cut.
function running(text, windowPids) {
    const rows = parse(text);
    const byPid = new Map(rows.map(r => [r.pid, r]));
    const roots = new Set(windowPids.filter(p => p > 1));
    const inWindow = row => {
        for (let r = row, i = 0; r !== undefined && i < rows.length; r = byPid.get(r.ppid), i++) {
            if (roots.has(r.pid))
                return true;
        }
        return false;
    };
    const names = [];
    for (const r of rows) {
        if (r.pid !== r.sid || r.tpgid <= 1 || r.tpgid === r.pgid || !inWindow(r))
            continue;
        const job = byPid.get(r.tpgid) || rows.find(x => x.pgid === r.tpgid);
        const name = job ? nameOf(job.args) : "";
        if (name !== "" && names.indexOf(name) < 0)
            names.push(name);
    }
    return names;
}

function sentence(names) {
    return names.slice(0, MAX_NAMES).join(", ") + (names.length > MAX_NAMES ? "…" : "");
}
