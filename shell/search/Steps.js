.pragma library
.import "Commands.js" as Commands

// The closed list of what Search may set (ADR-0094 D-10, docs/specs/command-palette.md section 3.9). Pure: no QML, no service;
// Steps.qml reads and sets the states. A step is {action, value}. It sets a state and never toggles one, so that running it twice
// changes nothing the second time and that what was there before can be put back.

const ACTIONS = {
    appearance: {values: ["light", "dark", "auto"]},
    volume: {min: 0, max: 100}, // whole per cent
    mute: {values: ["on", "off"]},
    media: {values: ["play", "pause", "next", "previous"]},
    calm: {values: ["on", "off", "hour", "tomorrow"]},
    nightlight: {values: ["on", "off"]}
};

// A step of the list, with nothing more in it than the list says.
function valid(step) {
    if (step === null || typeof step !== "object" || Array.isArray(step) || typeof step.action !== "string")
        return false;
    if (!Object.prototype.hasOwnProperty.call(ACTIONS, step.action) || Object.keys(step).some(k => k !== "action" && k !== "value"))
        return false;
    const a = ACTIONS[step.action];
    if (a.values !== undefined)
        return a.values.indexOf(step.value) >= 0;
    return Number.isInteger(step.value) && step.value >= a.min && step.value <= a.max;
}

// Whether `state` (Steps.qml `state(action)`) already is what the step asks. Another track is never "already there"; Calm for a time
// is set again, for the new time.
function holds(step, state) {
    switch (step.action) {
    case "appearance":
    case "volume":
        return state === step.value;
    case "mute":
    case "nightlight":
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
