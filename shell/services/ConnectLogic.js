.pragma library
.import "../platform/MenuBridge.js" as Bridge

// The shell's side of connect/1, grassfield-connect's socket (ADR-0093, docs/specs/connect.md). Pure functions, unit-tested by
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
const itemKinds = ["app", "file", "folder", "url"];
const standings = ["here", "copy", "absent"];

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

function isExchange(id) {
    return typeof id === "string" && /^[0-9a-f]{16}$/.test(id);
}

function isAppId(id) {
    return typeof id === "string" && /^[A-Za-z0-9_][A-Za-z0-9_.@+-]{0,127}$/.test(id);
}

// What another computer has open: {name, items: [{app, name, title, kind, size, standing}]}; null when one item is not understood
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

// One line -> {type: "state", devices} | {type: "ongoing", msg} (the raw object, for Ongoing.js parse) | {type: "ongoing-end", id}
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
        return {type: "state", devices: ordered(msg.devices.slice(0, limits.devices).map(device).filter(d => d !== null && d.name !== ""))};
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
