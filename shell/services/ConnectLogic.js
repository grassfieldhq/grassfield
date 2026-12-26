.pragma library
.import "../platform/MenuBridge.js" as Bridge

// The shell's side of connect/1, grassfield-connect's socket (ADR-0093, docs/specs/connect.md). Pure functions, unit-tested by
// tests/unit/tst_connect.qml; shell/services/Connect.qml runs them. What a device says of itself went through the service; it is
// checked here again (the socket is a trust boundary too).

const protocol = "connect/1";
const limits = {
    line: 256 * 1024, // characters of one line
    devices: 32,
    name: 64
};
const kinds = ["phone", "tablet", "laptop", "desktop", "tv"];
// What can be asked of a device from here.
const abilities = ["ring", "clipboard", "files"];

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

// One line -> {type: "state", devices} | {type: "ongoing", msg} (the raw object, for Ongoing.js parse) | {type: "ongoing-end", id}
// | {type: "answer", seq, error}, or null.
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

// `type`: ring, send-clipboard, choose-files.
function deviceLine(type, id, seq) {
    return isDevice(id) ? line(type, {device: id, seq: seq}) : "";
}
