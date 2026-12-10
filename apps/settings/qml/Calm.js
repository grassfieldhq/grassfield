.pragma library

// Settings > Calm (cahier des charges section 13, Q-42: Calm and the former Quiet are one mode, with its schedule and its
// exceptions; docs/specs/settings.md): the pure parts of the pane. The shell applies the schedule (shell/notifications/CalmMode.js).

// The schedule's times offered in its pop-up buttons: every half hour of the day, minutes after local midnight (calm.from and
// calm.until hold any minute: a hand-edited one off the half hours is offered too, in its place, so the button shows it).
const STEP_MINUTES = 30;
const DAY_MINUTES = 1440;

// [{id, text}] in time order: `id` is the minute as a string (ComboBox ids are strings), `text` the time as `label(minute)` writes
// it (the page passes the region's short time).
function timeChoices(current, label) {
    const minutes = [];
    for (let m = 0; m < DAY_MINUTES; m += STEP_MINUTES)
        minutes.push(m);
    if (typeof current === "number" && isFinite(current) && current >= 0 && current < DAY_MINUTES && minutes.indexOf(Math.round(current)) < 0)
        minutes.push(Math.round(current));
    return minutes.sort((a, b) => a - b).map(m => ({id: String(m), text: label(m)}));
}

// The minute of a choice's id, or -1 for anything that is not one.
function minuteOf(id) {
    const n = Number(id);
    return /^\d+$/.test(String(id)) && n < DAY_MINUTES ? n : -1;
}
