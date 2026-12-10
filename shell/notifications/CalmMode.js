.pragma library
.import Grassfield.Ui as Ui

// Calm (fr « Calme »), the one mode that holds banners and the calls' sounds (cahier des charges section 13, Q-42: Calm and the
// former Quiet are one mode, with its schedules and its exceptions; Q-28 and Q-38 apply to it; docs/specs/notifications.md N8).
// Pure: no QML, no clock, no file. Notifications.qml keeps the state of the mode's time limits in $stateDir/calm-until.json
// beside the switch (calm.on): the deadline of a Calm asked "for 1 hour" or "until tomorrow" (docs/specs/command-palette.md
// B7), or set by the schedule until its end, and the start of the last scheduled window already handled. A shell restart keeps
// both: at start the deadline is read back, a deadline in the past turns Calm off, one in the future is armed, and a window the
// person turned Calm off in stays off.

// ---- for a while ----

// The moment (ms) a Calm asked at `nowMs` ends: "hour" is `forMs` on, "tomorrow" is the next local hour `tomorrowHour` (the
// morning after, calm.tomorrowHour): the next such hour, this morning when it is still ahead. 0 for any other kind.
function deadline(kind, nowMs, forMs, tomorrowHour) {
    if (kind === "hour")
        return nowMs + forMs;
    if (kind === "tomorrow") {
        // The next `tomorrowHour` o'clock local: this morning when it is still ahead (at 00:05 that is 08:00 the same day).
        const d = new Date(nowMs);
        const today = new Date(d.getFullYear(), d.getMonth(), d.getDate(), tomorrowHour, 0, 0, 0).getTime();
        return today > nowMs ? today : new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1, tomorrowHour, 0, 0, 0).getTime();
    }
    return 0;
}

// What to do at `nowMs` with the deadline `until` (0 none) when Calm is `on`: "none" (nothing armed), "clear" (it was turned
// off another way: forget the deadline), "expire" (turn it off now, then forget), "wait".
function step(until, on, nowMs) {
    if (!(until > 0))
        return "none";
    if (!on)
        return "clear";
    return nowMs >= until ? "expire" : "wait";
}

// The wait before the next check: the time left, at most `checkMs` (a timer does not count the time asleep), at least a second.
function nextCheckMs(until, nowMs, checkMs) {
    return Math.max(1000, Math.min(checkMs, until - nowMs));
}

// ---- the schedule (calm.scheduled, calm.from, calm.until, calm.days) ----

const DAY_MS = 86400000;

// Whether a window may start on the local weekday `wd` (0 Sunday .. 6 Saturday): "everyDay", "weekdays" (Monday to Friday) or
// "weekends" (Saturday and Sunday). Anything else is every day (the contract reads an invalid value as its default).
function startsOn(days, wd) {
    if (days === "weekdays")
        return wd >= 1 && wd <= 5;
    if (days === "weekends")
        return wd === 0 || wd === 6;
    return true;
}

// The window of the schedule `s` ({from, until, days}: minutes after local midnight, an end at or before the start being on the
// next day, equal ends a whole day) that starts on the local date of `dayMs`, or null when none starts that day.
function windowOn(dayMs, s) {
    const d = new Date(dayMs);
    if (!startsOn(s.days, d.getDay()))
        return null;
    const from = Math.max(0, Math.min(1439, Math.round(s.from)));
    const to = Math.max(0, Math.min(1439, Math.round(s.until)));
    const start = new Date(d.getFullYear(), d.getMonth(), d.getDate(), Math.floor(from / 60), from % 60, 0, 0).getTime();
    const endDay = to > from ? d.getDate() : d.getDate() + 1;
    const end = new Date(d.getFullYear(), d.getMonth(), endDay, Math.floor(to / 60), to % 60, 0, 0).getTime();
    return {start: start, end: end};
}

// The window `nowMs` is in ({start, end} ms; one started yesterday that runs past midnight included), or null.
function windowAt(nowMs, s) {
    for (const day of [nowMs, nowMs - DAY_MS]) {
        const w = windowOn(day, s);
        if (w !== null && nowMs >= w.start && nowMs < w.end)
            return w;
    }
    return null;
}

// The next window start after `nowMs` (ms), within a week; 0 when none.
function nextStart(nowMs, s) {
    for (let i = 0; i <= 7; i++) {
        const w = windowOn(nowMs + i * DAY_MS, s);
        if (w !== null && w.start > nowMs)
            return w.start;
    }
    return 0;
}

// What the schedule does at `nowMs`. `scheduled`: calm.scheduled; `s`: {from, until, days}; `handled`: the start of the last
// window already handled (0 none); `on`: Calm as it is. Answers {turnOn, until, handled}: in a window not handled yet, Calm
// turns on until the window's end (`turnOn`; `until` 0 when it was already on, set by hand: it stays as the person set it) and
// the window is handled from then on, so a Calm turned off by hand within it stays off until the next start.
function scheduleStep(nowMs, scheduled, s, handled, on) {
    if (!scheduled)
        return {turnOn: false, until: 0, handled: handled};
    const w = windowAt(nowMs, s);
    if (w === null || w.start === handled)
        return {turnOn: false, until: 0, handled: handled};
    return {turnOn: !on, until: on ? 0 : w.end, handled: w.start};
}

// The wait before the schedule's next look (ms): the time to the next start or the current window's end, at most `checkMs`,
// at least a second.
function scheduleCheckMs(nowMs, s, checkMs) {
    const w = windowAt(nowMs, s);
    const next = w !== null ? w.end : nextStart(nowMs, s);
    return next > 0 ? Math.max(1000, Math.min(checkMs, next - nowMs)) : checkMs;
}

// ---- the exceptions ----

// Whether a banner is held back: never a critical one (urgency 2); always during a recording that asks for Calm (`recording`:
// capture.recordCalm, a runtime silence that no allowed app breaks, the screen being filmed); under Calm unless its sender is
// one of the allowed apps (calm.allowedApps).
function holdsBanner(on, recording, urgency, app, allowedApps) {
    if (urgency === 2)
        return false;
    if (recording)
        return true;
    return on === true && !Ui.NotificationPrefs.allowedIn(allowedApps, app);
}

// ---- the file ----

function serialize(until, handled) {
    return JSON.stringify({until: until > 0 ? Math.round(until) : 0, handled: handled > 0 ? Math.round(handled) : 0});
}

// The longest deadline a file may hold ahead of now (ms): "until tomorrow" and a scheduled window are under 24 hours away, so
// anything beyond 48 hours is not ours (a damaged or hand-edited file).
var MAX_AHEAD_MS = 48 * 3600000;

function number(text, key) {
    try {
        const o = JSON.parse(text);
        const n = o && typeof o === "object" ? o[key] : 0;
        return typeof n === "number" && isFinite(n) && n > 0 ? Math.round(n) : 0;
    } catch (e) {
        return 0;
    }
}

// The deadline of a file's text read at `nowMs`: 0 (no deadline: Calm stays as it was set) for anything that is not a finite
// positive number, or is more than 48 hours ahead. A deadline in the past is kept: it ends Calm at start.
function parse(text, nowMs) {
    const n = number(text, "until");
    return n <= nowMs + MAX_AHEAD_MS ? n : 0;
}

// The start of the last handled window of a file's text (0 none, or not a number, or ahead of `nowMs`).
function parseHandled(text, nowMs) {
    const n = number(text, "handled");
    return n <= nowMs ? n : 0;
}
