.pragma library

// Menu bar clock text (Clock options: show the date, the day of the week, a 24-hour time, seconds). Pure; the
// QML side formats with the locale (Qt.locale().toString / Qt.formatTime) from the patterns chosen here.

const HOURS = ["auto", "12", "24"];

function normalizeHours(mode) {
    return HOURS.indexOf(mode) >= 0 ? mode : "auto";
}

// Qt time pattern. `localeShort` is the locale's short time format (Locale.ShortFormat); "auto" keeps it, "24" and "12"
// replace it. Seconds are added after the minutes ("HH:mm" -> "HH:mm:ss"), or appended when the pattern has no minutes.
function timePattern(localeShort, hours, seconds, showAmPm) {
    const mode = normalizeHours(hours);
    let p = mode === "24" ? "HH:mm" : mode === "12" ? "h:mm AP" : String(localeShort || "HH:mm");
    if (seconds) {
        // Only an unquoted run of m is the minutes ('min' inside quotes is text).
        const parts = p.split("'");
        let done = false;
        for (let i = 0; i < parts.length && !done; i += 2) {
            const at = parts[i].search(/m+/);
            if (at >= 0) {
                parts[i] = parts[i].replace(/m+/, "mm:ss");
                done = true;
            }
        }
        p = done ? parts.join("'") : p + ":ss";
    }
    // 12-hour clock without AM/PM: the AP / A marker and the space before it go.
    if (showAmPm === false)
        p = p.replace(/\s*(AP|ap|A|a)(?=[^']*$)/, "").replace(/\s+$/, "");
    return p;
}

// Flashing separators: on the "off" beat the colons of the time are blanks of the same kind (the digits do not move
// in a monospaced-figure font; the width may change by a hair, which is accepted).
function flash(timeText, off) {
    return off ? String(timeText).replace(/:/g, " ") : String(timeText);
}

// The forms the clock may take, the widest first: the setting "always" and "never" have one; "auto" ("When Space Allows") drops the
// day of the week before the date, whose number is what people look for (A4-04), then the whole date.
function forms(mode, showDay) {
    if (mode === "always")
        return [dateKind(true, showDay)];
    if (mode === "never")
        return [dateKind(false, showDay)];
    return showDay ? ["both", "date", "none"] : ["date", "none"];
}

// Which date pattern the clock uses: "both" (day of the week and date), "day", "date" or "none". `showDate` is the
// date setting: true to show the day and month.
function dateKind(showDate, showDay) {
    if (showDate && showDay)
        return "both";
    if (showDay)
        return "day";
    return showDate ? "date" : "none";
}

// Whether the region writes the month before the day: the order in its LONG date format ("dddd, MMMM d, yyyy" in the US,
// "dddd d MMMM yyyy" in the UK, France and Canada in French), its unquoted runs of d (one or two: the day's number, not its name)
// and M. The short format does not say it: Canada in French and Sweden write "2026-12-25" and say "25 décembre" (A12-10).
function monthFirst(localeLongDate) {
    const runs = String(localeLongDate || "").replace(/'[^']*'/g, "").match(/d+|M+/g) || [];
    const m = runs.findIndex(r => r[0] === "M");
    const d = runs.findIndex(r => r[0] === "d" && r.length <= 2);
    return m >= 0 && d >= 0 && m < d;
}

// A day-month pattern ("ddd MMM d", "MMM d", or their day-first forms) in the region's order: the day number goes after
// the month name when the region writes the month first ("ddd MMM d"), before it otherwise ("ddd d MMM"); the day of the
// week stays first. A translated pattern of another shape is left alone.
function orderDate(pattern, monthFirstOrder) {
    const p = String(pattern);
    if (monthFirstOrder)
        return p.replace(/(^|[^d])(d{1,2}) (M{3,4})/, "$1$3 $2");
    return p.replace(/(M{3,4}) (d{1,2})(?!d)/, "$2 $1");
}

// Date part and time part joined by `gap` (Tokens.menubarClockGap: an en space and a space, wider than a
// word gap so the two parts read apart); an empty date part leaves the time alone.
function join(dateText, timeText, gap) {
    return dateText !== "" ? dateText + (gap === undefined ? " " : gap) + timeText : timeText;
}

// "When Space Allows": whether the clock takes `form` ("both", "date", "none"...). With the day of the week it needs the room of every
// status item (`hidden`: the optional ones that would have none, StatusLogic.hiddenItems, as a map); the date without it only needs
// that what cannot give way fits beside it (`rest`: the width of the items left, their overflow item included, in `available`): the
// hidden items are in the overflow menu, while a date that is dropped is nowhere on the bar (A4-04).
function dateFits(mode, form, hidden, rest, available) {
    if (mode === "always")
        return true;
    if (mode === "never")
        return false;
    return rest <= available && (form === "date" || Object.keys(hidden || {}).length === 0);
}

// The clock as the status area's crowding measures it (audit A-21): every digit a 0. The clock draws tabular figures, so this is
// the width of the clock as drawn, and it changes only when the date or the format does, never at the tick of a second or a
// minute: the crowding (statusList, the date's room, the hidden items) is not re-evaluated every second with the seconds shown.
function layoutText(text) {
    return String(text).replace(/[0-9]/g, "0");
}
