pragma ComponentBehavior: Bound
// Portions adapted from Omarchy shell/plugins/services/idle/Service.qml (omacom/omarchy, branch
// quattro): IdleMonitor with respectInhibitors. Copyright (c) David Heinemeier Hansson, MIT License (upstream
// LICENSE, basecamp/omarchy v4.0.4; notice shipped as packaging/licenses/omarchy-MIT.txt).
import QtQuick
import Quickshell
import Quickshell.Hyprland // layering-exception: ADR-0021 security
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Wayland
import Grassfield.Ui
import qs.services
import qs.security.lock
import "IdleModel.js" as IdleModel
import "../../lib/RunMode.js" as RunMode

// Idle handling (SEC7, ADR-0010): after T-10 s without input the screens dim, at T the session
// locks (T = lock.idleMinutes, default 5, 0 = never). Any input undims and cancels. Wayland idle
// inhibitors (video players, presentations) are respected by the compositor's idle-notify
// protocol. Display power-off on the lock screen (D-4, macOS): IdleModel.DISPLAY_OFF_SECONDS without input while
// locked switch the displays off (Hyprland DPMS); input or the unlock switch them on (the compositor also wakes them on
// a key press or pointer motion: misc.key_press_enables_dpms / mouse_move_enables_dpms, looknfeel.lua, so a shell that
// died meanwhile cannot leave the screen dark). While unlocked, lock.displayOffBattery / lock.displayOffPower minutes without
// input (the power source in use; 0 = never) also switch them off, without locking (macOS 27 Lock Screen: Turn display off when
// inactive); a lock that follows keeps them off until input. Also hosts the lock-before-sleep inhibitor, and the automatic
// sleep (Settings > Energy, Battery > Options…): once this module turned the displays off for lack of input, the computer sleeps:
// on battery after energy.batterySleepMinutes without input (15 by default), on the power adapter only when
// energy.preventSleep is off (on by default), a minute later (owner decision Q-64 of 2026-12-24); only in
// the LOCKED state with the lock secure (an unlocked session is locked first: the one lock it can add), never in the nested
// dev session.
//
// Process (ADR-0041 step 1, S2): instantiated in the security process only (../host/SecurityHost.qml), with the lock and the sleep
// inhibitor, so that the idle lock and the lock before sleep keep working whatever the UI does. What the UI knows of it
// (the displays switched off, for the screen saver) goes out with the lock state (Lock.displaysOff, LockPublisher); the
// polkit and secret sheets beside it (S3) read `displayOff` and `saverShown` in process (SheetSession, bound by the host);
// what it needs from the UI (the applications' org.freedesktop.ScreenSaver inhibitors, which the menu bridge serves to the
// UI) comes in as a lease (`idle inhibit <seconds>`, below), which ends by itself when the UI stops renewing it: a UI that
// crashed while a video played cannot keep the idle lock off.
Scope {
    id: root

    readonly property var timing: IdleModel.timings(Settings.lockIdleMinutes)
    property bool dimmed: false
    // Dev session only (RunMode.dev through the relative import, which no QML import path can replace): the dev hooks
    // answer. Never in a real session (GRASSFIELD_SESSION=1), SEC-03.
    readonly property bool devHooks: RunMode.dev(Quickshell.env("GRASSFIELD_DEV"), Quickshell.env("GRASSFIELD_SESSION"))
    // Seconds without input on the lock screen before the displays go off; 0 = never. Off in the nested dev session
    // unless a test sets it (`idle devDisplayOff <seconds>`): a dark nested output would spoil the lock tests' captures.
    property int displayOffSeconds: devHooks ? 0 : IdleModel.DISPLAY_OFF_SECONDS
    // This module switched the displays off (and must switch them on again).
    property bool displayOff: false
    // The lock's moving clouds hold while the displays are off (ADR-0040 step 9; display only, like Lock.fromDim).
    onDisplayOffChanged: Lock.displaysOff = root.displayOff
    // Seconds without input before the displays go off while unlocked, for the power source in use; 0 = never. Always off in
    // the nested dev session (a dark nested output would spoil every capture; no test needs it there).
    readonly property int inactiveOffSeconds: devHooks ? 0 : IdleModel.inactiveDisplayOffSeconds(Settings.lockDisplayOffBattery, Settings.lockDisplayOffPower, UPower.onBattery)
    // The unlocked monitor turned the displays off and no input came since.
    property bool offForInactivity: false
    property bool rearmingInactive: false

    // The compositor also switches the displays on at a key press or pointer motion, so "off" is sent whenever the state is
    // recomputed, never skipped as already done (a stale "off" would keep the next "off" from being sent); "on" only when this
    // module had them off (a repeated enable can flicker on some hardware), always while a lock is being acquired (an instance
    // restarted with the displays dark starts with displayOff false, and the compositor confirms a lock only once it has drawn
    // it), and again after a check gave up on a display that did not come back (displayCheck.unverified). Every "on" is checked
    // (DisplayCheck.qml, audit 2.1): Hyprland takes an "on" whose commit failed for done, so the state set here is what this
    // module wants, and the check makes the displays follow it.
    function setDisplays(on: bool): void {
        if (on && !displayOff && !displayCheck.unverified && !(Lock.locked && !Lock.holding))
            return;
        if (on === displayOff)
            console.info("grassfield-idle: displays " + (on ? "on" : (Lock.locked ? "off (locked, no input)" : "off (inactive)")));
        displayOff = !on;
        // Always the Lua form (Grassfield's configuration is Lua). Never by Hyprland.usingLua: it is false until Hyprland has
        // answered, so the "on" of a process started with the displays dark was sent in the old form and refused (VQ-061).
        Hyprland.dispatch("hl.dsp.dpms({ action = \"" + (on ? "enable" : "disable") + "\" })");
        if (on)
            displayCheck.verify("the displays switched on", IdleModel.WAKE_CHECK_MS);
    }

    // Did the displays come back (after every "on", a display added, a resume)? Display only.
    DisplayCheck {
        id: displayCheck
        displaysOff: root.displayOff
        sleeping: sleepInhibitor.sleeping
    }

    function updateDisplays(): void {
        setDisplays(!IdleModel.displaysOff(lockedMonitor.enabled && lockedMonitor.isIdle, root.offForInactivity && inactiveMonitor.enabled && inactiveMonitor.isIdle, Lock.locked, Lock.holding));
    }

    // A lock that starts lights the displays until it holds (IdleModel.displaysOff); an unlock without Wayland input (a
    // fingerprint) lights a session that went dark for inactivity. Later in the turn (Qt.callLater runs one call for all the
    // requests of a turn): once locked and holding have both settled, and after the lock request has been queued.
    Connections {
        target: Lock

        function onLockedChanged(): void {
            if (!Lock.locked) {
                root.offForInactivity = false;
                root.endDimUntilLock();
            } else {
                // The lock a pending display-off lock was waiting for is there (SS-10).
                root.cancelDisplayOffLock("locked");
            }
            root.acquireOnTries = 0;
            Qt.callLater(root.updateDisplays);
        }

        function onHoldingChanged(): void {
            root.acquireOnTries = 0;
            // The lock holds: the dim that led to it goes (under the lock surfaces, unseen).
            if (Lock.holding) {
                root.endDimUntilLock();
                root.dimmed = false;
            }
            Qt.callLater(root.updateDisplays);
        }
    }

    // A lock restored at start (a restarted shell) may not change Lock.locked: light the displays it has to draw on. The idle
    // period the previous process recorded is read first, before anything here writes it (SS-09).
    Component.onCompleted: {
        if (root.idleRecordPath !== "") {
            idleRecord.reload();
            idleRecord.waitForJob();
            root.inheritedSince = IdleModel.idleRecordSince(idleRecord.text());
        }
        if (Settings.loaded)
            Qt.callLater(root.decideInherited);
        else
            inheritedSettings.start();
        updateDisplays();
    }

    // While a lock is being acquired, "on" again until it holds (a lost request would leave it undrawn until input), a few
    // times only.
    property int acquireOnTries: 0
    Timer {
        interval: IdleModel.ACQUIRE_DISPLAYS_ON_MS
        repeat: true
        running: Lock.locked && !Lock.holding && root.acquireOnTries < IdleModel.ACQUIRE_DISPLAYS_ON_TRIES
        onTriggered: {
            root.acquireOnTries++;
            root.updateDisplays();
        }
    }

    // ---- ADR-0040 step 5 (ID-8): the dim stays until the lock it led to holds; the lock's content starts at the dim's level
    // (Lock.fromDim). The lock request is not delayed; when it fails, the dim lifts at once (as before). Display only. ----
    property bool dimUntilLock: false
    function endDimUntilLock(): void {
        if (!root.dimUntilLock)
            return;
        root.dimUntilLock = false;
        dimUntilLockBound.stop();
        Lock.fromDim = false;
        root.update();
    }
    Timer {
        id: dimUntilLockBound
        interval: IdleModel.DIM_UNTIL_LOCK_MAX_MS
        onTriggered: root.endDimUntilLock()
    }

    // ---- ADR-0040 step 5 (IQ-T4 A): a display that turns off for inactivity locks the session, at once (the displays stay
    // on until the lock holds, IdleModel.displaysOff, so the lock is drawn just before they go off) or after
    // lock.requirePasswordAfterDisplayOff without input, or never; lock.idleMinutes stays the ceiling. ----
    // SS-10: the delay, once started, runs to its first deadline whatever happens to the monitor that started it: a change of
    // the power source or of the setting re-arms that monitor (disabled, then enabled with the new timeout, which reads as
    // "not idle"), an application's idle inhibitor disarms it; neither is input. Only real input ends it (the monitor itself
    // reporting activity while armed, or displayOffInputProbe), or the session locking. Its interval is taken when it starts
    // (a setting changed meanwhile neither restarts nor shortens it).
    readonly property int requireAfterMs: IdleModel.requireAfterDisplayOffMs(Settings.lockRequirePasswordAfterDisplayOff)
    property bool displayOffLockPending: false
    function displayOffLock(): void {
        const result = Lock.lock("display-off");
        if (result !== "ok" && result !== "already-locked")
            console.warn("grassfield-idle: display-off lock not engaged:", result);
    }
    // One change of the unlocked display-off monitor (IdleModel.displayOffLockStep).
    function displayOffLockChange(): void {
        const step = IdleModel.displayOffLockStep(root.displayOffLockPending, inactiveMonitor.isIdle, inactiveMonitor.enabled, root.rearmingInactive, Lock.locked, root.requireAfterMs);
        if (step === "lock") {
            root.displayOffLock();
        } else if (step === "arm") {
            root.displayOffLockPending = true;
            displayOffLockTimer.interval = Math.max(1, root.requireAfterMs);
            displayOffLockTimer.restart();
            console.info("grassfield-idle: displays off for inactivity; the session locks in " + displayOffLockTimer.interval / 1000 + " s without input");
        } else if (step === "cancel") {
            root.cancelDisplayOffLock(Lock.locked ? "locked" : "input");
        }
    }
    function cancelDisplayOffLock(why: string): void {
        if (!root.displayOffLockPending)
            return;
        root.displayOffLockPending = false;
        displayOffLockTimer.stop();
        console.info("grassfield-idle: the display-off lock is no longer due (" + why + ")");
    }
    // Real time (shell/security/lock/RealTimer.qml): a QML Timer stretches while this process draws late frames (the dim fade).
    RealTimer {
        id: displayOffLockTimer
        onTriggered: {
            if (root.displayOffLockPending && !Lock.locked)
                root.displayOffLock();
            root.displayOffLockPending = false;
        }
    }
    // Input while a display-off lock is pending (respectInhibitors false: a video does not mean someone is there): the end of
    // an idle period of IdleModel.DISPLAY_OFF_INPUT_PROBE_SECONDS. Its own start, and the re-arm of inactiveMonitor, are not.
    property bool displayOffProbeWasIdle: false
    IdleMonitor {
        id: displayOffInputProbe
        enabled: root.displayOffLockPending
        timeout: IdleModel.DISPLAY_OFF_INPUT_PROBE_SECONDS
        respectInhibitors: false
        onIsIdleChanged: {
            const input = IdleModel.inputSeen(root.displayOffProbeWasIdle, isIdle);
            root.displayOffProbeWasIdle = isIdle && enabled;
            if (input && enabled)
                root.cancelDisplayOffLock("input");
        }
        onEnabledChanged: root.displayOffProbeWasIdle = false
    }

    function update(): void {
        // A lock that the dim led to is being acquired: the dim stays until it holds (ID-8).
        if (root.dimUntilLock)
            return;
        if (monitor.enabled && monitor.isIdle) {
            if (!dimmed)
                console.info("grassfield-idle: idle, dimming; lock in " + root.timing.lockDelayMs / 1000 + " s");
            dimmed = true;
            lockTimer.restart();
        } else {
            // Only real input counts as activity; a disabled monitor (locked, rearming) is not.
            if (dimmed && monitor.enabled)
                console.info("grassfield-idle: activity, idle lock cancelled");
            dimmed = false;
            lockTimer.stop();
        }
    }

    // Quickshell 0.3.1 IdleMonitor keeps the timeout it was enabled with (verified in nested:
    // a runtime change is ignored), and grassfield.json loads after startup. Re-enable it on
    // every timeout change so the new value applies.
    property bool rearming: false

    // Applications hold org.freedesktop.ScreenSaver idle inhibitors (GF-016: the menu bridge serves them to the UI, which
    // renews a lease here while one is held: `idle inhibit <seconds>`, IdleModel.inhibitLeaseMs). While true the screen
    // neither dims nor locks on idle, as on macOS while a video plays; a manual lock, the lid and the lock before sleep are
    // unaffected. The lease ends by itself (the UI renews it every IdleModel.INHIBIT_RENEW_MS while the inhibitor lasts), so
    // a UI that stopped or crashed cannot keep the idle lock off for longer than one lease.
    readonly property bool busInhibited: inhibitLease.running
    onBusInhibitedChanged: console.info("grassfield-idle: " + (busInhibited ? "idle inhibited by an application (org.freedesktop.ScreenSaver, through the shell)" : "no application inhibits idle (org.freedesktop.ScreenSaver)"))

    // Sets or ends the lease: `seconds` 0 ends it, anything else is bounded by IdleModel.inhibitLeaseMs.
    function inhibitFor(seconds: int): string {
        const ms = IdleModel.inhibitLeaseMs(seconds);
        if (ms === 0) {
            inhibitLease.stop();
            return "ok";
        }
        inhibitLease.interval = ms;
        inhibitLease.restart();
        return "ok";
    }

    Timer {
        id: inhibitLease
        onTriggered: console.info("grassfield-idle: the screen saver inhibitor lease ended without renewal")
    }

    // A player plays (MPRIS, which the UI reads: a lease of the same form, `idle playing <seconds>`, IdleModel.inhibitLeaseMs). It
    // holds back the automatic sleep alone (autoSleepArmed): the dim, the idle lock, the display-off lock and the displays' power-off
    // never read it, so music never keeps a session open.
    readonly property bool mediaPlaying: playingLease.running

    // Sets or ends that lease, bounded as the other.
    function playingFor(seconds: int): string {
        const ms = IdleModel.inhibitLeaseMs(seconds);
        if (ms === 0) {
            playingLease.stop();
            return "ok";
        }
        playingLease.interval = ms;
        playingLease.restart();
        return "ok";
    }

    Timer {
        id: playingLease
    }

    // ---- The UI's screen saver, as this process counts it (ADR-0041 step 1, S3). The UI draws the saver (shell/saver,
    // ADR-0032) after screensaver.idleMinutes without input; the polkit sheet and the secret sheets, which run here, hold a
    // request while it may show (SheetSession.saverShown, bound by the host). This monitor counts the same idle time by the
    // same rule (SaverModel.armed's) and the same Wayland inhibitors, so nothing the UI says is read, and it is only ever
    // early, never late (the opus review of S3, MINOR-1; IdleModel.sheetsSaverArmed, sheetsSaverShown): the applications'
    // ScreenSaver inhibitors, which reach this process only as the UI's `idle inhibit` lease, are left out, and from this
    // process's start until it has seen the user active the saver counts as possibly shown (Hyprland starts a new idle
    // notification's timer from zero, so a process restarted while the user was away would otherwise read "no saver" while
    // the UI's saver shows). It differs from the saver on the holding side only: while the UI is down, an application's
    // inhibitor, the start, and the moment between an input that dismisses the saver and the compositor's activity report.
    // The delay is off in a dev session, as the saver's own (`saver devShow` is the UI's alone); the start's hold is not. It
    // never locks, unlocks or dims. ----
    readonly property int saverSeconds: devHooks ? 0 : IdleModel.saverSeconds(Settings.screenSaverIdleMinutes)
    property bool rearmingSaver: false
    // The user was seen active since this process started (an input after a pause of IdleModel.ACTIVITY_PROBE_SECONDS).
    property bool activitySeen: false
    property bool activityProbeWasIdle: false
    readonly property bool saverShown: IdleModel.sheetsSaverShown(root.activitySeen, saverMonitor.enabled, saverMonitor.isIdle)
    // saverShown holds for the start alone (the sheets then say the request arrived while Grassfield was starting).
    readonly property bool starting: IdleModel.sheetsStarting(root.activitySeen, saverMonitor.enabled, saverMonitor.isIdle)
    // A sleep is under way (PrepareForSleep(true) until the resume): the polkit agent makes no registration attempt then.
    readonly property bool sleeping: sleepInhibitor.sleeping

    IdleMonitor {
        id: saverMonitor
        // Armed only once its timeout is the one wanted (Quickshell keeps the timeout it was enabled with, see `rearming`).
        enabled: timeout === Math.max(1, root.saverSeconds) && IdleModel.sheetsSaverArmed(root.saverSeconds, Lock.locked, root.rearmingSaver)
        timeout: Math.max(1, root.saverSeconds)
        respectInhibitors: true
        onTimeoutChanged: {
            root.rearmingSaver = true;
            Qt.callLater(() => root.rearmingSaver = false);
        }
    }

    // Activity since the start: an input after a pause, whatever inhibits idle (respectInhibitors false); off once seen.
    IdleMonitor {
        id: activityProbe
        enabled: !root.activitySeen
        timeout: IdleModel.ACTIVITY_PROBE_SECONDS
        respectInhibitors: false
        onIsIdleChanged: {
            const seen = IdleModel.sheetsActivitySeen(root.activitySeen, root.activityProbeWasIdle, isIdle);
            root.activityProbeWasIdle = isIdle;
            if (seen && !root.activitySeen) {
                console.info("grassfield-idle: activity seen since this process started; the sheets follow the screen saver's count");
                root.activitySeen = true;
            }
        }
    }

    IdleMonitor {
        id: monitor
        enabled: IdleModel.idleArmed(root.timing.enabled, Lock.locked, root.rearming, root.busInhibited)
        timeout: root.timing.dimSeconds
        respectInhibitors: true
        onIsIdleChanged: root.update()
        onEnabledChanged: root.update()
        onTimeoutChanged: {
            root.rearming = true;
            Qt.callLater(() => root.rearming = false);
        }
    }

    // ---- SS-09: the idle lock across a restart of this process. Hyprland starts a new idle notification's count from zero, so
    // a restarted process counted the idle time again from its start (a crash at T-1 s locked at about 2T; a slow crash loop
    // never locked). The idle period is kept in $XDG_RUNTIME_DIR (IdleModel.idleRecordName: one line per compositor
    // instance, "idle <uptime s when it began>" while `monitor` reports idle, "active" otherwise; /proc/uptime: monotonic,
    // never moved by a wall-clock change). At start the line left by the previous process is read before anything is written:
    // a period that already lasted lock.idleMinutes locks at once, a shorter one locks at its own deadline unless input comes
    // first (activitySeen, the sheets' activity probe). Decided once grassfield.json is read (the idle delay is the user's),
    // or after IdleModel.INHERITED_IDLE_SETTINGS_MS on the defaults. Only ever adds a lock. ----
    readonly property string idleRecordPath: {
        const dir = Quickshell.env("XDG_RUNTIME_DIR") || "";
        return dir !== "" ? dir + "/" + IdleModel.idleRecordName(Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE"), Quickshell.env("WAYLAND_DISPLAY")) : "";
    }
    readonly property bool idlePeriod: monitor.enabled && monitor.isIdle
    // The period the previous process recorded (-1: none), and whether its lock is still to come.
    property int inheritedSince: -1
    property bool inheritedIdle: false
    property bool inheritedDecided: false
    property bool idleRecordFailing: false

    onIdlePeriodChanged: {
        if (!root.idlePeriod) {
            root.writeIdleRecord(-1);
            return;
        }
        const now = root.uptime();
        if (now < 0)
            return;
        const since = Math.max(0, now - root.timing.dimSeconds);
        // No input since the inherited period began: it is still the same period.
        root.writeIdleRecord(root.inheritedIdle && root.inheritedSince >= 0 ? Math.min(root.inheritedSince, since) : since);
    }
    onActivitySeenChanged: {
        if (!root.activitySeen || !root.inheritedIdle)
            return;
        root.inheritedIdle = false;
        inheritedIdleLock.stop();
        console.info("grassfield-idle: activity since this process started; the idle period of the previous process ended");
        if (!root.idlePeriod)
            root.writeIdleRecord(-1);
    }

    function uptime(): int {
        uptimeFile.reload();
        uptimeFile.waitForJob();
        return IdleModel.uptimeSeconds(uptimeFile.text());
    }

    function writeIdleRecord(since: int): void {
        if (root.idleRecordPath === "" || !root.inheritedDecided)
            return;
        idleRecord.setText(IdleModel.idleRecordLine(since >= 0 ? since : null) + "\n");
    }

    function decideInherited(): void {
        if (root.inheritedDecided)
            return;
        root.inheritedDecided = true;
        inheritedSettings.stop();
        const ms = IdleModel.inheritedIdleLockMs(root.inheritedSince, root.uptime(), root.timing.lockSeconds, root.timing.enabled);
        if (ms < 0)
            return;
        // Input came already: the period ended (and must not count at the next start).
        if (root.activitySeen) {
            if (!root.idlePeriod)
                root.writeIdleRecord(-1);
            return;
        }
        root.inheritedIdle = true;
        if (ms === 0) {
            root.inheritedIdleDue();
            return;
        }
        console.info("grassfield-idle: the previous process saw the user idle; the idle lock is due in " + Math.round(ms / 1000) + " s unless input comes");
        inheritedIdleLock.interval = ms;
        inheritedIdleLock.restart();
    }

    function inheritedIdleDue(): void {
        if (!root.inheritedIdle)
            return;
        root.inheritedIdle = false;
        if (root.activitySeen || !root.timing.enabled || root.busInhibited || Lock.locked)
            return;
        console.info("grassfield-idle: idle for lock.idleMinutes across a restart of this process; locking");
        const result = Lock.lock("idle");
        if (result !== "ok" && result !== "already-locked")
            console.warn("grassfield-idle: idle lock not engaged:", result);
    }

    // Real time, as lockTimer: a lock deadline.
    RealTimer {
        id: inheritedIdleLock
        onTriggered: root.inheritedIdleDue()
    }
    Timer {
        id: inheritedSettings
        interval: IdleModel.INHERITED_IDLE_SETTINGS_MS
        onTriggered: root.decideInherited()
    }
    Connections {
        target: Settings
        function onLoadedChanged(): void {
            if (Settings.loaded)
                Qt.callLater(root.decideInherited);
        }
    }

    FileView {
        id: idleRecord
        path: root.idleRecordPath
        preload: false
        blockLoading: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
        onSaved: {
            if (root.idleRecordFailing)
                console.info("grassfield-idle: the idle period is recorded again");
            root.idleRecordFailing = false;
        }
        onSaveFailed: error => {
            if (!root.idleRecordFailing)
                console.warn("grassfield-idle: the idle period could not be recorded (" + FileViewError.toString(error) + "); a restart of this process counts idle time from its start");
            root.idleRecordFailing = true;
        }
    }
    FileView {
        id: uptimeFile
        path: "/proc/uptime"
        preload: false
        blockLoading: true
        printErrors: false
    }

    // Real time (shell/security/lock/RealTimer.qml), not a QML Timer: on the owner's machine (2026-11-21) "lock in 10 s" locked after 17 s,
    // the Timer following the animation clock while the dim fade drew late frames.
    RealTimer {
        id: lockTimer
        interval: root.timing.lockDelayMs
        onTriggered: {
            // The lock's content starts at the dim's level (ADR-0040 ID-8), and the dim stays until the lock holds. Set before
            // the request: Lock.lock() flips `locked` synchronously, which disables the monitor and runs update() at once
            // (opus review of 9a417967, MINOR 1).
            Lock.fromDim = true;
            root.dimUntilLock = true;
            dimUntilLockBound.restart();
            const result = Lock.lock("idle");
            if (result !== "ok") {
                // As before this step: the dim lifts at once, and no new attempt is scheduled (not through update()).
                root.dimUntilLock = false;
                dimUntilLockBound.stop();
                Lock.fromDim = false;
                root.dimmed = false;
                console.warn("grassfield-idle: idle lock not engaged:", result);
            }
        }
    }

    // No input while unlocked for inactiveOffSeconds: the displays go off; the session stays unlocked until the idle lock.
    IdleMonitor {
        id: inactiveMonitor
        // Armed only once its timeout is the one wanted, so that turning the setting on never arms it with the placeholder 1 s.
        enabled: timeout === root.inactiveOffSeconds && IdleModel.inactiveOffArmed(root.inactiveOffSeconds, Lock.locked, root.offForInactivity, root.rearmingInactive, root.busInhibited)
        timeout: Math.max(1, root.inactiveOffSeconds)
        respectInhibitors: true
        onIsIdleChanged: {
            root.offForInactivity = isIdle && enabled;
            // IQ-T4 A: the lock first (at once), or after the delay without input, or never; a re-arm keeps a pending one
            // (SS-10, displayOffLockChange).
            root.displayOffLockChange();
            root.updateDisplays();
        }
        onEnabledChanged: {
            if (!enabled)
                root.offForInactivity = false;
            Qt.callLater(root.updateDisplays);
        }
        // The power source changed (or the setting): re-enable so that the new timeout applies (see `rearming`).
        onTimeoutChanged: {
            root.rearmingInactive = true;
            Qt.callLater(() => root.rearmingInactive = false);
        }
    }

    // Input on the lock screen (respectInhibitors false: a video behind the lock is not being watched). Only while the lock
    // is secured (Lock.holding: the compositor confirmed it and the lock surfaces are up), never while it is still being
    // acquired: the displays never go dark over a session that is not locked yet.
    IdleMonitor {
        id: lockedMonitor
        enabled: Lock.holding && root.displayOffSeconds > 0 && !root.rearmingLocked
        timeout: Math.max(1, root.displayOffSeconds)
        respectInhibitors: false
        onIsIdleChanged: root.updateDisplays()
        onEnabledChanged: root.updateDisplays()
    }

    // ---- Automatic sleep (Settings > Energy, and Battery > Options…). The idle
    // lock, the display-off lock and the lock screen's power-off above never read any of this. The one lock it can cause is
    // the lock before an automatic sleep on a session not locked yet (autoSleepAction "lock"), which only ever adds a lock. On
    // battery the computer sleeps after energy.batterySleepMinutes, on the power adapter only when energy.preventSleep is false;
    // a value that cannot be read keeps it awake (IdleModel.sleepPrevented, owner decision Q-64 of 2026-12-24). ----
    readonly property bool sleepPrevented: IdleModel.sleepPrevented(Settings.energyPreventSleep, Settings.energyBatterySleepMinutes, UPower.onBattery)
    readonly property bool autoSleepArmed: IdleModel.autoSleepArmed(root.displayOff, root.sleepPrevented, root.busInhibited, root.mediaPlaying)
    // Seconds the displays stay off without input before the sleep; a dev test shortens it (`idle devAutoSleep <seconds>`).
    property int autoSleepSeconds: IdleModel.autoSleepDelay(Settings.energyBatterySleepMinutes, root.inactiveOffSeconds, UPower.onBattery, root.autoSleepLockedFirst)
    // The automatic sleep locked this session itself: the delay on battery passed already.
    property bool autoSleepLockedFirst: false
    // autoSleepSeconds passed since the displays went off (a monotonic Timer: the idle monitor below may count from the last
    // input, which came well before the displays went off).
    property bool autoSleepWaited: false
    // A lock or a suspend was asked for: not again until the retry Timer (IdleModel.AUTO_SLEEP_RETRY_MS) or a new display-off
    // period.
    property bool autoSleepAsked: false
    // Dev session: suspends that were due and not run (the dev session never suspends the owner's computer).
    property int autoSleepSuppressed: 0

    onAutoSleepArmedChanged: {
        root.autoSleepWaited = false;
        root.autoSleepAsked = false;
    }

    function autoSleepCheck(): void {
        if (!sleepMonitor.enabled || !IdleModel.autoSleepDue(root.autoSleepArmed, sleepMonitor.isIdle, root.autoSleepWaited, root.autoSleepAsked))
            return;
        // Read afresh at the moment of the decision (a binding that missed a change must not put the computer to sleep).
        if (IdleModel.sleepPrevented(Settings.energyPreventSleep, Settings.energyBatterySleepMinutes, UPower.onBattery) || root.busInhibited || root.mediaPlaying)
            return;
        const action = IdleModel.autoSleepAction(Lock.currentState(), Lock.currentlySecure());
        if (action === "wait")
            return;
        root.autoSleepAsked = true;
        if (action === "lock") {
            // The lock first: it lights the displays until it holds (IdleModel.displaysOff), they go off again, and the next
            // due time, with the lock LOCKED and secure, suspends.
            console.info("grassfield-idle: displays off for " + root.autoSleepSeconds + " s without input; locking before the automatic sleep");
            const result = Lock.lock("sleep");
            root.autoSleepLockedFirst = result === "ok" || result === "already-locked";
            if (!root.autoSleepLockedFirst)
                console.warn("grassfield-idle: lock before the automatic sleep not engaged:", result, "; staying awake");
            return;
        }
        if (root.devHooks) {
            root.autoSleepSuppressed++;
            console.info("grassfield-idle: automatic sleep suppressed (dev session)");
            return;
        }
        // Read once more right before systemctl runs (review of 95dab794: an unlock that began meanwhile, a fingerprint just
        // before the due time, is in AUTHENTICATING or RELEASING and must not be put to sleep).
        if (IdleModel.autoSleepAction(Lock.currentState(), Lock.currentlySecure()) !== "suspend") {
            root.autoSleepAsked = false;
            return;
        }
        console.info("grassfield-idle: displays off for " + root.autoSleepSeconds + " s without input, locked; going to sleep (automatic)");
        autoSleepRequest.running = true;
    }

    // A change of the lock (IdleModel.autoSleepOnLockChange, read afresh): a lock that settled LOCKED and secure after the due
    // time decides again; an unlock ends the attempt (the delay starts over with the next display-off), so an unlock can never
    // lead to the lock-first path and undo itself (review of 2a19231d: a fingerprint touch over the due time); anything else
    // changes nothing.
    function autoSleepLockChanged(): void {
        const next = IdleModel.autoSleepOnLockChange(Lock.currentState(), Lock.currentlySecure());
        if (next === "end") {
            root.autoSleepLockedFirst = false;
            root.autoSleepWaited = false;
            root.autoSleepAsked = false;
        } else if (next === "recheck") {
            Qt.callLater(root.autoSleepCheck);
        }
    }

    Connections {
        target: Lock

        function onSecureChanged(): void {
            root.autoSleepLockChanged();
        }

        function onLockStateChanged(): void {
            root.autoSleepLockChanged();
        }
    }

    Timer {
        id: autoSleepDelay
        interval: root.autoSleepSeconds * 1000
        running: root.autoSleepArmed
        onTriggered: {
            root.autoSleepWaited = true;
            root.autoSleepCheck();
        }
    }

    // A request that did not end in a sleep (logind refused it: an application's sleep block inhibitor such as a download;
    // a refused lock; a wake without input) is asked again every IdleModel.AUTO_SLEEP_RETRY_MS while the displays stay off
    // (review of 95dab794: a laptop otherwise stays awake all night once the download ends). Never a tight loop; monotonic, so
    // the time asleep does not count; stopped by input (the displays come on, the monitor disarms).
    Timer {
        id: autoSleepRetry
        interval: IdleModel.AUTO_SLEEP_RETRY_MS
        repeat: true
        running: IdleModel.autoSleepRetryArmed(root.autoSleepArmed, root.autoSleepAsked)
        onTriggered: {
            root.autoSleepAsked = false;
            root.autoSleepCheck();
        }
    }

    // No input and no Wayland idle inhibitor (a video plays, even behind the lock) for autoSleepSeconds since the displays
    // went off. Enabled only then, and enabled anew when the delay changes meanwhile (the power source, the setting, the lock of this
    // very sleep), so its timeout is the one wanted (see `rearming`).
    property bool rearmingSleep: false
    IdleMonitor {
        id: sleepMonitor
        enabled: root.autoSleepArmed && !root.rearmingSleep
        timeout: Math.max(1, root.autoSleepSeconds)
        respectInhibitors: true
        onTimeoutChanged: {
            root.rearmingSleep = true;
            Qt.callLater(() => root.rearmingSleep = false);
        }
        onIsIdleChanged: root.autoSleepCheck()
    }

    // logind decides (an application's sleep block inhibitor refuses it) and runs the lock before sleep (SleepInhibitor).
    // --no-ask-password: an automatic sleep never asks for authorization (polkit's suspend-multiple-sessions, another user
    // logged in): refused, the computer stays awake; no authorization sheet waits behind the lock to suspend after unlock.
    Process {
        id: autoSleepRequest
        command: ["systemctl", "--no-ask-password", "suspend"]
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0)
                console.warn("grassfield-idle: automatic sleep refused by the system (systemctl suspend exit " + exitCode + "); staying awake, locked; asked again in " + IdleModel.AUTO_SLEEP_RETRY_MS / 60000 + " min while the displays stay off");
        }
    }

    // ---- A resume from sleep lights the lock screen (macOS: waking the computer lights its displays; without input they go off
    // again after the lock screen's delay; the owner's rc6 report: "waking from sleep is very slow"). The displays stay
    // off across a suspend that started with them off (Hyprland changes its DPMS state only on a dpms request or input; the
    // automatic sleep always starts that way) and the key that woke the computer is
    // usually not delivered as input: the displays stayed dark until a second input, and only then did each external display
    // start to sync. Here the lock screen's display-off countdown starts over: its idle monitor (and the unlocked one) is
    // re-armed, so the displays come on (updateDisplays) and go off again after displayOffSeconds without input. Display only:
    // nothing here locks, unlocks, releases or delays a lock; only a locked session with the displays turned off by this module
    // is lit, never while a new sleep is under way (IdleModel.wakeAtResume, read when the Timer fires; the Timer also stops when
    // a sleep starts). A session that comes back on the screen from another console does the same (LogindSession.away). ----
    property bool rearmingLocked: false

    function wakeAfterResume(): void {
        if (!IdleModel.wakeAtResume(root.displayOff, Lock.locked, sleepInhibitor.sleeping))
            return;
        console.info("grassfield-idle: back with the displays off; lighting the lock screen");
        root.rearmingInactive = true;
        root.rearmingLocked = true;
        Qt.callLater(root.armAfterResume);
    }

    // One event-loop turn after wakeAfterResume: both monitors armed again, so the lock screen's countdown runs from now (without
    // this the lock screen's display-off would stay disarmed for the rest of the session: lit all night, no automatic sleep).
    function armAfterResume(): void {
        root.rearmingInactive = false;
        root.rearmingLocked = false;
    }

    Timer {
        id: resumeWake
        interval: IdleModel.RESUME_WAKE_MS
        onTriggered: root.wakeAfterResume()
    }

    // A sleep that starts before the wake was due: no wake from the previous resume (review of c94e3195).
    Connections {
        target: sleepInhibitor
        function onSleepingChanged(): void {
            if (sleepInhibitor.sleeping)
                resumeWake.stop();
        }
    }

    // The resume also has the displays checked (audit 2.3: nothing else re-initialises an output after a resume): twice, and a
    // display that did not come back gets its rule applied again (DisplayCheck.afterResume).
    SleepInhibitor {
        id: sleepInhibitor
        onResumed: {
            resumeWake.restart();
            displayCheck.afterResume();
        }
    }

    // logind's Lock signal for this session, its leaving the screen (ADR-0096), and its LockedHint (SS-02).
    LogindSession {
        id: logindSession
        locked: Lock.locked
        holding: Lock.holding
        onAwayChanged: {
            Lock.offScreen = logindSession.away;
            // Back on the screen, by a password typed on another console: no input came here, and the displays may be off.
            if (!logindSession.away)
                root.wakeAfterResume();
        }
        onLockAsked: reason => {
            const result = Lock.lock(reason);
            if (result !== "ok" && result !== "already-locked")
                console.warn("grassfield-idle: logind's lock not engaged (" + reason + "):", result);
        }
    }

    // Dim layer (IdleDim.qml): no input region, so pointer motion reaches the compositor and counts as activity. Its windows exist only
    // while the screens dim and for the fade that follows (ADR-0041 S2: no layer surface per output kept by the security
    // process the rest of the time; display only, nothing locks or waits for it).
    property bool dimShown: false
    onDimmedChanged: {
        if (root.dimmed) {
            dimHide.stop();
            root.dimShown = true;
        } else {
            dimHide.restart();
        }
    }
    Timer {
        id: dimHide
        interval: Appearance.duration(Tokens.motionFast) + 100
        onTriggered: root.dimShown = root.dimmed
    }

    LazyLoader {
        id: dimLayer
        active: root.dimShown
        source: Qt.resolvedUrl("IdleDim.qml")
    }
    // The dim's level follows `dimmed` once the windows exist (they are created at false: the dim fades in).
    Binding {
        target: dimLayer.item
        property: "dimmed"
        value: root.dimmed
        when: dimLayer.item !== null
    }

    // On the security instance only (ADR-0041 S2).
    IpcHandler {
        target: "idle"

        // The UI's lease of the applications' org.freedesktop.ScreenSaver inhibitors (shell/services/LockClient.js): `seconds`
        // bounded by IdleModel.inhibitLeaseMs, 0 ends it. Answers "ok". Only ever keeps the idle dim and lock from starting
        // for that long, as an application's own Wayland idle inhibitor does; a manual lock, the lid and the lock before sleep
        // are unaffected.
        function inhibit(seconds: int): string {
            return root.inhibitFor(seconds);
        }

        // The UI's lease while a player plays (shell/services/LockClient.js), bounded the same way, 0 ends it. Answers "ok". Only ever
        // keeps the computer from going to sleep by itself for that long: no lock, dim or display power-off reads it.
        function playing(seconds: int): string {
            return root.playingFor(seconds);
        }

        // Test hook (dev only, else "refused"): idle state as JSON.
        function status(): string {
            if (!root.devHooks)
                return RunMode.REFUSED;
            return JSON.stringify({
                enabled: monitor.enabled,
                idle: monitor.isIdle,
                dimmed: root.dimmed,
                dimSeconds: root.timing.dimSeconds,
                lockSeconds: root.timing.lockSeconds,
                sleepInhibitor: sleepInhibitor.inhibiting,
                sleepDegraded: sleepInhibitor.degraded,
                sleepBudgetMs: sleepInhibitor.budgetMs,
                displayOffSeconds: root.displayOffSeconds,
                displayOff: root.displayOff,
                inactiveOffSeconds: root.inactiveOffSeconds,
                inactiveOffArmed: inactiveMonitor.enabled,
                offForInactivity: root.offForInactivity,
                busInhibited: root.busInhibited,
                mediaPlaying: root.mediaPlaying,
                saverSeconds: root.saverSeconds,
                saver: root.saverShown,
                activitySeen: root.activitySeen,
                sleepPrevented: root.sleepPrevented,
                autoSleepArmed: root.autoSleepArmed,
                autoSleepSeconds: root.autoSleepSeconds,
                autoSleepSuppressed: root.autoSleepSuppressed,
                autoSleepRetrying: autoSleepRetry.running,
                displayCheck: displayCheck.checking,
                displayCheckAttempts: displayCheck.attempts,
                displaysUnverified: displayCheck.unverified
            });
        }

        // Dev hook (dev only, else "refused"): run the before-sleep ("before") or after-resume ("after") path without
        // logind (tests/security/reload_locked.sh). The dev shell never holds a real inhibitor, so nothing is delayed.
        function devSleep(phase: string): string {
            if (!root.devHooks)
                return RunMode.REFUSED;
            if (phase === "before")
                sleepInhibitor.beforeSleep();
            else if (phase === "after")
                sleepInhibitor.afterResume();
            else
                return "unknown phase";
            return "ok";
        }

        // Dev hook (dev only, else "refused"): display power-off delay on the lock screen, 0..600 s (0 = never), for
        // tests/security/lock_privacy.sh `display-off`. From 0 it arms at once, on the lock screen too, and 0 disarms at once; a
        // delay already armed changes for certain at the next lock, or when the displays are lit without input (a resume, a return from
        // another console).
        function devDisplayOff(seconds: int): string {
            if (!root.devHooks || seconds < 0 || seconds > 600)
                return RunMode.REFUSED;
            root.displayOffSeconds = seconds;
            return "ok";
        }

        // Dev hook (dev only, else "refused"): seconds the displays stay off before the automatic sleep, 1..600, for a nested
        // test of the sleep path (the dev session never suspends: it counts autoSleepSuppressed). Takes effect at the next
        // display-off.
        function devAutoSleep(seconds: int): string {
            if (!root.devHooks || seconds < 1 || seconds > 600)
                return RunMode.REFUSED;
            root.autoSleepSeconds = seconds;
            return "ok";
        }
    }
}
