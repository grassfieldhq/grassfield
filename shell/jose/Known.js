.pragma library
.import Grassfield.Ui as Ui
.import "../search/Calc.js" as Calc
.import "../search/Say.js" as Say
.import "../search/Steps.js" as Steps
.import "../search/Units.js" as Units
.import "../notifications/CountdownsLogic.js" as Hours
.import "../services/TasksLogic.js" as Tasks
.import "Kept.js" as Kept

// What José knows without a model (ADR-0127 D-1; docs/specs/jose.md section 11): the sentences a rule can read, in English and in French whatever the session's language. Pure; Known.qml
// does what is read here, and answers it from what the system holds. A sentence that is not read whole is not read at all: it goes to whoever answers for José, as before.
//
// `read(text, ctx)`: null, or
//   {what: "do", items: [{do: "timer" | "reminder", ms | at, label} | {do: "task", text, day, first} | {do: "step", step (Steps.js)} | {do: "light", to | by} | {do: "web", url}
//     | {do: "stop", of (its name or its length as it was said, "")} | {do: "wait" | "resume"}]}, a reminder with `event` when an appointment was asked for
//   {what: "time", place} {what: "date", day | date, until} {what: "sum", asked, text} {what: "weather", day, weekend, place} {what: "day", day} {what: "next", join} {what: "missed"}
//   {what: "latest"} {what: "playing"}
//   {what: "keep", text} {what: "forget", all, last (the newest), words} {what: "kept"} {what: "recall", ids: those that answer the question} {what: "hours": the timers and reminders} {what: "scarf", color} {what: "show", page} {what: "keys", words} {what: "message", to, text} {what: "call", to} {what: "find", words}
//   {what: "give", want: "file" | "screen" | "selection"} {what: "cannot", why}
// `ctx`: {now, hours12, morning, today ("YYYY-MM-DD"), locale (Qt.locale()), apps (Search's records), pages (SearchIndex), windows ([{address, title, app}]), front (an address, "" for
// none), volume (0 to 100), louder, kept (Kept.js)}.

const MAX_LENGTH = 300;
// The score from which a word is the name of an app or of a page: the start of one of its words.
const NAMED = 65;
// A setting is shown for words of its own, not for letters found here and there.
const SETTING = 50;

// Folded, one character for one: an index in it is the same in the sentence.
function fold(text) {
    return Hours.fold(text);
}

function plain(text) {
    return Hours.plain(text);
}

// Words that another program wrote (a song's title, which a page of the web gives): one line, no sign that hides or turns it, and an end.
function ofAnother(text) {
    return plain(text).slice(0, 160);
}

// What people say around a request, which asks for nothing by itself.
const BEFORE = new RegExp("^(?:(?:hey|ok|dis-moi|hello|hi|salut|bonjour)[ ,]+|(?:dis|say) *, *)?(?:jose[ ,:]+)?(?:(?:please|s'il (?:te|vous) plait|stp|svp)[ ,]+)?"
    + "(?:(?:est-ce que (?:tu peux|vous pouvez)|(?:tu peux|vous pouvez|peux-tu|pouvez-vous|pourrais-tu|pourriez-vous)|(?:can|could|would|will) you|i (?:want|need|would like|'d like)(?: you)? to"
    + "|je (?:veux|voudrais)(?: que tu)?|il faut)(?: (?:please|me))?[ ,]+)?(?:(?:please|stp|svp)[ ,]+)?");
// "Can you open Firefox?" asks for it; "open Firefox?" asks whether.
const CAN_YOU = /\b(?:peux-tu|pouvez-vous|pourrais-tu|pourriez-vous|tu peux|vous pouvez|can you|could you|would you|will you)\b/;
const AFTER = /(?:[ ,]+(?:please|s'il (?:te|vous) plait|stp|svp|merci|thanks|thank you))*[ .!]*$/;

// The sentence without these words, as it was typed: {text, doubts (it ends with a question mark, and asks nobody to do it)}.
function bare(typed) {
    let text = plain(typed);
    const asks = /[?？]\s*$/.test(text);
    text = text.replace(/[\s?？]+$/, "");
    const before = BEFORE.exec(fold(text))[0];
    // "Peux-tu me rappeler": the verb that is asked keeps its person.
    text = text.slice(before.length);
    const after = AFTER.exec(fold(text));
    return {text: text.slice(0, after.index).trim(), doubts: asks && !CAN_YOU.test(before)};
}

function read(typed, ctx) {
    if (typeof typed !== "string" || typed.length > MAX_LENGTH)
        return null;
    const said = bare(typed);
    if (said.text === "")
        return null;
    const f = fold(said.text);
    return _keep(said.text, f, ctx, said.doubts) ?? _scarf(f) ?? _about(said.text, f, ctx) ?? _file(said.text, f, ctx) ?? (said.doubts ? null : _doing(said.text, ctx)) ?? _people(said.text, f) ?? _sum(said.text, f, ctx) ?? _setting(f, ctx) ?? _cannot(f) ?? _given(f, ctx);
}

// ---- things to do -----------------------------------------------------------------------------------------------------------------------

const AND = /\s*(?:,\s*(?:et|puis|and|then)?|\s(?:et|puis|and then|then|and))\s+/gi;

function _doing(text, ctx) {
    // What is dictated to a memo is a text, whatever it holds: nothing of it is done. ("Note a meeting tomorrow at 3 pm", and nothing else, is an appointment.)
    const noted = _noted(text, fold(text));
    AND.lastIndex = 0;
    if (noted !== "" && (AND.test(text) || _event(text, fold(text), ctx) === null))
        return {what: "do", items: [{do: "step", step: {action: "memo", value: noted.slice(0, MAX_LENGTH)}}]};
    // (each part is read once, however many ways there are to cut the sentence)
    const done = new Map();
    const _one = (part, c, before) => {
        const key = (before === null ? "0" : "1" + (before.open === true) + JSON.stringify(before.slice(-1)) + (_opened(before)?.step.value ?? "")) + "|" + part;
        if (!done.has(key))
            done.set(key, _request(part, c, before));
        return done.get(key);
    };
    const one = _one(text, ctx, null);
    const cuts = [];
    AND.lastIndex = 0;
    for (let m = AND.exec(text); m !== null; m = AND.exec(text))
        cuts.push({from: m.index, to: m.index + m[0].length});
    // "Bread and butter" is one thing to remember; "… and remind me to …" begins another request.
    if (one !== null && !cuts.some((c, i) => _one(text.slice(c.to, cuts[i + 1]?.from ?? text.length), ctx, null) !== null || _one(text.slice(c.to), ctx, null) !== null))
        return {what: "do", items: one};
    // Several, each of them read: cut at the fewest "and" that make whole requests of all the parts.
    if (cuts.length === 0 || cuts.length > 6)
        return null;
    // A part that holds another request is not one thing ("call Ana, add bread to my tasks"): then there is one cut more.
    for (const strict of [true, false]) {
        for (let count = 1; count <= cuts.length; count++) {
            const items = _cut(text, cuts, 0, count, ctx, [], strict, _one);
            if (items !== null)
                return items.length <= Steps.MAX_STEPS ? {what: "do", items: items} : null;
        }
    }
    return one !== null ? {what: "do", items: one} : null;
}

// `text` in `count` + 1 parts, at the cuts from the `first` one on, after the items `before`: the items of all of them, null when one is not read.
function _cut(text, cuts, first, count, ctx, before, strict, _one) {
    const from = first === 0 ? 0 : cuts[first - 1].to;
    const holds = last => {
        for (let i = first; strict && i < last; i++)
            if (_one(text.slice(cuts[i].to, cuts[i + 1]?.from ?? text.length), ctx, null) !== null)
                return true;
        return false;
    };
    if (count === 0) {
        if (holds(cuts.length))
            return null;
        const tail = _one(text.slice(from), ctx, before);
        return tail !== null ? before.concat(tail) : null;
    }
    for (let i = first; i <= cuts.length - count; i++) {
        const head = holds(i) ? null : _one(text.slice(from, cuts[i].from), ctx, before);
        const asked = head !== null ? before.concat(head) : null;
        if (asked !== null)
            asked.open = _runsOn(text.slice(from, cuts[i].from), asked[asked.length - 1]);
        const all = asked !== null ? _cut(text, cuts, i + 1, count - 1, ctx, asked, strict, _one) : null;
        if (all !== null)
            return all;
    }
    return null;
}

// Whether `item`, a thing to remember, is said up to the end of `part`: what comes after an "and" may be more of it. "Remind me to call Ana at 5" ends with its hour, "add bread to my tasks" with its list.
function _runsOn(part, item) {
    const words = item.do === "reminder" ? item.label : item.do === "task" ? item.text : "";
    return words !== "" && fold(part).trim().endsWith(fold(words).trim());
}

// "Cancel the 10 minute timer", "arrête le minuteur des pâtes": which one, when it is said.
const STOP_TIMER = /^(?:annule|annuler|arrete|arreter|stoppe|supprime|enleve|cancel|stop|end|delete|remove)(?: +(?:le|mon|the|my))? +(?:(?:minuteur|minuterie|compte a rebours|timer|countdown)(?: +(?:d'|(?:de la|de|des|du|pour|of|for) +)(?:(?:les?|la|the) +)?(.+))?|(.+) +(?:timer|countdown))$/;

// One request: its items, null when it is not read. `before`: null when the sentence is this request alone, else what was asked before it in the sentence, which gives the
// words that are left out ("open Firefox and Terminal", "open the terminal and put it on the right").
function _request(text, ctx, before) {
    const f = fold(text).trim();
    const stop = STOP_TIMER.exec(f);
    // "Remind me to take the rice out and stop the timer" is one thing to remember.
    if (stop !== null)
        return before?.open === true || /\b(?:and|et)\b/.test(stop[1] ?? stop[2] ?? "") ? null : [{do: "stop", of: stop[1] ?? stop[2] ?? ""}];
    const hours = Hours.parse(text, ctx.now, {hours12: ctx.hours12, morning: ctx.morning});
    if (hours !== null)
        return [hours.kind === "timer" ? {do: "timer", ms: hours.ms, label: hours.label} : {do: "reminder", at: hours.at, label: hours.label}];
    const timer = "(?:(?:le|mon|the|my) +)?(?:minuteur|minuterie|compte a rebours|timer|countdown)";
    if (new RegExp("^(?:mets +" + timer + " +en +pause|(?:mets +en +pause|suspends|pause|hold|put +on +hold) +" + timer + ")$").test(f))
        return [{do: "wait"}];
    if (new RegExp("^(?:reprends|continue|resume|unpause) +" + timer + "$").test(f))
        return [{do: "resume"}];
    const event = _event(text, f, ctx);
    if (event !== null)
        return [event];
    const task = Tasks.asked(text, ctx.today) ?? _task(text, ctx);
    if (task !== null)
        return [{do: "task", text: task.text, day: task.day, first: task.first}];
    const light = _light(f);
    if (light !== null)
        return [light];
    const web = _web(text, ctx);
    if (web !== "")
        return [{do: "web", url: web}];
    const step = _step(text, f, ctx, before);
    return step !== null ? [{do: "step", step: step}] : null;
}

const GO_TO = /^(?:ouvre|ouvrir|va sur|montre|open|go to|visit|show) +((?:le site|the (?:web)?site) +)?((?:https?:\/\/)?(?:[a-z0-9-]+\.)+[a-z][a-z0-9]{1,23}(?:\/[^ ]*)?)$/i;
// The ends of a name that are a site's for everyone. The others can be a file's as well ("report.zip", "script.py"), and a stranger can own the site of that name.
const SITE = /\.(?:com|org|net|edu|gov|info|eu|africa|io|tv|fr|be|ch|ca|lu|cm|sn|ci|bj|tg|ga|cg|ma|dz|tn|ng|gh|ke|za|uk|ie|us|au|nz|de|at|nl|es|pt|it|se|dk|fi|jp|br|mx|in)$/i;

// The address that is asked for whole, "" for none: written as an address (https, www, "the site", a path) or with an end that only a site has. An app of that name goes before.
function _web(text, ctx) {
    const m = GO_TO.exec(text);
    if (m === null)
        return "";
    const host = m[2].replace(/^https?:\/\//i, "").replace(/\/.*$/, "");
    if (!/^https?:|^www\.|\//i.test(m[2]) && m[1] === undefined && (!SITE.test(host) || _appNamed(host, ctx)) || !/\.[a-z]{2,24}$/i.test(host))
        return "";
    return /^https?:/i.test(m[2]) ? m[2] : "https://" + m[2];
}

function _appNamed(name, ctx) {
    return (ctx.apps ?? []).some(a => fold(a.name ?? "") === fold(name));
}

// "Open report.pdf": a file of the person's, which Search finds. Never the site of that name.
function _file(text, f, ctx) {
    const m = /^(?:ouvre|ouvrir|montre|montrer|affiche|lis|open|show|read)(?:-moi| me)? +((?:(?:le|la|mon|ma|the|my) +)?(?:fichier|document|file)? *)(\S(?:.*\S)?\.[a-z][a-z0-9]{1,9})$/i.exec(text);
    return m !== null && !/[\/@:]/.test(m[2]) && _web(text, ctx) === "" && !_appNamed(m[2], ctx) ? {what: "find", words: m[2]} : null;
}

// An appointment: the Agenda is only read here, so it is a reminder, and she says so.
function _event(text, f, ctx) {
    const m = /^(?:ajoute|ajouter|note|noter|prends|prendre|planifie|planifier|programme|programmer|cree|mets|schedule|add|create|book|plan|set up|put) +(?:moi +)?((?:(?:un|une|a|an|my|mon|ma) +)?(?:rendez-vous|reunion|evenement|dejeuner|diner|cafe|appel|meeting|appointment|event|lunch|dinner|breakfast|coffee|call)\b.*)$/.exec(f);
    if (m === null)
        return null;
    const words = text.slice(f.length - m[1].length).replace(/^(?:une?|an?)\s+/i, "").replace(/\s+(?:dans|à|sur|in|to|on)\s+(?:mon|my)\s+(?:agenda|calendrier|calendar)$/i, "");
    const hours = Hours.parse("rappel " + words, ctx.now, {hours12: ctx.hours12, morning: ctx.morning});
    return hours !== null && hours.kind === "reminder" ? {do: "reminder", at: hours.at, label: hours.label, event: true} : null;
}

function _light(f) {
    const screen = "(?:la |the )?(?:luminosite|brightness)(?: +(?:de l'ecran|of the screen))?";
    const m = new RegExp("^(?:(?:mets|regle|regler|passe|monte|baisse|set|put|turn) +)?" + screen + "(?: +(?:up|down))?(?: +(?:a|sur|to|at))? +(\\d{1,3}|moitie|la moitie|half)(?: *(?:%|pour ?cent|percent))?$").exec(f);
    if (m !== null) {
        const level = /^\d/.test(m[1]) ? Number(m[1]) : 50;
        return level >= 1 && level <= 100 ? {do: "light", to: level} : null;
    }
    const some = "(?: +(?:un peu|a little|a bit|a little bit))?";
    if (new RegExp("^(?:monte|monter|augmente|augmenter|turn up|raise|increase)" + some + " +" + screen + some + "$|^turn " + screen + " up" + some + "$|^(?:eclaircis|brighten) (?:l'ecran|the screen)$").test(f))
        return {do: "light", by: 1};
    return new RegExp("^(?:baisse|baisser|diminue|diminuer|turn down|lower|reduce|decrease)" + some + " +" + screen + some + "$|^turn " + screen + " down" + some + "$|^(?:assombris|dim) (?:l'ecran|the screen)$").test(f) ? {do: "light", by: -1} : null;
}

// "Ajoute du lait à mes courses", "add milk to my list", a reminder that says no time, and an appointment that says one.
function _task(text, ctx) {
    const f = fold(text);
    let m = /^(?:ajoute|ajouter|mets|mettre|add|put)(?: +moi)? +(.+?) +(?:a|dans|sur|to|on|in) +(?:(?:ma|mes|la|les|my|the) +)?(?:(?:liste|list)(?: +(?:de +|des +|d')?(?:taches|courses|choses a faire))?|taches|courses|to-?dos?(?: +list)?|tasks?(?: +list)?|(?:shopping|grocery) +list)$/.exec(f);
    let from = m !== null ? m[0].indexOf(m[1]) : -1;
    if (m === null) {
        m = /^(?:rappelle|rappeler|rappelez)[- ]?(?:moi)? +(?:(?:de|que) +|d')(.+)$|^remind me +(?:to|of|that|about) +(.+)$|^(?:il faut que je|je dois|i (?:have|need) to) +(.+)$/.exec(f);
        from = m !== null ? f.length - (m[1] ?? m[2] ?? m[3]).length : -1;
    }
    if (from < 0)
        return null;
    const words = (m[1] ?? m[2] ?? m[3]).length;
    const read = Tasks.read(text.slice(from, from + words).replace(/^(?:du|de la|des|de l['’])\s*/i, ""), ctx.today);
    return read === null ? null : Object.assign(read, {text: _capital(read.text)});
}

function _capital(text) {
    return text.charAt(0).toUpperCase() + text.slice(1);
}

const ON = "(?:active|activer|allume|allumer|passe|passer|mets|mettre|bascule|lance|demarre|turn on|switch on|switch to|switch|enable|start|set|go|use|put|make it|turn|change to|begin)";
const OFF = "(?:desactive|desactiver|arrete|arreter|coupe|couper|eteins|eteindre|enleve|quitte|stoppe|turn off|switch off|disable|stop|end|leave|exit|fin d[eu])";
// (one way only to read each of them: with two, a long run of them takes for ever)
const SMALL = "(?:(?:le|la|les|en|au|a|dans|sur|the|to|in|into|on|my|mon|ma|mode|apparence|appearance|theme|tout|everything|it|ecran|screen)(?: +|$)|l' *)*";
const DARK = "sombre|noir|nuit|dark|night", LIGHT = "clair|jour|light|day", AUTO = "automatique|auto|automatic";
const QUIET = /^(?:ne me derange (?:pas|plus)|ne laisse rien me deranger|do not disturb me|don't disturb me|(?:pas de|aucune|plus de|no|no more) notifications?)(?: +(?:(pendant|pour|for) +(?:une heure|1 ?h(?:eure)?|an hour|one hour|1 hour|the next hour)|((?:jusqu'a|avant) demain|(?:until|before) tomorrow)))?$/;
const CALM = "calme|silence|silencieux|ne pas deranger|calm|do not disturb|dnd|quiet";
const WARM = "eclairage nocturne|lumiere (?:chaude|nocturne)|couleurs chaudes|night light|warm (?:light|colou?rs)";
const SOUND = "volume|son|sound";

// A state to set, an app, a window, a folder, a capture, a memo: a step of the closed list (Steps.js), null for none.
function _step(text, f, ctx, before) {
    let m = new RegExp("^(?:" + ON + " +)?" + SMALL + "(" + [DARK, LIGHT, AUTO].join("|") + ")(?: +(?:mode|appearance|theme))?$").exec(f);
    if (m !== null && (f !== m[1] || before !== null))
        return {action: "appearance", value: new RegExp("^(?:" + DARK + ")$").test(m[1]) ? "dark" : new RegExp("^(?:" + LIGHT + ")$").test(m[1]) ? "light" : "auto"};

    m = new RegExp("^(" + OFF + "|" + ON + ")? *" + SMALL + "(?:" + CALM + ")(?: +mode)?(?: +(?:(pendant|pour|for) +(?:une heure|1 ?h(?:eure)?|an hour|one hour|1 hour)|(jusqu'a demain|until tomorrow)))?$").exec(f);
    if (m !== null && (m[1] !== undefined || m[2] !== undefined || m[3] !== undefined || /\b(?:mode|do not disturb|ne pas deranger)\b/.test(f)))
        return {action: "calm", value: new RegExp("^" + OFF).test(m[1] ?? "") ? "off" : m[2] !== undefined ? "hour" : m[3] !== undefined ? "tomorrow" : "on"};

    const quiet = QUIET.exec(f);
    if (quiet !== null)
        return {action: "calm", value: quiet[1] !== undefined ? "hour" : quiet[2] !== undefined ? "tomorrow" : "on"};

    m = new RegExp("^(" + OFF + "|remove|" + ON + ")? *" + SMALL + "(?:" + WARM + ")(?: +(?:de l'ecran|from the screen|on|off))?$").exec(f);
    if (m !== null)
        return {action: "nightlight", value: new RegExp("^(?:remove|" + OFF + ")").test(m[1] ?? "") || / off$/.test(f) ? "off" : "on"};

    const level = _volume(f, ctx);
    if (level !== null)
        return level;
    const media = _media(f);
    if (media !== "")
        return {action: "media", value: media};
    const capture = _capture(f);
    if (capture !== "")
        return {action: "capture", value: capture};
    const window = _window(text, f, ctx, before);
    if (window !== null)
        return window;
    return _open(text, f, ctx, before);
}

function _noted(text, f) {
    const said = Say.noted(text);
    if (said !== "")
        return said;
    const m = /^(?:note[rz]?|prends? (?:en )?note|ecris (?:quelque part|dans (?:un|mes) memos?)|cree (?:un |une )?(?:memo|note)|nouveau memo|take a note|make a note|note down|write down|jot down|new memo)(?: +(?:que|qu'|de|that|of|pour dire que|:))?\s+(\S.*)$/.exec(f);
    return m === null || /^(?:de|sur|moi)$/.test(m[1]) ? "" : text.slice(f.length - m[1].length).replace(/^(?:que|qu['’]|that|:)\s*/i, "").trim();
}

function _volume(f, ctx) {
    if (/^(?:coupe|couper|enleve|mute|silence)(?: +(?:le|the))?(?: +(?:son|sound|volume|audio))?$/.test(f) && f !== "silence" && f !== "coupe" && f !== "enleve" || /^(?:mets|mettre|passe)(?: +le son)? +(?:en +)?(?:sourdine|muet)$/.test(f))
        return {action: "mute", value: "on"};
    if (/^(?:unmute|(?:remets|retablis|rallume|turn on|turn back on) +(?:le +|the +)?(?:son|sound))(?: +(?:le|the) +(?:son|sound))?$/.test(f))
        return {action: "mute", value: "off"};
    let m = new RegExp("^(?:(?:mets|mettre|regle|regler|passe|monte|baisse|set|put|turn|change) +)?(?:(?:le|the) +)?(?:" + SOUND + ")(?: +(?:up|down))?(?: +(?:a|sur|to|at))? +(\\d{1,3}|moitie|la moitie|half)(?: *(?:%|pour ?cent|percent))?$").exec(f);
    if (m !== null) {
        const level = /^\d/.test(m[1]) ? Number(m[1]) : 50;
        return level <= 100 ? {action: "volume", value: level} : null;
    }
    if (new RegExp("^(?:(?:mets|monte|set|turn|put) +)?(?:(?:le|the) +)?(?:" + SOUND + ") +(?:au (?:maximum|max)|a fond|to (?:the )?max(?:imum)?|all the way up)$").test(f))
        return {action: "volume", value: 100};
    const more = " *(?:un peu|a (?:little|bit)|a little bit|beaucoup|a lot)?";
    if (new RegExp("^(?:(?:monte|monter|augmente|augmenter|turn up|raise|increase) +(?:le +|the +)?(?:" + SOUND + ")" + more + "|(?:mets +)?(?:le son +)?plus fort|(?:make it +)?louder|turn (?:it|the (?:volume|sound)) up" + more + ")$").test(f))
        return {action: "volume", value: Math.min(100, ctx.volume + ctx.louder)};
    if (new RegExp("^(?:(?:baisse|baisser|diminue|diminuer|turn down|lower|decrease) +(?:le +|the +)?(?:" + SOUND + ")" + more + "|(?:mets +)?(?:le son +)?moins fort|(?:make it +)?quieter|turn (?:it|the (?:volume|sound)) down" + more + ")$").test(f))
        return {action: "volume", value: Math.max(0, ctx.volume - ctx.louder)};
    return null;
}

const SONG = "(?:musique|music|chanson|song|morceau|piste|track|titre|film|movie|video|lecture|playback|playing)";

function _media(f) {
    const it = "(?: +(?:la|le|the|this|cette|ce|my|ma))? *(?:" + SONG + ")?";
    if (new RegExp("^(?:mets +)?(?:la musique +)?(?:en +)?pause" + it + "$|^(?:arrete|stop) +(?:la|the) +(?:" + SONG + ")$").test(f))
        return "pause";
    if (new RegExp("^(?:reprends|reprendre|continue|resume|relance|joue|mets|lance|play)" + it + "$").test(f) && new RegExp(SONG).test(f) || /^(?:play|lecture|resume|joue de la musique|mets de la musique|play (?:some )?music)$/.test(f))
        return "play";
    if (new RegExp("^(?:(?:mets|passe|joue|play|go to|skip to) +)?(?:(?:a|to) +)?(?:la |le |the )?(?:" + SONG + " +suivante?|next +" + SONG + ")$|^(?:skip|passe|saute)(?: +(?:this|cette|ce|la|the))? +" + SONG + "$|^(?:next|suivante?|skip)$").test(f))
        return "next";
    if (new RegExp("^(?:(?:mets|passe|joue|play|go back to|remets) +)?(?:(?:a|to) +)?(?:la |le |the )?(?:" + SONG + " +precedente?|previous +" + SONG + "|last +" + SONG + ")(?: +(?:again|encore))?$").test(f))
        return "previous";
    return "";
}

function _capture(f) {
    const take = "(?:(?:prends|prendre|fais|faire|take|make|do|get) +)?(?:moi +)?(?:une? +|a +|the +|la +)?";
    if (new RegExp("^(?:" + take + ")(?:capture|screenshot|photo|picture|cliche)(?: +(?:d'ecran|de l'ecran|of (?:the|my) (?:whole )?screen|ecran|de tout l'ecran))?$").test(f) && /capture|screen|ecran/.test(f))
        return "screen";
    if (new RegExp("^(?:" + take + ")(?:capture|screenshot)(?: +d'ecran)? +(?:of +(?:a|the|this|my) +window|(?:d'une|de la|de cette) +fenetre)$").test(f))
        return "window";
    if (new RegExp("^(?:" + take + ")(?:capture|screenshot)(?: +d'ecran)? +(?:of +(?:a +)?(?:part|piece|area|region|section)(?: +of +(?:the|my) +screen)?|(?:d'une|de la) +(?:partie|zone)(?: +de l'ecran)?)$").test(f))
        return "area";
    if (/^(?:enregistre|enregistrer|filme|filmer|record) +(?:l'ecran|the screen|my screen|mon ecran)$/.test(f))
        return "record";
    return "";
}

// ---- windows and apps -------------------------------------------------------------------------------------------------------------------

const PLACES = [
    [/^(?:a |on |to |en |dans |in )?(?:(?:the|le|la) )?(?:plein ecran|full ?screen|whole screen)$/, "fill"],
    [/^(?:en |at |in |to |on |dans )?(?:(?:the|le) )?(?:haut|top)(?: [aà] | |-)(?:gauche|left)(?: corner)?$/, "top-left"],
    [/^(?:en |at |in |to |on |dans )?(?:(?:the|le) )?(?:haut|top)(?: [aà] | |-)(?:droite|right)(?: corner)?$/, "top-right"],
    [/^(?:en |at |in |to |on |dans )?(?:(?:the|le) )?(?:bas|bottom)(?: [aà] | |-)(?:gauche|left)(?: corner)?$/, "bottom-left"],
    [/^(?:en |at |in |to |on |dans )?(?:(?:the|le) )?(?:bas|bottom)(?: [aà] | |-)(?:droite|right)(?: corner)?$/, "bottom-right"],
    [/^(?:a |sur |on |to |at )?(?:(?:the|la) )?(?:gauche|left)(?: side| half)?$/, "left"],
    [/^(?:a |sur |on |to |at )?(?:(?:the|la) )?(?:droite|right)(?: side| half)?$/, "right"],
    [/^(?:en |at |on |to )?(?:(?:the) )?(?:haut|top)(?: half)?$/, "top"],
    [/^(?:en |at |on |to )?(?:(?:the) )?(?:bas|bottom)(?: half)?$/, "bottom"],
    [/^(?:au |in |to |at )?(?:(?:the) )?(?:centre|center|milieu|middle)$/, "center"]
];
const THIS = /^(?:(?:cette|la|this|the|my|ma) (?:fenetre|window)|this|it|le|la|ca|ceci|celle-ci)$/;

function _window(text, f, ctx, before) {
    if (/^(?:(?:mets|range|place|put|arrange|tile)(?: +(?:les|mes|the|my|these|deux|two))* +(?:fenetres|windows) +)?(?:cote a cote|side by side)$/.test(f) && ctx.front !== "")
        return {action: "arrange", value: "left-right", window: ctx.front};
    let m = /^(?:reduis|reduire|minimise|minimiser|minimize|hide|cache) +(.+)$/.exec(f);
    if (m !== null) {
        const window = _windowOf(text.slice(f.length - m[1].length), m[1], ctx, before);
        return window !== null ? Object.assign({action: "minimize", value: "on"}, window) : null;
    }
    m = /^(?:mets|mettre|place|placer|range|ranger|deplace|bouge|envoie|put|move|place|send|snap)[ -]+(.+)$/.exec(f);
    // "Firefox on the right" needs no verb.
    const rest = m !== null ? m[1] : f;
    const from = f.length - rest.length;
    // The place is the end: the longest that is one.
    for (let i = rest.indexOf(" "); i >= 0; i = rest.indexOf(" ", i + 1)) {
        const end = rest.slice(i + 1);
        const place = PLACES.find(p => p[0].test(end));
        if (place === undefined)
            continue;
        const window = _windowOf(text.slice(from, from + i), rest.slice(0, i), ctx, before);
        return window !== null ? Object.assign({action: "place", value: place[1]}, window) : null;
    }
    return null;
}

// The app that was opened last before this, in the same sentence.
function _opened(before) {
    return (before ?? []).filter(b => b.do === "step" && b.step.action === "open").pop();
}

// The window a person's words mean: the one in front, an app's, or the one window whose title holds them. {window} or {app}, null for none or several.
function _windowOf(words, folded, ctx, before) {
    const opened = _opened(before);
    if (opened !== undefined && /^(?:it|le|la)$/.test(folded))
        return {app: opened.step.value};
    if (THIS.test(folded))
        return ctx.front !== "" ? {window: ctx.front} : null;
    const name = words.replace(/^(?:la fenêtre (?:de |du |d['’])|le|la|les|l['’]|the|my|mon|ma|mes)\s*/i, "");
    const found = Steps.findApp(name, ctx.apps, NAMED);
    if (found.app !== undefined)
        return {app: found.app.id};
    const wanted = Ui.SearchIndex.words(name);
    const shown = wanted.length === 0 ? [] : ctx.windows.filter(w => {
        const title = Ui.SearchIndex.words(w.title);
        return wanted.every(q => title.some(t => t.startsWith(q)));
    });
    return shown.length === 1 ? {window: shown[0].address} : null;
}

function _open(text, f, ctx, before) {
    const m = /^(ouvre|ouvrir|lance|lancer|demarre|demarrer|montre|montrer|montre-moi|affiche|afficher|open|launch|start|show|show me|run) +(.+)$/.exec(f);
    const another = m === null && (before ?? []).length > 0 && before[before.length - 1].do === "step" && before[before.length - 1].step.action === "open";
    if (m === null && !another)
        return null;
    const words = (another ? text : text.slice(f.length - m[2].length)).replace(/^(?:l['’]app(?:lication)?|the app|the application)\s+/i, "");
    const folder = Say.folderOf(words);
    if (folder !== "")
        return {action: "folder", value: folder};
    const settings = /^(?:les |mes |the |my )?(?:reglages|parametres|settings|preferences)(?: +(?:de |du |des |d'|of |for |: *)?(.+))?$/.exec(fold(words));
    if (settings !== null && settings[1] !== undefined) {
        const page = _page(settings[1], ctx);
        return page !== null ? {action: "settings", value: page.id} : null;
    }
    const app = Steps.findApp(words.replace(/^(?:le|la|les|l['’]|the|my|mon|ma|un|une|a|an)\s+|^l['’]/i, ""), ctx.apps, NAMED).app;
    return app !== undefined ? {action: "open", value: app.id} : null;
}

// ---- what is asked about ----------------------------------------------------------------------------------------------------------------

const WHEN = [[/\b(?:demain|tomorrow)\b/, 1], [/\b(?:apres-demain|day after tomorrow)\b/, 2], [/\b(?:aujourd'hui|today|ce soir|tonight|cet apres-midi|this afternoon|now|maintenant)\b/, 0]];

function _dayOf(f, ctx, fallback) {
    if (WHEN[1][0].test(f))
        return Tasks.plusDays(ctx.today, 2);
    for (const w of WHEN)
        if (w[0].test(f))
            return Tasks.plusDays(ctx.today, w[1]);
    const named = new RegExp("\\b(" + [].concat(...Tasks.WEEKDAYS).join("|") + ")\\b").exec(f);
    return named !== null ? Tasks.dayNamed(named[1], ctx.today) : fallback;
}

// ---- the weather ------------------------------------------------------------------------------------------------------------------------
// The one thing she does by herself that asks the internet, and the town goes with it: so it is read only when the whole sentence asks for it. "The layoffs forecast in Project
// Bluebird", "did I leave my umbrella at the clinic" hold its words and are not about it: they go on to what else she knows, and to the model.

const _ASK = "(?:(?:quel(?:le)?s? (?:est|sont)|c'est quoi|donne(?:-moi)?|dis(?:-moi)?|montre(?:-moi)?|affiche|what(?:'s| is)|how(?:'s| is)|show(?: me)?|give me|tell me|check) )?(?:(?:la|les|the|today's|tomorrow's) )?";
const _GO = "(?:tres |trop |assez |very |too |really )?";
// How such a sentence begins; `of`: a town may follow "de", "for" or nothing ("la météo de Douala", "weather Paris").
const WEATHER = [
    {of: true, is: new RegExp("^" + _ASK + "(?:meteo|previsions? meteo|weather(?: forecast| report)?)(?: (?:sera|be|going to be))?(?: like)?(?= |$)")},
    {of: true, is: /^(?:what|how) (?:will|is) the weather (?:be|going to be)(?: like)?(?= |$)/},
    // Alone, these are also said of sales or of staff: a day may follow, and no town.
    {day: true, is: new RegExp("^" + _ASK + "(?:previsions?|forecast)(?= |$)")},
    {is: /^(?:quel temps|il fait quel temps|quelle temperature|il fait combien|combien fait-il)(?: (?:fait-il|fera-t-il|il fait|il fera|fait|fera|sera|qu'il fait|qu'il fera))?(?= |$)/},
    {is: /^(?:what(?:'s| is)|what will) (?:the )?temperature(?: be)?(?= |$)/},
    {is: new RegExp("^how " + "(?:hot|cold|warm) (?:is it|will it be|is it going to be)(?= |$)")},
    {is: new RegExp("^(?:est-ce qu'(?:il|elle) (?:va |risque de )?|va-t-il |risque-t-il de |il va |il )(?:pleuvoir|pleut|pleuvra|pleut-il|neiger|neige|neigera|(?:faire|fait|fera) " + _GO + "(?:chaud|froid|beau|doux|gris))(?= |$)")},
    {is: /^(?:pleut-il|pleuvra-t-il|neige-t-il|neigera-t-il)(?= |$)/},
    {is: new RegExp("^(?:will it|is it going to|is it|does it|it will) (?:rain(?:ing)?|snow(?:ing)?|be " + _GO + "(?:hot|cold|sunny|warm|windy|rainy)|" + _GO + "(?:hot|cold|sunny|warm|windy))(?= |$)")},
    {is: /^(?:(?:est-ce que )?(?:je dois|dois-je|faut-il|il faut|ai-je besoin d'|j'ai besoin d')(?: ?(?:prendre|emporter|sortir|avoir))?|je prends|est-ce que je prends) ?(?:un |mon |le )?parapluie(?= |$)/},
    {is: /^(?:do i need|will i need|should i (?:take|bring|have|carry)) (?:an |my )?umbrella(?= |$)/}
];
const _DAYS = [].concat(...Tasks.WEEKDAYS).join("|");
// A day, an hour, or "outside": what may stand before the town and after it.
const _WHEN = "(?:du jour|de la journee|of the day|(?:pour|for|on|de|d'|ce|this|next|le)? ?(?:" + _DAYS + ")(?: prochain| matin| apres-midi| soir| morning| afternoon| evening| night)?|(?:pour |for |de |d')?(?:aujourd'hui|(?:apres-)?demain(?: matin| soir| apres-midi)?|today|(?:the )?day after tomorrow"
    + "|tomorrow(?: morning| afternoon| evening| night)?|tonight|ce (?:matin|soir|week-?end)|cet(?:te)? (?:apres-midi|nuit|semaine)|la semaine prochaine|le week-?end(?: prochain)?|this (?:morning|afternoon|evening|week-?end|week)|(?:the |next )?week-?end|next week|(?:the )?(?:week|semaine))"
    + "|maintenant|en ce moment|now|right now|at the moment|actuellement|currently|dehors|outside|ici|here|later|plus tard|dans la (?:journee|matinee|soiree)|in the (?:morning|afternoon|evening)|at night|la nuit|le (?:matin|soir)"
    + "|dans (?:une|\\d{1,2}) (?:heures?|minutes?)|in (?:an|\\d{1,2}) (?:hours?|minutes?)|(?:a|vers|at|around) \\d{1,2}(?: ?h ?\\d{0,2}|:\\d{2})?(?: ?[ap]\\.?m\\.?)?)";
const WHEN_FIRST = new RegExp("^[ ,]+" + _WHEN + "(?=[ ,]|$)");
const WHEN_LAST = new RegExp("[ ,]+" + _WHEN + "$");
// No town: a month, a season, a unit, a place that is the person's own.
const NO_TOWN = /^(?:jan(?:uary|vier)|feb(?:ruary)?|fevrier|mar(?:s|ch)|a(?:pril|vril)|ma[iy]|jui?n(?:e)?|jui?l(?:y|let)|a(?:ugust|out)|sept(?:embre|ember)|octo(?:bre|ber)|nov(?:embre|ember)|dec(?:embre|ember)|winter|summer|spring|autumn|fall|hiver|ete|printemps|automne|(?:degr[a-z]*|celsius|fahrenheit)|home|maison|work|general|deg|hospital|clinic|school|church|court|prison|jail|bed|class|classe|cours|town|ville|salle|therapy|rehab|surgery|college|university|bureau|chambre|cuisine|cave|voiture|dialyse|dialysis|chemo|chimio|radiotherapie|reanimation|psychiatrie|pediatrie|maternite|cancerologie|oncology)(?: |$)/;
const AU = /^(?:cameroun|maroc|senegal|mali|niger|nigeria|tchad|gabon|congo|benin|togo|burkina(?: faso)?|ghana|kenya|rwanda|burundi|mozambique|soudan|caire|cap(?: vert)?|canada|quebec|mexique|bresil|perou|chili|japon|liban|qatar|koweit|pakistan|vietnam|portugal|danemark|luxembourg|royaume-uni|mans|havre|touquet|etats-unis|emirats(?: arabes unis)?|pays-bas|philippines|seychelles|comores)$/;
const _JOINS = /(?:^| )(?:and|et|or|ou|but|mais|that|que|qui|who|if|si|when|quand|because|car|with|avec|my|mon|ma|mes|your|ton|ta|tes|votre|vos|his|her|son|sa|ses|our|notre|nos|their|leur|leurs|this|ce|cet|cette|an?|une?)(?: |$)/;
const TOWN_WORDS = 4;
const TOWN_CHARS = 41;

function _isCapital(text, at) {
    const c = text.charAt(at);
    return c !== c.toLowerCase();
}

// What is left of the sentence once the question and the days are off it: a town, "" for here, null for something else.
function _town(text, f, of) {
    if (f === "")
        return "";
    const m = /^ (?:(a|au|aux|en|in|at)|(de|du|for|pour|of)) | (d')/.exec(f);
    const named = m !== null && m.index === 0 && (m[1] !== undefined || of);
    const at = named ? m[0].length : 1;
    const town = f.slice(at);
    const typed = text.slice(at);
    // Without a word before it ("weather Paris"), and for an article ("La Rochelle"), its capital says that it is a name.
    if (!named && !(of && _isCapital(typed, 0)))
        return null;
    if (!/^[a-z][a-z'. -]*$/.test(town) || town.length > TOWN_CHARS || town.split(" ").length > TOWN_WORDS || NO_TOWN.test(town) || _JOINS.test(town)
        || /^(?:the|l[ae]s?|los|el) /.test(town) && !_isCapital(typed, town.indexOf(" ") + 1) || /^l'/.test(town) && !_isCapital(typed, 2)
        // "Au Caire" is a town; "au bureau", "au service de…" are not, and a country has no need of its capital. Nor is what is somebody's ("Sophie's office").
        || /^(?:au|aux|du)$/.test(m?.[1] ?? m?.[2] ?? "") && !_isCapital(typed, 0) && !AU.test(town) || /'s /.test(town) && !_isCapital(typed, town.indexOf("'s ") + 3))
        return null;
    return typed;
}

function _weather(text, f, ctx) {
    const asked = WEATHER.find(w => w.is.test(f));
    if (asked === undefined)
        return null;
    let from = asked.is.exec(f)[0].length;
    let to = f.length;
    for (let m = WHEN_FIRST.exec(f.slice(from, to)); m !== null; m = WHEN_FIRST.exec(f.slice(from, to)))
        from += m[0].length;
    for (let m = WHEN_LAST.exec(f.slice(from, to)); m !== null; m = WHEN_LAST.exec(f.slice(from, to)))
        to -= m[0].length;
    const place = _town(text.slice(from, to), f.slice(from, to), asked.of === true);
    if (place === null || asked.day === true && place !== "")
        return null;
    return {what: "weather", day: _dayOf(f, ctx, ctx.today), weekend: /\bweek-?end\b/.test(f), place: place};
}

const FEASTS = [[/\b(?:noel|christmas)\b/, 11, 25], [/\b(?:nouvel an|jour de l'an|new year(?:'s day)?)\b/, 0, 1], [/\b(?:saint-valentin|valentine'?s(?: day)?)\b/, 1, 14], [/\bhalloween\b/, 9, 31]];

function _about(text, f, ctx) {
    let m = /^(?:(?:il est )?quelle heure(?: est-il| il est)?|what time is it|what(?:'s| is) the time)(?: +(?:now|maintenant))?(?: +(?:a|au|aux|en|in|at) +(.+))?$/.exec(f);
    if (m !== null)
        return {what: "time", place: m[1] !== undefined ? text.slice(f.length - m[1].length) : ""};
    if (/^(?:(?:on est |nous sommes )?quel jour(?: (?:on est|sommes-nous|est-on|est-ce|nous sommes))?(?: aujourd'hui)?|quel jour est-on(?: aujourd'hui)?|(?:on est|nous sommes) le combien(?: aujourd'hui)?|quelle (?:est la )?date(?: (?:est-on|sommes-nous|on est))?(?: aujourd'hui)?|what day is (?:it|today)(?: today)?|what(?:'s| is) (?:the|today's) date(?: today)?|what(?:'s| is) today)$/.test(f))
        return {what: "date", day: ctx.today, until: false};
    m = /^(?:dans combien de (?:jours|temps)(?: (?:est|c'est|on est))?|combien de jours (?:avant|jusqu'a|d'ici)|how (?:many days|long)(?: is it)?(?: (?:until|till|to|before))|quel jour (?:tombe|est|sera)|what day (?:is|does|will)) *(.+?)(?: fall(?: on)?| be)?$/.exec(f);
    if (m !== null) {
        const day = _date(m[1].replace(/^(?:le|la|the) /, ""), ctx);
        if (day !== "")
            return {what: "date", day: day, until: !/^(?:quel|what)/.test(f)};
    }
    const weather = _weather(text, f, ctx);
    if (weather !== null)
        return weather;
    if (/^(?:quand (?:est|a lieu) |when(?:'s| is) |(?:quel(?:le)? est |what(?:'s| is) )?)(?:mon |ma |my |le |la |the )(?:prochaine?|next) (?:rendez-vous|reunion|evenement|meeting|event|appointment)$/.test(f))
        return {what: "next", join: false};
    if (/^(?:rejoins|rejoindre|join|go to|ouvre|open) (?:a |ma |la |my |the )?(?:prochaine |next )?(?:reunion|visio|meeting|(?:video )?call)$/.test(f))
        return {what: "next", join: true};
    if (/^(?:(?:montre|affiche|voir|annule|supprime|efface|enleve|arrete|quels sont|show|cancel|delete|remove|list|what are)(?:-moi| me)? +)?(?:(?:le|les|mon|mes|the|my|all my|tous mes) +)?(?:rappels?|minuteurs|reveils?|alarmes?|reminders?|timers|alarms?)$/.test(f) && f !== "rappel" && f !== "reminder")
        return {what: "hours"};
    if (/^(?:lis|lire|montre|donne|read|show)(?:-moi| me)? (?:mes |les |my |the )?(?:dernier(?:e?s)?|nouveaux|nouvelles|latest|last|new|recent)(?: (?:messages|notifications|mails|emails|sms))+$/.test(f))
        return {what: "latest"};
    if (/^(?:(?:quelle est|c'est quoi|comment s'appelle|what(?:'s| is)) )?(?:cette|la|this|the) (?:chanson|musique|song|music)(?: (?:qui passe|playing|called))?$|^(?:qui chante|who sings this|who is singing|what(?:'s| is) playing|qu'est-ce qui passe)$/.test(f))
        return {what: "playing"};
    if (/^(?:a quoi ressemble|comment (?:est|sera|s'annonce)|montre(?:-moi)?|quel est|what(?:'s| is| does)|how(?:'s| is| does)|show(?: me)?|resume) ?(?:ma |mon |my |le |the )?(?:journee|programme|agenda|emploi du temps|planning|day|schedule|calendar)\b.*$/.test(f)
        || /^(?:ma|my) (?:journee|day)(?: (?:de |d')?(?:demain|aujourd'hui|tomorrow|today))?$/.test(f) || /^(?:qu'est-ce que j'ai|j'ai quoi|qu'ai-je|what do i have|what(?:'s| is) on)(?: (?:de prevu|prevu|a faire|planned|my calendar|my agenda|on my calendar))?(?: (?:pour |le |for |on )?(?:demain|aujourd'hui|tomorrow|today|apres-demain|ce soir|tonight|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|monday|tuesday|wednesday|thursday|friday|saturday|sunday))?$/.test(f) && /\b(?:demain|aujourd'hui|tomorrow|today|ce soir|tonight|calendar|agenda|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|[a-z]+day)\b/.test(f))
        return {what: "day", day: _dayOf(f, ctx, ctx.today)};
    if (/^(?:qu'est-ce que j'ai (?:manque|rate|loupe)|j'ai (?:manque|rate|loupe) (?:quoi|quelque chose)|qu'ai-je (?:manque|rate)|what (?:did|have) i miss(?:ed)?|did i miss (?:anything|something)|catch me up|quoi de neuf|what(?:'s| is) new|rattrape-moi)\b.*$/.test(f))
        return {what: "missed"};
    if (/\b(?:foulard|headscarf|head scarf|scarf)\b/.test(f) && /\b(?:jose|ton|son|votre|her|your|autre|change|changer|mets|couleur|colou?r|un|another|different)\b/.test(f))
        return {what: "scarf", color: _colorOf(f)};
    m = /^(?:(?:quel(?:le)? est|c'est quoi|what(?:'s| is)) )?(?:(?:le|la|the) )?(?:raccourci(?: clavier)?|touche|(?:keyboard )?shortcut|key)s? (?:pour|de|du|des|d'|for|to|of) *(.+)$/.exec(f) ?? /^(?:raccourci(?: clavier)?|(?:keyboard )?shortcut) +(.+)$/.exec(f) ?? /^(?:avec )?quelle touche (?:pour|ouvre|fait|lance) +(.+)$/.exec(f);
    if (m !== null)
        return {what: "keys", words: text.slice(f.length - m[1].length)};
    m = /^(?:trouve|trouver|retrouve|retrouver|cherche|chercher|find|look for|search for|where is|ou est)(?:-moi| me)? +((?:(?:le|la|les|l'|mon|ma|mes|un|une|the|my|a) *)?(?:fichier|document|dossier|photo|image|facture|contrat|pdf|video|lettre|file|folder|picture|invoice|contract|letter|bill|receipt|recu|devis|quote)\b.*)$/.exec(f);
    if (m !== null)
        return {what: "find", words: text.slice(f.length - m[1].length).replace(/^(?:le|la|les|l['’]|mon|ma|mes|une?|the|my|an?)\s*/i, "").replace(/^(?:fichier|document|file)s?\s+(?=\S)/i, "")};
    return null;
}

// A day said as a date, a feast, a name or "tomorrow": "YYYY-MM-DD", the next one; "" for none.
function _date(f, ctx) {
    const today = Tasks.dateOf(ctx.today);
    const next = (month, day) => {
        const here = Tasks.dayOf(new Date(today.getFullYear(), month, day, 12));
        return here >= ctx.today ? here : Tasks.dayOf(new Date(today.getFullYear() + 1, month, day, 12));
    };
    const feast = FEASTS.find(x => x[0].test(f));
    if (feast !== undefined)
        return next(feast[1], feast[2]);
    const d = Hours.readDay(f);
    if (d === null || d.length !== f.length)
        return "";
    if (d.date !== undefined)
        return d.date.year > 0 ? Tasks.dayOf(new Date(d.date.year, d.date.month, d.date.day, 12)) : next(d.date.month, d.date.day);
    return d.weekday >= 0 ? Tasks.dayNamed(Tasks.WEEKDAYS[d.weekday][0], ctx.today) : Tasks.plusDays(ctx.today, d.days);
}

// ---- what she keeps ---------------------------------------------------------------------------------------------------------------------

// `doubts`: it is a question ("forget my sister?"), so nothing is written and nothing is forgotten for it.
function _keep(text, f, ctx, doubts) {
    const m = /^(?:(?:retiens|retenez|retenir|souviens-toi|souvenez-vous|garde en memoire|remember|keep in mind)(?: +(?:bien|ceci|cela|this))?(?: +(?:que +|that +)| +qu'| *[:,] *| +(?!to |de |d'|when |quand |how |comment |what |ce que ))|(?:n'oublie pas|don't forget)(?: +que +| +qu'| +that +| *: *))(.{3,})$/.exec(f);
    if (doubts && (m !== null || /^(?:oublie|oublier|oubliez|forget) /.test(f)))
        return null;
    if (m !== null)
        return {what: "keep", text: _capital(text.slice(f.length - m[1].length))};
    const lost = /^(?:oublie|oublier|oubliez|forget) +(?:ce que (?:je|tu) .*|(?:que +|qu'|that +|about +)?(.+))$/.exec(f);
    if (lost !== null) {
        const words = lost[1] ?? "";
        // "Forget it": the last one.
        return {what: "forget", all: words === "" || /^(?:tout|toutes?|everything|all)\b/.test(words), last: /^(?:ca|cela|it|that|this)$/.test(words), words: words === "" ? "" : text.slice(f.length - words.length)};
    }
    if (/^(?:qu'est-ce que (?:tu sais|tu as retenu|vous savez|tu retiens)|qu'as-tu retenu|que (?:sais-tu|retiens-tu)|ce que tu (?:sais|as retenu)|what (?:do you (?:know|remember|keep)|have you kept|did you keep))(?: (?:de|sur|about|of) (?:moi|me))?$/.test(f)
        || /^(?:montre|montrer|show)(?:-moi| me)? (?:ce que tu (?:sais|as retenu|retiens)|what you (?:know|remember|keep))\b.*$/.test(f))
        return {what: "kept"};
    // A question about something of the person's that one of these sentences holds whole: they told her, she says it.
    if (!/^(?:what|who|when|where|which|how|qui|que|quoi|quand|ou|quel|quelle|quels|quelles|comment|combien|c'est|qu'est-ce|dis-moi|tell me|do you|tu te|est-ce)\b/.test(f) || !/\b(?:mon|ma|mes|my|notre|nos|our)\b/.test(f))
        return null;
    const held = Kept.holding(ctx.kept ?? [], text);
    return held.length > 0 ? {what: "recall", ids: held.slice(0, 3).map(i => i.id)} : null;
}

// ---- her headscarf ----------------------------------------------------------------------------------------------------------------------

const SCARVES = {rose: "pink", pink: "pink", corail: "coral", coral: "coral", orange: "coral", or: "gold", dore: "gold", doree: "gold", gold: "gold", golden: "gold", jaune: "gold", yellow: "gold", vert: "green", verte: "green", green: "green",
    bleu: "blue", bleue: "blue", blue: "blue", violet: "violet", violette: "violet", ocre: "gold", mauve: "violet", purple: "violet"};

function _scarf(f) {
    if (!/\b(?:foulards?|(?:head)?scar(?:f|ves)|head ?wrap)\b/.test(f) || !/^(?:(?:mets|mettre|change|changer|choisis|choisir|porte|porter|essaie|prends|put on|put|wear|change|pick|choose|try|give)\b.*|(?:un |a |an |le |ton |the |your )?(?:autre |nouveau |another |new |other )?[a-z]* ?(?:foulard|(?:head)?scarf|headwrap)(?: [a-z]+)?)$/.test(f))
        return null;
    return {what: "scarf", color: _colorOf(f)};
}

function _colorOf(f) {
    return f.split(/[^a-z]+/).map(w => SCARVES[w]).find(c => c !== undefined) ?? "";
}

// ---- people -----------------------------------------------------------------------------------------------------------------------------

function _people(text, f) {
    let m = /^(?:ecris|ecrire|envoie|envoyer|dis|dire|reponds|repondre|demande|text|message|tell|write(?: to)?|ask|send)(?: +(?:un |a )?(?:message|sms|texto|text(?: message)?))? +(?:(?:a|au|to) +)?(.{2,40}?) *(?:, *| +(?:pour (?:lui )?dire +)?)(?:que +|qu'|: *|that +|saying +(?:that +)?|to say +(?:that +)?|de +)(.+)$/.exec(f);
    if (m !== null && !/^(?:un|une|le|la|mon|ma|mes|moi|me|the|an?|my|nous|us|lui|him|her|eux|them)\b/.test(m[1]) && /^(?:text|message|tell|.* (?:a|au|to) )/.test(f.slice(0, f.indexOf(m[1]) + 1)))
        return {what: "message", to: text.substr(f.indexOf(m[1]), m[1].length), text: _capital(text.slice(f.length - m[2].length))};
    m = /^(?:ecris|envoie|write|send|text|message)(?: +(?:un |a )?(?:message|sms|texto|text))? +(?:(?:a|au|to) +)(\S{2,}(?: \S+)?)$/.exec(f);
    if (m !== null && !/^(?:un|une|le|la|mon|ma|mes|moi|me|the|an?|my)\b/.test(m[1]))
        return {what: "message", to: text.slice(f.length - m[1].length), text: ""};
    m = /^(?:appelle|appeler|telephone a|telephoner a|call|phone|ring) +(.{2,40})$/.exec(f);
    return m !== null && !/\b(?:taxi|video)\b/.test(m[1]) ? {what: "call", to: text.slice(f.length - m[1].length)} : null;
}

// Of the contacts that go with a name, those whose whole words it is, when there are: "Ana" is not Anabelle when there is an Ana.
function named(people, name) {
    const words = t => fold(t).split(/[^a-z0-9]+/).filter(w => w !== "");
    const wanted = words(name);
    const exact = people.filter(p => wanted.every(w => words(p.name).includes(w)));
    return exact.length > 0 ? exact : people;
}

// ---- sums -------------------------------------------------------------------------------------------------------------------------------

const DIGITS = {zero: 0, un: 1, une: 1, one: 1, deux: 2, two: 2, trois: 3, three: 3, quatre: 4, four: 4, cinq: 5, five: 5, six: 6, sept: 7, seven: 7, huit: 8, eight: 8, neuf: 9, nine: 9, dix: 10, ten: 10,
    onze: 11, eleven: 11, douze: 12, twelve: 12, treize: 13, thirteen: 13, quatorze: 14, fourteen: 14, quinze: 15, fifteen: 15, seize: 16, sixteen: 16, vingt: 20, twenty: 20, trente: 30, thirty: 30,
    quarante: 40, forty: 40, cinquante: 50, fifty: 50, soixante: 60, sixty: 60, cent: 100, mille: 1000};
const DIGIT = new RegExp("(^|[^a-z0-9.,-])(" + Object.keys(DIGITS).join("|") + ")(?![a-z0-9-])", "g");

function _sum(text, f, ctx) {
    // As the calculator reads it: the words of the question taken off, those of the operations in signs.
    const lead = /^(?:(?:combien|cela|ca) (?:font|fait|ca fait|vaut|valent|donne)|ca fait combien|calcule|calculer|what(?:'s| is)|how much is|calculate|compute|convertis|convertir|convert)\s+(?:le resultat de\s+)?/.exec(f);
    const asked = lead !== null ? text.slice(lead[0].length) : text;
    // No sign is written in words in an accent that would be lost: the folded text keeps the digits, the separators and the signs.
    let g = fold(asked).replace(/\u00b2/g, "^2").replace(/\u00b3/g, "^3").replace(DIGIT, (whole, before, word) => before + DIGITS[word]);
    g = g.replace(/(\d+) +et +demie?\b|(\d+) +and +a +half\b/g, (whole, a, b) => (a ?? b) + ".5").replace(/(\d+)( +[a-z]+) +et +demie?\b|(\d+)( +[a-z]+) +and +a +half\b/g, (whole, a, u, b, v) => (a ?? b) + ".5" + (u ?? v));
    const point = ctx.locale?.decimalPoint ?? ".";
    const unit = /^(?:combien de|combien d'|how many) *([a-z]+) +(?:(?:y a-t-il|il y a|font|fait|are|are there|is)? *(?:dans|en|in|font|for)?) *(.+)$/.exec(g);
    if (unit !== null) {
        const r = Units.answer(unit[2].replace(/^(?:un|une|a|an) /, "1 ").replace(".", point) + " in " + unit[1], ctx.locale);
        if (r !== null)
            return {what: "sum", asked: asked, text: r.text};
    }
    const converted = Units.answer(g.replace(/\.(?=\d)/g, point), ctx.locale);
    if (converted !== null)
        return {what: "sum", asked: asked, text: converted.text};
    g = g.replace(/\b(?:fois|times|multiplie par|multiplied by)\b/g, "*").replace(/\b(?:divise par|divided by|sur|over)\b/g, "/").replace(/\bplus\b/g, "+").replace(/\b(?:moins|minus)\b/g, "-")
        .replace(/ *\b(?:au carre|squared)\b/g, "^2").replace(/ *\b(?:au cube|cubed)\b/g, "^3").replace(/\b(?:la )?racine(?: carree)? de (\d[\d.,]*)/g, "sqrt($1)").replace(/\b(?:the )?square root of (\d[\d.,]*)/g, "sqrt($1)")
        .replace(/ *\b(?:pour ?cent|percent)\b/g, "%");
    if (!/\d/.test(g))
        return null;
    const r = Calc.answer(g, ctx.locale);
    return r !== null ? {what: "sum", asked: asked, text: r.text} : null;
}

// ---- a setting, to be shown where it is ---------------------------------------------------------------------------------------------------

// The page or the row of Settings that `f` names, null when none does by its own words.
function _page(f, ctx) {
    const found = Ui.SearchIndex.matchPages(ctx.pages, f);
    if (found.length === 0 || found[0].typo || found[0].score < SETTING)
        return null;
    // Several as good: the page, not one of its rows.
    const best = found.filter(h => h.score >= found[0].score - 10);
    const whole = found.filter(h => !h.typo && h.page.parent === undefined && Ui.SearchIndex.fold([h.page.title, h.page.keywords, h.page.also ?? ""].join(" ")).split(/\s+/).indexOf(f) >= 0);
    // A word that names a whole page is that page: "the keyboard", not the one on the screen.
    return (best.find(h => h.page.parent === undefined) ?? whole[0] ?? best[0]).page;
}

const HOW = /^(?:comment (?:faire pour |est-ce qu'on |est-ce que je |on |je (?:peux |fais pour )?)?|ou (?:est(?:-ce que)?|se trouve(?:nt)?|sont|puis-je|je peux|on peut)(?: le reglage| les reglages)?(?: de| du| des| d')? *|how (?:do i|can i|to) |where (?:is|are|do i|can i)(?: the setting(?:s)?(?: for| of)?)? *)(.+)$/;
// What she does not switch herself: the networks, the power (cahier 6.15). She shows where it is.
const SWITCH = new RegExp("^(?:turn up|turn down|baisse|monte|augmente|diminue|lower|raise|connecte|connecter|deconnecte|connect|disconnect|change|changer|modifie|regle|" + ON + "|" + OFF + ") +(.+?)(?: +(?:on|off|up|down))?$");
const SWITCHED = /\b(?:wi-?fi|bluetooth|vpn|luminosite|brightness|economie d'energie|low power|power sav(?:ing|er)|casque|ecouteurs|headphones|earbuds|imprimante|printer|fond d'ecran|wallpaper|avion|airplane|police|font|langue|language|souris|mouse|clavier|keyboard|mot de passe|password|contraste|contrast|taille du texte|text size|texte plus grand|larger text|bigger text)\b/;

function _setting(f, ctx) {
    const how = HOW.exec(f);
    const change = how === null ? SWITCH.exec(f) : null;
    const words = how !== null ? how[1] : change !== null && SWITCHED.test(f) ? change[1] : /^(?:agrandis|agrandir|grossis|make) (?:le |les |the )?(?:texte|caracteres|lettres|text|letters)(?: (?:bigger|larger))?$/.test(f) ? "text size" : "";
    if (words === "")
        return null;
    const page = _page(_things(words), ctx);
    return page !== null ? {what: "show", page: page.id} : null;
}

// The words of a question as the settings are named.
function _things(f) {
    if (/\b(?:agrandir|grossir|plus (?:gros|grand)s?|bigger|larger|enlarge|increase)\b/.test(f) && /\b(?:texte|caracteres|lettres|ecriture|police|text|letters|font)\b/.test(f))
        return Ui.SearchIndex.fold("taille du texte");
    return f.replace(/\b(?:changer|change|modifier|choisir|choose|regler|set|mettre|activer|desactiver|turn on|turn off|enable|disable|connecter|connect|ajouter|add|faire|trouver|find|ouvrir|open|utiliser|use|augmenter|baisser|monter|diminuer|couper|allumer|eteindre)\b/g, " ")
        .replace(/\b(?:le|la|les|l'|un|une|des|du|de|d'|mon|ma|mes|the|a|an|my|en|to|in|sur|on|off|mode)\b/g, " ").replace(/\s+/g, " ").trim();
}

// ---- what she cannot do, said at once -----------------------------------------------------------------------------------------------------

// What a model would turn into something else ("play Manu Dibango" into "play", measured on 2027-01-01). Not a question: that one is answered.
function _cannot(f) {
    if (/^(?:joue|jouer|play|ecouter?|mets-moi|listen to) +(?!(?:un role|le role|avec|devil|a role|the role|with|a game)\b)\S/.test(f))
        return {what: "cannot", why: "song"};
    if (/^(?:annule|deplace|decale|cancel|move|reschedule) +(?:mon |ma |le |la |my |the )?.*\b(?:rendez-vous|reunion|evenement|meeting|appointment|event)\b/.test(f))
        return {what: "cannot", why: "event"};
    if (/^(?:eteins|eteindre|redemarre|redemarrer|shut down|restart|power off|reboot|mets en veille|sleep)(?: +(?:l'ordinateur|le systeme|the computer|the system|my computer))?$/.test(f))
        return {what: "cannot", why: "power"};
    if (/^(?:vide|vider|empty) +(?:la |the )?(?:corbeille|trash)$/.test(f))
        return {what: "cannot", why: "trash"};
    if (/^(?:supprime|supprimer|efface|effacer|delete|erase) +/.test(f))
        return {what: "cannot", why: "forGood"};
    if (/^(?:ferme|fermer|close|quit|quitte) +(?:.* )?(?:fenetres?|windows?|apps?|applications?|toutes?|tout|everything|all)\b/.test(f))
        return {what: "cannot", why: "close"};
    if (/\b(?:chronometre|stopwatch)\b/.test(f))
        return {what: "cannot", why: "stopwatch"};
    if (/^(?:allume|eteins|regle|mets|monte|baisse|turn (?:on|off|up|down)|set|switch (?:on|off)) +.*\b(?:lampes?|lumieres?|chauffage|clim(?:atisation)?|volets?|lights?|lamps?|heating|heater|thermostat|air conditioning|blinds?)\b/.test(f) && !/\b(?:ecran|screen|night|nocturne|chaude)\b/.test(f))
        return {what: "cannot", why: "home"};
    if (/^(?:achete|acheter|commande|commander|reserve|reserver|buy|order|reserve|purchase) +|^book +(?:a|an|me|us|the|my|two|\d)\b/.test(f))
        return {what: "cannot", why: "buy"};
    if (/^(?:verrouille|verrouiller|lock)(?: +(?:l'ecran|the screen|my screen|la session|l'ordinateur|the computer))?$/.test(f))
        return {what: "cannot", why: "lock"};
    return null;
}

// "This file", "this page", "my screen": something has to be given first (`ctx.given`: something is).
function _given(f, ctx) {
    if (ctx.given === true || !/^(?:resume|resumer|traduis|traduire|explique|expliquer|corrige|corriger|lis|lire|compare|qu'est-ce que|c'est quoi|que veut dire|que dit|summari[sz]e|sum up|translate|explain|correct|fix|read|what(?:'s| is| does)|tell me about)\b/.test(f))
        return null;
    if (/\b(?:(?:ce|cet|cette|ces) (?:fichier|document|pdf|photo|image|facture|contrat|lettre|dossier)|this (?:file|document|pdf|photo|picture|image|invoice|contract|letter|folder))\b/.test(f))
        return {what: "give", want: "file"};
    if (/\b(?:(?:a|sur) (?:l'ecran|mon ecran)|on (?:my|the) screen|ce que je vois|what i see|cette (?:erreur|fenetre)|this (?:error|window|message))\b/.test(f))
        return {what: "give", want: "screen"};
    return /\b(?:(?:ce|cette) (?:texte|page|article|phrase|paragraphe|mail)(?: web)?|this (?:text|page|article|sentence|paragraph|e?mail|web ?page))\b/.test(f) ? {what: "give", want: "selection"} : null;
}

// ---- the day ----------------------------------------------------------------------------------------------------------------------------

const DAY_FROM = 8, DAY_TO = 19, GAP = 2 * 3600000;

// The longest time without an event in the working hours of `day`, between events ({start, end}) in their order, from `now` on: {from, to}, null for none of two hours.
function longestGap(events, now, day) {
    const d = Tasks.dateOf(day);
    const at = h => new Date(d.getFullYear(), d.getMonth(), d.getDate(), h).getTime();
    let from = Math.max(at(DAY_FROM), now > 0 ? Math.ceil(now / 900000) * 900000 : 0), best = null;
    if (events.length === 0 || from >= at(DAY_TO))
        return null;
    for (const e of events.concat([{start: at(DAY_TO), end: at(DAY_TO)}])) {
        const to = Math.min(e.start, at(DAY_TO));
        if (to - from >= GAP && (best === null || to - from > best.to - best.from))
            best = {from: from, to: to};
        from = Math.max(from, e.end);
    }
    return best;
}

// The words that count in a question about a shortcut.
function subject(text) {
    return fold(text).replace(/\b(?:le|la|les|l'|un|une|des|du|de|d'|the|a|an|to|my|mon|ma)\b/g, " ").replace(/\s+/g, " ").trim();
}
