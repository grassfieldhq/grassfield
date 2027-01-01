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
// "A 10 minute timer for the tea", "20 min de minuteur pour le riz".
const TIMER_WITHIN = new RegExp("^" + LEAD + "(.*?[0-9a-z]) +(?:de +)?(?:" + TIMER_WORDS + ")(?: +(?:for|pour) +(.+))?$");
const REMINDER_FIRST = new RegExp("^" + LEAD + "(?:" + REMINDER_WORDS + ")(?![a-z])");
// What comes after the kind or the time and says that nothing is asked for, or not now: "a timer for 12 minutes, no", "… unless it rains", "the alarm went off at 7".
const TAKEN_BACK = /^[ :,;.-]*(?:n'(?!oublie)|ne(?! pas oublier)(?![a-z])|(?:non|no|not|did|does|nope|never ?mind|forget it|actually|en fait|laisse tomber|or|ou|has|had|hasn't|won't|pas|plus|sauf|except|unless|but|mais|if|si|s'ils?|whether|when|whenever|quand|lorsque|only|seulement|instead|plutot|annule|cancel|stop|arrete|never|jamais|wait|attends|is|isn't|est|was|wasn't|etait|went|goes|rang|rings|didn't|doesn't|a sonne|sonne)(?![a-z]))/;
// "12 to 15 minutes": which one is the person's to say.
const RANGE = /\b\d{1,4} ?(?:to|a|or|ou|-|\u2013|\u2014) ?\d{1,4} ?(?:s|secs?|seconds?|secondes?|mn|mins?|minutes?|h|hrs?|hours?|heures?)(?![a-z])/;
// The same at the end of the sentence: "a timer for 12 minutes for the rice, never mind".
const NEVER_MIND = /(?:[ ,;.-]+(?:never ?mind|forget it|actually no|(?:en fait|finalement|ah),? non|please don't|laisse tomber|oublie (?:ca|cela))|[,;.-] *(?:no|non|nope|cancel(?: (?:that|it))?|annule))[ .!]*$/;
// For somebody else: "remind her to call me", "rappelle à Awa de venir".
const SOMEBODY = /^(?:(?:remind) +(?!(?:to|that|about|at|on|in|today|tonight|tomorrow)(?![a-z]))[a-z]|(?:rappelle|rappeler)(?:[- ]+(?:lui|leur|nous)(?![a-z])| +(?:a|au|aux) +[a-z]+ +(?:de(?![a-z])|d'|que(?![a-z])|qu')))/;
// The small words between the kind, the time and what it is for.
const JOIN = /^(?:[ :,;-]+|(?:de|for|of|pour|pendant)(?![a-z])|d')+/;

const UNIT = {
    s: "s|sec|secs|second|seconds|seconde|secondes",
    m: "m|mn|min|mins|minute|minutes",
    h: "h|hr|hrs|hour|hours|heure|heures",
    d: "d|day|days|j|jour|jours"
};
// The numbers people say in words, as far as a length goes: "ten minutes", "deux heures".
const COUNTS = {
    un: 1, une: 1, one: 1, deux: 2, two: 2, trois: 3, three: 3, quatre: 4, four: 4, cinq: 5, five: 5, six: 6, sept: 7, seven: 7, huit: 8, eight: 8, neuf: 9, nine: 9, dix: 10, ten: 10,
    onze: 11, eleven: 11, douze: 12, twelve: 12, quinze: 15, fifteen: 15, vingt: 20, twenty: 20, "vingt-cinq": 25, "twenty-five": 25, trente: 30, thirty: 30, quarante: 40, forty: 40,
    "quarante-cinq": 45, "forty-five": 45, cinquante: 50, fifty: 50, soixante: 60, sixty: 60, "quatre-vingt-dix": 90, ninety: 90
};
const COUNT = "\\d{1,5}(?:[.,]\\d{1,2})?|(?:" + Object.keys(COUNTS).sort((a, b) => b.length - a.length).join("|") + ")(?= )";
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
        const m = new RegExp("^( *(?:(?:and|et) +)?)(" + COUNT + ") *(?:" + UNIT[u] + ")(?![a-z])").exec(f.slice(at));
        if (!m)
            continue;
        ms += (COUNTS[m[2]] ?? Number(m[2].replace(",", "."))) * ({d: DAY, h: HOUR, m: MINUTE, s: SECOND})[u];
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

const MONTHS = ["january|janvier", "february|fevrier", "march|mars", "april|avril", "may|mai", "june|juin", "july|juillet", "august|aout", "september|septembre", "october|octobre",
    "november|novembre", "december|decembre"];
const MONTH = MONTHS.join("|");
const WEEKDAYS = ["sunday|dimanche", "monday|lundi", "tuesday|mardi", "wednesday|mercredi", "thursday|jeudi", "friday|vendredi", "saturday|samedi"];

// A day at the start of `f`: {days (from today, -1: a weekday, or a date), weekday, date ({day, month, year: 0 for the next one}), length}, or null.
function readDay(f) {
    const date = new RegExp("^(?:le +|on +|the +)?(?:(\\d{1,2})(?:er|st|nd|rd|th)? +(?:of +)?(" + MONTH + ")|(" + MONTH + ") +(?:the +)?(\\d{1,2})(?:st|nd|rd|th)?)(?:,? +(20\\d\\d))?(?![a-z\\d])").exec(f);
    if (date) {
        const day = Number(date[1] ?? date[4]), name = date[2] ?? date[3];
        const month = MONTHS.findIndex(m => m.split("|").indexOf(name) >= 0);
        if (day >= 1 && day <= new Date(2000, month + 1, 0).getDate())
            return {days: -1, weekday: -1, date: {day: day, month: month, year: Number(date[5] ?? 0)}, evening: false, length: date[0].length};
    }
    const after = /^(apres-demain|the day after tomorrow)(?![a-z])(?: +(?:matin|soir|morning|evening)(?![a-z]))?/.exec(f);
    if (after)
        return {days: 2, weekday: -1, evening: /soir|evening/.test(after[0]), length: after[0].length};
    const m = /^(today|aujourd'hui|tonight|ce soir|tomorrow|demain)(?![a-z])(?: +(?:matin|soir|morning|evening)(?![a-z]))?/.exec(f);
    if (m)
        return {days: m[1] === "tomorrow" || m[1] === "demain" ? 1 : 0, weekday: -1, evening: /soir|evening|tonight/.test(m[0]), length: m[0].length};
    for (let i = 0; i < 7; i++) {
        const w = new RegExp("^(?:on +|le +|next +)?(?:" + WEEKDAYS[i] + ")(?: +prochain)?(?: +(?:matin|soir|morning|evening))?(?![a-z])").exec(f);
        if (w)
            return {days: -1, weekday: i, evening: / (?:soir|evening)$/.test(w[0]), length: w[0].length};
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
    if (day !== null && day.date !== undefined) {
        const on = year => new Date(year, day.date.month, day.date.day, h, hour ? hour.min : 0, 0, 0).getTime();
        return day.date.year > 0 || on(d.getFullYear()) > nowMs ? on(day.date.year || d.getFullYear()) : on(d.getFullYear() + 1);
    }
    if (day !== null && day.weekday >= 0) {
        const ahead = (day.weekday - d.getDay() + 7) % 7;
        return ahead > 0 ? at(ahead, h) : next !== undefined ? next : at(7, h);
    }
    if (day !== null && day.days > 0)
        return at(day.days, h);
    return next !== undefined ? next : at(1, h);
}

// A day and an hour from `at` on, in either order: {day, hour, at (where they end)}, each null when it is not said.
function readMoment(f, at, hours12) {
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
        const h = hour === null ? readHour(f.slice(next), said, hours12) : null;
        if (!h)
            break;
        hour = h;
        at = next + h.length;
    }
    return {day: day, hour: hour, at: at};
}

// Where a sentence says its time at its end ("call Awa tomorrow at 10", "les pâtes, 10 min"): {from (where the time begins), length or day and hour}, null when its end is no time.
// The longest time that goes to the end.
function timeLast(f, at, length, moment, hours12) {
    const ends = i => /^[ .!]*$/.test(f.slice(i));
    const starts = /(?:^|[ ,])(?=[^ ,])/g;
    starts.lastIndex = at;
    for (let m = starts.exec(f); m !== null; m = starts.exec(f)) {
        const i = m.index + m[0].length;
        starts.lastIndex = i + 1;
        if (i <= at)
            continue;
        if (length) {
            const word = /^(?:in|dans|for|pour|pendant|de|of) +/.exec(f.slice(i));
            const from = i + (word ? word[0].length : 0);
            const l = readLength(f.slice(from), false, false);
            // "Dans": what is left of a reminder; a timer is as long as it says.
            if (l !== null && l.ms > 0 && ends(from + l.length) && (!moment || word !== null && /^(?:in|dans)/.test(word[0])))
                return {from: i, length: l};
        }
        if (moment) {
            const w = readMoment(f, i, hours12);
            if ((w.day !== null || w.hour !== null) && ends(w.at))
                return {from: i, length: null, day: w.day, hour: w.hour};
        }
    }
    return null;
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
    const within = TIMER_WITHIN.exec(f.trim());
    const timer = TIMER_FIRST.exec(f.slice(at));
    const reminder = timer ? null : REMINDER_FIRST.exec(f.slice(at));
    if ((within || timer || reminder) && NEVER_MIND.test(f) || (within || timer) && RANGE.test(f))
        return null;
    if (within !== null) {
        const said = within[1].replace(/(\d)-(?=[a-z])/g, "$1 ");
        const length = readLength(said, true, true);
        if (length !== null && length.length === said.length && length.ms >= SECOND && length.ms <= TIMER_MAX)
            return {kind: "timer", ms: length.ms, label: within[2] === undefined ? "" : labelOf(typed.trim(), f.trim().length - within[2].length)};
    }
    let kind = timer ? "timer" : reminder ? "reminder" : "";
    if (kind !== "") {
        const word = (timer || reminder)[0];
        if (TAKEN_BACK.test(f.slice(at + word.length)) || reminder && SOMEBODY.test(/(?:remind|rappelle|rappeler)$/.exec(word)?.[0] + f.slice(at + word.length)))
            return null;
        at += word.length;
        skip();
    } else {
        // (in a whole sentence, "cancel the 10 minute timer" asks for none)
        const last = opts.field ? TIMER_LAST.exec(f.trim()) : null;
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
        if (kind !== "" && TAKEN_BACK.test(f.slice(from + length.length)))
            return null;
        const label = labelOf(typed.slice(0, f.length), from + length.length);
        if (kind === "reminder" || length.ms > TIMER_MAX)
            return length.ms <= REMINDER_MAX && kind !== "timer" ? {kind: "reminder", at: Math.ceil((nowMs + length.ms) / SECOND) * SECOND, label: label} : null;
        return length.ms >= SECOND ? {kind: "timer", ms: length.ms, label: label} : null;
    }
    const morning = opts.morning > 0 ? opts.morning : 9;
    const first = kind === "timer" ? null : readMoment(f, at, opts.hours12 === true);
    if (first !== null && (first.hour !== null || first.day !== null))
        return kind !== "" && TAKEN_BACK.test(f.slice(first.at)) ? null : {kind: "reminder", at: momentOf(nowMs, first.day, first.hour, morning), label: labelOf(typed, first.at)};
    // What it is for comes first, its time last.
    const last = kind === "" ? null : timeLast(f, at, true, kind === "reminder", opts.hours12 === true);
    if (last === null)
        return null;
    const label = labelOf(typed.slice(0, last.from).replace(/[ ,;]+$/, ""), at);
    if (kind === "timer")
        return last.length.ms >= SECOND && last.length.ms <= TIMER_MAX ? {kind: "timer", ms: last.length.ms, label: label} : null;
    if (last.length !== null)
        return last.length.ms <= REMINDER_MAX ? {kind: "reminder", at: Math.ceil((nowMs + last.length.ms) / SECOND) * SECOND, label: label} : null;
    return {kind: "reminder", at: momentOf(nowMs, last.day, last.hour, morning), label: label};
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

// A timer that lasts `ms` more; a paused one has that much more left.
function longer(state, id, ms) {
    return {items: sorted(state.items.map(i => i.id === id && i.kind === "timer" ? Object.assign({}, i, {ends: i.ends + ms}, isPaused(i) ? {left: i.left + ms} : {}) : i))};
}

function removed(state, id) {
    return {items: state.items.filter(i => i.id !== id)};
}

// One that was taken out comes back as it was: it still ends at its hour.
function putBack(state, item) {
    if (state.items.length >= MAX_ITEMS)
        return state;
    const id = state.items.some(i => i.id === item.id) ? state.items.reduce((m, i) => Math.max(m, i.id), 0) + 1 : item.id;
    return {items: sorted(state.items.concat([Object.assign({}, item, {id: id})]))};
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
