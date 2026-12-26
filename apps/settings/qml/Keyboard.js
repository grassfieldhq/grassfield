.pragma library

// Settings > Keyboard: the Grassfield-owned keyboard.lua (ADR-0031 amendment), next to mouse-trackpad.lua, a Lua chunk returning
// plain values that config/hypr/grassfield/input.lua reads (and checks again) after Omarchy's keyboard defaults and before the
// user's own input.lua. It holds only what the user chose: without a key, the session's value stays. Also the xkb layouts of
// /usr/share/X11/xkb/rules/base.lst for Input Sources. Pure functions, unit-tested (tests/unit/tst_settingskeyboard.qml).

// The stops of the two sliders (8 for the rate, Off first, 6 for the delay, Long first). The session's 40 and 500 are stops, and Omarchy's 250.
var RATES = [0, 2, 5, 10, 15, 25, 40, 60];
var DELAYS = [1800, 1000, 600, 500, 400, 250];
// The session's values when keyboard.lua does not set them: Omarchy's rate, and Grassfield's delay (config/hypr/grassfield/omarchy.lua: Omarchy's
// 250 repeats a key held a quarter of a second, which a slow or shaking hand does; audit A8-23).
var SESSION_RATE = 40;
var SESSION_DELAY = 500;
// The longest delay Hyprland takes.
var MAX_DELAY = 2000;
var MAX_LAYOUTS = 4;

function nearestIndex(list, value) {
    let best = 0;
    for (let i = 1; i < list.length; i++) {
        if (Math.abs(list[i] - value) < Math.abs(list[best] - value))
            best = i;
    }
    return best;
}

function validLayout(s) {
    return typeof s === "string" && /^[a-z][a-z0-9_-]*$/.test(s) && s.length <= 16;
}

function validVariant(s) {
    return s === "" || (typeof s === "string" && /^[a-z0-9][a-z0-9_-]*$/.test(s) && s.length <= 32);
}

// Value of `key = <literal>` in the generated chunk, or undefined.
function field(text, key) {
    const m = new RegExp("^\\s*" + key + "\\s*=\\s*([^,\\n]+?)\\s*,?\\s*$", "m").exec(text);
    return m ? m[1] : undefined;
}

// Value of `key = "<text>"` in the generated chunk (a comma-separated list stays whole), or undefined.
function stringField(text, key) {
    const m = new RegExp("^\\s*" + key + "\\s*=\\s*\"([^\"\\n]*)\"\\s*,?\\s*$", "m").exec(text);
    return m ? m[1] : undefined;
}

// The choices the file holds ({rate, delay, desktopKeys: "control", superAlone: "off", windowsKeys: true, stickyKeys: true, sources: [{layout, variant}]}, each absent when the file does not set it), with the
// rules of input.lua: a rate 0-100, a delay 100-2000, 1 to 4 layouts with their variants.
function parse(text) {
    const out = {};
    if (typeof text !== "string")
        return out;
    const rate = field(text, "repeat_rate");
    if (rate !== undefined && /^\d{1,3}$/.test(rate) && Number(rate) <= 100)
        out.rate = Number(rate);
    const delay = field(text, "repeat_delay");
    if (delay !== undefined && /^\d{3,4}$/.test(delay) && Number(delay) >= 100 && Number(delay) <= MAX_DELAY)
        out.delay = Number(delay);
    if (stringField(text, "desktop_keys") === "control")
        out.desktopKeys = "control";
    if (stringField(text, "super_alone") === "off")
        out.superAlone = "off";
    if (field(text, "windows_keys") === "true")
        out.windowsKeys = true;
    if (field(text, "wins") === "true")
        out.wins = true;
    if (field(text, "sticky_keys") === "true")
        out.stickyKeys = true;
    const lay = stringField(text, "kb_layout");
    if (lay !== undefined) {
        const layouts = lay.split(",");
        const v = stringField(text, "kb_variant");
        // As input.lua: variants that do not fit (another count, a bad name) are dropped, the layouts stay.
        let variants = layouts.map(() => "");
        if (v !== undefined && v.split(",").length === layouts.length && v.split(",").every(validVariant))
            variants = v.split(",");
        if (layouts.length <= MAX_LAYOUTS && layouts.every(validLayout))
            out.sources = layouts.map((l, i) => ({layout: l, variant: variants[i]}));
    }
    return out;
}

// The file's text for the choices (only the keys they hold); "" when they hold none (the page then writes nothing new).
function serialize(choices) {
    const c = choices || {};
    const lines = [];
    if (Number.isInteger(c.rate) && c.rate >= 0 && c.rate <= 100)
        lines.push("  repeat_rate = " + c.rate + ",");
    if (Number.isInteger(c.delay) && c.delay >= 100 && c.delay <= MAX_DELAY)
        lines.push("  repeat_delay = " + c.delay + ",");
    if (c.desktopKeys === "control")
        lines.push("  desktop_keys = \"control\",");
    if (c.superAlone === "off")
        lines.push("  super_alone = \"off\",");
    if (c.windowsKeys === true)
        lines.push("  windows_keys = true,");
    // These choices come after the person's own input.lua (OverrideNote.qml).
    if (c.wins === true)
        lines.push("  wins = true,");
    if (c.stickyKeys === true)
        lines.push("  sticky_keys = true,");
    const sources = Array.isArray(c.sources) ? c.sources.filter(s => s && validLayout(s.layout) && validVariant(s.variant || "")) : [];
    if (sources.length > 0 && sources.length <= MAX_LAYOUTS) {
        lines.push("  kb_layout = \"" + sources.map(s => s.layout).join(",") + "\",");
        lines.push("  kb_variant = \"" + sources.map(s => s.variant || "").join(",") + "\",");
    }
    return "-- Generated by Grassfield Settings (Keyboard, Accessibility > Keyboard). Settings rewrites this file; the compositor reads it after Omarchy's\n"
        + (c.wins === true ? "-- keyboard defaults and again after your own ~/.config/hypr/input.lua (wins).\n" : "-- keyboard defaults and before your own ~/.config/hypr/input.lua, which wins over it.\n")
        + "return {\n" + lines.map(l => l + "\n").join("") + "}\n";
}

// The session's layout without keyboard.lua: XKBLAYOUT and XKBVARIANT of /etc/vconsole.conf (what Omarchy reads), else "us".
function sessionSources(vconsole) {
    let layout = "us", variant = "";
    for (const line of String(vconsole).split("\n")) {
        const m = /^\s*([A-Za-z_]+)\s*=\s*"?([^"#\s]*)"?/.exec(line);
        if (m && m[1] === "XKBLAYOUT" && m[2] !== "")
            layout = m[2];
        else if (m && m[1] === "XKBVARIANT")
            variant = m[2];
    }
    const layouts = layout.split(","), variants = variant.split(",");
    return layouts.filter(validLayout).map((l, i) => ({layout: l, variant: validVariant(variants[i] || "") ? (variants[i] || "") : ""}));
}

// Whether two lists of sources are the same ones in the same order.
function sameSources(a, b) {
    const key = list => (Array.isArray(list) ? list : []).map(s => s.layout + ":" + (s.variant || "")).join(",");
    return key(a) === key(b);
}

// The sources as the login screen's request (src/systembus.h keyboard.login), null when one is not an xkb name.
function loginKeyboard(sources) {
    const list = Array.isArray(sources) ? sources : [];
    if (list.length < 1 || list.length > MAX_LAYOUTS || !list.every(s => validLayout(s.layout) && validVariant(s.variant || "")))
        return null;
    return {op: "keyboard.login", layout: list.map(s => s.layout).join(","), variant: list.map(s => s.variant || "").join(",")};
}

// xkb's base.lst: {names: {"fr": "French", "fr:bepo": "French (BEPO)"}, all: [{layout, variant, name}] sorted by name}.
// `words` ({English name: the session's language's}, Backend.layoutNames: xkeyboard-config's own translations) names each in the
// person's language; `english` keeps the original, so a search finds either.
function parseLayouts(text, words) {
    const named = name => words && words[name] ? words[name] : name;
    const names = {};
    const all = [];
    let section = "";
    for (const line of String(text).split("\n")) {
        const head = /^!\s*(\w+)/.exec(line);
        if (head) {
            section = head[1];
            continue;
        }
        if (section === "layout") {
            const m = /^\s+(\S+)\s+(.+?)\s*$/.exec(line);
            if (m && validLayout(m[1])) {
                names[m[1]] = named(m[2]);
                all.push({layout: m[1], variant: "", name: named(m[2]), english: m[2]});
            }
        } else if (section === "variant") {
            const m = /^\s+(\S+)\s+([a-z][a-z0-9_-]*):\s+(.+?)\s*$/.exec(line);
            if (m && validVariant(m[1]) && validLayout(m[2])) {
                names[m[2] + ":" + m[1]] = named(m[3]);
                all.push({layout: m[2], variant: m[1], name: named(m[3]), english: m[3]});
            }
        }
    }
    all.sort((a, b) => a.name.localeCompare(b.name));
    return {names: names, all: all};
}

// Lower case, without accents: "éspag" finds "Espagnol".
function fold(s) {
    return String(s).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
}

// The layouts that answer `filter`, the best first (each group in the list's order): the name starts with it (in the person's
// language or in English) or it is the layout's code, then a word of the name starts with it, then the name holds it. "espag" gives
// Spanish before Asturian (Spain), audit 2 A2a-31.
function searchLayouts(list, filter) {
    const q = fold(String(filter || "").trim());
    if (q === "")
        return list;
    const rank = l => {
        const names = [fold(l.name), fold(l.english || "")].concat(l.also ? l.also.split(" ").map(fold) : []);
        if ((l.layout !== "" && l.layout === q) || names.some(n => n.indexOf(q) === 0))
            return 0;
        if (names.some(n => n.split(/[^a-z0-9]+/).some(w => w.indexOf(q) === 0)))
            return 1;
        return names.some(n => n.indexOf(q) >= 0) ? 2 : 3;
    };
    const ranked = list.map(l => ({l: l, r: rank(l)}));
    return [0, 1, 2].reduce((out, r) => out.concat(ranked.filter(x => x.r === r).map(x => x.l)), []);
}

// The name of a source, else its xkb codes.
function sourceName(source, names) {
    const key = source.variant ? source.layout + ":" + source.variant : source.layout;
    return (names && names[key]) || key;
}

// Layouts that cannot type Latin letters: the list of Omarchy's default/hypr/input.lua, as config/hypr/grassfield/input.lua
// keeps it (tests/shell/session_input.sh compares the three). Hyprland resolves the key bindings against the first layout, and
// a session starts in it (a Latin password at the lock screen), so a Latin one is always first.
var NON_LATIN = ["af", "am", "ara", "bd", "bg", "by", "et", "ge", "gr", "il", "in", "iq", "ir", "kg", "kh", "kz", "la", "lk", "mk",
    "mm", "mn", "mv", "np", "rs", "ru", "sy", "th", "tj", "ua"];

function latin(layout) {
    return NON_LATIN.indexOf(layout) < 0;
}

// The sources with a Latin one first, as input.lua applies them: the first Latin source moves to the front, else U.S. is added
// before the others (at most MAX_LAYOUTS).
function latinFirst(sources) {
    const list = Array.isArray(sources) ? sources.slice() : [];
    if (list.length > 0 && latin(list[0].layout))
        return list;
    const at = list.findIndex(s => latin(s.layout));
    if (at > 0)
        return [list[at]].concat(list.filter((s, i) => i !== at));
    return [{layout: "us", variant: ""}].concat(list).slice(0, MAX_LAYOUTS);
}
