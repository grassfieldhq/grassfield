.pragma library

// What José keeps because the person told her to (ADR-0127 D-5; docs/specs/jose.md section 12): sentences, in the person's own words, the newest first. Pure. Kept.qml holds the file.
// An item: {id, text, at (ms)}.

const MAX_ITEMS = 200;
const TEXT_MAX = 300;
const MAX_FILE_CHARS = 200000;
// What goes along with a question to the model of this computer, at the most.
const ALONG_ITEMS = 12;
const ALONG_CHARS = 1200;

function fold(text) {
    return String(text).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/\u0153/g, "oe").replace(/\u00e6/g, "ae").replace(/[\u2019\u02bc]/g, "'");
}

// Words that say nothing of what a sentence is about, in English and in French, folded.
const STOP = new Set(("the and are was has have had his her him its our your you they them this that these those what who whom whose which when where how why does did for from with about called name named "
    + "can tell know say said again please mine les des une est sont etait mon mes son ses nos notre vos votre leur leurs elle elles lui eux nous vous qui que quoi quel quelle quels quelles quand comment "
    + "pourquoi dans pour avec sur par pas plus appelle appelles nom prenom sais dis dire deja encore aux ces cet cette cela tout tous toute j'ai c'est s'appelle").split(" "));

function words(text) {
    return fold(text).split(/[^a-z0-9]+/).filter(w => (w.length >= 3 || /^\d+$/.test(w)) && !STOP.has(w));
}

// "fleur" and "fleurs", "allergic" and "allergy": one begins as the other, four letters at the least.
function _near(a, b) {
    if (a === b)
        return true;
    const short = Math.min(a.length, b.length);
    return short >= 4 && Math.abs(a.length - b.length) <= 2 && a.slice(0, short - (short > 5 ? 1 : 0)) === b.slice(0, short - (short > 5 ? 1 : 0));
}

function _shared(asked, item) {
    const has = words(item.text);
    return asked.filter(w => has.some(h => _near(w, h))).length;
}

// The items that hold all the words of `text`, the newest first; none for a text without any.
function holding(items, text) {
    const asked = words(text);
    return asked.length === 0 ? [] : items.filter(i => _shared(asked, i) === asked.length);
}

// A password, a code or the number of a card has no place in a plain file, nor in front of a model. These are the ones she recognises: by what the sentence calls them, in English and in French, and by
// their shape. Folded, a hyphen is a space: "mot-de-passe".
const _SECRET = new RegExp("\\b(?:" + [
    "mots? de passes?", "mdps?", "pass ?words?", "passwds?", "pwds?", "pass ?codes?", "pass ?phrases?", "phrases? secretes?", "(?:my|mon) pass(?=(?: (?:is|est)| c'est)(?! (?:valid|expired|lost|active|ready|not|good|valable|valide|perdu|expire|actif|pas|in|at|on|for|from|a|the|dans|pour|sur|en|le|un)\\b)| ?[:=])",
    "(?:recovery|seed|backup) (?:phrases?|codes?|keys?|words)", "(?:phrases?|mots) de (?:recuperation|secours|restauration)", "cb codes?",
    "codes? (?:de |d')?(?:la |ma |mon |notre )?(?:cb|visa|mastercard|box)", "codes? (?:of|for) (?:my|the|our) (?:visa|mastercard|atm|router)", "box codes?", "codes? (?:d'acces|de l'alarme)", "(?:access|alarm|safe) (?:codes?|combinations?)",
    "codes? (?:to|pour) (?:unlock|deverrouiller)", "combinaisons? (?:du|de mon|de notre) coffre", "pass ?keys?", "security answers?", "reponses? secretes?", "cles? (?:de|du) (?:recuperation|(?:la |ma |notre )?box|routeur)",
    "(?:my|mes) (?:12|24|twelve|twenty four|douze|vingt quatre) (?:secret )?(?:words|mots)(?= (?:are|sont)\\b| ?[:=])", "(?:my|mon|our|notre)(?: [a-z']+){0,2} pin(?: (?:is|est)| c'est| ?[:=])", "(?:security|secret|unlock|bank|banking|card) codes?", "codes? (?:of|for|to) (?:my|the|our) (?:(?:credit|bank|debit) )?(?:card|phone|account|bank|safe)",
    "codes? (?:pin|secrets?|confidentiels?|bancaires?|personnels?|banque|sim)", "codes? (?:de |d')?(?:la |ma |mon |notre )?(?:carte|recuperation|secours|securite|deverrouillage|compte|banque|telephone|coffre)",
    "codes? du (?:compte|telephone|coffre)", "cvv2?", "cvc2?", "cryptogrammes?", "cles? (?:privees?|secretes?|api|ssh|wep|wpa2?)", "(?:private|api|secret|access|encryption|ssh|wep|wpa2?) keys?",
    "(?:api|access|auth|bearer|refresh|secret) tokens?", "jetons? (?:d'acces|api|secrets?)",
    "(?:my|mon|the|le|his|her|son|our|notre|card|carte|sim|numero|number|code) pin"
].join("|") + ")\\b");

// What has one of these words and is no secret.
const _PLAIN = /\bpins? (?:boards?|badges?|ups?)\b|\b(?:safety|drawing|hair|rolling|bowling) pins?\b|\bcodes? (?:of|de) (?:conduct|conduite|practice|ethics|honou?r|deontologie|la route)\b/g;
// "My code is 4521", "my code's 4521", "mon pass c'est lune42", "my phone code: 4521": the person's own, and what it is right after. The code of a gate or of a letter box is another thing.
const _IS = "(?:'s\\b|,? ?\\b(?:is|est|c'est)\\b(?: (?:now|maintenant|le|the)\\b)?| ?[:=])";
const _VALUE = " ?[\"'(\u00ab\u201c]? ?(?=(?!802\\.)[^ ]*\\d)(?:[^ ]{3,}|\\d+(?: \\d+)+)";
const _OWN = new RegExp("\\b(?:my|our|her|his|mon|ma|notre|son|sa)((?: [a-z0-9']+){0,2}) (?:codes?|pass|pws?|login|cb)(?:((?: [a-z]+)?(?: (?:of|for|on|de|d'|du|des|pour|sur)(?: [a-z']+){1,3})?)" + _IS + ")?" + _VALUE
    // (and the other way round: "4521 is my code")
    + "|(?:^| )(?=[^ ]*\\d)[^ ]{3,} (?:is|est|c'est) (?:my|our|her|his|mon|ma|notre|son|sa)((?: [a-z0-9']+){0,2}) (?:codes?|pass|pws?|login)\\b((?: (?:of|for|on|de|d'|du|des|pour|sur)(?: [a-z']+){1,3})?)");
// "Pass lune42", "the pass for gmail is lune42".
const _PASS = /\b(?:pass|pws?)(?: (?:for|of|de|du|pour)(?: [a-z']+){1,2})?(?: ?(?:is|est|c'est|:|=))? ?["'(\u00ab\u201c]? ?(?=[^ ]*\d)(?=[^ ]*[a-z])[^ ]{5,}/;
// "Pin 45 21", "my PUK is 12345678"; a pine of 300 cm is none.
const _PIN = /\b(?:pins?|puks?)\b.*?\d(?: ?\d){2,}(?!\d| ?(?:cm|m|km|mm|g|kg|ans|years?|euros?|francs?|grams?|grammes?|\u20ac|\$)\b)/;
const _ELSEWHERE = /\b(?:flight|vol|booking|reservation|order|commande|office|bureau|exam|examen|course|cours|tracking|suivi|product|produit|invitation|error|erreur|metro|bus|train|tram|ski|boarding|navigo|museum|season|culture|postal|post|zip|area|country|promo|discount|dress|source|gate|building|door|entry|entree|immeuble|portail|porte|garage|locker|classe?|lycee|ecole)\b/;

function secret(text) {
    const plain = String(text).normalize("NFKC"), f = fold(plain).replace(/[-_\u2010-\u2015]+/g, " ").replace(/\s+/g, " ").replace(_PLAIN, " ");
    const own = _OWN.exec(f);
    return _SECRET.test(f)
        || own !== null && !_ELSEWHERE.test(own.slice(1).join(" "))
        || _PASS.test(f) && !_ELSEWHERE.test(f) || _PIN.test(f)
        // The one of a wireless network, whatever it is called.
        || /\bwi ?fi\b/.test(f) && (/\b(?:cles?|codes?|keys?|pass)\b/.test(f) || /\bwi ?fi(?: [a-z']+){0,3}?(?: (?:is|est|c'est)| ?[:=]) ?["'(\u00ab\u201c]? ?(?!802\.)(?=[^ ]*\d)(?=[^ ]*[a-z])[^ ]{5,}/.test(f))
        || _key(plain) || _card(plain);
}

// What a program signs in with: letters and figures without a space, as no name or number of a customer is.
function _key(text) {
    return /(?:^|[^A-Za-z0-9])(?:gh[opsur]_|github_pat_|glpat-|xox[abeprs]-|sk-|sk_|pk_|rk_|AKIA|ASIA|AIza|hf_|npm_|eyJ)[A-Za-z0-9_-]{10,}/.test(text)
        // (the number of an invoice has capitals alone, and the name of a street is made of words)
        || text.split(/[\s"'“”«»()<>,;]+/).some(w => w.length >= 20 && /^[A-Za-z0-9_+=-]+$/.test(w) && /\d/.test(w) && /[a-z]/i.test(w) && (w.length >= 32 || /[a-z]/.test(w) && /[A-Z]/.test(w)) && new Set(w).size >= 8
            && w.split("-").some(p => /\d/.test(p) && /[A-Za-z]/.test(p)));
}

// The number of a payment card, written in one go or in groups, with its date after it or not.
function _card(written) {
    const text = written.replace(/\s+/g, " ");
    // In the groups that stand on a card, whatever is between them: "4242/4242/4242/4242".
    const four = /(?:^|[^\d])(\d{4})([^\dA-Za-z]{1,3})(?:(\d{4})\2(\d{4})\2(\d{4})|(\d{6})\2(\d{5}))(?!\d)/.exec(text);
    if (four !== null && _luhn(four[1] + (four[3] ?? four[6]) + (four[4] ?? four[7]) + (four[5] ?? "")))
        return true;
    for (const run of text.match(/\d+(?:[\s.-]{1,3}\d+)*/g) ?? []) {
        const groups = run.split(/\D+/);
        // (two phone numbers side by side are pairs of digits: those are a card only when they are all of it)
        const pairs = groups.length > 1 && groups.every(g => g.length < 4);
        for (let from = 0; from < (pairs ? 1 : groups.length); from++) {
            let digits = "";
            for (let to = from; to < groups.length && digits.length < 19; to++) {
                digits += groups[to];
                if ((!pairs || to === groups.length - 1) && [13, 14, 15, 16, 19].includes(digits.length) && /^[2-6]/.test(digits) && _luhn(digits))
                    return true;
            }
        }
    }
    return false;
}

function _luhn(digits) {
    let sum = 0;
    for (let i = 0; i < digits.length; i++) {
        let d = Number(digits[digits.length - 1 - i]);
        if (i % 2 === 1)
            d = d * 2 > 9 ? d * 2 - 9 : d * 2;
        sum += d;
    }
    return sum % 10 === 0;
}

function clean(text) {
    return String(text).replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e\u2060-\u2069\ufeff]+/g, " ").replace(/\s+/g, " ").trim().slice(0, TEXT_MAX);
}

// `text` kept: the new list. The same sentence again comes first, once. null when there is nothing to keep, or no room.
function added(items, text, now) {
    const t = clean(text);
    if (t === "" || secret(t))
        return null;
    const others = items.filter(i => fold(i.text) !== fold(t));
    if (others.length >= MAX_ITEMS)
        return null;
    return [{id: items.reduce((m, i) => Math.max(m, i.id), 0) + 1, text: t, at: now}].concat(others);
}

// Those that go with `question`, as lines: the ones that share most words with it first, then the newest.
function along(items, question) {
    const asked = words(question);
    const order = items.map((i, at) => ({text: i.text, at: at, shared: _shared(asked, i)})).sort((a, b) => b.shared - a.shared || a.at - b.at);
    const out = [];
    let chars = 0;
    for (const i of order) {
        if (out.length === ALONG_ITEMS || chars + i.text.length > ALONG_CHARS)
            break;
        out.push(i.text);
        chars += i.text.length;
    }
    return out;
}

function serialize(items) {
    return JSON.stringify({v: 1, items: items});
}

// {ok, items}: what does not read as an item is left out; `ok` is false for a file that is not one of these.
function parse(text) {
    if (String(text).trim() === "")
        return {ok: true, items: []};
    let read = null;
    try {
        read = String(text).length <= MAX_FILE_CHARS ? JSON.parse(text) : null;
    } catch (e) {
        read = null;
    }
    if (read === null || typeof read !== "object" || read.v !== 1 || !Array.isArray(read.items))
        return {ok: false, items: []};
    const seen = new Set();
    const items = read.items.filter(i => {
        const good = i !== null && typeof i === "object" && Number.isSafeInteger(i.id) && i.id > 0 && !seen.has(i.id) && typeof i.text === "string" && clean(i.text) === i.text && i.text !== ""
            && Number.isSafeInteger(i.at) && i.at >= 0;
        if (good)
            seen.add(i.id);
        return good;
    }).slice(0, MAX_ITEMS).map(i => ({id: i.id, text: i.text, at: i.at}));
    return {ok: true, items: items};
}
