.pragma library

// Settings > Connect (ADR-0093; docs/specs/connect.md): what grassfield-connect-set and Grassfield's Connect service answer, read into
// plain values, and the actions the pane sends. Pure: no wording (qsTr stays in the QML), no process, no bus.

const SET = "/usr/lib/grassfield/grassfield-connect-set";

// The permissions the service knows (bridges/connect/src/Policy.cpp), in the order the device's sheet lists them: THERE is what may be
// done with the device from here, the others what it may do here.
const THERE = ["messages", "browse", "input"];
const PERMISSIONS = ["notifications", "calls", "files", "clipboard", "session", "media", "volume", "mirror", "control"].concat(THERE);
// Where a device whose pointer is this computer's stands.
const EDGES = ["left", "right", "above", "below"];
const PAIRINGS = ["none", "asked", "asking", "paired"];
const KINDS = ["phone", "tablet", "laptop", "desktop", "tv"];
const WAYS = ["open", "closed", "none", "other", "missing"];
// The longest list the pane draws (the service shows fewer).
const MAX_DEVICES = 64;

const QUERY = [SET];

// "on open" -> {on: true, way: "open"}; null for anything else.
function parseWay(text) {
    const m = /^(on|off) ([a-z]+)$/.exec(String(text ?? "").trim());
    return m && WAYS.indexOf(m[2]) >= 0 ? {on: m[1] === "on", way: m[2]} : null;
}

function turn(on) {
    return [SET, on === true ? "on" : "off"];
}

function text(value, longest) {
    return typeof value === "string" ? value.slice(0, longest) : "";
}

function validId(id) {
    return typeof id === "string" && /^[A-Za-z0-9_-]{32,38}$/.test(id);
}

function parseDevice(raw) {
    if (raw === null || typeof raw !== "object" || !validId(raw.id) || PAIRINGS.indexOf(raw.pairing) < 0)
        return null;
    const allowed = {};
    for (const p of PERMISSIONS)
        allowed[p] = raw.allowed !== null && typeof raw.allowed === "object" && raw.allowed[p] === true;
    const battery = Number.isInteger(raw.battery) && raw.battery >= 0 && raw.battery <= 100 ? raw.battery : -1;
    return {
        id: raw.id,
        name: text(raw.name, 128) || raw.id,
        kind: KINDS.indexOf(raw.kind) >= 0 ? raw.kind : "other",
        pairing: raw.pairing,
        reachable: raw.reachable === true,
        code: /^[0-9A-F]{8}$/.test(raw.code) ? raw.code : "",
        failure: raw.failure === "refused" || raw.failure === "timeout" ? raw.failure : "",
        battery: battery,
        charging: raw.charging === true && battery >= 0,
        lastSeen: Number.isFinite(raw.lastSeen) && raw.lastSeen > 0 ? raw.lastSeen : 0,
        canRing: raw.canRing === true,
        usable: Array.isArray(raw.usable) ? PERMISSIONS.filter(p => raw.usable.indexOf(p) >= 0) : [],
        allowed: allowed,
        edge: EDGES.indexOf(raw.edge) >= 0 ? raw.edge : ""
    };
}

// The switches of a device's sheet: [what it may do here, what this computer may do with it].
function switches(device) {
    const usable = device ? device.usable : [];
    return [usable.filter(p => THERE.indexOf(p) < 0), usable.filter(p => THERE.indexOf(p) >= 0)];
}

// A phone connected over Bluetooth that takes calls.
function validPhone(address) {
    return typeof address === "string" && /^([0-9A-F]{2}:){5}[0-9A-F]{2}$/.test(address);
}
function parsePhone(raw) {
    return raw !== null && typeof raw === "object" && validPhone(raw.address) ? {address: raw.address, name: text(raw.name, 64), calls: raw.calls === true} : null;
}

// A paired phone that can give its notifications over Bluetooth by itself, and its messages, and where each stands.
const ALERT_STATES = ["away", "waiting", "live"];
const TEXT_STATES = ["away", "waiting", "refused", "ready"];
function parseAlertPhone(raw) {
    return raw !== null && typeof raw === "object" && validPhone(raw.address) && ALERT_STATES.indexOf(raw.state) >= 0
        ? {address: raw.address, name: text(raw.name, 64), on: raw.on === true, state: raw.state,
            messages: raw.messages === true, messagesState: TEXT_STATES.indexOf(raw.messagesState) >= 0 ? raw.messagesState : "away"} : null;
}
// What a service of before lot C5 does not say is not offered.
function parseAlerts(raw) {
    const a = raw !== null && typeof raw === "object" ? raw : {};
    return {
        available: a.available === true,
        name: text(a.name, 64),
        inviting: a.inviting === true,
        phones: (Array.isArray(a.phones) ? a.phones : []).map(parseAlertPhone).filter(p => p !== null).slice(0, MAX_DEVICES)
    };
}

// The service's state: {running, engine, name, addresses, devices, phones, alerts}; null when it cannot be read.
function parseState(json) {
    let raw = null;
    try {
        raw = JSON.parse(json);
    } catch (e) {
        return null;
    }
    if (raw === null || typeof raw !== "object")
        return null;
    if (raw.running === false)
        return {running: false, engine: false, name: "", addresses: [], devices: [], phones: [], alerts: parseAlerts(null)};
    if (raw.version !== 1 || !Array.isArray(raw.devices))
        return null;
    return {
        running: true,
        engine: raw.engine === true,
        name: text(raw.name, 128),
        addresses: Array.isArray(raw.addresses) ? raw.addresses.filter(a => typeof a === "string" && a !== "").slice(0, 32).map(a => a.slice(0, 253)) : [],
        devices: raw.devices.map(parseDevice).filter(d => d !== null).slice(0, MAX_DEVICES),
        phones: (Array.isArray(raw.phones) ? raw.phones : []).map(parsePhone).filter(p => p !== null).slice(0, MAX_DEVICES),
        alerts: parseAlerts(raw.alerts ?? null)
    };
}

// The pane's rows, flat (System.syncModel): the paired devices, those in reach first, then by name; the others nearby, those
// that ask first. A paired device out of reach stays in its list; one that is not paired and out of reach is not nearby.
function byName(a, b) {
    return a.name.localeCompare(b.name) || (a.id < b.id ? -1 : 1);
}

function row(d) {
    return {device: d.id, name: d.name, kind: d.kind, pairing: d.pairing, reachable: d.reachable, battery: d.battery, charging: d.charging, lastSeen: d.lastSeen};
}

function paired(devices) {
    return devices.filter(d => d.pairing === "paired").sort((a, b) => Number(b.reachable) - Number(a.reachable) || byName(a, b)).map(row);
}

function nearby(devices) {
    return devices.filter(d => d.pairing !== "paired" && (d.reachable || d.pairing !== "none"))
        .sort((a, b) => Number(b.pairing === "asking") - Number(a.pairing === "asking") || byName(a, b)).map(row);
}

// The first device that asks to pair and was not shown yet (`offered`: ids), "" for none.
function asking(devices, offered) {
    const d = devices.find(x => x.pairing === "asking" && offered.indexOf(x.id) < 0);
    return d ? d.id : "";
}

// The devices whose question was pending in `before` (ids) and that are paired now: a pairing just made.
function justPaired(devices, before) {
    return devices.filter(d => d.pairing === "paired" && before.indexOf(d.id) >= 0);
}

// The devices with a question pending, from either side.
function pending(devices) {
    return devices.filter(d => d.pairing === "asked" || d.pairing === "asking").map(d => d.id);
}

// What a paired device has not: said in its sheet (R-6.14.6). Nothing while it is not known yet.
function missing(device) {
    // A computer has no calls, no text messages and no files it gives, and a session or a pointer only Grassfield shares: nothing they lack.
    const computer = device && (device.kind === "laptop" || device.kind === "desktop");
    const all = PERMISSIONS.filter(p => p !== "session" && p !== "input" && !(computer && ["calls", "messages", "browse"].indexOf(p) >= 0));
    return device && device.usable.length > 0 ? all.filter(p => device.usable.indexOf(p) < 0) : [];
}

function glyph(kind) {
    return kind === "laptop" ? "laptop" : kind === "desktop" ? "desktop" : kind === "tv" ? "display" : "phone";
}

// ---- actions (null for anything invalid; checked again in src/connectbus.cpp) ----

function pair(id) {
    return validId(id) ? {op: "connect.pair", id: id} : null;
}

function answer(id, yes) {
    return validId(id) ? {op: "connect.answer", id: id, on: yes === true} : null;
}

function unpair(id) {
    return validId(id) ? {op: "connect.unpair", id: id} : null;
}

function allow(id, permission, on) {
    return validId(id) && PERMISSIONS.indexOf(permission) >= 0 ? {op: "connect.allow", id: id, permission: permission, on: on === true} : null;
}

function edge(id, where) {
    return validId(id) && EDGES.indexOf(where) >= 0 ? {op: "connect.edge", id: id, edge: where} : null;
}

function calls(address, on) {
    return validPhone(address) ? {op: "connect.calls", address: address, on: on === true} : null;
}
function alerts(address, on) {
    return validPhone(address) ? {op: "connect.alerts", address: address, on: on === true} : null;
}
function texts(address, on) {
    return validPhone(address) ? {op: "connect.texts", address: address, on: on === true} : null;
}
// This computer shows itself to the phones around, while the sheet is open.
function invite(on) {
    return {op: "connect.invite", on: on === true};
}
function ring(id) {
    return validId(id) ? {op: "connect.ring", id: id} : null;
}

function refresh() {
    return {op: "connect.refresh"};
}

function address(value, add) {
    const a = String(value ?? "").trim();
    return a !== "" && a.length <= 253 && !/[\x00-\x20\x7f]/.test(a) ? {op: "connect.address", address: a, on: add === true} : null;
}
