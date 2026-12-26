.pragma library

// /proc parsers for the System widget (pure).

// First line of /proc/stat ("cpu  user nice system idle iowait irq softirq steal ...") to
// {idle, total} jiffies; null when it cannot be read.
function parseCpu(text) {
    const m = text.match(/^cpu\s+(.*)$/m);
    if (!m)
        return null;
    const f = m[1].trim().split(/\s+/).map(Number);
    if (f.length < 4 || f.some(n => !isFinite(n)))
        return null;
    // guest and guest_nice (fields 9 and 10) are already counted in user and nice.
    const used = f.slice(0, 8);
    const total = used.reduce((a, b) => a + b, 0);
    return {idle: f[3] + (f.length > 4 ? f[4] : 0), total: total};
}

// Load 0..1 between two samples.
function cpuLoad(prev, now) {
    const total = now.total - prev.total;
    if (!(total > 0))
        return 0;
    return Math.max(0, Math.min(1, 1 - (now.idle - prev.idle) / total));
}

// /proc/net/dev to {received, sent} in bytes since the start, over the computer's own network cards (cable, Wi-Fi, mobile, a phone's USB
// or Bluetooth link, by the names the system gives them): the loopback, the bridges of containers and virtual machines and a VPN's tunnel
// (its traffic is counted on the card already) are left out. null when unreadable.
function parseNetwork(text) {
    const out = {received: 0, sent: 0};
    let any = false;
    for (const line of String(text).split("\n")) {
        const m = /^\s*([^\s:]+):\s*(.*)$/.exec(line);
        if (!m)
            continue;
        any = true;
        if (!/^(en|eth|wl|ww|usb|bnep|ib)/.test(m[1]))
            continue;
        const f = m[2].trim().split(/\s+/).map(Number);
        if (f.length >= 9 && isFinite(f[0]) && isFinite(f[8])) {
            out.received += f[0];
            out.sent += f[8];
        }
    }
    return any ? out : null;
}

// Bytes a second between two samples `ms` apart, 0 when a counter went back (a card that came or went).
function rate(before, now, ms) {
    return ms > 0 && now >= before ? (now - before) * 1000 / ms : 0;
}

// A rate as it is written: {value, digits, unit: "K" | "M" | "G"} (1000 to the next, as Activity). Under a hundred bytes: 0 K.
function ratePart(bytesPerSecond) {
    const b = Math.max(0, bytesPerSecond);
    if (b >= 999500000)
        return {value: b / 1e9, digits: 1, unit: "G"};
    if (b >= 999500)
        return {value: b / 1e6, digits: 1, unit: "M"};
    return {value: b < 100 ? 0 : Math.max(1, b / 1000), digits: 0, unit: "K"};
}

// /proc/meminfo to {used, total} in kB (used = MemTotal - MemAvailable); null when unreadable.
function parseMemory(text) {
    const total = text.match(/^MemTotal:\s*(\d+) kB/m);
    const avail = text.match(/^MemAvailable:\s*(\d+) kB/m);
    if (!total || !avail)
        return null;
    const t = Number(total[1]);
    const a = Number(avail[1]);
    if (!(t > 0))
        return null;
    return {used: Math.max(0, t - a), total: t};
}
