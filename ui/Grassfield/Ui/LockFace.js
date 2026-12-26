.pragma library

// The pure rules of the lock face: the presentation the lock screen (shell/security/lock) and the login screen
// (packaging/greetd/ui) share (ADR-0071, amendment of the shared lock face). Tested in tests/security/tst_lockmachine.qml. Text in,
// text out: nothing here reads the appearance, a file or a password (PasswordField hands capsLockFromKey one typed character at a
// time, never the field's text). Imports nothing (tests/security/lock_palette.py, rule 5). Moved from
// shell/security/LockMachine.js unchanged.

// The name the lock face draws for an account: its full name, else its login name (UI audit 2026-12-09, 5.9: an account
// without a full name showed an empty disc and no name). "" only when both are empty.
function accountName(name, login) {
    var full = String(name || "").trim();
    return full !== "" ? full : String(login || "").trim();
}

// Up to two initials for the avatar placeholder: "Ada Lovelace" -> "AL".
function initials(name) {
    var parts = String(name || "").trim().split(/\s+/).filter(function (p) {
        return p.length > 0;
    });
    if (parts.length === 0)
        return "";
    var first = parts[0].charAt(0);
    var last = parts.length > 1 ? parts[parts.length - 1].charAt(0) : "";
    return (first + last).toUpperCase();
}

// Caps Lock inferred from a typed character (Quickshell 0.3.1 exposes no lock-key state):
// a cased letter that disagrees with Shift means Caps Lock is on. Returns true, false, or null
// when the character tells nothing (digits, symbols, uncased scripts).
function capsLockFromKey(text, shift) {
    var c = String(text || "");
    if (c.length !== 1 || c.toUpperCase() === c.toLowerCase())
        return null;
    var upper = c === c.toUpperCase();
    return upper !== !!shift;
}

// Lock-screen clock pattern: hours and minutes without AM/PM, 12 or 24 h as the menu bar's clock is (UI audit 2026-12-09, 5.9):
// `hours` is the menu bar's own setting (menubar.clockHours: "12", "24", else "auto"), and "auto" follows the locale's short
// time format, as the menu bar does (shell/menubar/ClockFormat.js timePattern). The lock's own form stays: no AM/PM, no
// leading zero on the hour.
function clockFormat(localeTimeFormat, hours) {
    if (hours === "24")
        return "H:mm";
    if (hours === "12")
        return "h:mm";
    return /a/i.test(String(localeTimeFormat || "")) ? "h:mm" : "H:mm";
}

// Lock-screen date pattern in the region's order (UI audit 2026-11-05 U24): `pattern` is the translated "dddd d MMMM";
// where the region writes the month first in its LONG date format ("dddd, MMMM d, yyyy" in the US), it becomes "dddd, MMMM d"
// ("Wednesday, November 5"); a day-first region ("dddd d MMMM yyyy": the UK, France, Canada in French, whose short format begins with
// the year and says nothing, A12-10) and a translated pattern of another shape are left alone. The menu bar's rule
// (shell/menubar/ClockFormat.js monthFirst and orderDate), repeated here: Grassfield.Ui imports no shell module, and a security
// module imports only lib, services, security and Grassfield.Ui (tests/ci/import_graph.py).
function datePattern(pattern, localeLongDate) {
    var p = String(pattern);
    var runs = String(localeLongDate || "").replace(/'[^']*'/g, "").match(/d+|M+/g) || [];
    var m = runs.findIndex(function (r) { return r[0] === "M"; });
    var d = runs.findIndex(function (r) { return r[0] === "d" && r.length <= 2; });
    if (m < 0 || d < 0 || d < m)
        return p;
    return p.replace(/^(d{4}) (d{1,2}) (M{3,4})$/, "$1, $3 $2");
}
