.pragma library

// The greeter's pure rules (ADR-0071), tested in tests/unit/tst_greeterlogic.qml. Nothing here touches the password: the
// functions get what greetd asked (a prompt), never what was typed.

// What to do with one message from greetd's authentication conversation (Quickshell's authMessage):
//   "show"           a PAM info or error line, no answer wanted: put it on screen;
//   "answer"         the first secret prompt, and the typed password is still held: answer it (once);
//   "refuse-secret"  a secret prompt with no password left to give (a second one: an expired password's new one, a
//                    second factor): cancel, nobody can answer it here;
//   "refuse-visible" a prompt whose answer is shown as typed (a user name, a one-time code): cancel, this screen asks
//                    for the account's password only.
// `held`: the typed password is held and not yet answered.
function promptAction(responseRequired, echoResponse, held) {
    if (!responseRequired)
        return "show";
    if (echoResponse)
        return "refuse-visible";
    return held ? "answer" : "refuse-secret";
}

// PAM's and greetd's stock wording for a wrong password or a failed conversation: words a person cannot use ("pam_authenticate:
// AUTH_ERR") or that only say what the screen says already. Anything else PAM reports on its own (a locked account, an
// expired one) is shown as PAM wrote it.
var GENERIC = [
    /^\s*$/,
    /^pam_\w+\s*:/i,
    /^(authentication|login|auth)\s+(failure|failed|error|incorrect)\.?$/i,
    /^(incorrect|wrong|invalid)\s+(password|credentials)\.?$/i,
    /^permission denied\.?$/i,
    /^sorry,? try again\.?$/i
];

function isGeneric(text) {
    var t = String(text === undefined || text === null ? "" : text);
    for (var i = 0; i < GENERIC.length; i++) {
        if (GENERIC[i].test(t))
            return true;
    }
    return false;
}

// A text from PAM, cut to what fits one line under the field and with no control characters.
function clean(text) {
    var t = String(text === undefined || text === null ? "" : text).replace(/[\u0000-\u001f\u007f]+/g, " ").trim();
    return t.length > 160 ? t.substring(0, 157) + "..." : t;
}

// What PAM said about a failed attempt, for Show Details (UI audit 2026-12-09, 10.5: the screen says it in a sentence of its
// own): the last error line PAM printed during the attempt (a locked account), else PAM's failure text when it is not stock
// wording, else "" (a wrong password: the screen's "Incorrect password. Try again." says all).
function failureReason(failure, lastError) {
    var e = clean(lastError);
    if (e !== "" && !isGeneric(e))
        return e;
    return isGeneric(failure) ? "" : clean(failure);
}

// The keyboard layouts the launcher exported: "us,fr" and ",oss" (variants, same order) -> [{code, variant}], at most 16.
function layouts(layoutList, variantList) {
    var codes = String(layoutList || "").split(",");
    var variants = String(variantList || "").split(",");
    var out = [];
    for (var i = 0; i < codes.length && i < 16; i++) {
        var code = codes[i].trim();
        var variant = (variants[i] || "").trim();
        if (/^[A-Za-z0-9_-]{1,16}$/.test(code))
            out.push({code: code, variant: /^[A-Za-z0-9_-]{1,32}$/.test(variant) ? variant : ""});
    }
    return out;
}

// The names XKB gives the layouts and their variants, from the text of its rules list (xkeyboard-config's evdev.lst, read by
// shell.qml): the "! layout" section's "  us   English (US)" lines and the "! variant" section's "  oss   fr: French (alt.)"
// lines -> {layouts: {us: "English (US)"}, variants: {"fr/oss": "French (alt.)"}}. Codes as layouts() accepts them; names cleaned
// (clean()); anything else is skipped. Empty maps for a text that is not such a list.
function xkbNames(text) {
    var out = {layouts: {}, variants: {}};
    var section = "";
    var lines = String(text === undefined || text === null ? "" : text).split("\n");
    for (var i = 0; i < lines.length && i < 20000; i++) {
        var line = lines[i];
        var head = /^!\s*(\w+)/.exec(line);
        if (head) {
            section = head[1];
            continue;
        }
        var m = /^\s+([A-Za-z0-9_-]{1,32})\s+(.+)$/.exec(line);
        if (!m)
            continue;
        if (section === "layout" && /^[A-Za-z0-9_-]{1,16}$/.test(m[1])) {
            out.layouts[m[1]] = clean(m[2]);
        } else if (section === "variant") {
            var v = /^([A-Za-z0-9_-]{1,16}):\s*(.+)$/.exec(m[2]);
            if (v)
                out.variants[v[1] + "/" + m[1]] = clean(v[2]);
        }
    }
    return out;
}

// The longest layout name the foot shows (characters): it fits its button at 1366 x 768 in French and English alike.
var LABEL_MAX = 32;

// The label of one layout: XKB's name of the variant, else of the layout ("English (US)", "French (alt.)"), else the code
// ("fr", "fr (oss)"); cut to LABEL_MAX characters. `names`: what xkbNames() read, or {} (the codes then).
function layoutLabel(entry, names) {
    if (!entry)
        return "";
    var n = names || {};
    var variants = n.variants || {};
    var layouts = n.layouts || {};
    var label = "";
    if (entry.variant !== "" && Object.prototype.hasOwnProperty.call(variants, entry.code + "/" + entry.variant))
        label = variants[entry.code + "/" + entry.variant];
    else if (Object.prototype.hasOwnProperty.call(layouts, entry.code))
        label = layouts[entry.code] + (entry.variant !== "" ? " (" + entry.variant + ")" : "");
    else
        label = entry.variant !== "" ? entry.code + " (" + entry.variant + ")" : entry.code;
    var chars = Array.from(label);
    return chars.length > LABEL_MAX ? chars.slice(0, LABEL_MAX - 1).join("") + "…" : label;
}

// The language each account chose, from the launcher's "login:fr_FR" lines -> {login: "fr_FR"}: names and languages in the
// launcher's own forms only.
var LANGUAGE = /^[a-z]{2,3}(_[A-Z]{2})?$/;

function languages(text) {
    var out = {};
    var lines = String(text === undefined || text === null ? "" : text).split("\n");
    for (var i = 0; i < lines.length && i < ACCOUNTS_MAX + 1; i++) {
        var colon = lines[i].indexOf(":");
        var user = lines[i].substring(0, colon);
        var language = lines[i].substring(colon + 1);
        if (colon > 0 && LOGIN_NAME.test(user) && LANGUAGE.test(language))
            out[user] = language;
    }
    return out;
}

// The layouts' names in a language, from the launcher's "fr_FR<TAB>Français<TAB>Anglais (US)" lines, index for index with the
// layouts: ["Français", "Anglais (US)"], cut to LABEL_MAX characters; [] without that language (layoutLabel() is drawn then).
function layoutTitles(text, language) {
    var lines = String(text === undefined || text === null ? "" : text).split("\n");
    for (var i = 0; i < lines.length && i < 32; i++) {
        var parts = lines[i].split("\t");
        if (parts.length > 1 && parts[0] !== "" && parts[0] === language) {
            return parts.slice(1, 17).map(function (name) {
                var chars = Array.from(clean(name));
                return chars.length > LABEL_MAX ? chars.slice(0, LABEL_MAX - 1).join("") + "…" : chars.join("");
            });
        }
    }
    return [];
}

function nextIndex(index, count) {
    return count > 0 ? (index + 1) % count : 0;
}

// The most accounts the picker shows (the launcher lists at most as many).
var ACCOUNTS_MAX = 24;

// The person accounts the launcher exported (owner decision Q-31, ADR-0071 A-14): GRASSFIELD_GREETER_ACCOUNTS, one
// "login:Full Name" line per account (the passwd fields 1 and 5, the GECOS cut at its first comma) -> [{user, name}], in the
// launcher's order, at most ACCOUNTS_MAX. A login name passes only in the launcher's own form (a letter or _, then letters,
// digits, _ or -, an optional final $), each once; a name is cleaned (clean()) and cut to NAME_MAX characters; anything else
// is skipped. The picker draws these; greetd is asked only for one of them (Login.choose()).
var NAME_MAX = 64;
var LOGIN_NAME = /^[a-z_][a-z0-9_-]{0,31}[$]?$/;

function accounts(text) {
    var out = [];
    var seen = {};
    var lines = String(text === undefined || text === null ? "" : text).split("\n");
    for (var i = 0; i < lines.length && out.length < ACCOUNTS_MAX; i++) {
        var line = lines[i];
        var colon = line.indexOf(":");
        var user = colon < 0 ? line : line.substring(0, colon);
        if (!LOGIN_NAME.test(user) || Object.prototype.hasOwnProperty.call(seen, user))
            continue;
        seen[user] = true;
        var chars = Array.from(clean(colon < 0 ? "" : line.substring(colon + 1)));
        out.push({user: user, name: chars.length > NAME_MAX ? chars.slice(0, NAME_MAX - 1).join("") + "…" : chars.join("")});
    }
    return out;
}

// What the screen draws for an account: its name, else its login name (an account without a full name).
function shownName(account) {
    if (!account)
        return "";
    return account.name !== "" ? account.name : account.user;
}

// The tile the picker starts on: the account the launcher named (Omarchy's greetd configuration names it), else the first.
function defaultIndex(list, user) {
    for (var i = 0; i < list.length; i++) {
        if (list[i].user === user)
            return i;
    }
    return 0;
}

// ---- Restart and Shut Down (ADR-0096) ----
// A session opening or ending makes several signals: the question is asked once they settle.
var POWER_ASK_MS = 500;

// logind's answer to CanPowerOff, as busctl prints it: "no" (its rule refuses this screen while somebody's session is open), else
// "yes": "yes" itself, "challenge", "na", and no answer; logind decides again at the press.
function powerAnswer(text) {
    return /^\s*s "no"\s*$/.test(String(text || "")) ? "no" : "yes";
}

// A line of `gdbus monitor` on logind's manager says that a session opened or ended.
function sessionsChanged(line) {
    return /^\/org\/freedesktop\/login1: org\.freedesktop\.login1\.Manager\.Session(New|Removed) \(/.test(String(line || ""));
}
