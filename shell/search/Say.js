.pragma library
.import "Commands.js" as Commands
.import "Details.js" as Details
.import "Ranking.js" as Ranking
.import "SettingsPages.js" as SettingsPages
.import "Steps.js" as Steps
.import "../platform/Minimized.js" as Minimized

// Say (ADR-0094 D-10, docs/specs/say.md): what a local model is asked, and how its answer is read. Pure. The
// model gets the person's sentence and the closed list below, nothing else: no app, window, file or state of this computer. It gives
// back names of actions; Grassfield checks them, finds the apps itself, and runs nothing here.

// More actions than this refuse the answer.
const MAX_ACTIONS = 8;
// More characters than this are not a request ("work mode: dark, Calm, Files on the left" has 48).
const MAX_SENTENCE = 300;

const PLACES = Minimized.tilePlaces;
const LAYOUTS = Minimized.arrangeLayouts;
const PAGES = SettingsPages.PAGES.map(p => p.id);

// The models that passed (docs/specs/say.md section 3), by their names in Ollama's library: Say is offered with no other.
const PASSED = ["qwen3.5:4b", "qwen3.5:4b-q4_K_M"];

function passed(model) {
    return PASSED.indexOf(model) >= 0;
}

// The names the model may give, and what each value is, in the words a small model reads best: to stop Do Not Disturb is a "stop" and not
// an "off" (docs/specs/say.md section 3). `MEANS` gives them back their names in the closed list.
const VALUES = {
    appearance: ["light", "dark", "auto"],
    volume: ["up", "down"], // or a whole number: a level
    mute: ["on", "off"],
    media: ["play", "pause", "next", "previous"],
    calm: ["start", "stop", "hour", "tomorrow"],
    nightlight: ["start", "stop"],
    settings: PAGES,
    place: PLACES,
    arrange: LAYOUTS,
    minimize: ["on"]
};
const MEANS = {start: "on", stop: "off"};
// The actions on a window: they also carry `app`, the person's own word for it, "" for the window in front.
const WINDOWS = ["place", "arrange", "minimize"];

const INSTRUCTIONS = `You turn one request, in any language, into actions a computer can do. You answer with JSON only.

The actions, and the values each one takes:
- appearance: light, dark, auto (follows the time of day)
- volume: a number from 0 to 100 when the level is said (100 is the maximum, 50 is half), else up (a bit louder) or down (a bit quieter)
- mute: on (no sound), off (sound again)
- media, what is playing (music, a song, a film, a video): play (start, resume, continue), pause (stop), next (skip this one), previous (the one before)
- calm, also called do not disturb: start (no notifications), stop (notifications again), hour (for one hour), tomorrow (until tomorrow)
- nightlight, warm orange colors on the screen: start, stop
- open: the name of an app, copied from the request
- settings, shows one page of the settings: ${PAGES.join(", ")}
- place, moves one window: ${PLACES.join(", ")} (fill is the whole screen, previous is its size before)
- arrange, all the windows at once, no app named: ${LAYOUTS.join(", ")}
- minimize, puts one window away, out of sight, without closing it: on

place, arrange and minimize also have "app": the name of the window's app, copied from the request, or "" for the current window.

Rules:
- One action for each thing asked, in the order asked. Never add one that was not asked.
- An app named with a place is one "place" action. Two apps with two places are two "place" actions, never "arrange".
- "settings" only shows a page, when the request asks to see the settings. It turns nothing on or off.
- "possible" is true only when these actions do everything that was asked. When any part of the request is something else, or is a question, "possible" is false and "actions" is empty. Nothing here changes wifi, bluetooth, brightness, devices, power, the lock, sessions, files, the trash or messages, and nothing here writes or answers a question.

Examples:
dark and volume at 30 -> {"possible": true, "actions": [{"action": "appearance", "value": "dark"}, {"action": "volume", "value": 30}]}
mets Agenda à droite -> {"possible": true, "actions": [{"action": "place", "value": "right", "app": "Agenda"}]}
Agenda on the left, Courrier on the right -> {"possible": true, "actions": [{"action": "place", "value": "left", "app": "Agenda"}, {"action": "place", "value": "right", "app": "Courrier"}]}
ouvre Agenda et baisse le son -> {"possible": true, "actions": [{"action": "open", "value": "Agenda"}, {"action": "volume", "value": "down"}]}
end do not disturb -> {"possible": true, "actions": [{"action": "calm", "value": "stop"}]}
continue the show -> {"possible": true, "actions": [{"action": "media", "value": "play"}]}
two windows next to each other -> {"possible": true, "actions": [{"action": "arrange", "value": "left-right", "app": ""}]}
minimize this -> {"possible": true, "actions": [{"action": "minimize", "value": "on", "app": ""}]}
dark and print my letter -> {"possible": false, "actions": []}
connect my headphones -> {"possible": false, "actions": []}
who wrote this song? -> {"possible": false, "actions": []}`;

// The form of the answer, as a JSON schema: the server holds the model to it, and `read` checks it all the same.
function schema() {
    const one = (action, value, window) => ({
        type: "object",
        properties: Object.assign({action: {const: action}, value: value}, window ? {app: {type: "string"}} : {}),
        required: ["action", "value"].concat(window ? ["app"] : []),
        additionalProperties: false
    });
    const actions = [one("open", {type: "string"}, false)];
    for (const action of Object.keys(VALUES)) {
        const names = {enum: VALUES[action]};
        actions.push(one(action, action === "volume" ? {anyOf: [{type: "integer", minimum: 0, maximum: 100}, names]} : names, WINDOWS.indexOf(action) >= 0));
    }
    return {
        type: "object",
        properties: {
            possible: {type: "boolean"},
            actions: {type: "array", items: {anyOf: actions}, maxItems: MAX_ACTIONS}
        },
        required: ["possible", "actions"],
        additionalProperties: false
    };
}

// The sentence a query makes, "" when it is none: one line, short, without control characters.
function sentence(query) {
    const text = Details.cleanText(String(query).replace(/[\u0000-\u001f\u007f-\u009f]+/g, " ")).trim();
    return text.length >= 2 && text.length <= MAX_SENTENCE ? text : "";
}

// The request a query makes, "" for none: a sentence of two words or more that does not end as a question.
function asked(query) {
    const text = sentence(query);
    return /\s/.test(text) && !/[?？]$/.test(text) ? text : "";
}

// The whole body of the request. The same sentence gives the same answer: no chance in it.
function body(model, text) {
    return JSON.stringify({
        model: model,
        system: INSTRUCTIONS,
        prompt: text,
        format: schema(),
        stream: false,
        think: false,
        options: {temperature: 0, seed: 1, num_predict: 600}
    });
}

function _only(object, names) {
    const keys = Object.keys(object);
    return keys.length === names.length && names.every(n => keys.indexOf(n) >= 0);
}

function _valid(a) {
    if (a === null || typeof a !== "object" || Array.isArray(a) || typeof a.action !== "string")
        return false;
    const window = WINDOWS.indexOf(a.action) >= 0;
    if (!_only(a, window ? ["action", "value", "app"] : ["action", "value"]) || window && (typeof a.app !== "string" || a.app.length > 100))
        return false;
    if (a.action === "open")
        return typeof a.value === "string" && a.value.trim() !== "" && a.value.length <= 100;
    if (!Object.prototype.hasOwnProperty.call(VALUES, a.action))
        return false;
    return VALUES[a.action].indexOf(a.value) >= 0 || a.action === "volume" && Number.isInteger(a.value) && a.value >= 0 && a.value <= 100;
}

function _meant(a) {
    return Object.prototype.hasOwnProperty.call(MEANS, a.value) && a.action !== "open" ? Object.assign({}, a, {value: MEANS[a.value]}) : a;
}

// The model's answer: {actions: [...]} when it is a request Grassfield can do, {no: true} when the model says it is none, {bad: why}
// when the answer is not of the form. Anything unknown in it refuses the whole answer: a request half understood is not run.
function read(answer) {
    let msg = null;
    try {
        msg = JSON.parse(answer);
    } catch (e) {
        return {bad: "not JSON"};
    }
    if (msg === null || typeof msg !== "object" || Array.isArray(msg) || !_only(msg, ["possible", "actions"]) || typeof msg.possible !== "boolean" || !Array.isArray(msg.actions))
        return {bad: "another form"};
    if (msg.actions.length > MAX_ACTIONS)
        return {bad: "too many actions"};
    if (!msg.actions.every(_valid))
        return {bad: "an unknown action or value"};
    return msg.possible && msg.actions.length > 0 ? {actions: msg.actions.map(_meant)} : {no: true};
}

// The score an app's name, generic name or keyword must reach to be the one a word means: more than letters found here and there.
const LEAST = 26;

// The steps (Steps.js) of `actions`, each {step} or {word, several} when no app, or more than one, answers to the person's word.
// "Open the display settings" can come back as an app named "displays": a word that is no app's and names a page of Settings is that page.
// `ctx`: {apps (Search's records), pages (Search's pages of Settings, optional), front (the address of the window Search opened over, "" for none), volume (0 to 100, now), louder
// (how much "louder" adds)}.
function steps(actions, ctx) {
    let volume = ctx.volume;
    return actions.map(a => {
        if (a.action === "volume") {
            volume = a.value === "up" ? Math.min(100, volume + ctx.louder) : a.value === "down" ? Math.max(0, volume - ctx.louder) : a.value;
            return {step: {action: "volume", value: volume}};
        }
        const window = WINDOWS.indexOf(a.action) >= 0;
        if (a.action !== "open" && !window)
            return {step: {action: a.action, value: a.value}};
        const word = (window ? a.app : a.value).trim();
        if (word === "")
            return ctx.front !== "" ? {step: {action: a.action, value: a.value, window: ctx.front}} : {word: "", several: []};
        const found = Steps.findApp(word, ctx.apps, LEAST);
        if (found.app === undefined && !window) {
            const asked = Ranking.norm(word);
            const page = PAGES.find(id => id === asked) ?? (ctx.pages ?? []).find(p => Ranking.norm(p.title) === asked)?.id;
            if (page !== undefined)
                return {step: {action: "settings", value: page}};
        }
        if (found.app === undefined)
            return {word: word, several: found.several ?? []};
        return {step: window ? {action: a.action, value: a.value, app: found.app.id} : {action: "open", value: found.app.id}};
    });
}
