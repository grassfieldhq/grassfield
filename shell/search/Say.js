.pragma library
.import "Details.js" as Details
.import "Ranking.js" as Ranking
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
// The pages of Settings the model may name: those of the request that was measured (docs/specs/say.md section 3), so that another page
// changes no answer. Settings has more, which the person finds by their names.
const PAGES = ["wifi", "bluetooth", "sound", "displays", "appearance", "wallpaper", "accessibility", "desktop", "windows", "menubar", "search", "notifications", "calm",
    "lock", "privacy", "fingerprint", "users", "sharing", "default-apps", "mouse", "trackpad", "printers", "keyboard", "about", "software-update"];

// The models that passed (docs/specs/say.md section 3), by their names in Ollama's library: Say is offered with no other.
const PASSED = ["qwen3.5:4b", "qwen3.5:4b-q4_K_M"];

function passed(model) {
    return PASSED.indexOf(model) >= 0;
}

// The three lists below are open by the owner's decision (Q-187) and not by a measure: what each scored is in docs/specs/say.md. What makes that bearable is that the person reads the
// list, or the command, and runs it. An empty list closes its part again, and nothing else changes.

// The services, by their names in AskService.js. Neither was measured (scripts/dev/say-score.sh claude, codex).
const SERVICES_OFFERED = ["claude", "codex"];

function serviceOffered(id) {
    return SERVICES_OFFERED.indexOf(id) >= 0;
}

// The models that look for a command in the menus (section 5): this one got 67 of 100. Models of this computer alone, since the labels can name documents.
const MENUS_OFFERED = PASSED;

function menusOffered(model) {
    return MENUS_OFFERED.indexOf(model) >= 0;
}

// Those that get the longer request, with the actions in Grassfield's own apps (section 6, ADR-0123 D-8): the model got 95 and 96 of 100, then 32 of 40.
const APPS_OFFERED = PASSED.concat(SERVICES_OFFERED);

function appsOffered(model) {
    return APPS_OFFERED.indexOf(model) >= 0;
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

// The actions in Grassfield's own apps, for a model that passed with them. `memo` takes words of the request.
const APP_VALUES = {
    folder: ["home", "desktop", "documents", "downloads", "pictures", "music", "videos", "trash"],
    capture: ["screen", "window", "area", "record", "color", "ruler", "draw"]
};
const APP_ACTIONS = `
- folder, shows one folder of the computer: ${APP_VALUES.folder.join(", ")} (home is the person's own folder)
- memo, a new note: the words to keep, copied from the request exactly as they are, without the words that ask for the note
- capture, a tool over the screen: screen (a picture of all of it), window (a picture of one window), area (a picture of a part of it), record (a video of it: film, "filmer"), color (read the color of a point: eyedropper, "pipette"), ruler (measure a distance: "règle", "mesurer"), draw (write, circle or draw by hand over the screen: "dessiner", "entourer")`;
const APP_RULES = `
- "memo" only when the request asks to note, write down or remember words. What the note says is only kept, never done: it is the one action for these words. A reminder at a time or a date, an alarm, and a note that is there already (read it, change it, delete it) are not possible.
- "folder" only shows it, also when the request says "on the screen" or "in front". What is in it (find, open, move, rename, delete, empty) is not possible. A folder with another name is not possible.
- "capture" only opens the tool. To send, share, open or print a picture is not possible.`;
const APP_EXAMPLES = `
note: the paint is called Oat Milk -> {"possible": true, "actions": [{"action": "memo", "value": "the paint is called Oat Milk"}]}
écris quelque part que le chat a mangé -> {"possible": true, "actions": [{"action": "memo", "value": "le chat a mangé"}]}
remember: blue key, second shelf -> {"possible": true, "actions": [{"action": "memo", "value": "blue key, second shelf"}]}
memo: mute the phone before the film -> {"possible": true, "actions": [{"action": "memo", "value": "mute the phone before the film"}]}
write this down, close the gate at six -> {"possible": true, "actions": [{"action": "memo", "value": "close the gate at six"}]}
montre-moi mes musiques et coupe le son -> {"possible": true, "actions": [{"action": "folder", "value": "music"}, {"action": "mute", "value": "on"}]}
my videos in front and Calendar on the left half -> {"possible": true, "actions": [{"action": "folder", "value": "videos"}, {"action": "place", "value": "left", "app": "Calendar"}]}
snap just this corner -> {"possible": true, "actions": [{"action": "capture", "value": "area"}]}
quelle est la couleur de ce bouton, à la pipette -> {"possible": true, "actions": [{"action": "capture", "value": "color"}]}
combien de pixels entre ces deux lignes -> {"possible": true, "actions": [{"action": "capture", "value": "ruler"}]}
let me scribble over the screen -> {"possible": true, "actions": [{"action": "capture", "value": "draw"}]}
open the Recipes folder -> {"possible": false, "actions": []}
find the contract in my downloads -> {"possible": false, "actions": []}
wake me at 7 -> {"possible": false, "actions": []}
throw away my old videos -> {"possible": false, "actions": []}
take a picture of the screen and send it to Ana -> {"possible": false, "actions": []}`;

// The longer request: the first one, with these in their places.
const APP_INSTRUCTIONS = INSTRUCTIONS.replace("\n\nplace, arrange and minimize also", APP_ACTIONS + "\n\nplace, arrange and minimize also")
    .replace("\n- \"possible\" is true only", APP_RULES + "\n- \"possible\" is true only")
    .replace("\ndark and print my letter ->", APP_EXAMPLES + "\ndark and print my letter ->");

// The form of the answer, as a JSON schema: the server holds the model to it, and `read` checks it all the same.
function schema(withApps) {
    const one = (action, value, window) => ({
        type: "object",
        properties: Object.assign({action: {const: action}, value: value}, window ? {app: {type: "string"}} : {}),
        required: ["action", "value"].concat(window ? ["app"] : []),
        additionalProperties: false
    });
    const actions = [one("open", {type: "string"}, false)];
    if (withApps === true) {
        actions.push(one("memo", {type: "string"}, false));
        for (const action of Object.keys(APP_VALUES))
            actions.push(one(action, {enum: APP_VALUES[action]}, false));
    }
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

// The whole body of the request. The same sentence gives the same answer: no chance in it. `withApps`: with the actions in Grassfield's apps.
function body(model, text, withApps) {
    return JSON.stringify({
        model: model,
        system: withApps === true ? APP_INSTRUCTIONS : INSTRUCTIONS,
        prompt: text,
        format: schema(withApps),
        stream: false,
        think: false,
        options: {temperature: 0, seed: 1, num_predict: 600}
    });
}

// The same request as one text, for a service: its helper takes nothing else, and holds the answer to no form. `read` checks it as any other.
function serviceText(text, withApps) {
    return (withApps === true ? APP_INSTRUCTIONS : INSTRUCTIONS) + "\n\nAnswer the request below with that JSON object alone: no other word, no code fence.\n\nThe request: " + text;
}

// The JSON of a service's answer: a model that nothing holds to a form can put it in a code fence all the same.
function unfenced(answer) {
    const m = /^\s*```(?:json)?\s*\n([\s\S]*?)\n\s*```\s*$/.exec(answer);
    return m !== null ? m[1] : answer;
}

function _only(object, names) {
    const keys = Object.keys(object);
    return keys.length === names.length && names.every(n => keys.indexOf(n) >= 0);
}

// Whether `words` stand in `text` as they are, but for the capitals and the spaces: a memo holds what the person said and nothing else.
function _said(words, text) {
    const plain = t => t.toLowerCase().replace(/\s+/g, " ").trim();
    return plain(words) !== "" && plain(text).indexOf(plain(words)) >= 0;
}

function _valid(a, text) {
    if (a === null || typeof a !== "object" || Array.isArray(a) || typeof a.action !== "string")
        return false;
    const window = WINDOWS.indexOf(a.action) >= 0;
    if (!_only(a, window ? ["action", "value", "app"] : ["action", "value"]) || window && (typeof a.app !== "string" || a.app.length > 100))
        return false;
    if (a.action === "open")
        return typeof a.value === "string" && a.value.trim() !== "" && a.value.length <= 100;
    // `text` is given only when these were in the request.
    if (text !== undefined && a.action === "memo")
        return typeof a.value === "string" && _said(a.value, text);
    if (text !== undefined && Object.prototype.hasOwnProperty.call(APP_VALUES, a.action))
        return APP_VALUES[a.action].indexOf(a.value) >= 0;
    if (!Object.prototype.hasOwnProperty.call(VALUES, a.action))
        return false;
    return VALUES[a.action].indexOf(a.value) >= 0 || a.action === "volume" && Number.isInteger(a.value) && a.value >= 0 && a.value <= 100;
}

// The words that name each folder, without their accents. A model shows the nearest of the eight for a folder of another name ("the Work folder"): one that the request does not
// name is not shown.
const FOLDER_WORDS = {
    home: /\b(home|personal|personnel|perso|maison|accueil)\b/,
    desktop: /\b(desktop|bureau)\b/,
    documents: /\b(documents?|docs?)\b/,
    downloads: /\b(download|telecharge)/,
    pictures: /\b(pictures?|pics?|photos?|images?)\b/,
    music: /\b(music|musiques?|songs?|chansons?|mp3s?|morceaux)\b/,
    videos: /\b(videos?|films?|movies?|clips?)\b/,
    trash: /\b(trash|bin|garbage|rubbish|corbeille|poubelle)\b/
};

function _plain(text) {
    return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
}

function _names(folder, text) {
    return FOLDER_WORDS[folder].test(_plain(text));
}

// Which request a sentence goes with, for a model that is offered the longer one. The longer one makes a small model a little worse at the older actions (93 of the 100 instead of 96,
// docs/specs/say.md section 6): a sentence that has their words, and none of a folder, a memo or a capture, goes with the first. Without their accents.
const APP_WORDS = new RegExp("\\b(home|personal|personnel|perso|maison|accueil|desktop|bureau|documents?|docs?|pictures?|pics?|photos?|images?|music|musiques?|songs?|chansons?|mp3s?|morceaux|videos?|films?|" +
    "movies?|clips?|trash|bin|garbage|rubbish|corbeille|poubelle|folders?|dossiers?)\\b|\\b(download|telecharg)|\\b(notes?|noter|notez|noted|memos?|remember|forget|retiens|retenir|retenez|" +
    "oublier?|oubliez|pense-bete|post-it|jot|write|writing|written|put down|take down|ecris|ecrire|ecrit|ecrivez|keep|garde|garder|marque|marquer|inscris|inscrire)\\b|\\b(capture|" +
    "capturer|screenshots?|screen ?grab|grab|snap|snip|crop|shot|cliche|photographi|record|enregistre|filme|colou?r|couleur|teinte|hex|pipette|eyedropper|dropper|ruler|regle|measure|" +
    "mesure|distance|pixels?|wide|width|large|largeur|hauteur|height|draw|scribble|circle|annotate|highlight|pen|pencil|dessin|entoure|gribouill|annote|surligne|crayon)");
const OLDER_WORDS = new RegExp("\\b(dark|light|lights|sombre|clair|theme|appearance|volume|sound|son|louder|quieter|softer|loud|quiet|fort|bas|mute|unmute|muet|silence|coupe|play|pause|resume|next|previous|skip|" +
    "track|lecture|suivant|suivante|precedent|precedente|piste|disturb|deranger|calm|calme|notifications?|night|nuit|warm|chaud|settings|preferences|reglages|parametres|left|right|" +
    "gauche|droite|half|moitie|full|maximize|minimize|minimise|reduis|reduire|agrandis|center|centre|side|cote|tile|window|fenetre|fenetres|open|launch|start|ouvre|ouvrir|lance|lancer|" +
    "demarre|wifi|wi-fi|bluetooth|brightness|luminosite)\\b");

function forApps(text) {
    const plain = _plain(text);
    return APP_WORDS.test(plain) || !OLDER_WORDS.test(plain);
}

// Whether a sentence has a word of some action. Without one, it is more likely a question: a service is then asked for its answer first (Jose.qml `actsFirst`). To write is what a
// model is asked for most, and says nothing of a memo.
function likely(text) {
    const plain = _plain(text).replace(/\b(?:writ(?:e|ing|ten)|ecri(?:s|re|t|vez))\b/g, "");
    return APP_WORDS.test(plain) || OLDER_WORDS.test(plain);
}

// The folder that `word` is, as a person says it ("my pictures", "le dossier images"): "" for a word that says more, or another thing.
function folderOf(word) {
    const bare = word.toLowerCase().replace(/^(?:the|my|le|la|les|mon|ma|mes)\s+/, "").replace(/^dossier\s+|\s+folder$/, "");
    return /^\S+$/.test(bare) ? APP_VALUES.folder.find(f => _names(f, bare)) ?? "" : "";
}

// A request that begins with "note:" is a memo of what follows, whatever a model makes of these words: they can name something to do. "" when it does not begin so.
function noted(text) {
    const m = /^(?:notes?|note to self|memo|m\u00e9mo|remember|retiens|rappelle-toi|\u00e0 noter|\u00e0 retenir)(?: this| that| \u00e7a| ceci)?\s*:\s*(\S.*)$/i.exec(text);
    return m === null ? "" : m[1].trim();
}

function _meant(a) {
    return Object.prototype.hasOwnProperty.call(MEANS, a.value) && a.action !== "open" && a.action !== "memo" ? Object.assign({}, a, {value: MEANS[a.value]}) : a;
}

// The model's answer: {actions: [...]} when it is a request Grassfield can do, {no: true} when the model says it is none, {bad: why}
// when the answer is not of the form. Anything unknown in it refuses the whole answer: a request half understood is not run. `text`: the sentence, when the request held the
// actions in Grassfield's apps.
function read(answer, text) {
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
    if (!msg.actions.every(a => _valid(a, text)))
        return {bad: "an unknown action or value"};
    const kept = text === undefined ? "" : noted(text);
    if (kept !== "" && !(msg.possible && msg.actions.some(a => a.action === "memo")))
        return {actions: [{action: "memo", value: kept}]};
    if (text !== undefined && msg.actions.some(a => a.action === "folder" && !_names(a.value, text)))
        return {no: true};
    return msg.possible && msg.actions.length > 0 ? {actions: msg.actions.map(_meant)} : {no: true};
}

// The score an app's name, generic name or keyword must reach to be the one a word means: more than letters found here and there.
const LEAST = 26;

// The steps (Steps.js) of `actions`, each {step} or {word, several} when no app, or more than one, answers to the person's word.
// "Open the display settings" can come back as an app named "displays": a word that is no app's and names a page of Settings is that page.
// `ctx`: {apps (Search's records), pages (Search's pages of Settings, optional), front (the address of the window Search opened over, "" for none), volume (0 to 100, now), louder
// (how much "louder" adds), inApps (whether the request was the longer one, with the folders)}.
function steps(actions, ctx) {
    let volume = ctx.volume;
    return actions.map(a => {
        if (a.action === "volume") {
            volume = a.value === "up" ? Math.min(100, volume + ctx.louder) : a.value === "down" ? Math.max(0, volume - ctx.louder) : a.value;
            return {step: {action: "volume", value: volume}};
        }
        if (a.action === "memo")
            return {step: {action: "memo", value: a.value.trim()}};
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
            // "Open my pictures" can come back as an app too, where the request knows the folders.
            const folder = ctx.inApps === true ? folderOf(word) : "";
            if (folder !== "")
                return {step: {action: "folder", value: folder}};
        }
        if (found.app === undefined)
            return {word: word, several: found.several ?? []};
        return {step: window ? {action: a.action, value: a.value, app: found.app.id} : {action: "open", value: found.app.id}};
    });
}

// ---- the menus of the application in front (ADR-0094 D-14) ---------------------------------------------------------------------------

// What is not in the closed list can be in the menus of the application Search opened over: a second request then names one of its commands, and only that. The
// labels can name documents: they go to a model of this computer and nowhere else.

// More commands than this are not a menu to choose from: nothing is asked.
const MAX_MENU = 400;
// How many tokens a model may be given for the menus. Ollama gives 4096 at least by itself, and loads the model again for another number.
const ROOMS = [4096, 8192, 16384];
// A submenu with more commands than this is a list of things (encodings, colour themes), not of commands: it stays out.
const MAX_LIST = 24;

// Whether the menus are looked in too, after what the closed list answered (`read`): it has nothing, or it would only move the window in front. "Two pages
// side by side" and "go to the end" are read as places of a window, and the application may do them inside it: its command comes first when there is one.
function looksInMenus(said) {
    return said.no === true || said.actions !== undefined && said.actions.every(a => WINDOWS.indexOf(a.action) >= 0 && a.app === "");
}

const MENU_INSTRUCTIONS = `You find the one command in the menus of an application that does what a person asks. The request can be in another language than the menus. You answer with JSON only.

"command" is one line of the menus, copied whole, or "none".

Rules:
- Choose the command that does what is asked, by itself. A command that ends with … opens a window where the person does the rest: choose it when it is the way to do what is asked.
- One command shows and hides, or starts and stops, the same thing: to hide the toolbar is "Show Toolbar".
- Look at all the lines that are close, and choose the one that does exactly what is asked: this page is not the whole document, one file is not all the files.
- The request can use none of the words of the command: think of what each command does. A command that sends or shares the document is one of this application.
- Answer "none" when no line does it, when the request needs two different commands (save and print), when it is a question, or when it is about the computer, another application, or where the window is on the screen.
- Never choose a command only because it shares a word with the request.

Examples, over the menus of another application (File > Save, File > Save All, File > Print…, File > Hand Over > To a Contact…, View > Show Ruler, View > Zoom In, View > Compare Two Versions, Playback > Play This Track, Playback > Play Whole Album, Tools > Alert at End of Track):
keep all my changes -> {"command": "File > Save All"}
cache la règle -> {"command": "View > Show Ruler"}
let me hear just this one -> {"command": "Playback > Play This Track"}
warn me once it is over -> {"command": "Tools > Alert at End of Track"}
passe-le à ma sœur -> {"command": "File > Hand Over > To a Contact…"}
the old one and the new one next to each other -> {"command": "View > Compare Two Versions"}
move the window to the left -> {"command": "none"}
enregistre et imprime -> {"command": "none"}
save my seat -> {"command": "none"}
turn off the wifi -> {"command": "none"}`;

// The commands of the menus (Menus.js `commands`) a model can choose from, as {text (its line in the request), command}: [] when there are none, or too many.
function menuLines(commands) {
    const inside = {};
    const menu = c => c.path.join("\n");
    for (const c of commands)
        inside[menu(c)] = (inside[menu(c)] ?? 0) + 1;
    const seen = new Set();
    const lines = commands.filter(c => c.path.length === 1 || inside[menu(c)] <= MAX_LIST).map(c => ({text: _line(c), command: c})).filter(l => !seen.has(l.text) && seen.add(l.text));
    return lines.length <= MAX_MENU && _room(lines) > 0 ? lines : [];
}

// The room the menus, a sentence and the answer need, 0 when that is more than ROOMS. The names of commands take more tokens than plain text: one for 2.7
// characters in French (measured), one for each in the alphabets that are not of Europe.
function _room(lines) {
    const text = lines.map(l => l.text).join("\n");
    const wide = (text.match(/[^\u0000-\u04ff]/g) || []).length;
    const need = (text.length - wide) / 2.5 + wide + 1000;
    return ROOMS.find(n => n >= need) || 0;
}

function _line(c) {
    return c.path.concat([c.label]).map(t => Details.cleanText(t).replace(/[\s\u0000-\u001f\u007f-\u009f]+/g, " ").trim()).join(" > ");
}

// The whole body of the request for a menu command. The menus come first, so that a second request over the same application reads only its sentence.
function menuBody(model, text, lines) {
    const room = _room(lines);
    return JSON.stringify({
        model: model,
        system: MENU_INSTRUCTIONS,
        prompt: "The menus:\n" + lines.map(l => l.text).join("\n") + "\n\nThe request: " + text,
        format: {type: "object", properties: {command: {enum: ["none"].concat(lines.map(l => l.text))}}, required: ["command"], additionalProperties: false},
        stream: false,
        think: false,
        truncate: false,
        shift: false,
        options: Object.assign({temperature: 0, seed: 1, num_predict: 200}, room > ROOMS[0] ? {num_ctx: room} : {})
    });
}

// The model's answer: {command} (one of `lines`), {no: true} for none, {bad: why} when it is not of the form.
function readMenu(answer, lines) {
    let msg = null;
    try {
        msg = JSON.parse(answer);
    } catch (e) {
        return {bad: "not JSON"};
    }
    if (msg === null || typeof msg !== "object" || Array.isArray(msg) || !_only(msg, ["command"]) || typeof msg.command !== "string")
        return {bad: "another form"};
    if (msg.command === "none")
        return {no: true};
    const found = lines.find(l => l.text === msg.command);
    return found !== undefined ? {command: found.command} : {bad: "a command that is not in the menus"};
}
