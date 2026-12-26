.pragma library

// Pure helpers of the idle module (tests/security/tst_idlemodel.qml).

var DEFAULT_MINUTES = 5;
var MAX_MINUTES = 240;
// The screen dims this many seconds before the idle lock (ADR-0010: dim at T-10 s).
var DIM_LEAD_SECONDS = 10;

// lock.idleMinutes (grassfield.json, 0..240, 0 = never) → idle timings. Invalid values fall
// back to the default rather than disabling the lock: only an exact 0 means never. Only a number is a number: false, "0",
// null and [0] convert to 0 in JavaScript and would switch the lock off. The value arrives here already read by the settings
// store through the contract (SettingsContract.normalize, rule zeroIsExact): a value above 240 is 240 there (the lock still
// fires), a fraction is rounded, and a negative number or a fraction that rounds to 0 is 5. This function is a backstop for
// anything else and is stricter on purpose (above 240 or a fraction: the default 5, sooner than the contract's reading); it
// never answers "never" for anything but a number that is exactly 0.
function timings(minutes) {
    var m = minutes;
    if (typeof m !== "number" || !isFinite(m) || m < 0 || m > MAX_MINUTES || Math.floor(m) !== m)
        m = DEFAULT_MINUTES;
    var lockSeconds = m * 60;
    var dimSeconds = Math.max(1, lockSeconds - DIM_LEAD_SECONDS);
    return {
        enabled: m > 0,
        lockSeconds: lockSeconds,
        dimSeconds: dimSeconds,
        lockDelayMs: (lockSeconds - dimSeconds) * 1000
    };
}

// The idle monitor (dim, then lock) is armed: idle locking is on (lock.idleMinutes > 0), the session is not locked, the
// monitor is not being re-armed, and no application holds an org.freedesktop.ScreenSaver idle inhibitor (GF-016,
// reported by the menu bridge; Wayland idle inhibitors are honoured by the compositor's idle-notify protocol). Anything
// but an explicit `true` for the inhibitor counts as not inhibited (fail closed: the idle lock works). A lock request
// (manual, lid, before sleep) never asks this.
function idleArmed(enabled, locked, rearming, busInhibited) {
    return enabled === true && locked !== true && rearming !== true && busInhibited !== true;
}

// Display power-off on the lock screen (D-4, macOS turns the display off soon after locking): seconds without input
// while locked before the displays go off (Hyprland DPMS); any input switches them on again.
var DISPLAY_OFF_SECONDS = 30;

// While a lock is being acquired, "on" is sent again this often, at most this many times: a lost request (a restarted shell,
// a dispatch the compositor refused) must not keep the lock undrawn, hence unconfirmed, until input; a lock that cannot hold
// (no display connected) is not woken all night.
var ACQUIRE_DISPLAYS_ON_MS = 2000;
var ACQUIRE_DISPLAYS_ON_TRIES = 5;

// A resume from sleep lights the lock screen (macOS: waking the computer lights its displays; without input they go off again
// after the lock screen's delay; the owner's rc6 report: "waking from sleep is very slow"). Hyprland keeps the displays off
// across a suspend that started with them off (the automatic sleep always does), and the key that woke the computer is usually
// not delivered as input, so they stayed dark until a second input. Only when this module turned them off (`displayOff`) and
// the session is locked (`locked`, Lock.locked: the lock before sleep is the sleep inhibitor's; a session found unlocked at the
// resume is locked first by afterResume), and no new sleep is under way (`sleeping`, SleepInhibitor.sleeping: a sleep that
// started before the wake was due is not lit; review of c94e3195): display only, exact values only (anything else changes
// nothing).
function wakeAtResume(displayOff, locked, sleeping) {
    return displayOff === true && locked === true && sleeping === false;
}

// How long after logind's PrepareForSleep(false) the lock screen is lit: the outputs are coming back then (a DPMS commit that
// fails is retried only once by Hyprland 0.56.2), so the request waits a moment. A monotonic Timer: the time asleep never counts.
var RESUME_WAKE_MS = 1500;

// ---- Did the displays come back? (audit 2.1 to 2.3; DisplayCheck.qml) ----
// Hyprland 0.56.2 sets a monitor's DPMS state to "on" before its commit is accepted and retries a failed commit once only
// (Monitor.cpp setDPMS, commitDPMSState), and a later "on" is ignored (the state is already on): a display that did not come
// back stayed black until it was unplugged. After every "on" this module sends (a wake, an unlock, a lock being acquired), a
// display added, and a resume, the displays are checked: each enabled monitor on and with a mode in Hyprland's answer, and,
// with the compositor plugin's feature monitor-presented, a frame presented since it was turned on
// (../../lib/MonitorRecovery.js failing). One that is not gets its rule applied again (the compositor plugin's forced re-apply,
// else a DPMS cycle of that monitor alone), checked again, at most WAKE_RECOVERIES times; then the check gives up (the journal
// says so) and the next "on" this module would skip is sent again (`unverified`).
var WAKE_CHECK_MS = 2000;
// How long a check waits for Hyprland's answer to its monitor query.
var CHECK_ANSWER_MS = 1000;
var WAKE_RECOVERIES = 3;
// A resume from sleep is checked twice, RESUME_FIRST_CHECK_MS and RESUME_LAST_CHECK_MS after it (nothing else re-initialises an
// output after a resume, audit 2.3): a display that did not come back gets its rule applied again. Only those: a re-apply is a
// full modeset of the monitor, a visible blink (the compositor plugin's contract, docs/specs/compositor.md FR60), so a display
// that came back is never re-applied, and a DisplayPort link whose training failed while Hyprland lists the display on at its
// size is not seen here (displays that were off at the sleep come back with this module's "on", a modeset already).
var RESUME_FIRST_CHECK_MS = 2000;
var RESUME_LAST_CHECK_MS = 8000;

// What a check does with its answer: "skip" (the displays are meant off, or a sleep is under way: nothing is verified or lit),
// "done" (every display came back), "recover" (some did not: their rules are applied again, then a new check), "give-up" (still
// not back after WAKE_RECOVERIES attempts). Exact values only: anything but a count of 0 or more failing displays is "skip".
function wakeCheckStep(failing, attempts, displaysOff, sleeping) {
    if (displaysOff !== false || sleeping !== false)
        return "skip";
    if (typeof failing !== "number" || !isFinite(failing) || failing < 0)
        return "skip";
    if (failing === 0)
        return "done";
    return typeof attempts === "number" && attempts >= 0 && attempts < WAKE_RECOVERIES ? "recover" : "give-up";
}

// Display power-off while the session is unlocked (macOS 27 Lock Screen: Turn display off on battery / on power adapter when
// inactive): the minutes of the power source in use, as seconds; 0 = never. The values arrive read through the contract
// (integers 0..240); anything else is never: turning the displays off is not what keeps the session safe (the lock is, and it
// does not depend on this).
function inactiveDisplayOffSeconds(batteryMinutes, powerMinutes, onBattery) {
    var m = onBattery === true ? batteryMinutes : powerMinutes;
    if (typeof m !== "number" || !isFinite(m) || m <= 0 || m > MAX_MINUTES || Math.floor(m) !== m)
        return 0;
    return m * 60;
}

// The unlocked display-off monitor is armed: a delay is set, it is not being re-armed, and no application holds an idle
// inhibitor (a video plays). While locked it stays armed only when it had already turned the displays off (`offForInactivity`):
// the lock that follows keeps them dark until input, instead of lighting them for its own display-off delay.
function inactiveOffArmed(seconds, locked, offForInactivity, rearming, busInhibited) {
    return seconds > 0 && (locked !== true || offForInactivity === true) && rearming !== true && busInhibited !== true;
}

// When a display that turned off for inactivity locks the session (ADR-0040 IQ-T4 A, lock.requirePasswordAfterDisplayOff):
// 0 at once, a delay in ms, or -1 never. Anything unknown reads as at once (fail closed: the stricter choice).
var REQUIRE_AFTER_DISPLAY_OFF_MS = {immediately: 0, "5s": 5000, "1m": 60000, "5m": 300000, "15m": 900000, "1h": 3600000, never: -1};

function requireAfterDisplayOffMs(choice) {
    return typeof choice === "string" && Object.prototype.hasOwnProperty.call(REQUIRE_AFTER_DISPLAY_OFF_MS, choice) ? REQUIRE_AFTER_DISPLAY_OFF_MS[choice] : 0;
}

// The idle dim stays until the lock it led to holds (ADR-0040 ID-8), at most this long: a lock that never confirms does not
// leave the screen dimmed for ever (the lock itself keeps trying; the dim is display only).
var DIM_UNTIL_LOCK_MAX_MS = 5000;

// The displays are off: the lock screen's monitor is idle, or the unlocked one turned them off (`inactiveOff`), but never
// while a lock is being acquired (locked, not holding yet): the compositor confirms a lock only once it has drawn it on every
// display, and a display that is off draws nothing (review of 6e61829: the sleep inhibitor would wait out its budget and the
// ownership check would not run). Once the lock holds, a session that went dark for inactivity is dark again.
function displaysOff(lockedIdle, inactiveOff, locked, holding) {
    if (lockedIdle === true)
        return true;
    return inactiveOff === true && (locked !== true || holding === true);
}

// ---- Automatic sleep (macOS 27 Energy and Battery > Options: the computer sleeps once the displays are off for
// inactivity: sleepPrevented says when it does not). The idle lock, the display-off lock and
// the lock screen's display power-off above never read it (timings, idleArmed, inactiveOffArmed, requireAfterDisplayOffMs,
// displaysOff take no part of it). The one lock it can cause is autoSleepAction's "lock": a lock requested before a sleep
// on a session that is not locked yet, which only ever adds a lock (never removes, delays or skips one). The computer is
// only put to sleep by Grassfield while its own lock is confirmed and in the LOCKED state. ----

// Seconds the displays stay off without input before the computer sleeps (macOS sleeps about a minute after the display).
var AUTO_SLEEP_SECONDS = 60;

// A request that did not put the computer to sleep (logind refused it: an application's sleep block inhibitor, a download)
// or a wake without input is tried again this often while the displays stay off: never a tight loop. A monotonic Timer, so
// the time asleep does not count.
var AUTO_SLEEP_RETRY_MS = 300000;

// Whether automatic sleep is prevented, by the power source (owner decision Q-64 of 2026-12-24, which replaces the integrator's
// of 2026-11-04 that one switch rules both):
//  - on the power adapter, or without a battery, unless energy.preventSleep is exactly false (default true: never by itself);
//  - on battery, unless energy.batterySleepMinutes is a whole number of minutes from 1 to 240 (default 15; 0 = never).
// The values arrive read through the contract; anything else keeps the computer awake, and so does a power source that is not
// exactly "on battery" with the default switch: a value that cannot be read never puts the computer to sleep.
function sleepPrevented(preventSleep, batteryMinutes, onBattery) {
    if (onBattery === true)
        return !(typeof batteryMinutes === "number" && Math.floor(batteryMinutes) === batteryMinutes && batteryMinutes >= 1 && batteryMinutes <= MAX_MINUTES);
    return preventSleep !== false;
}

// The seconds the displays stay off without input before the sleep. On the power adapter a minute. On battery what is left
// of energy.batterySleepMinutes, counted from the last input: the displays went off `offSeconds` after it (0: they go off
// another way, with the lock; the whole time then counts from there, never less than asked), never under the minute. A session
// this module had to lock first (`lockedFirst`) has already waited: a minute after the displays are off again.
function autoSleepDelay(batteryMinutes, offSeconds, onBattery, lockedFirst) {
    if (onBattery !== true || lockedFirst === true || typeof batteryMinutes !== "number" || !isFinite(batteryMinutes))
        return AUTO_SLEEP_SECONDS;
    var before = typeof offSeconds === "number" && isFinite(offSeconds) && offSeconds > 0 ? offSeconds : 0;
    return Math.max(AUTO_SLEEP_SECONDS, Math.round(batteryMinutes * 60 - before));
}

// The retry Timer runs: the monitor is armed (displays off for lack of input, not prevented, no ScreenSaver cookie) and a
// lock or a suspend was already asked for in this display-off period. Exact values only.
function autoSleepRetryArmed(armed, asked) {
    return armed === true && asked === true;
}

// The automatic sleep monitor is armed: this module turned the displays off for lack of input (the unlocked display-off
// monitor or the lock screen's), sleep is not prevented, and no application holds an org.freedesktop.ScreenSaver inhibitor
// (Wayland idle inhibitors: the monitor respects them), and no player plays (`playing`: music goes on with the displays off, so
// a computer that plays is in use; the UI's lease, `idle playing <seconds>`). Anything but these exact values disarms it (fail
// awake). A copy, an install or a download holds logind's own sleep block inhibitor, which refuses the request.
function autoSleepArmed(displaysOff, prevented, busInhibited, playing) {
    return displaysOff === true && prevented === false && busInhibited !== true && playing !== true;
}

// What a due automatic sleep does, from the lock's state machine state (LockMachine.js, read afresh: Lock.currentState())
// and Lock.currentlySecure() (confirmed by the compositor and verified): "suspend" only in LOCKED with the lock secure;
// "lock" only when the session is exactly UNLOCKED (the lock first; the sleep waits for the next due time, after it holds);
// "wait" in every other case: LOCKING, AUTHENTICATING (a password or a fingerprint being checked), RELEASING (the unlock's
// fade: a fingerprint success just before the due time must not start a sleep), LOCKED but not secure yet, or a state it
// does not know. Never "suspend" on an unlocked, unconfirmed or opening session (review of 95dab794: `holding` alone
// includes AUTHENTICATING and RELEASING and skips the verification).
function autoSleepAction(state, secure) {
    if (state === "locked" && secure === true)
        return "suspend";
    if (state === "unlocked")
        return "lock";
    return "wait";
}

// An automatic sleep is due: the monitor is armed, no input and no idle inhibitor for the delay (`idle`), the delay passed
// since the displays went off (`waited`), and nothing was asked for yet in this attempt. Exact values only.
function autoSleepDue(armed, idle, waited, asked) {
    return armed === true && idle === true && waited === true && asked !== true;
}

// What a change of the lock (its state or its secure flag) does to a pending automatic sleep: "recheck" only once the
// lock is LOCKED and secure (a lock that settled after the due time); "end" when the session is UNLOCKED (the user is back:
// an unlock ends that attempt, so it can never lead to the lock-first path and undo the unlock; review of 2a19231d: a
// fingerprint touch over the due time answered "wait", then "lock" once UNLOCKED); "none" otherwise (LOCKING,
// AUTHENTICATING, RELEASING, LOCKED not secure yet, a state it does not know).
function autoSleepOnLockChange(state, secure) {
    if (state === "locked" && secure === true)
        return "recheck";
    if (state === "unlocked")
        return "end";
    return "none";
}

// Sleep inhibitor and PrepareForSleep watcher restarts (GF-030: never given up silently). A child that exits within
// FAST_EXIT_MS of its start is a failure; MAX_FAST_FAILURES in a row make the module "degraded" (a notice tells the user)
// and the child is then retried every SLOW_RETRY_MS instead of every FAST_RETRY_MS, for as long as the shell runs.
var FAST_EXIT_MS = 2000;
var MAX_FAST_FAILURES = 5;
var FAST_RETRY_MS = 5000;
var SLOW_RETRY_MS = 60000;
// A child must show progress within PROGRESS_BUDGET_MS of its start (the inhibitor: the line its command prints once
// systemd-inhibit holds the lock; the watcher: watcherSubscribed). One that runs without it is hung: it is stopped and
// counted as a failure (review of eee45cc: a hung child counted as healthy, so the user was never told that the screen
// may not lock before sleep). 35 s: above sd-bus' and GDBus' default method call timeout (25 s), so a slow but healthy
// logind (systemd-inhibit's Inhibit call, gdbus' GetNameOwner) is waited for rather than killed on every retry (review of
// 100692f); a hung child still costs only the sleep delay, the lock arms anyway.
var PROGRESS_BUDGET_MS = 35000;

// The PrepareForSleep watcher is subscribed: `gdbus monitor --dest org.freedesktop.login1` prints this line from its
// name watcher, which GLib starts after it sent the signal subscription (AddMatch); the bus answers one connection's
// messages in order, so once the owner is known the match is in place. Its first line ("Monitoring signals ...") is
// printed before subscribing and proves nothing (review of 100692f). From GLib's gdbus-tool source order; not observed
// at runtime here (no system bus in the sandbox).
function watcherSubscribed(line) {
    return typeof line === "string" && line.indexOf("The name org.freedesktop.login1 is owned by ") === 0;
}

// Consecutive fast failures after a child exited: `ranLong` is true only when it ran at least FAST_EXIT_MS AND showed
// progress (SleepInhibitor times that with Timers, a monotonic clock: review of 2dfd992, a wall-clock step forward made an
// early exit look long and hid the failure; review of eee45cc, a hung child looked healthy). Anything else (false, unknown,
// a child that never started or never progressed) counts as a failure.
function failuresAfterRun(failures, ranLong) {
    var n = Number(failures);
    if (!isFinite(n) || n < 0)
        n = 0;
    return ranLong === true ? 0 : n + 1;
}

// Delay before the next restart of a child after `failures` consecutive fast failures.
function retryDelayMs(failures) {
    return Number(failures) >= MAX_FAST_FAILURES ? SLOW_RETRY_MS : FAST_RETRY_MS;
}

function degraded(failures) {
    return Number(failures) >= MAX_FAST_FAILURES;
}

// How long the sleep delay may wait for a confirmed lock, from logind's InhibitDelayMaxUSec as printed by
// `busctl get-property org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager InhibitDelayMaxUSec`
// ("t 15000000"). logind suspends when its window expires, locked or not: keep a fifth of the window (at least 1 s) for
// logind to act on the release, and cap at 12 s so that a raised window cannot strand a closed laptop in a bag (port
// of Omarchy's omarchy-system-sleep-lock derive_budget_ms, MIT). Unreadable: logind's default window, 5 s -> 4 s.
// Omarchy ships InhibitDelayMaxSec=15 because a lid close that reconfigures displays can take longer than 4 s to lock.
var BUDGET_CAP_MS = 12000;

function sleepBudgetMs(busctlOutput) {
    var m = String(busctlOutput || "").match(/^\s*t\s+([0-9]+)\s*$/);
    var windowMs = m ? Math.floor(Number(m[1]) / 1000) : 0;
    if (!isFinite(windowMs) || windowMs <= 0)
        windowMs = 5000;
    var budget = windowMs - Math.max(Math.floor(windowMs / 5), 1000);
    return Math.max(0, Math.min(budget, BUDGET_CAP_MS));
}

// One line of `gdbus monitor --system --dest org.freedesktop.login1 --object-path
// /org/freedesktop/login1`. Returns true (about to sleep), false (resumed) or null.
function prepareForSleep(line) {
    var m = String(line || "").match(/org\.freedesktop\.login1\.Manager\.PrepareForSleep \((true|false),?\)/);
    return m ? m[1] === "true" : null;
}

// ---- A resume that was not seen (stability audit of 2026-11-30, G5) ----
// The inhibitor is released before a sleep and taken again only by afterResume, on PrepareForSleep(false). A watcher that
// missed that signal (it was restarting, or gdbus lost the line) left the session without its inhibitor, and so without a lock
// before the next sleep, for good. So while the module believes the computer sleeps, it asks logind every RESUME_CHECK_MS
// whether it still prepares for sleep (the Manager's PreparingForSleep property: true from the delay's start until the sleep
// job ends, after the resume, or until a sleep that was given up). RESUME_CONFIRM_READS answers "false" in a row are a resume
// (two, so that a PrepareForSleep(false) already on its way is read first, which a single read could race); a Timer does not
// run while the computer sleeps, so the first answers after the resume come within RESUME_CHECK_MS of it.
var RESUME_CHECK_MS = 5000;
var RESUME_CONFIRM_READS = 2;
// While awake, the inhibitor's state is checked this often (no process: Qt state only); one that is neither held nor
// being retried is taken again.
var INHIBITOR_CHECK_MS = 60000;

// `busctl get-property org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager PreparingForSleep`
// ("b true" / "b false"): true, false, or null for anything else (no answer, an error, another type).
function preparingForSleep(busctlOutput) {
    var m = String(busctlOutput === undefined || busctlOutput === null ? "" : busctlOutput).match(/^\s*b\s+(true|false)\s*$/);
    return m ? m[1] === "true" : null;
}

// The count of "false" answers in a row after one more answer: false adds one, anything else (true, unknown) starts again.
function resumeReads(count, preparing) {
    var n = Number(count);
    if (!isFinite(n) || n < 0)
        n = 0;
    return preparing === false ? n + 1 : 0;
}

// The resume is certain: the module still believes the computer sleeps, and logind said "false" RESUME_CONFIRM_READS times.
function resumeMissed(sleeping, count) {
    return sleeping === true && Number(count) >= RESUME_CONFIRM_READS;
}

// The inhibitor is missing while awake: a real session (never in dev), not between a sleep request and its resume, not held
// and no retry pending. Anything else is the module's normal course.
function inhibitorMissing(dev, sleeping, held, retrying) {
    return dev === false && sleeping === false && held === false && retrying === false;
}

// ---- The applications' org.freedesktop.ScreenSaver inhibitors, leased by the UI (ADR-0041 step 1, S2) ----
// The menu bridge serves those inhibitors to the UI process; the idle module runs in the security process. The UI renews a
// lease every INHIBIT_RENEW_MS while an application holds one (`idle inhibit <seconds>`), and the lease ends by itself
// INHIBIT_MAX_SECONDS at most after the last renewal: a UI that stopped or crashed while a video played keeps the idle lock
// off for one lease at most, never for good.
var INHIBIT_RENEW_MS = 60000;
var INHIBIT_MAX_SECONDS = 150;

// The lease in ms for `idle inhibit <seconds>` and `idle playing <seconds>`: 0 (ends it) for 0, a negative value or anything that is not a whole number;
// otherwise bounded by INHIBIT_MAX_SECONDS.
function inhibitLeaseMs(seconds) {
    if (typeof seconds !== "number" || !isFinite(seconds) || Math.floor(seconds) !== seconds || seconds <= 0)
        return 0;
    return Math.min(seconds, INHIBIT_MAX_SECONDS) * 1000;
}

// ---- The UI's screen saver, as the security process counts it (ADR-0041 step 1, S3) ----
// The screen saver is the UI's (shell/saver, ADR-0032): after screensaver.idleMinutes without input while the session is
// unlocked, no application inhibits idle and the monitor is not being re-armed. The polkit sheet and the secret sheets run
// in the security process and hold a request while it may show; that process counts the same idle time by the same rule
// (shell/saver/SaverModel.js `armed`; tests/security/tst_idlemodel.qml compares the two), so it reads nothing from the UI.
var SAVER_MAX_SECONDS = 240 * 60;

// The saver's delay in seconds for screensaver.idleMinutes (Settings normalizes it; as the saver, minutes x 60): 0 (never)
// for anything that is not a finite number.
function saverSeconds(minutes) {
    return typeof minutes === "number" && isFinite(minutes) ? minutes * 60 : 0;
}

// The saver's monitor counts (SaverModel.armed's rule).
function saverArmed(seconds, locked, busInhibited, rearming) {
    return seconds > 0 && seconds <= SAVER_MAX_SECONDS && locked !== true && busInhibited !== true && rearming !== true;
}

// What the sheets count of the saver (the opus review of S3, MINOR-1): it may only ever be early, never late, so it holds
// rather than opens.
//  - The applications' ScreenSaver inhibitors are left out (the sheets' count is armed with `busInhibited` false): they
//    reach this process only as the UI's `idle inhibit` lease, which a lost `idle inhibit 0` or any same-user caller can
//    keep for 150 s while the UI's saver (which reads them from the menu bridge) shows. Wayland inhibitors still count
//    (the monitor respects them, as the saver's does).
function sheetsSaverArmed(seconds, locked, rearming) {
    return saverArmed(seconds, locked, false, rearming);
}

//  - From the process's start until it has seen the user active, the saver counts as possibly shown: Hyprland starts a new
//    idle notification's timer from zero (IdleNotify, 0.56.2), so a process restarted while the user was away (a crash, a
//    same-user SIGSEGV) would read "no saver" for up to screensaver.idleMinutes while the UI's saver is on screen.
//    `activitySeen` turns true at the first input that ends an idle period of ACTIVITY_PROBE_SECONDS (sheetsActivitySeen).
var ACTIVITY_PROBE_SECONDS = 1;

function sheetsSaverShown(activitySeen, armed, idle) {
    return activitySeen !== true || (armed === true && idle === true);
}

// The saver counts as shown only for that start, not for its own idle time: a request held then says it arrived while
// Grassfield was starting, not that it waited for the screen saver (the opus delta review of S3, LOW). Text only: what
// holds a request is sheetsSaverShown.
function sheetsStarting(activitySeen, armed, idle) {
    return activitySeen !== true && !(armed === true && idle === true);
}

// The activity probe's state after a change of its idle state: activity is seen once the probe was idle and is no longer
// (an input after a pause); a probe that never went idle has seen nothing it can tell from its own start.
function sheetsActivitySeen(seen, wasIdle, idle) {
    return seen === true || (wasIdle === true && idle === false);
}

// ---- The unlocked display-off lock across a re-arm (SS-10) ----
// What a change of the unlocked display-off monitor (`inactiveMonitor`) does to the lock that "require password after the
// display turns off" (IQ-T4 A) schedules: "lock" (the delay is 0: lock now), "arm" (start the delay; never restarted while
// one runs, so its deadline stays the first one), "cancel" (real input: the monitor, enabled and not being re-armed,
// reports activity), "none". A re-arm (the power source or the setting changed: the monitor is disabled and enabled again
// with a new timeout, which Quickshell reports as "not idle") and a disarm (an application's idle inhibitor, the lock
// itself) are not input: a pending lock stays. The session already locked ends it (the lock is there). Exact values only.
function displayOffLockStep(pending, idle, enabled, rearming, locked, requireMs) {
    if (locked === true)
        return pending === true ? "cancel" : "none";
    if (rearming === true || enabled !== true)
        return "none";
    if (idle === true) {
        if (pending === true)
            return "none";
        if (requireMs === 0)
            return "lock";
        return typeof requireMs === "number" && requireMs > 0 ? "arm" : "none";
    }
    return pending === true ? "cancel" : "none";
}

// The input probe beside a pending display-off lock (an idle monitor of DISPLAY_OFF_INPUT_PROBE_SECONDS, any inhibitor
// ignored): input is an end of an idle period, never the probe's own start or a re-arm of the other monitor.
var DISPLAY_OFF_INPUT_PROBE_SECONDS = 1;

function inputSeen(wasIdle, idle) {
    return wasIdle === true && idle === false;
}

// ---- The idle lock across a restart of the security process (SS-09) ----
// Hyprland starts a new idle notification's count from zero (IdleNotify, 0.56.2), so a restarted process would count the
// idle time again from its start: a crash at T-1 s locked at about 2T, and a slow crash loop never locked. The process
// therefore keeps one line in $XDG_RUNTIME_DIR (one file per compositor instance, idleRecordName): "idle <s>" while its
// idle monitor reports the user idle (s: /proc/uptime seconds at which the idle period began, i.e. when the monitor fired
// minus its timeout), "active" otherwise. A restarted process reads it before writing anything: a period that has lasted
// lock.idleMinutes already locks at once, a shorter one at its own deadline unless input comes first.
function idleRecordName(instance, display) {
    var id = String(instance || display || "default").replace(/[^A-Za-z0-9_.-]/g, "_");
    return "grassfield-idle-" + id;
}

function idleRecordLine(idleSince) {
    return typeof idleSince === "number" && isFinite(idleSince) && idleSince >= 0 ? "idle " + Math.floor(idleSince) : "active";
}

// The second at which the recorded idle period began, or -1 (no period, or a line that is not ours).
function idleRecordSince(text) {
    var m = String(text || "").trim().match(/^idle ([0-9]{1,12})$/);
    return m ? Number(m[1]) : -1;
}

// /proc/uptime ("12345.67 4567.89") -> whole seconds, or -1.
function uptimeSeconds(text) {
    var m = String(text || "").match(/^\s*([0-9]{1,12})(?:\.[0-9]+)?\s/);
    return m ? Number(m[1]) : -1;
}

// What a start does with the record: -1 nothing (no period, idle locking off, an unreadable clock, a period from the future:
// another boot), 0 lock now (the period has lasted lockSeconds), else the ms left before the idle lock is due.
function inheritedIdleLockMs(idleSince, now, lockSeconds, enabled) {
    if (enabled !== true || typeof idleSince !== "number" || idleSince < 0 || typeof now !== "number" || now < 0 || now < idleSince)
        return -1;
    if (typeof lockSeconds !== "number" || !isFinite(lockSeconds) || lockSeconds <= 0)
        return -1;
    var left = idleSince + lockSeconds - now;
    return left <= 0 ? 0 : left * 1000;
}

// ---- logind's session (SS-02) ----
// `loginctl lock-session`, `lock-sessions` and logind.conf's HandleLidSwitch=lock or HandlePowerKey=lock make logind emit
// org.freedesktop.login1.Session.Lock on the session's object; the security process locks on it, and when the session leaves the
// screen for another console (ADR-0096). The session is found by
// `busctl` (sessionPathFrom reads its answer): GetSession(XDG_SESSION_ID), the user's Display session, then
// GetSessionByPID(the compositor's pid). Unlock is never followed: only a PAM success opens the lock.

// The session object path in a busctl answer (`o "/org/freedesktop/login1/session/_32"` or `(so) "2" "/org/..."`), or "".
function sessionPathFrom(busctlOutput) {
    var m = String(busctlOutput || "").match(/"(\/org\/freedesktop\/login1\/session\/[A-Za-z0-9_]{1,64})"\s*$/);
    if (!m || m[1] === "/org/freedesktop/login1/session/auto" || m[1] === "/org/freedesktop/login1/session/self")
        return "";
    return m[1];
}

// A session id as logind prints them ("2", "c1"); anything else is not used.
function sessionIdValid(id) {
    return typeof id === "string" && /^[A-Za-z0-9_-]{1,64}$/.test(id);
}

// The compositor's pid from Hyprland's instance lock file (first line), or 0.
function compositorPid(text) {
    var m = String(text || "").match(/^\s*([1-9][0-9]{0,9})\s*(?:\n|$)/);
    return m ? Number(m[1]) : 0;
}

// One line of `gdbus monitor --system --dest org.freedesktop.login1 --object-path <path>`: "lock", "unlock", "away" (the session
// left the screen: its Active property became false, another console is shown), "here" (it is on the screen again) or null. Only a
// signal of that path counts.
function sessionSignal(line, path) {
    if (typeof path !== "string" || path === "")
        return null;
    var text = String(line || "");
    var m = text.match(/^(\/[A-Za-z0-9_\/]+): org\.freedesktop\.login1\.Session\.(Lock|Unlock) \(\)\s*$/);
    if (m)
        return m[1] !== path ? null : m[2] === "Lock" ? "lock" : "unlock";
    m = text.match(/^(\/[A-Za-z0-9_\/]+): org\.freedesktop\.DBus\.Properties\.PropertiesChanged \('org\.freedesktop\.login1\.Session', \{(.*)\}, /);
    if (!m || m[1] !== path)
        return null;
    var active = m[2].match(/(?:^|, )'Active': <(true|false)>(?:,|$)/);
    return !active ? null : active[1] === "false" ? "away" : "here";
}

// The same of busctl's answer to the session's Active property ("b false", "b true"), null for anything else.
function sessionPresence(busctlOutput) {
    var m = String(busctlOutput || "").match(/^\s*b (true|false)\s*$/);
    return !m ? null : m[1] === "false" ? "away" : "here";
}

// LockedHint follows the lock: true once it holds (the compositor confirmed it), false only once the session is unlocked;
// null while a lock is on its way (nothing changes).
function lockedHint(locked, holding) {
    if (locked !== true)
        return false;
    return holding === true ? true : null;
}

// How long a start waits for grassfield.json before it decides on the inherited idle period with the default delay.
var INHERITED_IDLE_SETTINGS_MS = 10000;
