.pragma library
.import Grassfield.Ui as Ui
.import "Ranking.js" as Ranking
.import "../platform/Minimized.js" as Minimized

// The closed list of what Search may set (ADR-0094 D-10, docs/specs/command-palette.md section 3.9). Pure: no QML, no service;
// Steps.qml reads and sets the states. A step is {action, value}, and for an action on a window either `window` (its address, hex
// without 0x) or `app` (a desktop entry's id: the window of that app used last). It sets a state and never toggles one, so that
// running it twice changes nothing the second time and that what was there before can be put back.

// What these do shows itself, or takes the screen: who asked for it makes room (docs/specs/jose.md section 14).
const SHOWN = ["open", "folder", "settings", "capture", "place", "arrange", "minimize"];

const ACTIONS = {
    appearance: {values: ["light", "dark", "auto"]},
    volume: {min: 0, max: 100}, // whole per cent
    mute: {values: ["on", "off"]},
    media: {values: ["play", "pause", "next", "previous"]},
    calm: {values: ["on", "off", "hour", "tomorrow"]},
    nightlight: {values: ["on", "off"]},
    open: {app: true}, // the value is a desktop entry's id
    settings: {values: Ui.SearchIndex.pages().concat(Ui.SearchIndex.places()).map(p => p.id)},
    place: {values: Minimized.tilePlaces, window: true},
    arrange: {values: Minimized.arrangeLayouts, window: true},
    minimize: {values: ["on"], window: true},
    // In Grassfield's own apps (ADR-0123 D-8). None of them deletes or sends, and none can be put back: a window opened, a memo is there.
    folder: {values: ["home", "desktop", "documents", "downloads", "pictures", "music", "videos", "trash"]},
    memo: {text: 300}, // a new memo with these words, the person's own
    capture: {values: ["screen", "window", "area", "record", "color", "ruler", "draw"]} // the tool opens: the person takes the picture
};

function isAppId(id) {
    return typeof id === "string" && id.length > 0 && id.length <= 256 && !/[\u0000-\u001f\u007f]/.test(id);
}

// Whether the step says which window, in one way only.
function namesWindow(step) {
    return step.app === undefined ? /^[0-9a-f]{1,16}$/.test(step.window) : step.window === undefined && isAppId(step.app);
}

// A step of the list, with nothing more in it than the list says.
function valid(step) {
    if (step === null || typeof step !== "object" || Array.isArray(step) || typeof step.action !== "string")
        return false;
    if (!Object.prototype.hasOwnProperty.call(ACTIONS, step.action))
        return false;
    const a = ACTIONS[step.action];
    const fields = a.window ? ["action", "value", "window", "app"] : ["action", "value"];
    if (Object.keys(step).some(k => fields.indexOf(k) < 0) || a.window && !namesWindow(step))
        return false;
    if (a.app)
        return isAppId(step.value);
    if (a.text !== undefined)
        return typeof step.value === "string" && step.value.trim() !== "" && step.value.length <= a.text && !/[\u0000-\u001f\u007f-\u009f]/.test(step.value);
    if (a.values !== undefined)
        return a.values.indexOf(step.value) >= 0;
    return Number.isInteger(step.value) && step.value >= a.min && step.value <= a.max;
}

// ---- Steps the person keeps (docs/specs/keep.md) ----

// More steps than this are not one command.
const MAX_STEPS = 8;

// Whether a list can be kept: not one that writes a memo, whose words are for once.
function keepable(steps) {
    return steps.length > 0 && steps.length <= MAX_STEPS && steps.every(s => ACTIONS[s.action].text === undefined);
}

// A step as commands.json holds it: a window has no address there, it is the app's, or the one in front when the command runs.
function validKept(step) {
    if (step === null || typeof step !== "object" || Array.isArray(step))
        return false;
    if (step.front === undefined)
        return step.window === undefined && valid(step) && keepable([step]);
    return step.front === true && step.window === undefined && step.app === undefined && Object.keys(step).length === 3 && valid({action: step.action, value: step.value, window: "0"});
}

function toKept(step) {
    return step.window !== undefined ? {action: step.action, value: step.value, front: true} : Object.assign({}, step);
}

// The step to run, for the window in front (`front`: its address, "" for none): null when there is no such window.
function fromKept(step, front) {
    if (step.front !== true)
        return Object.assign({}, step);
    return front !== "" ? {action: step.action, value: step.value, window: front} : null;
}

// Whether `state` (Steps.qml `state(step)`) already is what the step asks. Another track is never "already there"; Calm for a time
// is set again, for the new time. An app and a page are opened again, which brings them forward; a window is placed again: what the
// shell last read of its place can be old.
function holds(step, state) {
    switch (step.action) {
    case "appearance":
    case "volume":
        return state === step.value;
    case "mute":
    case "nightlight":
    case "minimize":
        return state === (step.value === "on");
    case "media":
        return step.value === "play" ? state === true : step.value === "pause" ? state === false : false;
    case "calm":
        // On without an end, or off.
        return step.value === "off" ? !state.on : step.value === "on" ? state.on && state.until === 0 : false;
    }
    return false;
}

// The volume a query asks for ("volume 40", "set the volume to 40 %", "40% volume"), 0 to 100, or -1. Exactly one whole number and one
// of `names` (the localized words for it); every other word must be one of `fillers`, so that a file named "volume 2 notes" stays a
// file. A sign before the number is a change, not a level: it is not read.
function volumeAsked(query, names, fillers) {
    const text = String(query);
    if (/[-+−.,]\s*\d|\d[.,]/.test(text))
        return -1;
    const known = names.map(Ui.SearchIndex.fold);
    const others = fillers.map(Ui.SearchIndex.fold);
    let level = -1;
    let named = false;
    for (const word of Ui.SearchIndex.fold(text).split(" ")) {
        if (/^\d{1,3}$/.test(word)) {
            if (level >= 0)
                return -1;
            level = Number(word);
        } else if (known.indexOf(word) >= 0) {
            named = true;
        } else if (others.indexOf(word) < 0) {
            return -1;
        }
    }
    return named && level <= ACTIONS.volume.max ? level : -1;
}

// The app a person's own word means among `apps` (Search's records: {id, name, genericName, comment, keywords}), by Search's own
// ranking without what was picked before: {app} when one comes first, {several: [names]} when some come first together, {} for none.
// `least`: the score under which a match is not one (65: the start of a word of the name).
function findApp(word, apps, least) {
    const hits = Ranking.rank(apps, word, null, 0).filter(h => h.score >= least);
    if (hits.length === 0)
        return {};
    const first = hits.filter(h => h.score === hits[0].score);
    return first.length === 1 ? {app: first[0].app} : {several: first.map(h => h.app.name)};
}

// The words of `list` without those of `fillers` at both ends.
function trimmed(list, fillers) {
    let from = 0;
    let to = list.length;
    while (from < to && fillers.indexOf(list[from]) >= 0)
        from++;
    while (to > from && fillers.indexOf(list[to - 1]) >= 0)
        to--;
    return list.slice(from, to);
}

// The window a query names ("files left", "put Files on the left", "minimize files"): {action, value, app} or null. `t`: {places
// (place -> its localized name), minimize: [words], fillers: [words]}, `open`: the apps that have a window, as records. Every word
// must be understood: the place, the start of one open app's name, and link words around them.
function windowAsked(query, t, open) {
    const words = Ui.SearchIndex.fold(query).split(" ");
    const fillers = t.fillers.map(Ui.SearchIndex.fold);
    const asks = Object.keys(t.places).map(p => ({action: "place", value: p, words: Ui.SearchIndex.fold(t.places[p]).split(" ")}))
        .concat(t.minimize.map(w => ({action: "minimize", value: "on", words: Ui.SearchIndex.fold(w).split(" ")})));
    // "Top Left" before "Left".
    asks.sort((a, b) => b.words.length - a.words.length);
    for (const ask of asks) {
        for (let i = 0; i + ask.words.length <= words.length; i++) {
            if (ask.words.some((w, k) => words[i + k] !== w))
                continue;
            const name = [trimmed(words.slice(0, i), fillers), trimmed(words.slice(i + ask.words.length), fillers)].filter(part => part.length > 0);
            const found = name.length === 1 ? findApp(name[0].join(" "), open, 65) : {};
            if (found.app !== undefined)
                return {action: ask.action, value: ask.value, app: found.app};
        }
    }
    return null;
}

// ---- Undo ----
//
// A record is what a run kept of a step: {step, address (of its window, "" for none), before, after, woke (a level that gave a muted
// output its sound back)}. `before` and `after` are its state (Steps.qml `state`) read around it; for a window that is placed or arranged,
// `before` is where every window was (WindowTiling.parsePlaces), null when it could not be read.

// Whether a step can be put back at all: what opened, a memo and another track cannot.
function undoable(step) {
    return ["open", "settings", "folder", "memo", "capture"].indexOf(step.action) < 0 && !(step.action === "media" && (step.value === "next" || step.value === "previous"));
}

// Whether the undo of `record` has something to put back: it can be, what was there is known, and it was another state.
function leavesUndo(record) {
    if (!undoable(record.step))
        return false;
    if (record.step.action === "place" || record.step.action === "arrange")
        return record.before !== null;
    return record.woke === true || !holds(record.step, record.before);
}

// Whether `record` set what was there already: nothing of it is left to put back.
function changedNothing(record) {
    return undoable(record.step) && record.step.action !== "place" && record.step.action !== "arrange" && !leavesUndo(record);
}

// The value that sets `state` again (the steps with values of their own words).
function valueOf(action, state) {
    switch (action) {
    case "mute":
    case "nightlight":
        return state ? "on" : "off";
    case "media":
        return state ? "play" : "pause";
    }
    return state;
}

// Whether what `record` set is still there: `now` is the state read again. Otherwise the person chose something else since.
function kept(record, now) {
    if (record.step.action === "calm" && (record.step.value === "hour" || record.step.value === "tomorrow"))
        return now.on && now.until === record.after.until;
    return holds(record.step, now);
}

// What puts back the records of a run but its windows' places, last first: [{record (the last one of its action, or of its window),
// before (what was there ahead of the first one)}].
function statesBack(records) {
    const out = [];
    // A level that gave the sound back set two states.
    const states = [];
    for (const r of records) {
        if (r.woke === true)
            states.push({step: {action: "mute", value: "off"}, address: r.address, before: true, after: false});
        states.push(r);
    }
    for (const r of states) {
        if (r.step.action === "place" || r.step.action === "arrange" || !leavesUndo(r))
            continue;
        const known = out.findIndex(b => b.record.step.action === r.step.action && b.record.address === r.address);
        const before = known >= 0 ? out.splice(known, 1)[0].before : r.before;
        out.push({record: r, before: before});
    }
    return out.reverse();
}

function sameSpot(a, b) {
    return a === null || b === null ? a === b : a.place === b.place && a.layout === b.layout && a.zone === b.zone;
}

// Where the windows of a run go back, last first: [{address, to}], `to` null (its size and place before it was tiled) or {place, layout,
// zone}. `now` is where every window is. A window the person moved since stays there; so does one that already is where it was.
function placesBack(records, now) {
    const moved = new Map();
    const at = address => now[address] ?? null;
    const note = (address, before, there) => {
        const first = moved.has(address) ? moved.get(address).before : before[address] ?? null;
        moved.delete(address);
        moved.set(address, {before: first, there: there});
    };
    for (const r of records) {
        if (r.step.action !== "place" && r.step.action !== "arrange" || !leavesUndo(r))
            continue;
        const here = at(r.address);
        if (r.step.action === "place") {
            note(r.address, r.before, r.step.value === "previous" ? here === null : here !== null && here.place === r.step.value);
            continue;
        }
        const arranged = here !== null && here.layout === r.step.value;
        note(r.address, r.before, arranged);
        // The other windows the arrangement took: those of its group now.
        for (const address of Object.keys(now)) {
            if (arranged && here.group > 0 && address !== r.address && now[address].group === here.group)
                note(address, r.before, true);
        }
    }
    return Array.from(moved).filter(([address, m]) => m.there && !sameSpot(m.before, at(address))).map(([address, m]) => ({address: address, to: m.before})).reverse();
}
