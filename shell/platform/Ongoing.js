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
    call: "handset",
    progress: "activity",
    // The shell's own (shell/notifications/Countdowns.qml), never an application's: not in `kinds`.
    // The clock, as a timer's: the bell of the menu bar says that a notification came unseen.
    reminder: "clock",
    // A display connected without wires (shell/services/WirelessDisplay.qml).
    display: "display",
    // The phone as a camera (shell/services/PhoneCamera.qml), never an application's either.
    camera: "camera",
    // The next event of the day (shell/notifications/Day.qml) and the files held for a moment (shell/services/HeldFiles.qml).
    event: "clock",
    files: "download",
    // The track that plays, in the capsule alone (musicItem).
    music: "now-playing"
};

// The symbol of an item in the capsule: its own when it has one (messageItem, an event), else its kind's.
function glyphOf(item) {
    return !item ? "" : item.symbol ? item.symbol : symbolOf(item.kind);
}

function symbolOf(kind) {
    return symbols[kind] !== undefined ? symbols[kind] : symbols.progress;
}

function isKey(id) {
    return typeof id === "string" && /^[0-9a-f]{16}$/.test(id);
}

// ---- the shell's own activities: its timers and reminders (docs/specs/notifications.md), what an agent was allowed (docs/specs/act.md), a display
// connected without wires (docs/specs/wireless-display.md) ----
// They stand beside the applications' in the same item, capsule and popover, under ids no application can have: fffffffffffe for the
// timers and reminders, which come and go together (withOwn), fffffffffffd for the others, each of which `stays` until its own end.

function isOwnId(id) {
    return typeof id === "string" && /^fffffffffff[de][0-9a-f]{4}$/.test(id);
}

function ownId(n) {
    return "fffffffffffe" + (n & 0xffff).toString(16).padStart(4, "0");
}

// {n, kind: "timer" | "reminder", title, subtitle, started, ends, left, actions: [{id, label}]}. A paused timer (`left`, what it has left)
// tells no time that runs: nothing ticks for it, and it has no end to ring at.
function ownItem(o) {
    const held = o.kind === "timer" && typeof o.left === "number";
    return {id: ownId(o.n), app: "", kind: o.kind, title: o.title, subtitle: o.subtitle, progress: held ? Math.max(0, Math.min(1, 1 - o.left / Math.max(1, o.ends - o.started))) : null,
        started: o.kind === "timer" && !held ? o.started : null, ends: held ? null : o.ends, left: held ? o.left : null, actions: o.actions, redacted: false, own: true};
}

// {n, title, subtitle, actions, kind}: an agent that may change this desktop (shell/agent/Agreement.qml), a display connected without wires
// (kind "display"), or the phone as a camera (kind "camera", shell/services/PhoneCamera.qml). It has a Stop that must stay at hand.
function agreementItem(o) {
    return {id: "fffffffffffd" + (o.n & 0xffff).toString(16).padStart(4, "0"), app: "", kind: ["display", "camera", "event", "files"].includes(o.kind) ? o.kind : "progress",
        symbol: o.symbol, text: o.text, title: Bridge.plainText(o.title, limits.title),
        subtitle: Bridge.plainText(o.subtitle, limits.subtitle), progress: null, started: null, ends: o.ends !== undefined ? o.ends : null, actions: o.actions, redacted: false, own: true, stays: true,
        still: o.kind === "files"}; // they wait: nothing goes on
}

function agreementNumber(id) {
    return parseInt(id.slice(-4), 16);
}

// The state with exactly these timers and reminders of the shell's own (what the applications publish and an agreement stay).
function withOwn(state, list) {
    const items = {};
    let seq = state.seq;
    for (const id in state.items) {
        if (!isOwnId(id) || state.items[id].stays === true)
            items[id] = state.items[id];
    }
    for (const it of list) {
        const known = state.items[it.id];
        items[it.id] = Object.assign({}, it, {seq: known !== undefined ? known.seq : ++seq, reached: false, rang: false});
    }
    return {items: items, seq: seq};
}

function isActionId(id) {
    return typeof id === "string" && /^[a-z][a-z0-9-]{0,31}$/.test(id);
}

function timeOrNull(value) {
    return typeof value === "number" && isFinite(value) && Math.floor(value) === value && value > 0 ? value : null;
}

// A parsed "ongoing" JSON object -> {id, app, kind, title, subtitle, progress, started, ends, actions, redacted}, or null.
function parse(msg) {
    if (!msg || typeof msg !== "object" || !isKey(msg.id) || isOwnId(msg.id) || kinds.indexOf(msg.kind) < 0)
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

// ---- a phone's call (R-6.16.1, docs/specs/connect.md: Grassfield Connect alone tells one; an application's call has none of it) ----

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

// Who a phone's call is with, in its bar item beside the time: neither a click nor the pointer is needed to know. "" while it rings (its
// capsule says it, with the buttons) and in a locked session.
function barName(item) {
    return isPhoneCall(item) && !rings(item) && item.ended !== true && !item.redacted ? item.title : "";
}

// Those of `list` (by start) that give way to nothing: an agreement's, whose Stop must stay at hand, a phone's call that rings, whose capsule
// hangs under its item, and one that goes on, under any number of downloads. One: a phone gives a call for each person of a conference.
function holding(list) {
    const calls = list.filter(isPhoneCall), call = calls.filter(it => it.phase === "active").pop() ?? calls.pop();
    return list.filter(it => it.stays === true || it === call || rings(it));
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

// `state` is not changed. A new activity past limits.activities is dropped, but the shell's own. An item keeps two marks for the capsule's moments
// (ADR-0074): `reached`, its progress was at 1 in some update (an end after it is "done"), and `rang`, its timer's end was
// already a moment (cleared when the app moves the end).
function apply(state, item) {
    const items = Object.assign({}, state.items);
    const known = items[item.id];
    if (!known && item.own !== true && Object.keys(items).length >= limits.activities)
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

// Without the activities of one source: "" the applications' (the menu bridge), "connect" those of Grassfield Connect. The shell's own
// always stay.
function without(state, source) {
    const items = {};
    for (const id of Object.keys(state.items)) {
        if (state.items[id].own === true || (state.items[id].source || "") !== source)
            items[id] = state.items[id];
    }
    return {items: items, seq: state.seq};
}

// Oldest first.
function ordered(state) {
    return Object.keys(state.items).map(k => state.items[k]).sort((a, b) => a.seq - b.seq);
}

// The menu bar's items: the `max` most recently started, left to right in the order they started. Those that hold their place are
// always among them.
function barItems(state, max) {
    const all = ordered(state);
    const first = holding(all);
    let room = Math.max(0, max - first.length);
    const kept = all.slice().reverse().filter(it => first.includes(it) || room-- > 0);
    return kept.reverse();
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
    if (typeof item.left === "number")
        return {kind: "time", text: duration(Math.ceil(item.left / 1000))};
    // A reminder says its hour in words, not a countdown.
    if (item.own === true && item.kind !== "timer")
        return {kind: "none"};
    if (item.ends !== null)
        return {kind: "time", text: duration(Math.ceil((item.ends - nowMs) / 1000))};
    if (item.started !== null)
        return {kind: "time", text: duration((nowMs - item.started) / 1000)};
    if (item.progress !== null)
        return {kind: "percent", value: Math.floor(item.progress * 100)};
    return {kind: "none"};
}

// The text of a menu bar item: `compact`, but the shell's own activities count in whole minutes until the last one ({kind: "minutes",
// value}), so that a timer nobody looks at does not wake the computer every second. The capsule and the popover say the seconds.
function barText(item, nowMs) {
    if (typeof item.text === "string")
        return item.text !== "" ? {kind: "time", text: item.text} : {kind: "none"};
    if (item.own !== true || item.ends === null)
        return compact(item, nowMs);
    const left = item.ends - nowMs;
    // An event that has begun: its hours say the rest.
    if (item.kind === "event" && left <= 0)
        return {kind: "none"};
    if (item.kind === "timer" && left <= MINUTE)
        return compact(item, nowMs);
    return {kind: "minutes", value: Math.max(1, Math.ceil(left / MINUTE))};
}

var MINUTE = 60000;

// How long until a time shown moves (ms), 0 when none does: a second (`stepMs`) for an application's time and for a timer in its last
// minute, else the shell's own next whole minute. `watched`: a capsule or a popover shows the seconds; `hidden`: the session is locked
// (the bar is under the lock, and the shell's own timers ring by their own clock).
function nextTick(items, nowMs, watched, hidden, stepMs) {
    let wait = 0;
    for (const it of items) {
        if (it.ends === null && it.started === null)
            continue;
        let own = stepMs;
        if (it.own === true) {
            if (hidden)
                continue;
            const left = it.ends - nowMs;
            if (it.kind !== "timer" || left > MINUTE && !watched)
                own = left <= 0 ? MINUTE : left % MINUTE + 1;
        }
        wait = wait === 0 ? own : Math.min(wait, own);
    }
    return wait;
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
    return ordered(state).filter(it => it.kind === "timer" && it.own !== true && !it.redacted && !it.rang && it.ends !== null && it.ends <= nowMs && nowMs - it.ends <= freshMs);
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

// ---- what is no activity but shows in the capsule (ADR-0074 amendment 3, owner decision Q-191) ----

var MUSIC = "music";
var messageMark = "message-";
function isMessage(id) {
    return typeof id === "string" && id.indexOf(messageMark) === 0;
}

// The track that plays or is paused: {title, artist, app, playing, position, length} (seconds; a length of 0: a radio, no line).
function musicItem(o) {
    const known = o.length > 0 && o.position >= 0;
    return {id: MUSIC, app: o.app, kind: "music", title: Bridge.plainText(o.title, limits.title), subtitle: Bridge.plainText(o.artist, limits.subtitle), progress: known ? Math.min(1, o.position / o.length) : null,
        started: null, ends: null, actions: [], redacted: false, own: true, still: !known, text: known ? duration(o.position) : ""};
}

// What was just changed, by a key or a cable: {kind, symbol, title, level (0 to 1, or -1: none), text}. It says itself, and goes.
function messageItem(o) {
    return {id: messageMark + o.kind, app: "", kind: o.kind, symbol: o.symbol, title: Bridge.plainText(o.title, limits.title), subtitle: "", progress: o.level >= 0 ? Math.min(1, o.level) : null, started: null, ends: null, actions: [],
        redacted: false, own: true, still: true, text: o.text};
}

// The capsule a bar shows: {id, outcome, large} (outcome null when no moment of that activity is shown), or null. A phone that rings comes
// before all. Then the one a click opened (`open`), whole; then what was just changed (`message`, its id or ""); then the item the
// pointer rests on (or the keyboard's ring is on), before a moment of another activity: the person looks at it; on the moment's own item
// the moment stays with its word. `momentShown` is the shown moment when this bar is on the active display, else null.
function capsuleOf(momentShown, restingId, open, message) {
    const of = (id, large) => ({id: id, outcome: momentShown && momentShown.id === id ? momentShown.outcome : null, large: large});
    if (momentShown && rings(momentShown.item))
        return of(momentShown.id, false);
    if (open)
        return of(open, true);
    if (message)
        return of(message, false);
    if (restingId)
        return of(restingId, false);
    return momentShown ? of(momentShown.id, false) : null;
}

// The small drop beside the open capsule: the other activity of `items` that started last, or null. A permanent notice (what was allowed to
// an agent, a wireless display, the phone as a camera) has its Stop in its own item, and says nothing here.
function besideOf(items, id) {
    const others = items.filter(i => i.id !== id && !isMessage(i.id) && i.ended !== true && (i.stays !== true || i.kind === "event" || i.kind === "files"));
    return others.length > 0 ? others[others.length - 1] : null;
}

// What follows the title: {kind: "check"} (done: a check symbol), {kind: "word", word: "stopped"}, else the item's own compact
// text (a time, a percent, or none). Every state says itself by a word or a shape besides its colour (R-8.4).
function trailingOf(item, outcome, nowMs) {
    if (outcome === "done")
        return {kind: "check"};
    if (outcome === "stopped")
        return {kind: "word", word: "stopped"};
    if (typeof item.text === "string")
        return item.text !== "" ? {kind: "time", text: item.text} : {kind: "none"};
    return item.kind === "event" ? barText(item, nowMs) : compact(item, nowMs);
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
    if (item.ends === null && item.started === null && outcome !== "stopped" && item.kind !== "call" && item.still !== true)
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
