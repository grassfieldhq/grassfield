.pragma library
.import Grassfield.Ui as Ui

// The command catalogue of Search (ADR-0067 D-2, docs/specs/command-palette.md N2). Pure: no QML, no service. Providers
// (Search.qml for the system commands; later windows, settings, scripts, links, snippets, menus) hand over entries whose
// titles and keywords are already translated; `build` validates them and refuses a duplicate id; `match` ranks them like the
// five fixed rows were ranked before the registry; `run` calls the entry's own `run`, which is the function the UI already calls.
//
// Entry: {id, title, subtitle, keywords[], keywordsEn[], glyph, kind, provider, args[], actions[], available, run}
// - id: ^[a-z][a-z0-9.-]{0,63}$ (`sys.lock`); ids of menu items are ephemeral and never stored.
// - keywords: words in the shell's language; keywordsEn: English words kept besides them (optional).
// - actions: the entry's own Actions (Tab), after Run: [{id, title, shortcut?, destructive?, enabled?, run(args, origin)}], ids as above;
//   Actions.js (palette P3) drops a malformed one and puts the destructive ones last.
// - cuts: true when running it switches off or cuts what its name says (Wi-Fi, Bluetooth...): never the row Return runs for a query
//   that only names the thing (Search.qml compute).
// - own: the words one of which the query must hold (or begin) for the entry to be the row Return runs, folded: "éteindre l'ordinateur"
//   shuts down, "ordinateur" alone does not; "heure" names no wish for an hour of Calm. Absent: any match will do.
// - available: a boolean or a function returning one (default: available); an unavailable entry is never offered or run.
// - run(args, origin): the action; origin is "row", "quickkey", "hotkey", "ipc" or "refresh".

const ID_RE = /^[a-z][a-z0-9.-]{0,63}$/;
const KINDS = ["system", "window", "setting", "script", "link", "text", "menu"];
const MIN_SCORE = 50;

function validId(id) {
    return typeof id === "string" && ID_RE.test(id);
}

function _strings(list) {
    return list === undefined || (Array.isArray(list) && list.every(w => typeof w === "string"));
}

// "" when the entry is well formed, else the reason (for the log and the tests).
function validate(entry) {
    if (!entry || typeof entry !== "object")
        return "not an object";
    if (!validId(entry.id))
        return "bad id";
    if (typeof entry.title !== "string" || entry.title.trim() === "")
        return "empty title";
    if (!_strings(entry.keywords) || !_strings(entry.keywordsEn))
        return "keywords must be strings";
    if (!_strings(entry.own))
        return "own must be strings";
    if (entry.kind !== undefined && KINDS.indexOf(entry.kind) < 0)
        return "unknown kind";
    if (entry.args !== undefined && !Array.isArray(entry.args))
        return "args must be a list";
    if (entry.actions !== undefined && !Array.isArray(entry.actions))
        return "actions must be a list";
    if (typeof entry.run !== "function")
        return "run must be a function";
    if (entry.available !== undefined && typeof entry.available !== "function" && typeof entry.available !== "boolean")
        return "available must be a boolean or a function";
    return "";
}

// providers: a list of arrays of entries (or of functions returning one). Returns {entries, byId, errors}: an invalid
// entry, or an id already taken (the first wins), is left out and told in `errors` as "<id>: <reason>".
function build(providers) {
    const entries = [];
    const byId = {};
    const errors = [];
    for (const p of providers) {
        const list = typeof p === "function" ? p() : p;
        for (const e of list || []) {
            const why = validate(e);
            if (why !== "") {
                errors.push((e && e.id !== undefined ? e.id : "?") + ": " + why);
                continue;
            }
            if (Object.prototype.hasOwnProperty.call(byId, e.id)) {
                errors.push(e.id + ": duplicate id");
                continue;
            }
            byId[e.id] = e;
            entries.push(e);
        }
    }
    return {entries: entries, byId: byId, errors: errors};
}

function isAvailable(entry) {
    if (entry.available === undefined)
        return true;
    return typeof entry.available === "function" ? entry.available() === true : entry.available === true;
}

function find(registry, id) {
    return typeof id === "string" && Object.prototype.hasOwnProperty.call(registry.byId, id) ? registry.byId[id] : null;
}

// Title, then keywords at 80 %; below 50 nothing. The words are read as every search of a setting reads them (Grassfield.Ui
// SearchIndex: accents, hyphens and spaces do not count, the words in any order, never the middle of a word). `typos`: one slip is
// forgiven, under every real match.
function score(entry, query, typos) {
    return Ui.SearchIndex.score({title: entry.title, keywords: (entry.keywords || []).concat(entry.keywordsEn || [])}, query, typos === true);
}

// Available entries matching the query, best first (stable for equal scores): [{cmd, score, typo}]. A typo is forgiven only when no
// command matches as typed.
function match(registry, query) {
    for (const typos of [false, true]) {
        const hits = [];
        registry.entries.forEach((e, i) => {
            if (!isAvailable(e))
                return;
            const s = score(e, query, typos);
            if (s > 0)
                hits.push({cmd: e, score: s, typo: typos, at: i});
        });
        if (hits.length > 0)
            return hits.sort((a, b) => b.score - a.score || a.at - b.at);
    }
    return [];
}

// Whether the query asks for this command, so that it may be the best result and the row Return runs (docs/specs/search.md, "A noun is
// not an order"). `asked`: the query holds a verb (SearchIndex.asksForAction).
function ordered(entry, query, asked) {
    if (entry.cuts === true && !asked)
        return false;
    if (!Array.isArray(entry.own))
        return true;
    return Ui.SearchIndex.queryWords(query).some(w => entry.own.some(o => o.startsWith(w) || Ui.SearchIndex.typoWord(o, w)));
}

// The everyday words of the five system commands, in English and in French whatever the session's language (command-palette.md § 3.4),
// without their small words, which a query loses too ("mettre en veille" is read "mettre veille"); `own`: the ones that ask for it.
const SYSTEM_WORDS = {
    "sys.lock": {words: ["lock screen", "lock computer", "lock session", "verrouiller écran", "verrouiller ordinateur", "verrouiller pc", "verrouiller session"],
        own: ["lock", "verrouiller", "verrouille", "verrouillage"]},
    "sys.sleep": {words: ["sleep", "suspend", "standby", "go sleep", "put computer sleep", "suspendre", "mettre veille", "mise veille", "mettre ordinateur veille",
            "mettre pc veille", "dormir", "endormir"],
        own: ["sleep", "suspend", "standby", "suspendre", "suspension", "mettre", "mise", "dormir", "endormir"]},
    "sys.restart": {words: ["restart", "reboot", "restart computer", "restart pc", "redémarrer ordinateur", "redémarrer pc", "relancer ordinateur", "relancer pc", "rebooter"],
        own: ["restart", "reboot", "redemarrer", "redemarre", "redemarrage", "relancer", "rebooter"]},
    "sys.shutdown": {words: ["shut down", "shutdown", "shut down computer", "power off", "turn off computer", "turn off pc", "switch off computer", "éteindre ordinateur",
            "éteindre pc", "arrêter ordinateur", "arrêter pc"],
        own: ["shut", "shutdown", "power", "poweroff", "turn", "switch", "eteindre", "eteins", "arreter", "arrete", "arret", "extinction"]},
    "sys.logout": {words: ["log out", "logout", "log off", "sign out", "quit session", "end session", "se déconnecter", "me déconnecter", "déconnecter", "déconnexion",
            "quitter session", "fermer session"],
        own: ["log", "logout", "sign", "signout", "quit", "end", "deconnecter", "deconnexion", "quitter", "fermer"]}
};

// The system provider: the five commands Search always had, in their old order. `t` holds the translated words (Search.qml
// owns the qsTr calls so lupdate finds them), `act` the function each command calls today, `lockOn` whether Lock Screen is
// offered. Ids are stable; the glyphs are branding/icons/symbolic names.
function systemCommands(t, act, lockOn) {
    const mk = (id, title, words, glyph, run, available) => ({id: id, title: title, subtitle: t.subtitle, keywords: words, keywordsEn: SYSTEM_WORDS[id].words,
        own: SYSTEM_WORDS[id].own, glyph: glyph, kind: "system", provider: "system", available: available !== false, run: run});
    return [
        mk("sys.lock", t.lock, [t.lockWord], "lock", act.lock, lockOn),
        mk("sys.sleep", t.sleep, [t.sleepWord], "moon", act.sleep),
        mk("sys.restart", t.restart, [t.restartWord], "power", act.restart),
        mk("sys.shutdown", t.shutdown, [t.shutdownWord, t.shutdownWord2], "power", act.shutdown),
        mk("sys.logout", t.logout, [t.logoutWord, t.logoutWord2], "person", act.logout)
    ];
}

// ---- The Help (shell/overlay/HelpPages.qml) ------------------------------------------------------------------------------------

const HELP_MAX = 3;
// The names of the Help, the words that ask for one of its pages ("how do I…"), and the small ones that go with them; folded, in English
// and French.
const HELP_NAMES = ["help", "guide", "aide", "manual", "manuel", "tutorial", "tutoriel"];
const HELP_ASKS = new Set(HELP_NAMES.concat(["how", "comment", "aider"]));
const HELP_SMALL = new Set(["do", "does", "can", "i", "faire", "fait", "je", "j", "on"]);

// The pages of the Help that answer the query, best first: [{page, title, subtitle, score, asked}]. `asked`: the query asks for help
// ("aide", "comment partager l'écran"), so its page may be the best result; a page that only holds the words ("trois doigts") is an
// answer when nothing else is (Search.qml). `t`: {help: the Help's name}. No typo is forgiven.
function helpPages(pages, query, t) {
    const words = Ui.SearchIndex.queryWords(query);
    const asked = words.some(w => HELP_ASKS.has(w));
    const rest = asked ? words.filter(w => !HELP_ASKS.has(w) && !HELP_SMALL.has(w)) : words;
    const whole = Ui.SearchIndex.score({title: t.help, keywords: HELP_NAMES}, query, false);
    if (whole > 0 && pages.length > 0)
        return [{page: pages[0].id, icon: pages[0].icon, title: t.help, subtitle: pages[0].title, score: whole, asked: asked}];
    if (rest.length === 0)
        return [];
    return pages.map((p, i) => ({page: p.id, icon: p.icon, title: p.title, subtitle: t.help, asked: asked, at: i,
        score: Ui.SearchIndex.score({title: p.title, keywords: String(p.words).split(/\s*[,،、]\s*/)}, rest.join(" "), false)}))
        .filter(h => h.score > 0).sort((a, b) => b.score - a.score || a.at - b.at).slice(0, HELP_MAX);
}

// The one place a command runs. Returns whether it ran; an unknown or unavailable id does nothing.
function run(registry, id, args, origin) {
    const e = find(registry, id);
    if (!e || !isAvailable(e))
        return false;
    e.run(args || [], origin || "row");
    return true;
}

// An action of an entry (its `actions`, shown in the Actions panel), through the same gate as `run`: an unknown or unavailable
// entry, an unknown or disabled action does nothing. Returns whether it ran.
function runAction(registry, id, actionId, origin) {
    const e = find(registry, id);
    if (!e || !isAvailable(e) || !Array.isArray(e.actions))
        return false;
    const a = e.actions.find(x => x && x.id === actionId);
    if (!a || a.enabled === false || typeof a.run !== "function")
        return false;
    a.run([], origin || "row");
    return true;
}
