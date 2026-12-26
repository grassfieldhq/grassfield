.pragma library

// Pure logic of the system sections (Wi-Fi, Bluetooth, Sound, Displays): parsers of the backends' answers, the actions as
// the Backend takes them. No I/O here (Displays' helpers are Displays.js).
//   Wi-Fi and Bluetooth: NetworkManager and BlueZ over D-Bus (src/systembus.h); the Backend answers with a JSON state
//   (Backend.busQuery) and takes actions as {op: ...} maps (Backend.busAct).
//   Sound: `wpctl` (PipeWire and WirePlumber have no D-Bus interface): its read-only query and its action programs must stay
//   in step with apps/settings/src/systemguard.cpp: tests/shell/settings_system_guard.sh runs every QUERY entry through the real
//   guard and fails if one is refused. wpctl runs in the C locale (Backend forces LC_ALL=C): the parser reads the English output.

// Two names as a person looks for them: the language's own order, accents and case beside their letter ("Écouteurs" under E).
function byName(a, b) {
    return a.toLowerCase().localeCompare(b.toLowerCase());
}

// ---- Read-only queries ---------------------------------------------------------------------------------------------

// The command-line queries of the system sections (the Sound page: the devices, then their PipeWire node names for the Type
// column); Wi-Fi and Bluetooth are read over D-Bus (SystemService.queryBus).
var QUERY = {
    audio: ["wpctl", "status"],
    audioNames: ["wpctl", "status", "-n"],
    // The level of one app that plays (streamQuery): its node's number is added.
    audioStream: ["wpctl", "get-volume"],
    // The output a processing one (a speaker tuning, EasyEffects) feeds: where the loudness is (Omarchy's own tool; S1-22).
    audioFed: ["omarchy-audio-output-sink"]
};

function validUuid(s) {
    return typeof s === "string" && /^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$/.test(s);
}

// ---- Stable-id models ----------------------------------------------------------------------------------------------

// Make a ListModel hold exactly `items` (plain objects with scalar fields, in order), keyed by the field `keyName`:
// rows of keys that vanished are removed, new keys are inserted, kept rows are moved only when the order changed and
// updated only in the fields that differ. A kept row is never rebuilt, so its delegate keeps focus and selection.
function syncModel(model, items, keyName) {
    const wanted = {};
    for (const it of items)
        wanted[it[keyName]] = true;
    for (let i = model.count - 1; i >= 0; i--) {
        if (!wanted[model.get(i)[keyName]])
            model.remove(i);
    }
    for (let i = 0; i < items.length; i++) {
        const it = items[i];
        if (i >= model.count) {
            model.append(it);
            continue;
        }
        if (model.get(i)[keyName] !== it[keyName]) {
            let j = -1;
            for (let k = i + 1; k < model.count; k++) {
                if (model.get(k)[keyName] === it[keyName]) {
                    j = k;
                    break;
                }
            }
            if (j < 0) {
                model.insert(i, it);
                continue;
            }
            model.move(j, i, 1);
        }
        const row = model.get(i);
        for (const p of Object.keys(it)) {
            if (row[p] !== it[p])
                model.setProperty(i, p, it[p]);
        }
    }
}

// ---- Wi-Fi (NetworkManager over D-Bus) -----------------------------------------------------------------------------

// Text of a hex string of UTF-8 bytes ("486F"): {text, valid}. Bad sequences become U+FFFD and valid is false; so is it
// for malformed hex. Never throws.
function hexToText(hex) {
    const h = String(hex).trim();
    if (h.length % 2 !== 0 || !/^[0-9A-Fa-f]*$/.test(h))
        return {text: "", valid: false};
    const b = [];
    for (let i = 0; i < h.length; i += 2)
        b.push(parseInt(h.substr(i, 2), 16));
    let text = "";
    let valid = true;
    let i = 0;
    while (i < b.length) {
        const c = b[i];
        if (c < 0x80) {
            text += String.fromCharCode(c);
            i++;
            continue;
        }
        let n = 0;
        let cp = 0;
        if (c >= 0xC2 && c <= 0xDF) {
            n = 1;
            cp = c & 0x1F;
        } else if (c >= 0xE0 && c <= 0xEF) {
            n = 2;
            cp = c & 0x0F;
        } else if (c >= 0xF0 && c <= 0xF4) {
            n = 3;
            cp = c & 0x07;
        }
        let ok = n > 0;
        for (let k = 1; ok && k <= n; k++) {
            if (i + k >= b.length || (b[i + k] & 0xC0) !== 0x80)
                ok = false;
            else
                cp = cp * 64 + (b[i + k] & 0x3F);
        }
        const min = n === 1 ? 0x80 : n === 2 ? 0x800 : 0x10000;
        if (!ok || cp < min || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) {
            text += "\uFFFD";
            valid = false;
            i++;
            continue;
        }
        text += String.fromCodePoint(cp);
        i += n + 1;
    }
    return {text: text, valid: valid};
}

// Uppercase hex of the UTF-8 bytes of a string ("Home" -> "486F6D65").
function textToHex(text) {
    const s = unescape(encodeURIComponent(String(text)));
    let out = "";
    for (let i = 0; i < s.length; i++)
        out += (s.charCodeAt(i) < 16 ? "0" : "") + s.charCodeAt(i).toString(16).toUpperCase();
    return out;
}

// Control characters of a network name replaced by U+FFFD, so that a crafted name shows as one line of text.
function printable(text) {
    return String(text).replace(/[\u0000-\u001f\u007f-\u009f\u2028\u2029]/g, "\uFFFD");
}

// NetworkManager's access point flags as the label nmcli printed (the old SECURITY column): "" for an open network, else
// "WPA3", "WPA2", "WPA1", "802.1X", "OWE" (Enhanced Open: no password), "WEP", joined by spaces. `flags` is the AP's Flags (bit 0: privacy), `wpa` and
// `rsn` its WpaFlags and RsnFlags (key management bits 0x100 PSK, 0x200 802.1X, 0x400 SAE, 0x800 OWE).
function wifiSecurity(flags, wpa, rsn) {
    const out = [];
    if (rsn & 0x400)
        out.push("WPA3");
    if (rsn & 0x100)
        out.push("WPA2");
    if (wpa & 0x100)
        out.push("WPA1");
    if ((rsn | wpa) & 0x200)
        out.push("802.1X");
    if (rsn & 0x800)
        out.push("OWE");
    // 0x1000: OWE transition, an open network that also has an Enhanced Open twin: no credentials, still open (as systembus.cpp).
    if (out.length === 0 && (wpa !== 0 || (rsn & ~0x1000) !== 0))
        out.push("WPA");
    if (out.length === 0 && (flags & 1) && rsn === 0 && wpa === 0)
        out.push("WEP");
    return out.join(" ");
}

// The `wifi.state` JSON of the Backend (src/systembus.h wifiState): {radio, device: {name, connected} | null, networks,
// profiles: {SSID hex: UUID of the first saved profile with that SSID}, signIn (a captive portal)}; null when the text is not that. `networks` are the
// visible networks, one per SSID and security (the strongest access point; the connected one wins), connected first, then by
// signal, as flat objects with the stable id `key` (SSID bytes + security): {key, hex, ssid, label, strength (0-100),
// security, secured, enterprise, active, valid (the name can be passed on as it is)}. Hidden networks (empty SSID) are skipped.
function parseWifiState(text) {
    let j;
    try {
        j = JSON.parse(String(text));
    } catch (e) {
        return null;
    }
    if (j === null || typeof j !== "object" || typeof j.radio !== "boolean" || !Array.isArray(j.aps) || !Array.isArray(j.profiles))
        return null;
    const best = {};
    for (const ap of j.aps) {
        if (ap === null || typeof ap !== "object" || typeof ap.hex !== "string" || ap.hex.trim() === "")
            continue;
        const name = hexToText(ap.hex);
        if (name.text === "")
            continue;
        const security = wifiSecurity(ap.flags | 0, ap.wpa | 0, ap.rsn | 0);
        const hex = ap.hex.trim().toUpperCase();
        const net = {
            key: hex + "|" + security,
            hex: hex,
            ssid: name.text,
            label: printable(name.text),
            strength: Math.max(0, Math.min(100, ap.strength | 0)),
            security: security,
            secured: security !== "" && security !== "OWE", // Enhanced Open joins without a password, like an open network
            enterprise: security.indexOf("802.1X") >= 0,
            active: ap.active === true,
            valid: name.valid && plainName(name.text)
        };
        const old = best[net.key];
        if (!old || (net.active && !old.active) || (net.active === old.active && net.strength > old.strength))
            best[net.key] = net;
    }
    const networks = Object.keys(best).map(k => best[k]);
    networks.sort((a, b) => (a.active === b.active ? b.strength - a.strength || (a.key < b.key ? -1 : 1) : a.active ? -1 : 1));
    const known = {};
    for (const p of j.profiles) {
        if (p !== null && typeof p === "object" && validUuid(p.uuid) && typeof p.hex === "string" && p.hex !== "") {
            const hex = p.hex.toUpperCase();
            if (known[hex] === undefined)
                known[hex] = p.uuid;
        }
    }
    const device = j.device !== null && typeof j.device === "object" && typeof j.device.name === "string" ? {name: j.device.name, connected: j.device.connected === true} : null;
    return {radio: j.radio, device: device, networks: networks, known: known, signIn: j.signIn === true};
}

// Signal glyph of the shell's icon set for a 0-100 strength.
function wifiGlyph(signal) {
    return signal >= 67 ? "wifi-3" : signal >= 34 ? "wifi-2" : "wifi-1";
}

// What a click on a network does; `known` maps the SSID hex of each saved profile to its UUID.
// "current" (already connected), "known" (saved profile with that SSID), "open" (no password), "password" (WPA/WPA3
// personal: the page asks for the passphrase), "account" (802.1X only: JoinNetworkSheet) or "unsupported"
// (WEP).
function wifiClickKind(net, known) {
    if (net.active)
        return "current";
    if (known[net.hex] !== undefined)
        return "known";
    if (!net.secured)
        return "open";
    return /WPA/.test(net.security) ? "password" : net.enterprise ? "account" : "unsupported";
}

// The two lists of the pane: Known Network (the networks in range with a saved profile, the current one first)
// and Other Networks (the rest, strongest first). `networks` as parseWifiState gives them.
function wifiSections(networks, known) {
    const out = {known: [], other: []};
    for (const n of networks)
        (n.active || known[n.hex] !== undefined ? out.known : out.other).push(n);
    return out;
}

// A WPA/WPA3 personal passphrase as NetworkManager takes it (src/systembus.cpp isPassphrase): 8 to 63 printable ASCII
// characters, or 64 hex digits.
function validPassphrase(psk) {
    return typeof psk === "string" && (/^[\x20-\x7E]{8,63}$/.test(psk) || /^[0-9A-Fa-f]{64}$/.test(psk));
}

// Wi-Fi band of a frequency in MHz ("2.4 GHz", "5 GHz", "6 GHz", the number in the language's format: "2,4 GHz" in French);
// "" when unknown. `locale` defaults to the UI's.
function wifiBand(mhz, locale) {
    const f = Number(mhz);
    const ghz = f >= 5925 ? 6 : f >= 4900 ? 5 : f >= 2400 ? 2.4 : 0;
    return ghz === 0 ? "" : qsTr("%1 GHz").arg((locale || Qt.locale()).toString(ghz, "f", Number.isInteger(ghz) ? 0 : 1));
}

// IPv4 subnet mask of a prefix length (24 -> "255.255.255.0"); "" when out of range.
function subnetMask(prefix) {
    const n = Number(prefix);
    if (!Number.isInteger(n) || n < 0 || n > 32)
        return "";
    const parts = [];
    for (let i = 0; i < 4; i++) {
        const bits = Math.max(0, Math.min(8, n - 8 * i));
        parts.push(256 - Math.pow(2, 8 - bits));
    }
    return parts.join(".");
}

// The `net.state` JSON of the Backend (src/systembus.h networkState): {devices, vpns} with only well-formed entries (strings
// where strings are due, lists of strings, the states the Backend gives); null when the text is not that.
function parseNetState(text) {
    let j;
    try {
        j = JSON.parse(String(text));
    } catch (e) {
        return null;
    }
    if (j === null || typeof j !== "object" || !Array.isArray(j.devices) || !Array.isArray(j.vpns))
        return null;
    const str = v => (typeof v === "string" ? printable(v) : "");
    const strs = v => (Array.isArray(v) ? v.filter(x => typeof x === "string" && x !== "").map(printable) : []);
    const states = ["connected", "connecting", "disconnected", "unavailable"];
    const devices = [];
    for (const d of j.devices) {
        if (d === null || typeof d !== "object" || (d.type !== "ethernet" && d.type !== "wifi") || typeof d.name !== "string" || d.name === "")
            continue;
        devices.push({
            name: printable(d.name), type: d.type, state: states.indexOf(d.state) >= 0 ? d.state : "unavailable", mac: str(d.mac),
            connection: str(d.connection), uuid: validUuid(d.uuid) ? d.uuid : "", ip4: strs(d.ip4), router: str(d.router), dns: strs(d.dns),
            ip6: strs(d.ip6), router6: str(d.router6), bitrate: Number(d.bitrate) > 0 ? Number(d.bitrate) : 0,
            frequency: Number(d.frequency) > 0 ? Number(d.frequency) : 0, ssid: typeof d.ssid === "string" ? hexToText(d.ssid).text : "",
            speed: Number(d.speed) > 0 ? Number(d.speed) : 0, own: ownAddresses(d.own)
        });
    }
    const vpns = [];
    for (const v of j.vpns) {
        if (v !== null && typeof v === "object" && validUuid(v.uuid) && typeof v.name === "string")
            vpns.push({uuid: v.uuid, name: printable(v.name !== "" ? v.name : v.uuid), kind: v.kind === "wireguard" ? "wireguard" : "vpn",
                       account: v.account === true, user: str(v.user),
                       state: states.indexOf(v.state) >= 0 ? v.state : "disconnected"});
    }
    vpns.sort((a, b) => byName(a.name, b.name));
    const fw = j.firewall !== null && typeof j.firewall === "object" ? j.firewall : {};
    const firewall = fw.name === "ufw" || fw.name === "firewalld" ? fw.name : "";
    return {devices: devices, vpns: vpns, firewall: {name: firewall, active: firewall !== "" && fw.active === true}};
}

// What the person chose for a connection (`net.state` "own"): {manual, address, prefix, router, dns}, as the network gives them when
// it says nothing.
function ownAddresses(own) {
    const o = own !== null && typeof own === "object" ? own : {};
    const manual = o.manual === true && validIp4(o.address) && Number.isInteger(o.prefix) && o.prefix > 0 && o.prefix <= 32;
    return {manual: manual, address: manual ? o.address : "", prefix: manual ? o.prefix : 0, router: manual && validIp4(o.router) ? o.router : "",
        dns: Array.isArray(o.dns) ? o.dns.filter(d => validIp4(d) || validIp6(d)) : []};
}

function validIp4(s) {
    return typeof s === "string" && /^(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(\.(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}$/.test(s);
}

// An IPv6 address without a zone; the Backend asks the system once more (inet_pton).
function validIp6(s) {
    if (typeof s !== "string" || !/^[0-9A-Fa-f:]{2,39}$/.test(s) || /:::/.test(s) || /^:[^:]/.test(s) || /[^:]:$/.test(s))
        return false;
    const halves = s.split("::");
    const words = s.split(":").filter(w => w !== "");
    return halves.length <= 2 && words.every(w => w.length <= 4) && (halves.length === 2 ? words.length <= 7 : words.length === 8);
}

// A subnet mask as it is written, "255.255.255.0", "24" or "/24": its prefix length, 0 for anything else.
function maskPrefix(text) {
    const t = String(text).trim().replace(/^\//, "");
    if (/^\d{1,2}$/.test(t))
        return Number(t) >= 1 && Number(t) <= 32 ? Number(t) : 0;
    for (let n = 1; n <= 32; n++) {
        if (subnetMask(n) === t)
            return n;
    }
    return 0;
}

// Network > a connection > Change…: the form as the connection has it. What the network gave fills the fields, so "Fixed" starts from an
// address that works.
function networkForm(device) {
    const own = device.own;
    const now = device.ip4.length > 0 ? device.ip4[0].split("/") : ["", ""];
    return {manual: own.manual, address: own.manual ? own.address : now[0], mask: subnetMask(own.manual ? own.prefix : now[1]),
        router: own.manual ? own.router : device.router, ownDns: own.dns.length > 0, dns: (own.dns.length > 0 ? own.dns : device.dns).join(", ")};
}

// The form's request: {op, problem}. `problem` names the first field to correct ("address", "mask", "router", "dns", "noDns": a fixed
// address gets no DNS server from the network), "" when op is ready.
function networkConfigure(uuid, form) {
    const no = problem => ({op: null, problem: problem});
    const address = form.address.trim(), router = form.router.trim();
    const prefix = maskPrefix(form.mask);
    const dns = form.manual || form.ownDns ? form.dns.split(/[\s,;]+/).filter(d => d !== "") : [];
    if (form.manual && !validIp4(address))
        return no("address");
    if (form.manual && prefix === 0)
        return no("mask");
    if (form.manual && router !== "" && !validIp4(router))
        return no("router");
    if ((form.manual || form.ownDns) && dns.length === 0)
        return no("noDns");
    if (dns.length > 4 || !dns.every(d => validIp4(d) || validIp6(d)))
        return no("dns");
    if (!validUuid(uuid))
        return no("connection");
    return {op: {op: "net.configure", uuid: uuid, manual: form.manual, address: form.manual ? address : "", prefix: form.manual ? prefix : 0,
        router: form.manual ? router : "", dns: dns}, problem: ""};
}

// The request that puts back what the connection had.
function networkRestore(device) {
    const o = device.own;
    return validUuid(device.uuid) ? {op: "net.configure", uuid: device.uuid, manual: o.manual, address: o.address, prefix: o.prefix, router: o.router, dns: o.dns} : null;
}

// Network > Proxy: `gsettings list-recursively org.gnome.system.proxy`, one "schema key value" per line: {mode ("none" | "auto" |
// "manual"), host, port, script, exceptions}; null when the text has no mode.
function parseProxy(text) {
    const values = {};
    for (const line of String(text).split("\n")) {
        const m = /^org\.gnome\.system\.proxy(\.[a-z]+)? ([a-z-]+) (.*)$/.exec(line);
        if (m)
            values[(m[1] || "") + "/" + m[2]] = m[3].trim();
    }
    const str = v => (/^'[^']*'$/.test(v || "") ? v.slice(1, -1) : "");
    const mode = str(values["/mode"]);
    if (["none", "auto", "manual"].indexOf(mode) < 0)
        return null;
    const list = [];
    for (const m of (values["/ignore-hosts"] || "").match(/'[^']*'/g) || [])
        list.push(m.slice(1, -1));
    const port = Number(values[".http/port"]);
    return {mode: mode, host: str(values[".http/host"]), port: port >= 1 && port <= 65535 ? port : 0, script: str(values["/autoconfig-url"]), exceptions: list};
}

// The proxy form's request: {proxy, problem} ("host", "port", "script", "exceptions" or "").
function proxyRequest(form) {
    const host = form.host.trim().replace(/^https?:\/\//, "").replace(/\/+$/, "");
    const exceptions = form.exceptions.split(/[\s,;]+/).filter(e => e !== "");
    const port = /^\d{1,5}$/.test(form.port.trim()) ? Number(form.port.trim()) : 0;
    const script = form.script.trim();
    const no = problem => ({proxy: null, problem: problem});
    if (form.mode === "manual" && !/^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)*$/.test(host))
        return no("host");
    if (form.mode === "manual" && (port < 1 || port > 65535))
        return no("port");
    if (form.mode === "auto" && !/^https?:\/\/[A-Za-z0-9.-]+(:\d{1,5})?(\/[^\s'"\\$`]*)?$/.test(script))
        return no("script");
    if (form.mode === "manual" && !exceptions.every(e => /^(\*?\.)?[A-Za-z0-9][A-Za-z0-9.-]*(\/\d{1,2})?$|^[0-9A-Fa-f:]{2,39}(\/\d{1,3})?$/.test(e)))
        return no("exceptions");
    return {proxy: {mode: form.mode, host: form.mode === "manual" ? host : "", port: form.mode === "manual" ? port : 0, script: form.mode === "auto" ? script : "",
        exceptions: form.mode === "manual" ? exceptions : []}, problem: ""};
}

// ufw's own switch: ENABLED= of /etc/ufw/ufw.conf (yes or no; ufw.service is active either way). null when the file says neither.
function ufwEnabled(text) {
    const m = /^[ \t]*ENABLED[ \t]*=[ \t]*"?(yes|no)"?[ \t]*$/m.exec(String(text));
    return m ? m[1] === "yes" : null;
}

// The services of the Network pane, from parseNetState and the Wi-Fi radio (true, false or null): one per device,
// {id, kind ("wifi" | "ethernet"), name, status ("connected", "connecting", "notConnected", "unplugged", "off"), device}.
// Connected ones (and connecting) first, in device order: `active`; the rest: `other`. Several Ethernet devices are numbered.
function networkServices(state, radio) {
    const out = {active: [], other: []};
    if (!state)
        return out;
    let ethernet = 0;
    const count = state.devices.filter(d => d.type === "ethernet").length;
    for (const d of state.devices) {
        const wifi = d.type === "wifi";
        if (!wifi)
            ethernet++;
        let status = d.state === "connected" ? "connected" : d.state === "connecting" ? "connecting" : "notConnected";
        if (d.state === "unavailable")
            status = wifi ? "off" : "unplugged";
        if (wifi && radio === false)
            status = "off";
        const service = {id: d.name, kind: wifi ? "wifi" : "ethernet", number: wifi || count < 2 ? 0 : ethernet, status: status, device: d};
        (status === "connected" || status === "connecting" ? out.active : out.other).push(service);
    }
    return out;
}

// ---- Bluetooth (BlueZ over D-Bus) ----------------------------------------------------------------------------------

// The `bt.state` JSON of the Backend (src/systembus.h bluetoothState): {present, powered, discovering, alias, devices: [{mac,
// name, connected, icon, battery}] with the paired devices connected first, then by name, nearby: [{mac, name, icon, rssi}]
// strongest first}; null when the text is not that.
function parseBtState(text) {
    let j;
    try {
        j = JSON.parse(String(text));
    } catch (e) {
        return null;
    }
    if (j === null || typeof j !== "object" || typeof j.present !== "boolean" || typeof j.powered !== "boolean" || !Array.isArray(j.devices))
        return null;
    const mac = d => d !== null && typeof d === "object" && typeof d.mac === "string" && /^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$/.test(d.mac);
    const nameOf = d => (typeof d.name === "string" && d.name.trim() !== "" ? printable(d.name.trim()) : d.mac.toUpperCase());
    const icon = d => (typeof d.icon === "string" ? d.icon : "");
    const list = [];
    for (const d of j.devices) {
        if (mac(d))
            list.push({mac: d.mac.toUpperCase(), name: nameOf(d), connected: d.connected === true, icon: icon(d),
                       battery: Number.isInteger(d.battery) && d.battery >= 0 && d.battery <= 100 ? d.battery : -1});
    }
    list.sort((a, b) => (a.connected === b.connected ? byName(a.name, b.name) : a.connected ? -1 : 1));
    const nearby = [];
    for (const d of Array.isArray(j.nearby) ? j.nearby : []) {
        if (mac(d) && typeof d.name === "string" && d.name.trim() !== "")
            nearby.push({mac: d.mac.toUpperCase(), name: nameOf(d), icon: icon(d), rssi: Number.isInteger(d.rssi) ? d.rssi : -127});
    }
    nearby.sort((a, b) => b.rssi - a.rssi || byName(a.name, b.name));
    return {present: j.present, powered: j.present && j.powered, discovering: j.discovering === true, discoverable: j.discoverable === true, alias: typeof j.alias === "string" ? printable(j.alias) : "",
            devices: list, nearby: nearby};
}

// The glyph of a Bluetooth device from BlueZ's Icon (a freedesktop icon name).
function btGlyph(icon) {
    const i = String(icon);
    if (/^audio-(headphones|headset)/.test(i) || i === "audio-card")
        return "headphones";
    if (i === "input-keyboard")
        return "keyboard";
    if (i === "input-mouse" || i === "input-tablet")
        return "mouse";
    if (i === "phone")
        return "phone";
    if (i === "computer")
        return "laptop";
    return "bluetooth";
}

// ---- wpctl -------------------------------------------------------------------------------------------------------

// The apps that play or have just played, from the Audio block's Streams of `wpctl status`: [{id, name}], in its order, at most
// MAX_STREAMS. A stream that only listens (its ports are inputs) is none of them. Their levels are asked one by one (streamQuery).
const MAX_STREAMS = 12;
function parseStreams(text) {
    const out = [];
    let block = "";
    let section = "";
    let stream = null;
    for (const raw of String(text).split("\n")) {
        const line = raw.replace(/[│├└─]/g, " ").trim();
        if (/^(Audio|Video|Settings)$/.test(line)) {
            block = line;
            section = "";
        } else if (/^[A-Za-z ]+:$/.test(line)) {
            section = line.slice(0, -1);
        } else if (block === "Audio" && section === "Streams") {
            const m = /^(\d+)\.\s+(.+)$/.exec(line);
            if (!m)
                continue;
            const port = /^(output|input|monitor|playback|capture)_\S+(?:\s+([<>])|\s*$)/.exec(m[2]);
            if (!port) {
                stream = {id: parseInt(m[1], 10), name: m[2].trim()};
            } else if (stream !== null && port[1] === "output" && out.length < MAX_STREAMS) {
                out.push(stream);
                stream = null;
            }
        }
    }
    return out;
}

function streamQuery(id) {
    return validId(id) ? QUERY.audioStream.concat([String(id)]) : null;
}

// "Volume: 0.40 [MUTED]" -> {volume, muted}, or null.
function streamVolume(text) {
    const m = /^Volume:\s*([0-9]+(?:\.[0-9]+)?)(\s+\[MUTED\])?\s*$/.exec(String(text).trim());
    return m ? {volume: parseFloat(m[1]), muted: m[2] !== undefined} : null;
}

// One row an app: [{name, ids, volume (the loudest of its streams), muted (all of them)}]; `levels`: id -> streamVolume's answer. A stream
// whose level is not known yet is left out.
function appRows(streams, levels) {
    const rows = [];
    for (const s of streams) {
        const l = levels[s.id];
        if (!l)
            continue;
        const r = rows.find(x => x.name === s.name);
        if (!r) {
            rows.push({name: s.name, ids: [s.id], volume: l.volume, muted: l.muted});
        } else {
            r.ids.push(s.id);
            r.volume = Math.max(r.volume, l.volume);
            r.muted = r.muted && l.muted;
        }
    }
    return rows;
}

// `wpctl status`: {sinks, sources}, each [{id, name, isDefault, volume (0-1.5), muted}]. Only the Sinks and Sources
// sections of the Audio block carry volumes; other sections (devices, streams, video) are ignored.
function parseAudio(text) {
    const out = {sinks: [], sources: []};
    let section = "";
    for (const raw of String(text).split("\n")) {
        const line = raw.replace(/[│├└─]/g, " ").trim();
        const head = /^([A-Za-z ]+):$/.exec(line);
        if (head) {
            section = head[1];
            continue;
        }
        if (/^[A-Za-z]+$/.test(line)) {
            section = line; // "Audio", "Video", "Settings"
            continue;
        }
        if (section !== "Sinks" && section !== "Sources")
            continue;
        const m = /^(\*)?\s*(\d+)\.\s+(.*?)\s+\[vol:\s*([0-9.]+)(\s+MUTED)?\]$/.exec(line);
        if (!m)
            continue;
        const dev = {id: parseInt(m[2], 10), name: m[3], isDefault: m[1] === "*", volume: parseFloat(m[4]), muted: m[5] !== undefined};
        (section === "Sinks" ? out.sinks : out.sources).push(dev);
    }
    return out;
}

// The kind of an audio device from its PipeWire node name (`wpctl status -n`; ALSA and BlueZ name their nodes
// alsa_output.<bus>-<path>.<profile> and bluez_output.<address>.<n>): builtin, usb, bluetooth, hdmi, digital, network or virtual.
function audioKind(nodeName) {
    const n = String(nodeName);
    if (/^bluez_(output|input)\./.test(n))
        return "bluetooth";
    if (/^(raop_sink|roc_sink|roc_source|tunnel)[._]/.test(n))
        return "network";
    if (!/^alsa_(output|input)\./.test(n))
        return "virtual";
    if (/^alsa_(output|input)\.usb-/.test(n))
        return "usb";
    if (/\.(hdmi|dp)-/.test(n))
        return "hdmi";
    if (/\.iec958-/.test(n))
        return "digital";
    return "builtin";
}

// id -> kind for every sink and source of `wpctl status -n`.
function audioKinds(text) {
    const a = parseAudio(text);
    const kinds = {};
    for (const d of a.sinks.concat(a.sources))
        kinds[d.id] = audioKind(d.name);
    return kinds;
}

// id -> PipeWire node name for every output of `wpctl status -n` (Sound Effects' "Play sound effects through", ADR-0047).
function audioNodeNames(text) {
    const names = {};
    for (const d of parseAudio(text).sinks)
        names[d.id] = d.name;
    return names;
}

// The output whose volume is what one hears while `output` is the selected one: itself, or for a processing output the device
// `fed` (audioFed's answer, a node name; `names`: node id -> node name) names, when it is in the list.
function levelOutput(output, sinks, names, fed) {
    if (!output || audioKind(names[output.id] ?? "alsa_output.") !== "virtual")
        return output;
    const node = String(fed).trim();
    return sinks.find(d => names[d.id] !== undefined && names[d.id] === node) ?? output;
}

function defaultOf(list) {
    for (const d of list) {
        if (d.isDefault)
            return d;
    }
    return null;
}

// Volume as a whole percent for display.
function percent(volume) {
    return Math.round(volume * 100);
}

// Output glyph of the shell's icon set for a volume and mute state.
function volumeGlyph(volume, muted) {
    return muted || volume <= 0 ? "volume-mute" : volume < 0.34 ? "volume-1" : volume < 0.67 ? "volume-2" : "volume-3";
}

// ---- Actions (wpctl argument vectors and D-Bus action maps; null for anything invalid, so a bad value never reaches a process) ----

function plainName(s) {
    return typeof s === "string" && s !== "" && s.length <= 255 && s[0] !== "-" && !/[\x00-\x1f]/.test(s);
}

// Wi-Fi and Bluetooth actions are maps the Backend takes (Backend.busAct, validated again in src/systembus.cpp).
function wifiRadio(on) {
    return {op: "wifi.radio", on: on === true};
}

function wifiConnectKnown(uuid) {
    return validUuid(uuid) ? {op: "wifi.connectKnown", uuid: uuid} : null;
}

// An open network by its (clean, at most 32 bytes) name.
function wifiConnectOpen(ssid) {
    if (!plainName(ssid) || ssid.indexOf("\uFFFD") >= 0)
        return null;
    const hex = textToHex(ssid);
    return hex.length <= 64 ? {op: "wifi.connectOpen", hex: hex} : null;
}

// A WPA/WPA3 personal network by its (clean, at most 32 bytes) name, with its passphrase.
function wifiConnectSecure(ssid, psk) {
    if (!plainName(ssid) || ssid.indexOf("\uFFFD") >= 0 || !validPassphrase(psk))
        return null;
    const hex = textToHex(ssid);
    return hex.length <= 64 ? {op: "wifi.connectSecure", hex: hex, psk: psk} : null;
}

// The path of a file:// URL a file chooser gives, "" for anything else.
function localPath(url) {
    const s = String(url);
    if (s.indexOf("file://") !== 0)
        return "";
    try {
        return decodeURIComponent(s.substring(7));
    } catch (e) {
        return "";
    }
}

// A network whose name was typed (hidden), or one that asks for an account (802.1X): JoinNetworkSheet's form as the request the
// Backend takes (src/systembus.cpp validJoinOther), null while something is missing or wrong. A name may start with "-" here: no
// command line ever sees it.
function wifiJoinOther(form) {
    const name = String(form.ssid || "");
    if (name === "" || /[\u0000-\u001f\u007f\uFFFD]/.test(name))
        return null;
    const hex = textToHex(name);
    if (hex.length > 64)
        return null;
    const spec = {op: "wifi.joinOther", hex: hex, hidden: form.hidden === true, security: form.security};
    const line = (v, min, max) => typeof v === "string" && v.length >= min && v.length <= max && !/[\u0000-\u001f\u007f-\u009f]/.test(v);
    switch (form.security) {
    case "none":
        return spec;
    case "personal":
        return validPassphrase(form.psk) ? Object.assign(spec, {psk: form.psk}) : null;
    case "enterprise":
        break;
    default:
        return null;
    }
    const domain = form.check === "none" ? "" : String(form.domain || "");
    const certificate = form.check === "file" ? String(form.certificate || "") : "";
    if (!line(form.identity, 1, 253) || !line(form.password, 1, 256) || !line(form.anonymous || "", 0, 253))
        return null;
    if (domain !== "" && (domain.length > 253 || !/^([A-Za-z0-9-]{1,63}\.)*[A-Za-z0-9-]{1,63}$/.test(domain)))
        return null;
    if ((form.check === "system" && domain === "") || (form.check === "file" && certificate[0] !== "/") || ["system", "file", "none"].indexOf(form.check) < 0
        || ["peap-mschapv2", "ttls-pap", "ttls-mschapv2"].indexOf(form.method) < 0)
        return null;
    return Object.assign(spec, {method: form.method, identity: form.identity, anonymous: form.anonymous || "", password: form.password,
        check: form.check, domain: domain, certificate: certificate});
}

// Forget This Network: the saved profile with that UUID.
function wifiForget(uuid) {
    return validUuid(uuid) ? {op: "wifi.forget", uuid: uuid} : null;
}

// A VPN or WireGuard profile switched on or off.
function vpnConnect(uuid, on) {
    return validUuid(uuid) ? {op: "vpn.connect", uuid: uuid, on: on === true} : null;
}

function vpnRename(uuid, name, imported) {
    const n = printable(String(name)).trim().slice(0, 64);
    return validUuid(uuid) && n !== "" ? {op: "vpn.rename", uuid: uuid, name: n, imported: imported === true} : null;
}

function vpnRemove(uuid) {
    return validUuid(uuid) ? {op: "vpn.remove", uuid: uuid} : null;
}

function vpnAccount(uuid, user, password) {
    return validUuid(uuid) && user !== "" && password !== "" ? {op: "vpn.account", uuid: uuid, user: user, password: password} : null;
}

// ---- Share the Connection (Sharing) -------------------------------------------------------------------------------------------

// `hotspot.state` (systembus.h), null when it is not that.
function parseHotspot(text) {
    let j;
    try {
        j = JSON.parse(String(text));
    } catch (e) {
        return null;
    }
    if (j === null || typeof j !== "object" || typeof j.available !== "boolean" || typeof j.state !== "string")
        return null;
    const s = v => typeof v === "string" ? v : "";
    return {available: j.available, iface: s(j.interface), made: s(j.uuid) !== "", name: s(j.ssid), state: j.state, source: s(j.source?.name), sourceType: s(j.source?.type), out: s(j.source?.interface),
        sameCard: j.sameCard === true, ufw: j.firewall?.name === "ufw" && j.firewall?.active === true};
}

// A network's name in UTF-8 takes 1 to 32 bytes; a WPA2 password 8 to 63 characters any keyboard has.
function hotspotNameOk(name) {
    const hex = textToHex(name);
    return name.trim() !== "" && hex !== "" && hex.length <= 64;
}

function hotspotPasswordOk(password) {
    return /^[\x20-\x7e]{8,63}$/.test(password);
}

function hotspotSet(name, password, on) {
    return hotspotNameOk(name) && hotspotPasswordOk(password) ? {op: "hotspot.set", hex: textToHex(name), psk: password, on: on === true} : null;
}

function hotspotOn(on) {
    return {op: "hotspot.on", on: on === true};
}

// `iw dev <interface> station dump`: how many devices are joined; its argument vector, null for a name that is none.
function stationCount(text) {
    return String(text).split("\n").filter(l => /^Station [0-9a-f:]{17} /i.test(l)).length;
}

function stationQuery(iface) {
    return /^[A-Za-z0-9_][A-Za-z0-9_.-]{0,14}$/.test(iface) ? ["iw", "dev", iface, "station", "dump"] : null;
}

// Disconnect the Wi-Fi device (the Backend takes the first Wi-Fi device; `device` is the one the page knows, a valid name).
function wifiDisconnect(device) {
    return typeof device === "string" && /^[A-Za-z0-9_][A-Za-z0-9_.-]{0,14}$/.test(device) ? {op: "wifi.disconnect"} : null;
}

function wifiScan() {
    return {op: "wifi.scan"};
}

function btPower(on) {
    return {op: "bt.power", on: on === true};
}

function btDiscover(on) {
    return {op: "bt.discover", on: on === true};
}

function btVisible(on) {
    return {op: "bt.visible", on: on === true};
}

function btPair(mac) {
    return typeof mac === "string" && /^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$/.test(mac) ? {op: "bt.pair", mac: mac.toUpperCase()} : null;
}

function btForget(mac) {
    return typeof mac === "string" && /^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$/.test(mac) ? {op: "bt.forget", mac: mac.toUpperCase()} : null;
}

function btConnect(mac, connect) {
    return typeof mac === "string" && /^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$/.test(mac) ? {op: "bt.connect", mac: mac.toUpperCase(), connect: connect === true} : null;
}

function validId(id) {
    return Number.isInteger(id) && id >= 0 && id < 1000000000;
}

function setDefaultDevice(id) {
    return validId(id) ? ["wpctl", "set-default", String(id)] : null;
}

// `max`: 1, or VOLUME_ABOVE_100 for an output while "Allow more than 100%" is on.
const VOLUME_ABOVE_100 = 1.5;
function setVolume(id, volume, max) {
    if (!validId(id) || typeof volume !== "number" || isNaN(volume))
        return null;
    return ["wpctl", "set-volume", String(id), Math.max(0, Math.min(max === VOLUME_ABOVE_100 ? max : 1, volume)).toFixed(2)];
}

function setMute(id, muted) {
    return validId(id) ? ["wpctl", "set-mute", String(id), muted ? "1" : "0"] : null;
}

// Displays > Brightness: the shell's own command (Brightness.qml), one backlight and a whole percentage, never below 1 %: at 0 some
// panels go black (docs/specs/osd.md O6).
function setBrightness(device, level) {
    if (typeof device !== "string" || !/^[A-Za-z0-9_.:][A-Za-z0-9_.:-]{0,63}$/.test(device) || typeof level !== "number" || isNaN(level))
        return null;
    return ["brightnessctl", "-q", "-d", device, "set", Math.max(1, Math.round(Math.min(1, level) * 100)) + "%"];
}

// Displays > Brightness of an external display (ADR-0045 OC-4): Omarchy's DDC/CI command, as the shell runs it
// (shell/services/BrightnessLogic.js). `output` is a Hyprland connector name ("DP-1", "HDMI-A-1": a letter, letters and
// hyphens, "-" and a number; systemguard.cpp isConnectorName takes the same rule).
function validConnector(output) {
    return typeof output === "string" && /^[A-Za-z][A-Za-z-]{0,23}-[0-9]{1,4}$/.test(output) && !/^(eDP|LVDS|DSI)-/.test(output);
}

// Both run bounded by coreutils' timeout, as the shell does (BrightnessLogic.BOUND): the command is a bash script whose ddcutil
// is a child, which the Backend's own time limit (a kill of the script alone) would leave on the bus while the slider's next
// write starts. timeout ends the command's whole process group (TERM after 12 s, KILL 2 s later), so a run is over within 14 s,
// before the Backend's wait: an action's 15 s (Backend.act), and DDC_WAIT_MS for the read (security review, LOW 3).
var DDC_BOUND = ["timeout", "-k", "2", "12"];
var DDC_WAIT_MS = 15000;

// Its level: the command with the connector alone prints it (0 to 100) and exits 0, or exits 1 when the display does not answer.
// Not a read-only query of the dev guard (systemguard.cpp): a dev session never asks the owner's displays, so it shows no slider.
function ddcBrightnessQuery(output) {
    return validConnector(output) ? DDC_BOUND.concat(["omarchy-brightness-display-ddc", output]) : null;
}

// Its answer: the level 0..1, or -1 when it is not one (the display did not answer).
function parseDdcLevel(text) {
    const t = typeof text === "string" ? text.trim() : "";
    if (!/^[0-9]{1,3}$/.test(t) || parseInt(t, 10) > 100)
        return -1;
    return parseInt(t, 10) / 100;
}

// Set it: a whole percentage (the command keeps it within 1..100).
function setDdcBrightness(output, level) {
    if (!validConnector(output) || typeof level !== "number" || isNaN(level))
        return null;
    return DDC_BOUND.concat(["omarchy-brightness-display-ddc", output, Math.round(Math.max(0, Math.min(1, level)) * 100) + "%"]);
}
