.pragma library
.import "../platform/MenuBridge.js" as Bridge

// The shell's side of connect/1, grassfield-connect's socket (ADR-0103, docs/specs/connect.md). Pure functions, unit-tested by
// tests/unit/tst_connect.qml; shell/services/Connect.qml runs them. What a device says of itself went through the service; it is
// checked here again (the socket is a trust boundary too).

const protocol = "connect/1";
const limits = {
    line: 256 * 1024, // characters of one line
    devices: 32,
    name: 64,
    title: 200,
    desktops: 32,
    items: 200, // of a session, all desktops together
    path: 8192
};
const kinds = ["phone", "tablet", "laptop", "desktop", "tv"];
// What can be asked of a device from here.
// `session`: another Grassfield computer (Continue on, Resume Its Session). `messages`, `browse`: a phone's messages and its own files, which the
// Messages and Files apps show.
const abilities = ["ring", "clipboard", "files", "session", "messages", "browse"];
const callees = 5;
const itemKinds = ["app", "file", "folder", "url"];
const standings = ["here", "copy", "absent"];

// Stability audit ST-C12. What was asked with a callback (people, a session, a page) waited for its answer without an end: a
// service that is there and says nothing kept the panel that asked "asking" for good, and its callback in memory. The service
// answers by itself within 12 s at the latest (its own kAnswerMs): after answerSeconds without an answer the callback gets
// what it gets when the service goes away ("failed"; nobody, for people).
const answerSeconds = 30;
// And a link that was lost while the service says it is there (its file) was never tried again: the shell that restarts while
// the service still holds the socket of the one before is turned away, and stayed without Connect until the service restarted.
// It is tried again after reconnectFirstMs, then twice as long each time, up to reconnectMaxMs.
const reconnectFirstMs = 2000;
const reconnectMaxMs = 60000;

// One second passed. `ages`: {seq: the seconds it has waited}; `waiting`: the seqs that still wait. -> {ages (of those, one
// second older), late: [seq] that waited `limit` seconds}.
function tick(ages, waiting, limit) {
    const next = {};
    const late = [];
    for (const seq of waiting || []) {
        const age = (Number(ages && ages[seq]) || 0) + 1;
        if (age >= limit)
            late.push(Number(seq));
        else
            next[seq] = age;
    }
    return {ages: next, late: late};
}

// The pause before the next try, after one that did not connect.
function reconnectAfter(ms) {
    return Math.min(reconnectMaxMs, Math.max(reconnectFirstMs, ms * 2));
}

function isDevice(id) {
    return typeof id === "string" && /^[A-Za-z0-9_-]{32,38}$/.test(id);
}

function device(value) {
    if (!value || typeof value !== "object" || !isDevice(value.id))
        return null;
    const battery = Number.isInteger(value.battery) && value.battery >= 0 && value.battery <= 100 ? value.battery : -1;
    return {
        id: value.id,
        name: Bridge.plainText(value.name, limits.name),
        kind: kinds.indexOf(value.kind) >= 0 ? value.kind : "phone",
        reachable: value.reachable === true,
        battery: value.reachable === true ? battery : -1,
        charging: value.charging === true,
        can: Array.isArray(value.can) ? abilities.filter(a => value.can.indexOf(a) >= 0) : []
    };
}

// The phone that places a call, by its Bluetooth address, and the number: digits, and nothing that changes the settings of its line.
function isPhone(address) {
    return typeof address === "string" && /^([0-9A-F]{2}:){5}[0-9A-F]{2}$/.test(address);
}
function isNumber(number) {
    return typeof number === "string" && /^(?:\+?[0-9]{3,17}|1[0-9])$/.test(number);
}

// Who is written to: a number as the contacts write it, or for an iPhone an email address. The service checks it again, by the phone's own rules.
function isAddress(number) {
    return typeof number === "string" && /^[^\s\u0000-\u001f\u007f][^\u0000-\u001f\u007f]{1,319}$/.test(number);
}

// The phones a call can be placed with: [{phone, name, contacts}] (how many people it knows: a change is a reason to ask again).
function callers(value) {
    return (Array.isArray(value) ? value.slice(0, limits.devices) : []).filter(c => c && isPhone(c.phone)).map(c => ({phone: c.phone, name: Bridge.plainText(c.name, limits.name), contacts: Number.isInteger(c.contacts) ? c.contacts : 0})).filter(c => c.name !== "");
}

function isExchange(id) {
    return typeof id === "string" && /^[0-9a-f]{16}$/.test(id);
}

function isAppId(id) {
    return typeof id === "string" && /^[A-Za-z0-9_][A-Za-z0-9_.@+-]{0,127}$/.test(id);
}

// What another computer has open: {name, items: [{app, name, title, kind, host, size, standing}]}; null when one item is not understood
// (the others are known by their number).
function sessionDesktops(value) {
    if (!Array.isArray(value) || value.length > limits.desktops)
        return null;
    const out = [];
    let count = 0;
    for (const desktop of value) {
        const items = [];
        for (const item of (desktop && Array.isArray(desktop.items) ? desktop.items : [])) {
            if (!item || itemKinds.indexOf(item.kind) < 0 || standings.indexOf(item.standing) < 0 || ++count > limits.items)
                return null;
            items.push({
                app: isAppId(item.app) ? item.app : "",
                name: Bridge.plainText(item.name, limits.name),
                title: Bridge.plainText(item.title, limits.title),
                kind: item.kind,
                // Where a page is: letters, digits, dots and hyphens (or an address in brackets), as the service makes it.
                host: item.kind === "url" && typeof item.host === "string" && /^[A-Za-z0-9.:_[\]-]{1,253}$/.test(item.host) ? item.host : "",
                size: Number.isInteger(item.size) && item.size > 0 ? item.size : 0,
                standing: item.standing
            });
        }
        out.push({name: Bridge.plainText(desktop ? desktop.name : "", limits.name), items: items});
    }
    return out;
}

// Something to open here: {device, id (the session, "" for an offer), item (its number there, -1), kind, app, path, url, page, safe}.
function opening(msg) {
    const text = value => typeof value === "string" && value.length <= limits.path && value.indexOf("\u0000") < 0 ? value : "";
    const out = {
        device: msg.device,
        id: isExchange(msg.id) ? msg.id : "",
        item: Number.isInteger(msg.item) && msg.item >= 0 ? msg.item : -1,
        kind: msg.kind,
        app: isAppId(msg.app) ? msg.app : "",
        path: text(msg.path),
        url: text(msg.url),
        page: Number.isInteger(msg.page) && msg.page > 0 ? msg.page : 0,
        safe: msg.safe === true
    };
    if (!isDevice(out.device) || itemKinds.indexOf(out.kind) < 0)
        return null;
    if (out.kind === "app" ? out.app === "" : out.kind === "url" ? !/^https?:\/\/[^\s]+$/.test(out.url) : !out.path.startsWith("/"))
        return null;
    return out;
}

// One line -> {type: "state", devices, callers} | {type: "people", seq, people: [{name, number, phone}]} | {type: "contacts", seq, phones, people: [{name, number, device, phone}]} | {type: "ongoing", msg} (the raw object, for Ongoing.js parse) | {type: "ongoing-end", id}
// | {type: "answer", seq, error} | {type: "windows", id} (what is open here is asked for) | {type: "session", device, id, desktops}
// | {type: "open", opening}, or null.
function parse(line) {
    if (typeof line !== "string" || line.length > limits.line)
        return null;
    let msg = null;
    try {
        msg = JSON.parse(line);
    } catch (e) {
        return null;
    }
    if (!msg || typeof msg !== "object")
        return null;
    switch (msg.type) {
    case "state":
        if (msg.v !== protocol || !Array.isArray(msg.devices))
            return null;
        return {type: "state", devices: ordered(msg.devices.slice(0, limits.devices).map(device).filter(d => d !== null && d.name !== "")), callers: callers(msg.callers)};
    case "ongoing":
        return {type: "ongoing", msg: msg};
    case "ongoing-end":
        return typeof msg.id === "string" && /^[0-9a-f]{16}$/.test(msg.id) ? {type: "ongoing-end", id: msg.id} : null;
    case "windows":
        return isExchange(msg.id) ? {type: "windows", id: msg.id} : null;
    case "session": {
        const desktops = sessionDesktops(msg.desktops);
        return desktops && isDevice(msg.device) && isExchange(msg.id) ? {type: "session", device: msg.device, id: msg.id, desktops: desktops} : null;
    }
    case "open": {
        const what = opening(msg);
        return what ? {type: "open", opening: what} : null;
    }
    case "people":
        return Number.isInteger(msg.seq) && msg.seq > 0 && Array.isArray(msg.people) ? {
            type: "people",
            seq: msg.seq,
            people: msg.people.slice(0, callees).filter(p => p && isPhone(p.phone) && isNumber(p.number)).map(p => ({name: Bridge.plainText(p.name, limits.name), number: p.number, phone: p.phone})).filter(p => p.name !== "")
        } : null;
    case "contacts":
        return Number.isInteger(msg.seq) && msg.seq > 0 && Number.isInteger(msg.phones) && Array.isArray(msg.people) ? {
            type: "contacts",
            seq: msg.seq,
            phones: msg.phones,
            people: msg.people.slice(0, callees).filter(p => p && (isDevice(p.device) || isPhone(p.device)) && isAddress(p.number)).map(p => ({name: Bridge.plainText(p.name, limits.name), number: p.number, device: p.device, phone: Bridge.plainText(p.phone, limits.name)})).filter(p => p.name !== ""),
            more: msg.more === true
        } : null;
    case "answer":
        return Number.isInteger(msg.seq) && msg.seq > 0 ? {type: "answer", seq: msg.seq, error: typeof msg.error === "string" ? msg.error : "failed"} : null;
    }
    return null;
}

// The connected ones first, then by name.
function ordered(devices) {
    return devices.slice().sort((a, b) => Number(b.reachable) - Number(a.reachable) || a.name.localeCompare(b.name) || (a.id < b.id ? -1 : 1));
}

function can(device, ability) {
    return !!device && device.reachable && device.can.indexOf(ability) >= 0;
}

// Which devices are connected, for one line of words: {count, name (when it is one)}.
function summary(devices) {
    const here = devices.filter(d => d.reachable);
    return {count: here.length, name: here.length === 1 ? here[0].name : ""};
}

// ---- lines to the service, "" when an argument is not valid ----

function line(type, fields) {
    return JSON.stringify(Object.assign({type: type}, fields || {})) + "\n";
}

function helloLine() {
    return line("hello", {v: protocol});
}

// `type`: ring, send-clipboard, choose-files, ask-session; continue with {window}, take with {id, items}.
function deviceLine(type, id, seq, more) {
    return isDevice(id) ? line(type, Object.assign({device: id, seq: seq}, more || {})) : "";
}

function callLine(phone, number, seq) {
    return isPhone(phone) && isNumber(number) ? line("call", {phone: phone, number: number, seq: seq}) : "";
}

// A message to one person, by the phone `device`.
function writeLine(device, number, text, seq) {
    return (isDevice(device) || isPhone(device)) && isAddress(number) && typeof text === "string" && text.trim() !== "" ? line("write", {device: device, number: number, text: text, seq: seq}) : "";
}
