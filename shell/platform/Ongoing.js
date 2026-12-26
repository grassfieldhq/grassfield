.pragma library
.import "MenuBridge.js" as Bridge

// Ongoing activities, the shell's side (ADR-0052): what grassfield-menu-bridge forwards from org.grassfield.Ongoing1 (menu/1
// "ongoing" and "ongoing-end" lines), the state the menu bar draws, the lock-screen redaction and the compact text of a menu
// bar item. Pure functions, unit-tested by tests/unit/tst_ongoing.qml.
//
// The bridge already validated what applications sent; this side checks it again (the socket is a trust boundary too): every
// field is type-checked, text is one plain line and capped (MenuBridge.js plainText), at most limits.activities are kept.

var kinds = ["timer", "transfer", "recording", "install", "call", "progress"];

var limits = {
    activities: 16, // as the bridge's kMaxTotal
    title: 64,
    subtitle: 128,
    label: 24,
    actions: 3,
    app: 255
};

// The menu bar glyph of each kind (ui/Grassfield/Ui/icons-bar).
var symbols = {
    timer: "clock",
    transfer: "transfer",
    recording: "record",
    install: "download",
    call: "phone",
    progress: "activity"
};

function symbolOf(kind) {
    return symbols[kind] !== undefined ? symbols[kind] : symbols.progress;
}

function isKey(id) {
    return typeof id === "string" && /^[0-9a-f]{16}$/.test(id);
}

function isActionId(id) {
    return typeof id === "string" && /^[a-z][a-z0-9-]{0,31}$/.test(id);
}

function timeOrNull(value) {
    return typeof value === "number" && isFinite(value) && Math.floor(value) === value && value > 0 ? value : null;
}

// A parsed "ongoing" JSON object -> {id, app, kind, title, subtitle, progress, started, ends, actions, redacted}, or null.
function parse(msg) {
    if (!msg || typeof msg !== "object" || !isKey(msg.id) || kinds.indexOf(msg.kind) < 0)
        return null;
    const redacted = msg.redacted === true;
    const app = typeof msg.app === "string" && /^[A-Za-z0-9._-]{0,255}$/.test(msg.app) ? msg.app : "";
    let progress = null;
    if (msg.progress !== null && msg.progress !== undefined) {
        if (typeof msg.progress !== "number" || !isFinite(msg.progress) || msg.progress < 0 || msg.progress > 1)
            return null;
        progress = msg.progress;
    }
    const actions = [];
    if (!redacted && Array.isArray(msg.actions)) {
        for (let i = 0; i < msg.actions.length && actions.length < limits.actions; i++) {
            const a = msg.actions[i];
            if (!a || !isActionId(a.id) || actions.some(b => b.id === a.id))
                continue;
            const label = Bridge.plainText(a.label, limits.label);
            if (label !== "")
                actions.push({id: a.id, label: label});
        }
    }
    return {
        id: msg.id,
        app: redacted ? "" : app,
        kind: msg.kind,
        title: redacted ? "" : Bridge.plainText(msg.title, limits.title),
        subtitle: redacted ? "" : Bridge.plainText(msg.subtitle, limits.subtitle),
        progress: progress,
        started: timeOrNull(msg.started),
        ends: timeOrNull(msg.ends),
        actions: actions,
        redacted: redacted
    };
}

// ---- a phone's call (R-6.14.1, docs/specs/connect.md: Grassfield Connect alone tells one; an application's call has none of it) ----

var callPhases = ["ringing", "dialing", "active", "held"];

// {phase, here, phone} of a call told by Connect, to add to the parsed item: where it stands, whether its sound is on this
// computer, and its phone's Bluetooth address, by which its sound is found. {} for anything else.
function callOf(msg) {
    if (!msg || msg.kind !== "call" || callPhases.indexOf(msg.phase) < 0)
        return {};
    return {
        phase: msg.phase,
        here: msg.here === true,
        phone: typeof msg.phone === "string" && /^([0-9A-F]{2}:){5}[0-9A-F]{2}$/.test(msg.phone) ? msg.phone : ""
    };
}

function isPhoneCall(item) {
    return !!item && callPhases.indexOf(item.phase) >= 0;
}

function rings(item) {
    return !!item && item.phase === "ringing" && !item.redacted && item.ended !== true;
}

// The buttons an item's capsule carries: Decline and Answer while a phone rings (CN-12), none otherwise (ADR-0074 P1).
function capsuleButtons(item) {
    return rings(item) ? item.actions.filter(a => a.id === "decline" || a.id === "answer") : [];
}

// The phones that have a call, by address.
function phonesWithCalls(state) {
    return ordered(state).filter(isPhoneCall).map(it => it.phone);
}

// Which of the phones in `mutes` keep their microphone muted: those with a call (`now`), and those whose sound is still here (`streams`)
// although no call is known, because Connect went away in the middle of it. A call that was known (`before`) and ended takes its mute with
// it, so that the next one does not start muted.
function mutesKept(mutes, before, now, streams) {
    return mutes.filter(p => now.includes(p) || (!before.includes(p) && streams.includes(p)));
}

// The digit a key types on the keypad of a call -> its action, or "".
function toneOf(text) {
    if (/^[0-9]$/.test(text))
        return "tone-" + text;
    return text === "*" ? "tone-star" : text === "#" ? "tone-hash" : "";
}

// ---- state: {items: {id: item}, seq: n}; an item keeps its first arrival's `seq` (its place in the bar) ----

function empty() {
    return {items: {}, seq: 0};
}

// `state` is not changed. A new activity past limits.activities is dropped. An item keeps two marks for the capsule's moments
// (ADR-0074): `reached`, its progress was at 1 in some update (an end after it is "done"), and `rang`, its timer's end was
// already a moment (cleared when the app moves the end).
function apply(state, item) {
    const items = Object.assign({}, state.items);
    const known = items[item.id];
    if (!known && Object.keys(items).length >= limits.activities)
        return state;
    const seq = known ? known.seq : state.seq + 1;
    const reached = (known !== undefined && known.reached === true) || item.progress === 1;
    const rang = known !== undefined && known.rang === true && known.ends === item.ends;
    items[item.id] = Object.assign({}, item, {seq: seq, reached: reached, rang: rang});
    return {items: items, seq: Math.max(state.seq, seq)};
}

function end(state, id) {
    if (state.items[id] === undefined)
        return state;
    const items = Object.assign({}, state.items);
    delete items[id];
    return {items: items, seq: state.seq};
}

// Without the activities of one source: "" the applications' (the menu bridge), "connect" those of Grassfield Connect.
function without(state, source) {
    const items = {};
    for (const id of Object.keys(state.items)) {
        if ((state.items[id].source || "") !== source)
            items[id] = state.items[id];
    }
    return {items: items, seq: state.seq};
}

// Oldest first.
function ordered(state) {
    return Object.keys(state.items).map(k => state.items[k]).sort((a, b) => a.seq - b.seq);
}

// The menu bar's items: the `max` most recently started, left to right in the order they started.
function barItems(state, max) {
    const all = ordered(state);
    return all.slice(Math.max(0, all.length - max));
}

// What a locked session may show: the kind, its progress and times, nothing the application wrote, no button.
function redact(item) {
    return Object.assign({}, item, {app: "", title: "", subtitle: "", actions: [], redacted: true});
}

function view(item, locked) {
    return locked && item && !item.redacted ? redact(item) : item;
}

function find(state, id) {
    return state.items[id] !== undefined ? state.items[id] : null;
}

// ---- compact text of a menu bar item ----

// "0:05", "4:05", "1:02:03" for a number of seconds (negative counts as 0).
function duration(seconds) {
    const s = Math.max(0, Math.floor(seconds));
    const h = Math.floor(s / 3600);
    const m = Math.floor((s % 3600) / 60);
    const sec = s % 60;
    const two = n => (n < 10 ? "0" : "") + n;
    return h > 0 ? h + ":" + two(m) + ":" + two(sec) : m + ":" + two(sec);
}

// {kind: "time", text} (the countdown's remaining or the elapsed time), {kind: "percent", value} (0..100, whole), or
// {kind: "none"} (indeterminate). A countdown rounds up, as a kitchen timer shows 0:01 until the end.
function compact(item, nowMs) {
    if (item.ends !== null)
        return {kind: "time", text: duration(Math.ceil((item.ends - nowMs) / 1000))};
    if (item.started !== null)
        return {kind: "time", text: duration((nowMs - item.started) / 1000)};
    if (item.progress !== null)
        return {kind: "percent", value: Math.floor(item.progress * 100)};
    return {kind: "none"};
}

// True while some item shows a time that moves (the bar then ticks once a second).
function ticking(items) {
    return items.some(it => it.ends !== null || it.started !== null);
}

// ---- shell -> bridge lines ("" when an argument is invalid) ----

function lockLine(locked) {
    return JSON.stringify({type: "lock", locked: locked === true}) + "\n";
}

function actionLine(id, action) {
    if (!isKey(id) || !isActionId(action))
        return "";
    return JSON.stringify({type: "ongoing-action", id: id, action: action}) + "\n";
}

// ---- the In Progress capsule (ADR-0074, owner decision Q-51) ----
//
// An activity's item grows into a capsule under the menu bar at a moment, for ongoing.momentMs, one at a time; resting on the
// item shows it too. The moments are read from what the bridge already sends (no change to org.grassfield.Ongoing1):
//   - "done": an end after a progress at 1, or a timer at its end (the clock reaches `ends`);
//   - "stopped": an end before that: a timer ended before its time, a transfer, install or task whose progress was known and
//     under 1;
//   - "incoming": a call that starts; of a phone's calls, one that rings. That one stays until it is answered or stops ringing
//     (settle), and comes forward again when what kept it away goes (ringing).
// An activity that told no amount to its end (indeterminate) makes no moment: the shell cannot tell done from stopped, and a
// wrong word is worse than none (its notification, if the app sends one, says it). A failure an app wants to say keeps its
// notification (ADR-0074 P2). A redacted item (the session locked) makes none.

// The kinds whose end can be a moment.
var endKinds = ["timer", "transfer", "install", "progress"];

function moment(item, outcome, nowMs) {
    return {id: item.id, outcome: outcome, item: item, at: nowMs};
}

// The moment an update brings, or null. `known` is the item before the update (null for a new one), `item` the item as kept
// (apply). A call that is already running when the shell learns of it (the replay after the bridge reconnects, a shell that
// restarts) started more than `freshMs` ago: not a moment.
function momentOfUpdate(known, item, nowMs, freshMs) {
    if (!item || item.redacted || item.kind !== "call")
        return null;
    if (isPhoneCall(item))
        return rings(item) && !rings(known) ? moment(item, "incoming", nowMs) : null;
    if (known)
        return null;
    if (item.started !== null && nowMs - item.started > freshMs)
        return null;
    return moment(item, "incoming", nowMs);
}

// The moment an end brings, or null. `known` is the item as kept before its end (null for an unknown id).
function momentOfEnd(known, nowMs) {
    if (!known || known.redacted || endKinds.indexOf(known.kind) < 0)
        return null;
    if (known.kind === "timer") {
        if (known.rang)
            return null; // its end was the moment already
        if (known.ends === null)
            return null;
        return moment(known, known.ends <= nowMs ? "done" : "stopped", nowMs);
    }
    if (known.reached)
        return moment(known, "done", nowMs);
    if (known.progress !== null)
        return moment(known, "stopped", nowMs);
    return null;
}

// The timers whose end came within the last `freshMs` and was not a moment yet, oldest first: each one is "done" now (ring
// marks it). A timer that ended long before the shell learned of it (a replay) rings no more.
function dueTimers(state, nowMs, freshMs) {
    return ordered(state).filter(it => it.kind === "timer" && !it.redacted && !it.rang && it.ends !== null && it.ends <= nowMs && nowMs - it.ends <= freshMs);
}

function ring(state, id) {
    const known = state.items[id];
    if (known === undefined || known.rang)
        return state;
    const items = Object.assign({}, state.items);
    items[id] = Object.assign({}, known, {rang: true});
    return {items: items, seq: state.seq};
}

// ---- the moments' queue: {shown: moment or null, queue: [moment]} ----

function noMoments() {
    return {shown: null, queue: []};
}

// Whether a moment may come forward now (ADR-0074 P2). `ctx`: {locked, fullscreen, menuOpen, calm, calmAllows}; calmAllows
// says that Calm lets the moment's app through (its allowed apps). Never while the session is locked, over a full-screen
// window or while a menu or popover of the bar is open; during Calm only an incoming call from an app Calm lets through
// (owner decision Q-51.2).
function admits(m, ctx) {
    if (!m || !ctx || ctx.locked || ctx.fullscreen || ctx.menuOpen)
        return false;
    if (ctx.calm)
        return m.outcome === "incoming" && ctx.calmAllows === true;
    return true;
}

// Whether a shown capsule folds at once and the waiting moments are dropped: the session locks, a window goes full screen, a
// menu or popover of the bar opens. Nothing stale comes back after it.
function blocks(ctx) {
    return !!ctx && (ctx.locked === true || ctx.fullscreen === true || ctx.menuOpen === true);
}

// A phone's call that rings waits for no other moment: it takes the place at once, and what was shown comes back after it.
//
// Offers a moment admitted by `admits` (`admitted` false: the state as it was). With none shown it shows at once; a new moment
// of the shown activity replaces it in place (its newest word, its time again); another activity's waits its turn, the newest
// last, at most `max` waiting (the oldest gives way); a waiting moment of the same activity is replaced where it waits.
function offer(state, m, admitted, max, nowMs) {
    if (!admitted || !m)
        return state;
    const fresh = Object.assign({}, m, {at: nowMs});
    if (state.shown === null)
        return {shown: fresh, queue: []};
    if (state.shown.id === m.id)
        return {shown: fresh, queue: state.queue};
    if (rings(m.item) && !rings(state.shown.item)) {
        const after = [state.shown].concat(state.queue.filter(q => q.id !== m.id));
        return {shown: fresh, queue: after.slice(0, Math.max(0, max))};
    }
    const at = state.queue.findIndex(q => q.id === m.id);
    if (at >= 0) {
        const queue = state.queue.slice();
        queue[at] = m;
        return {shown: state.shown, queue: queue};
    }
    const queue = state.queue.concat([m]);
    return {shown: state.shown, queue: queue.slice(Math.max(0, queue.length - Math.max(0, max)))};
}

// The shown moment's time is over (`at` + `durationMs`): true when it should fold (the host holds it while the pointer rests on
// it, and folds it when the pointer leaves).
function due(state, nowMs, durationMs) {
    return state.shown !== null && nowMs - state.shown.at >= durationMs;
}

// Folds the shown moment (its time is over, or Esc): the next waiting one comes forward, from `nowMs`.
function next(state, nowMs) {
    if (state.queue.length === 0)
        return noMoments();
    return {shown: Object.assign({}, state.queue[0], {at: nowMs}), queue: state.queue.slice(1)};
}

// Without the moments of calls that ring no more: answered here or on the phone, declined, given up. `activities` is the state of
// `apply`. The same object when nothing changes.
function settle(state, activities, nowMs) {
    const over = m => rings(m.item) && !rings(find(activities, m.id));
    const queue = state.queue.filter(m => !over(m));
    if (state.shown !== null && over(state.shown))
        return next({shown: state.shown, queue: queue}, nowMs);
    return queue.length === state.queue.length ? state : {shown: state.shown, queue: queue};
}

// The moments of the phones' calls that ring now, oldest first: the lock, a full-screen window or a menu kept them away and is gone.
function ringing(activities, nowMs) {
    return ordered(activities).filter(rings).map(it => moment(it, "incoming", nowMs));
}

// An activity that ended keeps its item in the bar, in its place, while one of its moments is shown or waits: the capsule grows
// from it and folds back into it, then it goes. Returns a state to draw (`state` when nothing lingers); a lingering item is
// marked `ended` with its moment's `outcome`.
function withLingering(state, moments) {
    const all = moments.shown !== null ? [moments.shown].concat(moments.queue) : moments.queue;
    let items = null;
    for (const m of all) {
        if (state.items[m.id] !== undefined || (items !== null && items[m.id] !== undefined))
            continue;
        if (items === null)
            items = Object.assign({}, state.items);
        items[m.id] = Object.assign({}, m.item, {ended: true, outcome: m.outcome});
    }
    return items === null ? state : {items: items, seq: state.seq};
}

// The capsule a bar shows: {id, outcome} (outcome null when no moment of that activity is shown), or null. The item the pointer
// rests on (or the keyboard's ring is on) wins over a moment of another activity: the person looks at it; on the moment's own
// item the moment stays with its word. `momentShown` is the shown moment when this bar is on the active display, else null.
function capsuleOf(momentShown, restingId) {
    if (restingId)
        return {id: restingId, outcome: momentShown && momentShown.id === restingId ? momentShown.outcome : null};
    return momentShown ? {id: momentShown.id, outcome: momentShown.outcome} : null;
}

// What follows the title: {kind: "check"} (done: a check symbol), {kind: "word", word: "stopped"}, else the item's own compact
// text (a time, a percent, or none). Every state says itself by a word or a shape besides its colour (R-8.4).
function trailingOf(item, outcome, nowMs) {
    if (outcome === "done")
        return {kind: "check"};
    if (outcome === "stopped")
        return {kind: "word", word: "stopped"};
    return compact(item, nowMs);
}

// The horizon line along the capsule's lower edge: {kind: "fill", value} (its length the progress, 0..1), {kind: "pulse"} (an
// activity that tells no amount: pale and pulsing, as the Dock's launching line), or {kind: "none"} (a call, a time without a
// span). Done fills it; a timer with both its start and its end fills as its time passes.
function lineOf(item, outcome, nowMs) {
    const clamp = v => Math.max(0, Math.min(1, v));
    if (outcome === "done")
        return {kind: "fill", value: 1};
    if (item.progress !== null)
        return {kind: "fill", value: clamp(item.progress)};
    if (item.ends !== null && item.started !== null && item.ends > item.started)
        return {kind: "fill", value: clamp((nowMs - item.started) / (item.ends - item.started))};
    if (item.ends === null && item.started === null && outcome !== "stopped" && item.kind !== "call")
        return {kind: "pulse"};
    return {kind: "none"};
}

// ---- the capsule's place (ADR-0074 P4) ----

// Its width: what its row needs, at least the item's own width, at most `maxWidth` (ongoing.capsuleMaxWidth).
function capsuleWidth(contentWidth, itemWidth, maxWidth) {
    return Math.min(maxWidth, Math.max(itemWidth, contentWidth));
}

// Its left edge: under the item's leading edge, never centred, shifted only to stay within the screen's margins.
function capsuleX(itemX, width, screenWidth, insetLeft, insetRight) {
    return Math.max(insetLeft, Math.min(itemX, screenWidth - insetRight - width));
}

// Where it grows from, in its own coordinates: under the item's centre (kept on the capsule), on the bar's lower edge, `gap`
// above the capsule's top.
function sproutOrigin(itemX, itemWidth, x, width, gap) {
    return {x: Math.max(0, Math.min(width, itemX + itemWidth / 2 - x)), y: -gap};
}

// The smallest whole number of logical pixels that is also a whole number of device pixels at `ratio` (1 at 1x and 2x, 4 at
// 1.25, 2 at 1.5): a popup's origin, which Wayland gives in whole logical pixels, on that step stays on the device grid.
function gridStep(ratio) {
    const r = ratio > 0 ? ratio : 1;
    for (let n = 1; n <= 8; n++) {
        if (Math.abs(n * r - Math.round(n * r)) < 0.01)
            return n;
    }
    return 1;
}

// The popup of the bar's surface that holds the capsule and its shadow: from the bar's top (the shadow is never cut along the
// bar), `margin` (the shadow's reach) round the capsule, within the screen, its left edge on the device grid. Returns
// {left, width, height, capsuleX} (capsuleX: the capsule's left edge in the popup).
function frame(x, width, top, height, screenWidth, margin, ratio) {
    const step = gridStep(ratio);
    const left = Math.max(0, Math.floor(Math.max(0, x - margin) / step) * step);
    const right = Math.min(screenWidth, Math.ceil(x + width + margin));
    return {left: left, width: Math.max(1, right - left), height: Math.ceil(top + height + margin), capsuleX: x - left};
}

// The capsule as drawn while it scales about `origin` (its own coordinates) by `scale`, in the popup's coordinates: the blur
// region follows it (a region that follows an item ignores its scale: UI audit of 2026-12-12, O6).
function scaledRect(x, y, width, height, origin, scale) {
    return {
        x: x + origin.x * (1 - scale),
        y: y + origin.y * (1 - scale),
        width: width * scale,
        height: height * scale
    };
}
