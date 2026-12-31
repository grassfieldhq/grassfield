.pragma library

// Timers and reminders (docs/specs/notifications.md, "Timers and reminders"). Pure: no QML, no clock, no
// file; Countdowns.qml keeps the state and calls these. The words are read in English and in French whatever the session's language,
// as Search reads its commands.
//
// Item: {id, kind: "timer" | "reminder", label, started, ends} (ms since the epoch). State: {items}, the next one first. A timer that is
// paused also has `left`, what it had left (ms): `ends` waits with it, and moves when the timer goes on.

const SECOND = 1000;
const MINUTE = 60000;
const HOUR = 3600000;
const DAY = 86400000;
// The longest timer, the furthest reminder, and how many wait at most.
const TIMER_MAX = 24 * HOUR;
const REMINDER_MAX = 366 * DAY;
const MAX_ITEMS = 24;
const LABEL_MAX = 64;
// Later than this after its hour, the notice says the hour it was for.
const LATE_MS = MINUTE;
// A reminder joins the menu bar this long before its hour.
const BAR_MS = HOUR;

// ---- reading what is typed ------------------------------------------------------------------------------------------

// One character for one, lower case, without its accent: an index in the folded text is the same in the typed one.
function fold(text) {
    return Array.from(String(text)).map(c => {
        const f = c === "\u2019" ? "'" : c === "\u00a0" || c === "\u202f" ? " " : c.normalize("NFD").charAt(0).toLowerCase();
        return f.length === c.length ? f : c;
    }).join("");
}

function plain(text) {
    return String(text).replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e\u2066-\u2069]/g, " ").replace(/\s+/g, " ").trim();
}

const LEAD = "(?:(?:set|start|add|create|make|lance|lancer|mets|mettre|demarre|demarrer|ajoute|ajouter|cree|creer|regle|regler) +)?(?:(?:me|moi) +)?(?:(?:a|an|un|une|le|the) +)?";
const TIMER_WORDS = "timer|countdown|minuteur|minuterie|compte a rebours";
const REMINDER_WORDS = "reminder|remind me|remind|rappelle[- ]moi|rappelle|rappeler|rappel|alarm|alarme|reveille[- ]moi|reveil|wake me up|wake me";
const TIMER_FIRST = new RegExp("^" + LEAD + "(?:" + TIMER_WORDS + ")(?![a-z])");
const TIMER_LAST = new RegExp("^(.*[0-9a-z]) +(?:" + TIMER_WORDS + ")$");
const REMINDER_FIRST = new RegExp("^" + LEAD + "(?:" + REMINDER_WORDS + ")(?![a-z])");
// The small words between the kind, the time and what it is for.
const JOIN = /^(?:[ :,;-]+|(?:de|for|of|pour|pendant)(?![a-z])|d')+/;

const UNIT = {
    s: "s|sec|secs|second|seconds|seconde|secondes",
    m: "m|mn|min|mins|minute|minutes",
    h: "h|hr|hrs|hour|hours|heure|heures",
    d: "d|day|days|j|jour|jours"
};
const NAMED = [
    [/^(?:une? +)?demi[- ]heure(?![a-z])/, 30 * MINUTE],
    [/^half +an +hour(?![a-z])/, 30 * MINUTE],
    [/^(?:un +)?quart +d'heure(?![a-z])/, 15 * MINUTE],
    [/^(?:a +)?quarter +of +an +hour(?![a-z])/, 15 * MINUTE],
    [/^(?:an|one) +hour(?![a-z])/, HOUR],
    [/^une +heure(?![a-z])/, HOUR],
    [/^(?:a|one) +minute(?![a-z])/, MINUTE],
    [/^une +minute(?![a-z])/, MINUTE]
];

// A length of time at the start of `f` (folded): {ms, length}, or null. "10 min", "1 h 30", "1h30", "90 s", "2 h 15 min 10 s", "1,5 h",
// "half an hour", "une demi-heure"; "5:30" (minutes and seconds) with `clock`; a bare number is minutes with `bare`.
function readLength(f, clock, bare) {
    for (const n of NAMED) {
        const m = n[0].exec(f);
        if (m)
            return {ms: n[1], length: m[0].length};
    }
    if (clock) {
        const c = /^(\d{1,3}):([0-5]\d)(?::([0-5]\d))?(?![\d:])/.exec(f);
        if (c)
            return {ms: c[3] !== undefined ? Number(c[1]) * HOUR + Number(c[2]) * MINUTE + Number(c[3]) * SECOND : Number(c[1]) * MINUTE + Number(c[2]) * SECOND, length: c[0].length};
    }
    let at = 0;
    let ms = 0;
    let last = "";
    for (const u of ["d", "h", "m", "s"]) {
        const m = new RegExp("^( *(?:(?:and|et) +)?)(\\d{1,5}(?:[.,]\\d{1,2})?) *(?:" + UNIT[u] + ")(?![a-z])").exec(f.slice(at));
        if (!m)
            continue;
        ms += Number(m[2].replace(",", ".")) * ({d: DAY, h: HOUR, m: MINUTE, s: SECOND})[u];
        at += m[0].length;
        last = u;
    }
    // "1h30", "1 h 30": the minutes after an hour need no word.
    if (last === "h") {
        const m = /^ *([0-5]?\d)(?![\d:a-z])/.exec(f.slice(at));
        if (m) {
            ms += Number(m[1]) * MINUTE;
            at += m[0].length;
        } else if (/^ +(?:et +demie|and +a +half)(?![a-z])/.test(f.slice(at))) {
            ms += 30 * MINUTE;
            at += /^ +(?:et +demie|and +a +half)/.exec(f.slice(at))[0].length;
        }
    }
    if (at > 0)
        return {ms: Math.round(ms), length: at};
    const n = bare ? /^(\d{1,4})(?![\d.,:a-z])/.exec(f) : null;
    return n ? {ms: Number(n[1]) * MINUTE, length: n[0].length} : null;
}

const WEEKDAYS = ["sunday|dimanche", "monday|lundi", "tuesday|mardi", "wednesday|mercredi", "thursday|jeudi", "friday|vendredi", "saturday|samedi"];

// A day at the start of `f`: {days (from today, -1: a weekday), weekday, length}, or null.
function readDay(f) {
    const m = /^(today|aujourd'hui|tonight|ce soir|tomorrow|demain)(?![a-z])(?: +(?:matin|soir|morning|evening)(?![a-z]))?/.exec(f);
    if (m)
        return {days: m[1] === "tomorrow" || m[1] === "demain" ? 1 : 0, weekday: -1, evening: /soir|evening|tonight/.test(m[0]), length: m[0].length};
    for (let i = 0; i < 7; i++) {
        const w = new RegExp("^(?:on +|le +|next +)?(?:" + WEEKDAYS[i] + ")(?: +prochain)?(?![a-z])").exec(f);
        if (w)
            return {days: -1, weekday: i, evening: false, length: w[0].length};
    }
    return null;
}

// An hour of the day at the start of `f`: {h, min, half (it may be morning or afternoon), length}, or null. "15 h", "15h30", "15:30",
// "3 pm", "3:30 pm", "midi", "midnight"; "at 3" and "à 15" with `at` read before.
function readHour(f, at, hours12) {
    const w = /^(midi|noon|minuit|midnight)(?![a-z])/.exec(f);
    if (w)
        return {h: w[1] === "midi" || w[1] === "noon" ? 12 : 0, min: 0, half: false, length: w[0].length};
    let m = /^(\d{1,2})(?:(?::| *h(?:eures?)? *)([0-5]\d)(?!\d)| *h(?:eures?)?(?![a-z\d]))?(?: *(am|pm|a\.m\.|p\.m\.)(?![a-z])| +o'clock(?![a-z]))?/.exec(f);
    if (!m || (m[0] === m[1] && !at) || /^[\d.,:%/a-z]/.test(f.slice(m[0].length)))
        return null;
    let h = Number(m[1]);
    const half = m[3];
    if (h > 23 || (half && (h < 1 || h > 12)))
        return null;
    if (half)
        h = h % 12 + (half.charAt(0) === "p" ? 12 : 0);
    return {h: h, min: m[2] !== undefined ? Number(m[2]) : 0, half: !half && hours12 && h >= 1 && h <= 12, length: m[0].length};
}

// The moment of a day and an hour, the next one from `nowMs`: one that has passed today is tomorrow's. "At 3" where hours are said
// twice a day is read in the daytime (7:00 to 18:59), or this evening when that is still ahead.
function momentOf(nowMs, day, hour, morning) {
    const d = new Date(nowMs);
    const at = (days, h) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + days, h, hour ? hour.min : 0, 0, 0).getTime();
    const evening = day !== null && day.evening;
    const h = !hour ? (evening ? 20 : morning) : evening && hour.h < 12 ? hour.h + 12 : hour.half && hour.h < 7 ? hour.h + 12 : hour.h;
    const today = [at(0, h)].concat(hour && hour.half && h < 12 ? [at(0, h + 12)] : []);
    const next = today.find(t => t > nowMs);
    if (day !== null && day.weekday >= 0) {
        const ahead = (day.weekday - d.getDay() + 7) % 7;
        return ahead > 0 ? at(ahead, h) : next !== undefined ? next : at(7, h);
    }
    if (day !== null && day.days > 0)
        return at(day.days, h);
    return next !== undefined ? next : at(1, h);
}

function labelOf(typed, from) {
    // What is left is what it is for, without the small word that ties it to the time.
    const rest = plain(typed.slice(from)).replace(/^[:,;–-]+ */, "").replace(/^(?:to|for|that|pour|que|de) +/i, "").replace(/^(?:d['\u2019]) */i, "").replace(/^(?:called|named|appelé|nommé)(?= )\s*/i, "");
    return rest === "" ? "" : rest.charAt(0).toUpperCase() + rest.slice(1, LABEL_MAX);
}

// What is asked, or null: {kind: "timer", ms, label} or {kind: "reminder", at, label}. `o`: {hours12: the session's hours are said
// twice a day, morning: the hour of a day given alone, field: the Feed's own field, where the word may be left out}.
function parse(text, nowMs, o) {
    const typed = String(text).slice(0, 400);
    let f = fold(typed);
    let at = /^ */.exec(f)[0].length;
    const opts = o || {};
    const skip = () => {
        const m = JOIN.exec(f.slice(at));
        if (m)
            at += m[0].length;
    };
    const timer = TIMER_FIRST.exec(f.slice(at));
    const reminder = timer ? null : REMINDER_FIRST.exec(f.slice(at));
    let kind = timer ? "timer" : reminder ? "reminder" : "";
    if (kind !== "") {
        at += (timer || reminder)[0].length;
        skip();
    } else {
        const last = TIMER_LAST.exec(f.trim());
        if (last) {
            kind = "timer";
            f = " ".repeat(at) + last[1];
        } else if (!opts.field) {
            return null;
        }
    }
    if (f.slice(at).trim() === "")
        return null;

    // A length: "10 min", "in 20 minutes", "dans 2 h".
    const inWord = /^(?:in|dans) +/.exec(f.slice(at));
    const from = at + (inWord ? inWord[0].length : 0);
    const length = kind === "reminder" && !inWord ? null : readLength(f.slice(from), kind === "timer", kind === "timer" || !!inWord);
    // The field alone: "15 h" is an hour of the day, "2 h" a length.
    const hourLike = kind === "" && !inWord && length !== null && length.ms >= 6 * HOUR;
    if (length !== null && length.ms > 0 && !hourLike) {
        const label = labelOf(typed.slice(0, f.length), from + length.length);
        if (kind === "reminder" || length.ms > TIMER_MAX)
            return length.ms <= REMINDER_MAX && kind !== "timer" ? {kind: "reminder", at: Math.ceil((nowMs + length.ms) / SECOND) * SECOND, label: label} : null;
        return length.ms >= SECOND ? {kind: "timer", ms: length.ms, label: label} : null;
    }
    if (kind === "timer")
        return null;

    // A day and an hour, in either order.
    let day = null;
    let hour = null;
    for (let i = 0; i < 3; i++) {
        const joined = /^(?:[ ,]+|(?:at|a|vers|pour|for|on)(?= +[\d a-z]) +)+/.exec(f.slice(at));
        const next = at + (joined ? joined[0].length : 0);
        const said = joined !== null && /(?:at|a|vers) +$/.test(joined[0]);
        const d = day === null ? readDay(f.slice(next)) : null;
        if (d) {
            day = d;
            at = next + d.length;
            continue;
        }
        const h = hour === null ? readHour(f.slice(next), said, opts.hours12 === true) : null;
        if (!h)
            break;
        hour = h;
        at = next + h.length;
    }
    if (hour === null && day === null)
        return null;
    return {kind: "reminder", at: momentOf(nowMs, day, hour, opts.morning > 0 ? opts.morning : 9), label: labelOf(typed, at)};
}

// ---- the state ------------------------------------------------------------------------------------------------------

function empty() {
    return {items: []};
}

function goodTime(v) {
    return typeof v === "number" && Number.isFinite(v) && Number.isInteger(v) && v > 0;
}

function serialize(state) {
    return JSON.stringify({version: 1, items: state.items});
}

// The file read back; anything that is not what serialize wrote is left out.
function restore(text, nowMs) {
    let o = null;
    try {
        o = JSON.parse(text);
    } catch (e) {
        return empty();
    }
    const out = empty();
    if (!o || typeof o !== "object" || !Array.isArray(o.items))
        return out;
    for (const i of o.items) {
        if (out.items.length >= MAX_ITEMS)
            break;
        if (i && typeof i === "object" && (i.kind === "timer" || i.kind === "reminder") && goodTime(i.id) && goodTime(i.ends) && goodTime(i.started) && i.ends - nowMs <= REMINDER_MAX
            && typeof i.label === "string" && !out.items.some(x => x.id === i.id))
            out.items.push(Object.assign({id: i.id, kind: i.kind, label: plain(i.label).slice(0, LABEL_MAX), started: i.started, ends: i.ends}, i.kind === "timer" && goodTime(i.left) && i.left <= i.ends - i.started ? {left: i.left} : {}));
    }
    return out;
}

// The paused ones, which wait for the person, last.
function sorted(items) {
    return items.slice().sort((a, b) => (isPaused(a) ? 1 : 0) - (isPaused(b) ? 1 : 0) || a.ends - b.ends || a.id - b.id);
}

function isPaused(item) {
    return item.left !== undefined;
}

// The timer `id` stopped where it is, or going on from there; the state as it is for anything else.
function paused(state, id, nowMs) {
    return changed(state, id, i => i.kind === "timer" && !isPaused(i) && i.ends > nowMs, i => Object.assign({}, i, {left: i.ends - nowMs}));
}
function resumed(state, id, nowMs) {
    return changed(state, id, isPaused, i => ({id: i.id, kind: i.kind, label: i.label, started: nowMs + i.left - (i.ends - i.started), ends: nowMs + i.left}));
}
function changed(state, id, may, change) {
    const known = state.items.find(i => i.id === id);
    return known && may(known) ? {items: sorted(state.items.map(i => i.id === id ? change(i) : i))} : state;
}

// Adds what `parse` read; the state as it is when the list is full.
function added(state, asked, nowMs) {
    if (!asked || state.items.length >= MAX_ITEMS)
        return state;
    const id = state.items.reduce((m, i) => Math.max(m, i.id), 0) + 1;
    const ends = asked.kind === "timer" ? nowMs + asked.ms : asked.at;
    return {items: sorted(state.items.concat([{id: id, kind: asked.kind, label: asked.label, started: nowMs, ends: ends}]))};
}

function removed(state, id) {
    return {items: state.items.filter(i => i.id !== id)};
}

// The ones whose hour has come, the oldest first.
function due(state, nowMs) {
    return state.items.filter(i => !isPaused(i) && i.ends <= nowMs);
}

function late(item, nowMs) {
    return nowMs - item.ends >= LATE_MS;
}

// Whether an item stands in the menu bar: a timer always, a reminder in its last hour.
function inBar(item, nowMs) {
    return item.kind === "timer" || item.ends - nowMs <= BAR_MS;
}

// The wait until the next thing to do (an hour that comes, a reminder that joins the menu bar), at most `capMs` (a QML timer holds 24 days); 0 when there is nothing.
function nextWait(state, nowMs, capMs) {
    let at = Infinity;
    for (const i of state.items.filter(x => !isPaused(x)))
        at = Math.min(at, inBar(i, nowMs) ? i.ends : i.ends - BAR_MS);
    return at === Infinity ? 0 : Math.max(1, Math.min(capMs, at - nowMs));
}
