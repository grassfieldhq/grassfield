.pragma library

// How a time of day is written everywhere: the region's own format, in 24 hours or in 12 with AM/PM when Settings > Date & Time says so
// (menubar.clockHours: "24", "12", else "auto"). One rule for the shell, Settings and the apps: only the menu bar's clock and the lock
// screen used to follow that switch (usage audit of 24 December, A2a-45). QML asks Appearance.timeText and Appearance.dateTimeText;
// the C++ side is apps/clockhours.h, held to the same vectors (tests/fixtures/clock-hours-vectors.json).

// `pattern`: a Qt time or date and time pattern (Qt.locale().timeFormat, dateTimeFormat); text in quotes is left as it is.
function pattern(pattern, hours) {
    var p = String(pattern || "");
    if (hours !== "24" && hours !== "12")
        return p;
    // Even parts are outside the quotes.
    var parts = p.split("'");
    var marked = false;
    for (var i = 0; i < parts.length; i += 2)
        marked = marked || /[aA]/.test(parts[i]);
    var done = false;
    for (var j = 0; j < parts.length; j += 2) {
        if (hours === "24") {
            parts[j] = parts[j].replace(/[hH]+/g, "HH").replace(/(?:AP|Ap|aP|ap|A|a)\s*(?=H)/, "").replace(/\s*(?:AP|Ap|aP|ap|A|a)/, "");
        } else {
            parts[j] = parts[j].replace(/H+/g, "h");
            if (!marked && !done && /m/.test(parts[j]) && /h/.test(parts[j])) {
                parts[j] = parts[j].replace(/(m+(?:[:.]s+(?:[.,]z+)?)?)/, "$1 AP");
                done = true;
            }
        }
    }
    return parts.join("'");
}
