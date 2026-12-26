.pragma library

// The screen saver's pure logic (ADR-0032): when it is armed, which saver, the clock's text, where the clocks stand and how far
// the drift has gone.
// Saver.qml and SaverView.qml only run what this decides; tests/unit/tst_savermodel.qml.

var KINDS = ["artwork", "wallpaperClock", "slideshow", "clock", "moving"];

// A saver on screen when the session starts to lock stays until the lock holds (ADR-0040 ID-8), at most this long.
var UNTIL_LOCK_MAX_MS = 5000;
// The longest delay the settings allow (screensaver.idleMinutes), in seconds.
var MAX_SECONDS = 240 * 60;

// The monitor counts only while the session is unlocked, no application holds a ScreenSaver inhibitor, the delay is set
// and the monitor is not being re-armed for a new delay.
function armed(seconds, locked, busInhibited, rearming) {
    return seconds > 0 && seconds <= MAX_SECONDS && locked !== true && busInhibited !== true && rearming !== true;
}

// A stored kind the shell does not know (a newer or hand-edited file) shows the artwork.
function kindOf(kind) {
    return KINDS.indexOf(kind) >= 0 ? kind : "artwork";
}

// The slideshow's folder: the setting, or the Pictures folder when it is empty.
function folderOf(setting, picturesRoot) {
    return typeof setting === "string" && setting !== "" ? setting : picturesRoot;
}

// The clock's format from the locale's short time format: 12-hour where the locale writes AM/PM, else 24-hour, and what Settings
// says over both (`hours`: "24", "12", else "auto"): the lock screen's rule, LockFace.clockFormat.
function clockFormat(localeTimeFormat, hours) {
    if (hours === "24" || hours === "12")
        return hours === "24" ? "H:mm" : "h:mm";
    return /a/i.test(String(localeTimeFormat || "")) ? "h:mm" : "H:mm";
}

// Where a clock of the saver stands during minute `minute` (minutes since the epoch; the clock alone and the wallpaper's clock
// alike, UI audit 2026-12-09 10.3): a place inside the screen, with `margin`
// around it, that changes every minute and repeats only after a long while. Pure: the same minute gives the same place on
// every screen of the same size.
function clockPlace(minute, width, height, boxWidth, boxHeight, margin) {
    const spanX = Math.max(0, width - boxWidth - 2 * margin);
    const spanY = Math.max(0, height - boxHeight - 2 * margin);
    // Two coprime steps walk the unit square without settling (a low-discrepancy sequence).
    const fx = ((minute * 0.6180339887) % 1 + 1) % 1;
    const fy = ((minute * 0.7548776662) % 1 + 1) % 1;
    return {x: Math.round(margin + fx * spanX), y: Math.round(margin + fy * spanY)};
}

// The drift's scale phase, 0..1, `ms` into its out-and-back period `periodMs`: a sine out and back (0 at the start and the end of
// the period, 1 halfway), the curve the drift always had. 0 for a period that is not positive.
function driftPhase(ms, periodMs) {
    if (!(periodMs > 0))
        return 0;
    const t = ((Number(ms) % periodMs) + periodMs) % periodMs;
    return (1 - Math.cos(2 * Math.PI * t / periodMs)) / 2;
}

// The drift's next step: `stepMs` (saver.driftFrameMs) further along, wrapped into the period, so that it never grows without
// bound while a saver runs for hours.
function driftStep(ms, stepMs, periodMs) {
    if (!(periodMs > 0))
        return 0;
    return ((Number(ms) + Number(stepMs)) % periodMs + periodMs) % periodMs;
}

// What the wallpaper-with-clock saver draws under its clock for one display: the picture the desktop shows there (a file the
// wallpaper helper prepared: the shell decodes only those, ADR-0016), else the wallpaper's colour, else the artwork.
// `published` is {file: WallpaperState.lockStill(name)} (the checked picture, "" when there is none) or undefined, `cfg` the
// display's resolved wallpaper settings.
function backdrop(published, cfg) {
    if (published && typeof published.file === "string" && published.file !== "")
        return {kind: "picture", file: published.file, color: ""};
    if (cfg && cfg.source === "color" && typeof cfg.color === "string")
        return {kind: "color", file: "", color: cfg.color};
    return {kind: "art", file: "", color: ""};
}

// The saver's two flags: `byHand` (Start Screen Saver, shown without the idle delay) and `dismissed` (the first input ended it
// before the compositor's activity report reached the monitor). `idle` is whether the idle monitor says idle.
function isShown(s, idle) {
    return s.dismissed !== true && (s.byHand === true || idle === true);
}

// The first input while the saver shows. A saver the idle monitor also holds up stays dismissed until the monitor sees activity
// (its idle to active change clears it); one that only the hand started, with the monitor not idle, just ends: `dismissed` must not
// stay set, or the next idle saver would never show.
function afterDismiss(s, idle) {
    if (!isShown(s, idle))
        return s;
    return {byHand: false, dismissed: idle === true};
}

// The idle monitor went from idle to active: both flags clear.
function afterActivity() {
    return {byHand: false, dismissed: false};
}

// Start Screen Saver.
function afterStart() {
    return {byHand: true, dismissed: false};
}

// A saver started by hand ends when the pointer moves, as the idle one does at the compositor's activity report. The first
// position a display reports is where the pointer already was: `origin` null takes it, a later different one ends the saver.
function pointerEnds(origin, x, y) {
    return origin !== null && (x !== origin.x || y !== origin.y);
}
