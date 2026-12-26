.pragma library

// Stay Awake's decisions (cahier des charges R-6.14.8, ADR-0079 section 3.4; docs/specs/controlcenter.md "Stay Awake"). Pure: no
// QML, no clock, no service (tests/unit/tst_stayawake.qml). StayAwake.qml holds the state and reads the clocks.

// The choices, in the order the detail lists them: "always" is until it is turned off.
const CHOICES = ["halfHour", "hour", "twoHours", "always"];

// How long `choice` lasts in ms; 0 for no end of its own. `durations`: {halfHour, hour, twoHours} (the tokens stayAwake.*).
function durationMs(choice, durations) {
    return choice === "always" ? 0 : durations[choice];
}

// Its time is over. Two clocks, the first of them to say so ends it: the monotonic time since it was turned on (a clock set back
// never prolongs it) and the wall clock against the time the surfaces show (the monotonic clock does not count the time asleep).
function timeOver(durationMs, elapsedMs, untilMs, nowMs) {
    return durationMs > 0 && (elapsedMs >= durationMs || nowMs >= untilMs);
}

// The wait before the next look at its end: what is left, at most `checkMs`, at least a second.
function nextCheckMs(durationMs, elapsedMs, checkMs) {
    return Math.max(1000, Math.min(checkMs, durationMs - elapsedMs));
}

// How low the battery is, as its warnings count it: 0 on the power adapter, without a battery or above the low level, 1 low, 2
// very low. `source` and `level` are BatteryLogic's.
function batteryStep(present, source, level) {
    if (!present || source !== "battery")
        return 0;
    return level === "critical" ? 2 : level === "low" ? 1 : 0;
}
