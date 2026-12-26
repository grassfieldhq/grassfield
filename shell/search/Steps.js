.pragma library
.import "Commands.js" as Commands
.import "Ranking.js" as Ranking
.import "SettingsPages.js" as SettingsPages
.import "../platform/Minimized.js" as Minimized

// The closed list of what Search may set (ADR-0094 D-10, docs/specs/command-palette.md section 3.9). Pure: no QML, no service;
// Steps.qml reads and sets the states. A step is {action, value}, and for an action on a window either `window` (its address, hex
// without 0x) or `app` (a desktop entry's id: the window of that app used last). It sets a state and never toggles one, so that
// running it twice changes nothing the second time and that what was there before can be put back.

const ACTIONS = {
    appearance: {values: ["light", "dark", "auto"]},
    volume: {min: 0, max: 100}, // whole per cent
    mute: {values: ["on", "off"]},
    media: {values: ["play", "pause", "next", "previous"]},
    calm: {values: ["on", "off", "hour", "tomorrow"]},
    nightlight: {values: ["on", "off"]},
    open: {app: true}, // the value is a desktop entry's id
    settings: {values: SettingsPages.PAGES.map(p => p.id)},
    place: {values: Minimized.tilePlaces, window: true},
    arrange: {values: Minimized.arrangeLayouts, window: true},
    minimize: {values: ["on"], window: true}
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
    if (a.values !== undefined)
        return a.values.indexOf(step.value) >= 0;
    return Number.isInteger(step.value) && step.value >= a.min && step.value <= a.max;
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
    const known = names.map(Commands.fold);
    const others = fillers.map(Commands.fold);
    let level = -1;
    let named = false;
    for (const word of Commands.fold(text).split(" ")) {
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
    const words = Commands.fold(query).split(" ");
    const fillers = t.fillers.map(Commands.fold);
    const asks = Object.keys(t.places).map(p => ({action: "place", value: p, words: Commands.fold(t.places[p]).split(" ")}))
        .concat(t.minimize.map(w => ({action: "minimize", value: "on", words: Commands.fold(w).split(" ")})));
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
