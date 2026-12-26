.pragma library
.import "Ranking.js" as Ranking

// "Why is it slow?" (ADR-0094 D-11; docs/specs/diagnosis.md): what why-measure.sh read, and what in it slows this
// computer down. Pure: no model, no sentence (Why.qml words the findings). Every finding carries its measure and its limit.

// From these measures on, a thing is a problem.
const LIMIT = {
    cpuPercent: 85, // of the whole processor, over the sample
    corePercent: 90, // of one core, by one program: it is slow on its own
    memoryWaitPercent: 10, // of the last 10 s, some program waited for memory (/proc/pressure)
    memoryFreePercent: 5, // where the kernel gives no pressure
    diskWaitPercent: 20, // of the last 10 s, some program waited for the disk
    spacePercent: 5, // free, and less than:
    spaceKb: 10 * 1024 * 1024,
    wifiPercent: 35,
    crashes: 1 // in the last hour
};

// The words that ask the question, in the interface's languages: a person can type the other one.
const WORDS = ["slow", "slowly", "slower", "slowness", "lag", "lags", "laggy", "lagging", "sluggish", "stutter", "stutters", "freeze", "freezes", "freezing", "frozen",
    "lent", "lente", "lenteur", "lentement", "rame", "rament", "ramer", "ralenti", "ralentit", "ralentie", "saccade", "saccades", "fige", "figee", "gele"];

// Whether a typed line asks why the computer is slow: more than one word, one of them in WORDS. (One word alone finds the row as any
// command, by its keywords.)
function asks(query) {
    const words = Ranking.norm(query).split(/[^a-z0-9]+/).filter(w => w !== "");
    return words.length >= 2 && words.length <= 14 && words.some(w => WORDS.indexOf(w) >= 0);
}

function _sections(text) {
    const out = {};
    let name = "";
    for (const line of String(text).split("\n")) {
        const m = /^@([a-z]+[12]?)$/.exec(line);
        if (m) {
            name = m[1];
            out[name] = [];
        } else if (name !== "" && line !== "") {
            out[name].push(line);
        }
    }
    return out;
}

function _cpu(lines) {
    const f = (lines ?? [])[0]?.replace(/^cpu\s+/, "").split(/\s+/).map(Number) ?? [];
    if (f.length < 5 || f.some(n => !isFinite(n)))
        return null;
    return {idle: f[3] + f[4], total: f.slice(0, 8).reduce((a, b) => a + b, 0)};
}

function _procs(lines) {
    const out = new Map();
    for (const line of lines ?? []) {
        const m = /^(\d+) (\d+) (\d+) (\d+) (-|\d+) (.*)$/.exec(line);
        if (m)
            out.set(Number(m[1]), {pid: Number(m[1]), parent: Number(m[2]), ticks: Number(m[3]), pages: Number(m[4]), io: m[5] === "-" ? null : Number(m[5]), name: m[6]});
    }
    return out;
}

function _count(lines) {
    const n = Number((lines ?? [])[0]);
    return (lines ?? []).length > 0 && isFinite(n) ? n : null;
}

// The text of why-measure.sh: null when the processor's lines are missing (the script did not run to its end).
function parse(text, seconds) {
    const s = _sections(text);
    const before = _cpu(s.cpu1);
    const after = _cpu(s.cpu2);
    if (s.end === undefined || before === null || after === null || !(after.total > before.total))
        return null;
    const memory = {};
    for (const line of s.memory ?? []) {
        const m = /^(\w+):\s+(\d+) kB/.exec(line);
        if (m)
            memory[m[1]] = Number(m[2]);
    }
    const pressure = {};
    for (const line of s.pressure ?? []) {
        const m = /^(cpu|memory|io) some avg10=([\d.]+)/.exec(line);
        if (m)
            pressure[m[1]] = Number(m[2]);
    }
    const space = [];
    for (const line of s.space ?? []) {
        const m = /^(\d+) (\d+) (\/.*)$/.exec(line);
        // The home folder on the same disk as / says the same thing twice.
        if (m && Number(m[2]) > 0 && !space.some(d => d.free === Number(m[1]) && d.total === Number(m[2])))
            space.push({free: Number(m[1]), total: Number(m[2]), path: m[3]});
    }
    let crashes = [];
    try {
        const list = JSON.parse((s.crashes ?? []).join("\n") || "[]");
        crashes = Array.isArray(list) ? list.filter(c => c && typeof c.exe === "string" && c.exe !== "").map(c => c.exe.replace(/ \(deleted\)$/, "").split("/").pop()) : [];
    } catch (e) {
        crashes = [];
    }
    const hot1 = _count(s.hot1);
    const hot2 = _count(s.hot2);
    return {
        seconds: seconds,
        cores: Math.max(1, _count(s.cores) ?? 1),
        pageKb: Math.max(1, (_count(s.pagesize) ?? 4096) / 1024),
        ticks: after.total - before.total,
        busy: Math.max(0, Math.min(100, 100 * (1 - (after.idle - before.idle) / (after.total - before.total)))),
        before: _procs(s.procs1),
        now: _procs(s.procs2),
        slowedByHeat: hot1 !== null && hot2 !== null ? hot2 - hot1 : 0,
        memory: memory,
        pressure: pressure,
        space: space,
        crashes: crashes
    };
}

const SHELLS = ["bash", "zsh", "fish", "sh", "dash", "nu", "xonsh", "tmux: server", "tmux", "zellij"];

// What a process belongs to, so that an app with twenty processes is one name: the app of the window it descends from; the command
// itself when it was started in a terminal; "kernel" for the kernel's own threads; else its own name.
function owner(pid, procs, windows) {
    let p = procs.get(pid);
    if (p === undefined)
        return null;
    if (p.pid === 2 || p.parent === 2)
        return {key: "kernel", kernel: true};
    let child = p;
    for (let i = 0; i < 64 && p !== undefined && p.pid > 1; i++) {
        const win = windows.find(w => w.pid === p.pid && w.cls !== "");
        if (win !== undefined)
            return {key: "app " + win.cls, app: win.cls};
        const parent = procs.get(p.parent);
        if (parent !== undefined && SHELLS.indexOf(parent.name) >= 0 && SHELLS.indexOf(p.name) < 0)
            return {key: "name " + p.name, name: p.name};
        p = parent;
    }
    return {key: "name " + child.name, name: child.name};
}

// What each program took during the sample: [{app | name | kernel, cpu (% of the whole processor), core (% of one core, its busiest
// process), memoryKb, io (bytes a second)}].
function programs(sample, windows) {
    const out = new Map();
    for (const [pid, p] of sample.now) {
        const who = owner(pid, sample.now, windows);
        const old = sample.before.get(pid);
        const ticks = old !== undefined ? Math.max(0, p.ticks - old.ticks) : 0;
        const g = out.get(who.key) ?? Object.assign({}, who, {cpu: 0, core: 0, memoryKb: 0, io: 0});
        g.cpu += 100 * ticks / sample.ticks;
        g.core = Math.max(g.core, 100 * sample.cores * ticks / sample.ticks);
        g.memoryKb += p.pages * sample.pageKb;
        if (p.io !== null && old !== undefined && old.io !== null)
            g.io += Math.max(0, p.io - old.io) / sample.seconds;
        out.set(who.key, g);
    }
    return Array.from(out.values());
}

function _most(list, field, least) {
    const top = list.filter(p => p[field] >= least).sort((a, b) => b[field] - a[field])[0];
    return top ?? null;
}

// What slows the computer down, the heaviest first. `ctx`: {windows: [{pid, cls}], notResponding: [cls], lowPower, network ("none",
// "offline" or "online"), wifi (0 to 100, null without a Wi-Fi connection)}.
// Each finding: {kind, value, limit, program}: `program` is one of programs(), null when none stands out.
function findings(sample, ctx) {
    const out = [];
    const all = programs(sample, ctx.windows);
    for (const cls of ctx.notResponding)
        out.push({kind: "notResponding", program: {app: cls}});
    const free = sample.memory.MemTotal > 0 ? 100 * sample.memory.MemAvailable / sample.memory.MemTotal : 100;
    if (sample.pressure.memory !== undefined ? sample.pressure.memory >= LIMIT.memoryWaitPercent : free < LIMIT.memoryFreePercent)
        out.push({kind: sample.pressure.memory !== undefined ? "memoryWait" : "memoryFull", value: sample.pressure.memory ?? free,
            limit: sample.pressure.memory !== undefined ? LIMIT.memoryWaitPercent : LIMIT.memoryFreePercent, program: _most(all, "memoryKb", 1)});
    if (sample.busy >= LIMIT.cpuPercent)
        out.push({kind: "cpu", value: sample.busy, limit: LIMIT.cpuPercent, program: _most(all, "cpu", 10)});
    if (sample.slowedByHeat > 0)
        out.push({kind: "heat", program: null});
    if (sample.pressure.io >= LIMIT.diskWaitPercent)
        out.push({kind: "diskWait", value: sample.pressure.io, limit: LIMIT.diskWaitPercent, program: _most(all, "io", 1000000)});
    for (const d of sample.space) {
        if (100 * d.free / d.total < LIMIT.spacePercent && d.free < LIMIT.spaceKb)
            out.push({kind: "space", value: d.free, total: d.total, path: d.path, program: null});
    }
    if (sample.busy < LIMIT.cpuPercent) {
        const alone = _most(all.filter(p => p.kernel !== true), "core", LIMIT.corePercent);
        if (alone !== null && sample.cores > 1)
            out.push({kind: "oneCore", value: alone.core, limit: LIMIT.corePercent, program: alone});
    }
    if (ctx.lowPower)
        out.push({kind: "lowPower", program: null});
    if (ctx.network === "offline")
        out.push({kind: "offline", program: null});
    else if (ctx.wifi !== null && ctx.wifi < LIMIT.wifiPercent)
        out.push({kind: "weakWifi", value: ctx.wifi, limit: LIMIT.wifiPercent, program: null});
    const crashed = {};
    for (const name of sample.crashes)
        crashed[name] = (crashed[name] ?? 0) + 1;
    // The engine's sort is not stable: the order they came in breaks a tie.
    const order = Object.keys(crashed);
    for (const name of order.slice().sort((a, b) => crashed[b] - crashed[a] || order.indexOf(a) - order.indexOf(b)).slice(0, 3))
        out.push({kind: "crashed", value: crashed[name], program: {name: name}});
    return out;
}

// The page or app that goes further, by finding.
const COMMANDS = {notResponding: "activity", memoryWait: "activity", memoryFull: "activity", cpu: "activity", oneCore: "activity", diskWait: "activity",
    space: "storage", lowPower: "power", offline: "network", weakWifi: "wifi"};

// The one of the first finding that has one, "" for none: a single button, beside Measure Again and Copy, fits in every language.
function command(list) {
    return list.map(f => COMMANDS[f.kind]).find(c => c !== undefined) ?? "";
}

// ---- in plain words, by a model of this computer ----

// Whether a model may be asked to say `list` in plain words: there is something to say, and memory is not what lacks. A model takes
// gigabytes of it, which would make that very computer slower.
function explains(list) {
    return list.length > 0 && !list.some(f => f.kind === "memoryWait" || f.kind === "memoryFull");
}

// The whole text the model gets: the findings, one sentence each, and what to do with them. A program's name is in them, and a name
// can say anything: the answer is only ever read, never run.
function request(sentences) {
    return "Someone finds their computer slow. This was just measured on it:\n" + sentences.map(s => "- " + s).join("\n")
        + "\n\nTell them in plain words what slows it down and which program does it, then the one thing to try first. If that is to close a program,"
        + " tell them to save their work in it before. Use only what was measured: no other cause and no other number."
        + " Three short sentences at most, without a title or a list, in the language of the measures.";
}
