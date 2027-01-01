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

// A password, a code or the number of a card has no place in a plain file, nor in front of a model.
function secret(text) {
    const f = fold(text);
    if (/\b(?:mots? de passe|mdp|passwords?|passwd|passcode|passphrase|phrase secrete|recovery phrase|seed phrase|code (?:pin|secret|confidentiel|de (?:la |ma )?carte)|pin(?: code| is|:)|cvv|cvc|cle (?:privee|wifi|api)|private key|api key|secret key)\b/.test(f))
        return true;
    return (String(text).match(/\d(?:[ -]?\d){12,18}/g) ?? []).some(n => _luhn(n.replace(/\D/g, "")));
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
