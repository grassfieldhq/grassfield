.pragma library

// Settings > Users (owner decision Q-59, ADR-0077): the pure rules of the pane, its sheets and their tests
// (tests/unit/tst_settingsusers.qml). The Backend checks every one of them again before it acts (apps/settings/src/accounts.h):
// these only grey a button and say why.

// A login name Settings may create: useradd's rule without the machine accounts' trailing '$' (accounts.h isLoginName).
var LOGIN = /^[a-z_][a-z0-9_-]{0,31}$/;
var FULL_NAME_MAX = 128;
var MAX_ACCOUNTS = 256;

// AccountsService's state as the Backend gives it (accounts.state, accounts.h accountsState), checked field by field: null when
// it is not that shape. The account in use first, then by the name shown.
function parseState(text) {
    var j;
    try {
        j = JSON.parse(text);
    } catch (e) {
        return null;
    }
    if (j === null || typeof j !== "object" || !Array.isArray(j.accounts))
        return null;
    var out = [];
    for (var i = 0; i < j.accounts.length && out.length < MAX_ACCOUNTS; i++) {
        var a = j.accounts[i];
        if (a === null || typeof a !== "object" || typeof a.uid !== "number" || a.uid < 1 || Math.floor(a.uid) !== a.uid
                || typeof a.name !== "string" || a.name === "")
            continue;
        out.push({
            uid: a.uid,
            name: a.name,
            fullName: typeof a.fullName === "string" ? a.fullName : "",
            admin: a.admin === true,
            picture: typeof a.picture === "string" && a.picture.indexOf("/var/lib/AccountsService/icons/") === 0 ? a.picture : "",
            self: a.self === true,
            signedIn: a.signedIn === true,
            locked: a.locked === true,
            homed: a.homed === true
        });
    }
    out.sort(function (x, y) {
        if (x.self !== y.self)
            return x.self ? -1 : 1;
        return shownName(x).localeCompare(shownName(y));
    });
    var admins = 0;
    for (var k = 0; k < out.length; k++)
        admins += out[k].admin ? 1 : 0;
    return {accounts: out, admins: admins, signedInKnown: j.signedInKnown === true};
}

// The name a row shows: the full name, else the login name.
function shownName(account) {
    return account && account.fullName !== "" ? account.fullName : (account ? account.name : "");
}

function accountOf(state, uid) {
    if (!state)
        return null;
    for (var i = 0; i < state.accounts.length; i++)
        if (state.accounts[i].uid === uid)
            return state.accounts[i];
    return null;
}

// Why an account cannot be removed, as a key the page words ("" when it can): "self" (the account in use), "unknown" (whether
// it is logged in cannot be read), "signedIn", "lastAdmin" (the only administrator). accounts.h removalProblem.
function removalBlock(state, account) {
    if (!state || !account)
        return "missing";
    if (account.self)
        return "self";
    if (!state.signedInKnown)
        return "unknown";
    if (account.signedIn)
        return "signedIn";
    if (account.admin && state.admins <= 1)
        return "lastAdmin";
    return "";
}

// Why an account cannot lose the administrator right ("" when it can): the only administrator. accounts.h demotionProblem.
function demotionBlock(state, account) {
    if (!state || !account)
        return "missing";
    return account.admin && state.admins <= 1 ? "lastAdmin" : "";
}

function validLogin(name) {
    return LOGIN.test(name);
}

// Why a login name cannot be used here ("" when it can): "invalid" (its form) or "taken" (an account listed has it). The
// Backend also refuses a name the system's users or groups already have.
function loginProblem(name, state) {
    if (!validLogin(name))
        return "invalid";
    if (state)
        for (var i = 0; i < state.accounts.length; i++)
            if (state.accounts[i].name === name)
                return "taken";
    return "";
}

// A full name AccountsService keeps: 1 to 128 characters, no comma, no colon, no control character (C0, DEL, C1: NEL among
// them), no line or paragraph separator and no bidirectional control ("" when it can be used, else "empty", "long" or
// "characters").
function fullNameProblem(text) {
    var t = String(text);
    if (t.trim() === "")
        return "empty";
    if (t.length > FULL_NAME_MAX)
        return "long";
    if (/[,:\u0000-\u001f\u007f-\u009f\u2028\u2029\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]/.test(t))
        return "characters";
    return "";
}

// The login name proposed for a full name: its first word in lower-case ASCII letters and digits ("Élise Martin" -> "elise"),
// then the whole name run together when that one is taken; "" when nothing usable is left.
function loginFor(fullName, state) {
    var plain = String(fullName).normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
    var words = plain.split(/[^a-z0-9]+/).filter(function (w) {
        return w !== "";
    });
    var candidates = [];
    if (words.length > 0)
        candidates.push(words[0]);
    if (words.length > 1)
        candidates.push(words.join(""));
    for (var i = 0; i < candidates.length; i++) {
        var c = candidates[i].replace(/^[0-9]+/, "").substring(0, 32);
        if (c !== "" && loginProblem(c, state) === "")
            return c;
    }
    return "";
}

// The fewest characters a new password may have: the system's rule (libpwquality's minlen in /etc/security/pwquality.conf, 8 when it
// says nothing; the Backend's own rule without libpwquality is 8 too).
function minPassword(pwqualityConf) {
    var m = /^[ \t]*minlen[ \t]*=[ \t]*([0-9]{1,3})[ \t]*$/m.exec(String(pwqualityConf || ""));
    var n = m ? Number(m[1]) : 8;
    return n >= 6 && n <= 128 ? n : n < 6 ? 6 : 8;
}

// The languages a new account can start in, from `locale -a` (the locales this computer has): ["fr_FR.UTF-8", ...], `own` (the
// session's locale name, "fr_FR") first; [] when it is not a list.
function accountLanguages(localeList, own) {
    var out = [];
    String(localeList || "").split("\n").forEach(function (line) {
        var m = /^([a-z]{2,3}_[A-Z]{2})\.utf-?8$/i.exec(line.trim());
        if (m && out.indexOf(m[1] + ".UTF-8") < 0)
            out.push(m[1] + ".UTF-8");
    });
    return out.sort(function (a, b) {
        var first = own + ".UTF-8";
        return a === first ? -1 : b === first ? 1 : a < b ? -1 : 1;
    });
}

// The two new passwords are typed and the same.
function passwordsReady(password, verify) {
    return password !== "" && password === verify;
}

// The picture's URL for an Image: never the file itself (review of the Users pane, HIGH-1: each account sets its own picture
// without a password, and Qt would pick a decoder by sniffing the file, Ghostscript for an EPS), but the Backend's
// image://accountpicture provider, which reads only a PNG or a JPEG with that one decoder (src/accountpictureprovider.h). The
// count after it makes a picture changed in place be read again.
function pictureUrl(account, generation) {
    return account && account.picture !== "" && /^[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}$/.test(account.name)
        ? "image://accountpicture/" + account.name + "?v=" + generation : "";
}
