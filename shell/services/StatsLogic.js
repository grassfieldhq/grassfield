.pragma library

// The System Stats status item's readings (docs/specs/menubar.md item 6, "System Stats"): parsers of /proc and of the
// tools the sampler streams, and the arithmetic between two samples. Pure functions (tests/unit/tst_statslogic.qml).

// /proc/stat's first line ("cpu  user nice system idle iowait irq softirq steal guest guest_nice") to jiffies
// {user, system, idle, total}; null when it cannot be read. User counts nice; System counts irq, softirq and steal; Idle
// counts iowait. guest and guest_nice are already inside user and nice.
function parseCpu(text) {
    const m = typeof text === "string" ? text.match(/^cpu\s+(.*)$/m) : null;
    if (!m)
        return null;
    const f = m[1].trim().split(/\s+/).map(Number);
    if (f.length < 4 || f.some(n => !isFinite(n) || n < 0))
        return null;
    const at = i => (i < f.length ? f[i] : 0);
    const user = at(0) + at(1);
    const system = at(2) + at(5) + at(6) + at(7);
    const idle = at(3) + at(4);
    return {user: user, system: system, idle: idle, total: user + system + idle};
}

// The shares of the processor between two parseCpu samples, {user, system} each in [0, 1]; zeros when no time passed.
function cpuShares(prev, now) {
    if (!prev || !now)
        return {user: 0, system: 0};
    const total = now.total - prev.total;
    if (!(total > 0))
        return {user: 0, system: 0};
    const clamp = v => Math.max(0, Math.min(1, v));
    const user = clamp((now.user - prev.user) / total);
    return {user: user, system: clamp(Math.min(1 - user, (now.system - prev.system) / total))};
}

// /proc/meminfo to kB {total, used, cached, swapTotal, swapUsed}: used is MemTotal less MemAvailable (what the kernel could
// not hand to a new program without swapping), cached the page cache it could. null when unreadable.
function parseMemory(text) {
    if (typeof text !== "string")
        return null;
    const read = key => {
        const m = text.match(new RegExp("^" + key + ":\\s*(\\d+) kB", "m"));
        return m ? Number(m[1]) : NaN;
    };
    const total = read("MemTotal");
    const available = read("MemAvailable");
    if (!(total > 0) || !(available >= 0))
        return null;
    const swapTotal = read("SwapTotal");
    const swapFree = read("SwapFree");
    const cached = read("Cached");
    return {
        total: total,
        used: Math.max(0, total - available),
        cached: cached >= 0 ? cached : 0,
        swapTotal: swapTotal > 0 ? swapTotal : 0,
        swapUsed: swapTotal > 0 && swapFree >= 0 ? Math.max(0, swapTotal - swapFree) : 0
    };
}

// Interfaces whose traffic is not the machine's own: the loopback, and the bridges, veths and tunnels of containers, virtual
// machines and VPNs, whose packets also cross a physical interface and would count twice.
const VIRTUAL_NET = /^(lo|veth|virbr|vnet|docker|br-|podman|cni|flannel|tun|tap|wg|tailscale|zt|vboxnet|vmnet)/;

// /proc/net/dev to the bytes {rx, tx} summed over the machine's own interfaces; null when unreadable.
function parseNet(text) {
    if (typeof text !== "string")
        return null;
    let rx = 0, tx = 0, seen = false;
    for (const line of text.split("\n")) {
        const m = line.match(/^\s*([^:\s]+):\s*(.*)$/);
        if (!m || VIRTUAL_NET.test(m[1]))
            continue;
        const f = m[2].trim().split(/\s+/).map(Number);
        if (f.length < 9 || !isFinite(f[0]) || !isFinite(f[8]))
            continue;
        rx += f[0];
        tx += f[8];
        seen = true;
    }
    return seen ? {rx: rx, tx: tx} : null;
}

// Whole disks only (a partition's sectors are already its disk's): NVMe namespaces, SCSI and virtio disks, MMC cards.
const WHOLE_DISK = /^(nvme\d+n\d+|sd[a-z]+|vd[a-z]+|xvd[a-z]+|mmcblk\d+)$/;

// /proc/diskstats to the bytes {read, written} summed over the whole disks (sectors of 512 bytes, as the kernel counts them
// here whatever the disk's own sector); null when there is none.
function parseDisks(text) {
    if (typeof text !== "string")
        return null;
    let read = 0, written = 0, seen = false;
    for (const line of text.split("\n")) {
        const f = line.trim().split(/\s+/);
        if (f.length < 10 || !WHOLE_DISK.test(f[2]))
            continue;
        const r = Number(f[5]), w = Number(f[9]);
        if (!isFinite(r) || !isFinite(w))
            continue;
        read += r * 512;
        written += w * 512;
        seen = true;
    }
    return seen ? {read: read, written: written} : null;
}

// A counter's rate per second between two samples `seconds` apart; 0 when it went back (an interface or disk went away).
function rate(prev, now, seconds) {
    if (!(seconds > 0) || !(now >= prev))
        return 0;
    return (now - prev) / seconds;
}

// One line of `nvidia-smi --query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw,name
// --format=csv,noheader,nounits` to {load (0..1), memUsed, memTotal (MiB), temperature (°C), power (W), name}; a field the card
// does not report ("[N/A]", "[Not Supported]") is NaN. null for a line that is not one.
function parseGpu(line) {
    if (typeof line !== "string")
        return null;
    const f = line.split(",").map(s => s.trim());
    if (f.length < 6)
        return null;
    const num = s => (/^-?\d+(\.\d+)?$/.test(s) ? Number(s) : NaN);
    const load = num(f[0]);
    if (!isFinite(load))
        return null;
    return {
        load: Math.max(0, Math.min(1, load / 100)),
        memUsed: num(f[1]),
        memTotal: num(f[2]),
        temperature: num(f[3]),
        power: num(f[4]),
        name: f.slice(5).join(",").slice(0, 80)
    };
}

// The rows of one frame of `top -b -o %CPU` (LC_ALL=C, the default columns: PID USER PR NI VIRT RES SHR S %CPU %MEM TIME+
// COMMAND), `lines` after its column header, to [{pid, name, cpu (percent of one core), memory (percent), resident (KiB, NaN
// when unreadable)}], the first
// `count` in top's order. A row that does not parse is skipped. The name is top's command, at most 64 characters, drawn as
// plain text.
// top's RES: KiB, or scaled with a suffix when it does not fit ("1.8g"; m, g, t, p). NaN when it does not parse.
function residentKib(field) {
    const m = /^(\d+(?:\.\d+)?)([kmgtp]?)$/i.exec(String(field));
    if (!m)
        return NaN;
    return Number(m[1]) * Math.pow(1024, Math.max(0, "kmgtp".indexOf((m[2] || "k").toLowerCase())));
}

function parseTop(lines, count) {
    const out = [];
    for (const line of lines || []) {
        if (out.length >= count)
            break;
        const f = String(line).trim().split(/\s+/);
        if (f.length < 12 || !/^\d+$/.test(f[0]))
            continue;
        const cpu = Number(f[8]), memory = Number(f[9]);
        if (!isFinite(cpu) || !isFinite(memory))
            continue;
        out.push({pid: Number(f[0]), name: f.slice(11).join(" ").replace(/[\u0000-\u001f\u007f]/g, "").slice(0, 64), cpu: cpu, memory: memory, resident: residentKib(f[5])});
    }
    return out;
}

// One line of `nvidia-smi pmon -s u` ("    0  4632  G  28  2  -  -  -  -  Hyprland"): {pid, load} with the card's
// streaming-multiprocessor share in percent, 0 for "-" (no sample); null for its "#" headers and anything else.
function parsePmon(line) {
    const f = String(line || "").trim().split(/\s+/);
    if (f.length < 4 || f[0].startsWith("#") || !/^\d+$/.test(f[0]) || !/^\d+$/.test(f[1]))
        return null;
    const load = f[3] === "-" ? 0 : Number(f[3]);
    return isFinite(load) && load >= 0 ? {pid: Number(f[1]), load: load} : null;
}

// The busiest processes with the card's share of each (`gpuByPid`: pid -> percent): `gpu` null without a reading for the
// card (no card, or pmon not read yet), 0 for a process the card does not list.
// The rows of `df -B1 -P -l` (LC_ALL=C: Filesystem 1-blocks Used Available Capacity Mounted on) to the space of the
// machine's own disks: [{mount, size, used, free}] in bytes, in df's order. Only block devices under /dev, not loop or
// zram devices (snaps, swap); a device mounted twice (a btrfs subvolume, a bind mount) once, at its first mount point.
function parseDf(lines) {
    const out = [];
    const seen = {};
    for (const line of lines || []) {
        const f = String(line).trim().split(/\s+/);
        if (f.length < 6 || !/^\/dev\//.test(f[0]) || /^\/dev\/(loop|zram|ram)\d/.test(f[0]) || seen[f[0]])
            continue;
        const size = Number(f[1]), used = Number(f[2]), free = Number(f[3]);
        if (!isFinite(size) || !isFinite(used) || !isFinite(free) || size <= 0)
            continue;
        seen[f[0]] = true;
        out.push({mount: f.slice(5).join(" ").replace(/[\u0000-\u001f\u007f]/g, ""), size: size, used: used, free: free});
    }
    return out;
}

// The first `count` of `processes` by `key` ("cpu", "gpu" or "memory"), highest first (lowest first with `ascending`); an
// unknown share counts as 0 and ties keep their order (top's, by processor).
function topBy(processes, key, count, ascending) {
    const field = key === "gpu" || key === "memory" ? key : "cpu";
    const value = p => {
        const n = Number(p[field]);
        return p[field] === null || p[field] === undefined || !isFinite(n) ? 0 : n;
    };
    return (processes || []).map((p, i) => ({p: p, i: i})).sort((a, b) => (ascending === true ? value(a.p) - value(b.p) : value(b.p) - value(a.p)) || a.i - b.i).slice(0, count).map(e => e.p);
}

function withGpu(processes, gpuByPid) {
    const known = gpuByPid !== null && typeof gpuByPid === "object";
    return (processes || []).map(p => Object.assign({}, p, {gpu: known ? Number(gpuByPid[p.pid]) || 0 : null}));
}

// `history` with `value` appended, the oldest dropped beyond `max` samples; a new array, so a binding sees the change.
function push(history, value, max) {
    const out = (history || []).slice(Math.max(0, (history || []).length + 1 - max));
    out.push(value);
    return out;
}

// The largest value of a history, at least `floor`: a rate graph's full height, so a quiet link does not draw noise as a
// peak.
function peak(history, floor) {
    let top = floor > 0 ? floor : 0;
    for (const v of history || [])
        if (v > top)
            top = v;
    return top;
}

// Bytes (or bytes per second) to {value, unit} in decimal units, "B", "KB", "MB", "GB" or "TB", the value rounded to one
// decimal under 100 and to a whole number from 100: the caller words it (qsTr) and formats the number for the locale.
function scaled(bytes) {
    const units = ["B", "KB", "MB", "GB", "TB"];
    let v = bytes > 0 && isFinite(bytes) ? bytes : 0;
    let i = 0;
    while (v >= 1000 && i < units.length - 1) {
        v /= 1000;
        i++;
    }
    return {value: v < 100 && i > 0 ? Math.round(v * 10) / 10 : Math.round(v), unit: units[i], decimals: v < 100 && i > 0 ? 1 : 0};
}
