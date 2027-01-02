.pragma library

// The battery as every surface tells it (UI audit 2026-12-09 § 10.6, R-8.4): the menu bar's glyph and its menu, Quick
// Settings' battery line, the Battery widget and Settings › Battery take the level, the glyph, the words of the state and
// the duration from here, so they say the same thing. Pure (unit-tested in tests/unit/tst_battery.qml). Enum values are
// UPower's device states, as Quickshell's UPowerDeviceState and Settings' D-Bus reading number them (Unknown 0, Charging 1,
// Discharging 2, Empty 3, FullyCharged 4, PendingCharge 5, PendingDischarge 6), and power-profiles-daemon's profiles as
// Quickshell's PowerProfile numbers them (PowerSaver 0, Balanced 1, Performance 2). The low and critical thresholds are
// the tokens battery.lowPercent and battery.criticalPercent, passed in by the caller.

const CHARGING = 1;
const DISCHARGING = 2;
const EMPTY = 3;
const FULL = 4;
const PENDING_CHARGE = 5;
const PENDING_DISCHARGE = 6;
const POWER_SAVER = 0;
const BALANCED = 1;

// Whole percent 0..100 from UPower's fraction 0..1.
function percent(fraction) {
    if (typeof fraction !== "number" || isNaN(fraction))
        return 0;
    return Math.max(0, Math.min(100, Math.round(fraction * 100)));
}

// A charge as the surfaces write it ("80%"; French puts a no-break space before the sign).
function percentText(value) {
    const n = typeof value === "number" && !isNaN(value) ? Math.max(0, Math.min(100, Math.round(value))) : 0;
    return qsTr("%1%", "a battery charge in percent").arg(n);
}

// The one duration of the battery ("1:12": hours, then minutes on two digits, rounded to whole minutes; French writes
// « 1 h 12 »); "" for no estimate (zero, negative or not a number).
function duration(seconds) {
    if (typeof seconds !== "number" || !(seconds > 0))
        return "";
    const minutes = Math.round(seconds / 60);
    return qsTr("%1:%2", "a battery duration: hours, then minutes on two digits").arg(Math.floor(minutes / 60)).arg(String(minutes % 60).padStart(2, "0"));
}

// Where the power comes from: "adapter" while charging, full or waiting to charge, or when UPower says the system is
// not on battery; "battery" otherwise.
function source(state, onBattery) {
    if (state === CHARGING || state === FULL || state === PENDING_CHARGE)
        return "adapter";
    if (onBattery === false && state !== DISCHARGING && state !== EMPTY)
        return "adapter";
    return "battery";
}

// The state: {kind, time} with kind "full", "charging", "notCharging" (plugged in and waiting: a charge limit), "discharging"
// or "idle" (UPower does not say), and time the duration until full or until empty ("" for none).
function status(state, timeToEmpty, timeToFull) {
    if (state === FULL)
        return {kind: "full", time: ""};
    if (state === CHARGING)
        return {kind: "charging", time: duration(timeToFull)};
    if (state === PENDING_CHARGE)
        return {kind: "notCharging", time: ""};
    if (state === DISCHARGING || state === EMPTY || state === PENDING_DISCHARGE)
        return {kind: "discharging", time: duration(timeToEmpty)};
    return {kind: "idle", time: ""};
}

// The state in a few words, without the time ("Charging"): the widget's title line. `onBattery` decides the idle state.
function stateWord(kind, onBattery) {
    switch (kind) {
    case "full":
        return qsTr("Fully charged");
    case "charging":
        return qsTr("Charging");
    case "notCharging":
        return qsTr("Not charging");
    case "discharging":
        return qsTr("On battery");
    }
    return onBattery === false ? qsTr("Not charging") : qsTr("On battery");
}

// The time of the state ("1:12 until full", "2:30 remaining"), "" when UPower has no estimate or the state has no time.
function timeText(kind, time) {
    if (time === "")
        return "";
    if (kind === "charging")
        return qsTr("%1 until full").arg(time);
    if (kind === "discharging")
        return qsTr("%1 remaining").arg(time);
    return "";
}

// The state's one line: its time when UPower has an estimate, else its words ("2:30 remaining", "Fully charged").
function stateText(state, timeToEmpty, timeToFull, onBattery) {
    const s = status(state, timeToEmpty, timeToFull);
    const t = timeText(s.kind, s.time);
    return t !== "" ? t : stateWord(s.kind, onBattery);
}

// Whether `words` (stateText) say where the power comes from and nothing else: a line that leads with the source has nothing to add to them.
function saysSource(words) {
    return words === stateWord("discharging", true);
}

// The power that goes into the battery while it charges, in whole watts ("45 W"); "" when it does not charge or the battery does not say
// (UPower then answers 0). `watts` is UPower's rate; its sign is not read, the state tells the way.
function chargePower(state, watts) {
    if (state !== CHARGING || typeof watts !== "number" || !isFinite(watts))
        return "";
    const whole = Math.round(Math.abs(watts));
    return whole > 0 ? qsTr("%1 W", "a power in watts").arg(whole) : "";
}

// The state in the battery's menu, a line each: its words (stateText), then that power (chargePower) while it charges. Without an estimate
// (`time` "") the words are only "Charging", which the power's line says too: it stands alone.
function stateLines(words, time, power) {
    if (power === "")
        return [words];
    const line = qsTr("Charging: %1", "the power that goes into the battery, in watts").arg(power);
    return time !== "" ? [words, line] : [line];
}

// How full the battery is, as a shape tells it: "critical" at or under `criticalAt`, "low" at or under `lowAt` (the tokens
// battery.criticalPercent and battery.lowPercent), else "normal". A charging battery is never low.
function level(value, state, lowAt, criticalAt) {
    if (state === CHARGING || state === FULL)
        return "normal";
    if (value <= criticalAt)
        return "critical";
    if (value <= lowAt)
        return "low";
    return "normal";
}

// The menu bar's battery glyph (branding/icons/symbolic, its bold twin in icons-bar): the charging shape while it charges,
// the low and critical shapes (an exclamation beside the body: a shape, not a colour), else the body filled to the level in
// four steps.
function glyphName(value, state, lowAt, criticalAt) {
    if (state === CHARGING)
        return "battery-charging";
    const l = level(value, state, lowAt, criticalAt);
    if (l !== "normal")
        return "battery-" + l;
    if (value > 87)
        return "battery-100";
    if (value > 62)
        return "battery-75";
    if (value > 37)
        return "battery-50";
    return "battery-25";
}

// The low or critical level in words (what the glyph's shape shows; grassfield-battery-watch's warnings say the same),
// "" for a normal level.
function levelWord(lvl) {
    if (lvl === "critical")
        return qsTr("Very low battery");
    if (lvl === "low")
        return qsTr("Low battery");
    return "";
}

// The battery for a screen reader, in one sentence: the low or critical level in words, the charge and the state
// ("Low battery, 18%, 0:40 remaining"; "Battery 80%, Charging").
function spoken(value, state, timeToEmpty, timeToFull, onBattery, lowAt, criticalAt) {
    const charge = percentText(value);
    const words = stateText(state, timeToEmpty, timeToFull, onBattery);
    const lvl = levelWord(level(value, state, lowAt, criticalAt));
    if (lvl !== "")
        return qsTr("%1, %2, %3", "the battery's level in words, its charge, its state").arg(lvl).arg(charge).arg(words);
    return qsTr("Battery %1, %2", "the battery's charge, its state").arg(charge).arg(words);
}

// Low Power Mode is the power-saver profile of power-profiles-daemon.
function lowPower(profile) {
    return profile === POWER_SAVER;
}

// The profile that Low Power Mode on or off selects (off returns to Balanced).
function profileFor(on) {
    return on ? POWER_SAVER : BALANCED;
}
