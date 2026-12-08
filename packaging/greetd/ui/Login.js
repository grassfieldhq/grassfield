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

// The line after a failed attempt: the last error line PAM printed during the attempt (a locked account), else PAM's failure
// text when it is not stock wording, else `generic` (the translated "Wrong password").
function failureText(failure, lastError, generic) {
    var e = clean(lastError);
    if (e !== "")
        return e;
    return isGeneric(failure) ? generic : clean(failure);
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

// The short label of one layout: "fr", "fr (oss)".
function layoutLabel(entry) {
    return entry ? (entry.variant !== "" ? entry.code + " (" + entry.variant + ")" : entry.code) : "";
}

function nextIndex(index, count) {
    return count > 0 ? (index + 1) % count : 0;
}

// The first letters of a name, for the disc that stands for a picture: "Ada Lovelace" -> "AL".
function initials(name) {
    var parts = String(name || "").trim().split(/\s+/).filter(function (p) { return p.length > 0; });
    if (parts.length === 0)
        return "";
    var first = Array.from(parts[0])[0];
    var last = parts.length > 1 ? Array.from(parts[parts.length - 1])[0] : "";
    return (first + last).toUpperCase();
}
