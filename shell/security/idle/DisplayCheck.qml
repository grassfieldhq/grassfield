pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland // layering-exception: ADR-0021 security
import "IdleModel.js" as IdleModel
import "../../lib/MonitorRecovery.js" as MonitorRecovery

// Did the displays come back? (audit 2.1 to 2.3; IdleModel "Did the displays come back?"). The idle module switches the
// displays off and on (the lock screen's display-off, the inactivity display-off, the automatic sleep); Hyprland 0.56.2 takes an
// "on" whose commit failed for done, and a display left black that way stayed black until it was unplugged (with three displays
// on a dock, typically the third: its CRTC is given back while it is off). After every "on" (verify), a display added, and a
// resume (afterResume), Hyprland's monitors are asked for and each enabled one must be on and have a mode
// (MonitorRecovery.failing). One that is not gets its rule applied again by ../../lib/MonitorRecovery.js (the compositor
// plugin's forced re-apply, else a DPMS cycle of that monitor alone, never a dpms request that could reach every monitor), at
// most IdleModel.WAKE_RECOVERIES times, each logged; then the check gives up, says so, and `unverified` lets the idle module
// send its next "on" again instead of skipping it.
// Limit: a monitor whose commit failed is still listed on, at its size (Hyprland's `monitors` answer has no word of frames
// presented, and the plugin's frame probe records nothing while the session is locked, where nearly every wake happens):
// only the resume's re-apply reaches that one. The compositor would have to tell (a per-monitor "presented since its last DPMS
// on"); until then the user's workaround stays a TTY switch and back.
// Display only: nothing here locks, unlocks or delays the lock; nothing is sent while the displays are meant off (`displaysOff`)
// or a sleep is under way, so this never lights a display the idle module switched off.
Scope {
    id: root

    // The idle module wants the displays off (Idle.displayOff).
    property bool displaysOff: false
    // A sleep is under way (SleepInhibitor.sleeping).
    property bool sleeping: false
    // A check found displays that did not come back and gave up: the next "on" is sent again (Idle.setDisplays).
    property bool unverified: false
    // What the check under way follows ("" for none), and its recoveries so far.
    property string reason: ""
    property int attempts: 0
    // The monitors whose DPMS cycle waits for its `enable`.
    property var cycling: []
    // Answers to monitor queries seen (any monitor object updated), and that count when the check asked.
    property int answers: 0
    property int askedAt: 0
    // The resume's re-apply of every monitor is due (the displays were on when the sleep began).
    property bool reapplyAtResume: false
    // Recovery is impossible without a Lua configuration (said once).
    property bool noLuaSaid: false
    readonly property bool checking: checkDelay.running || answerWait.running || cycleEnd.running

    // A check `delayMs` from now, after `why` ("the displays switched on", "a display added", "resume"). A check under way
    // keeps its attempts (its recovery checks again anyway).
    function verify(why: string, delayMs: int): void {
        if (root.displaysOff || root.sleeping)
            return;
        if (!answerWait.running && !cycleEnd.running) {
            root.attempts = 0;
            root.reason = why;
        }
        root.unverified = false;
        checkDelay.interval = Math.max(1, delayMs);
        checkDelay.restart();
    }

    // logind's PrepareForSleep(false). `onAtSleep`: the displays were on when the sleep began.
    function afterResume(onAtSleep: bool): void {
        root.reapplyAtResume = onAtSleep;
        resumeReapply.restart();
        resumeCheck.restart();
    }

    function stopAll(): void {
        checkDelay.stop();
        answerWait.stop();
        resumeReapply.stop();
        resumeCheck.stop();
        root.reason = "";
    }

    // A sleep that starts ends every check (the displays go off); a cycle under way still gets its `enable` (the state Hyprland
    // keeps across the sleep must not be a monitor left off).
    onSleepingChanged: {
        if (root.sleeping)
            root.stopAll();
    }
    // The displays meant off: nothing to verify (the next "on" checks again).
    onDisplaysOffChanged: {
        if (root.displaysOff) {
            root.stopAll();
            root.unverified = false;
        }
    }

    function ask(): void {
        if (IdleModel.wakeCheckStep(0, 0, root.displaysOff, root.sleeping) === "skip") {
            root.reason = "";
            return;
        }
        // Never while Quickshell's monitor model is empty (LockMachine.monitorQueryAllowed: such a query leaves it empty).
        if (Hyprland.monitors.values.length === 0) {
            root.reason = "";
            return;
        }
        root.askedAt = root.answers;
        Hyprland.refreshMonitors();
        answerWait.restart();
    }

    function evaluate(): void {
        // No answer: the next check (a recovery's, or the next "on") looks again; nothing is sent on an old answer.
        if (root.answers === root.askedAt) {
            console.warn("grassfield-idle: displays: no answer from Hyprland to the check after " + root.reason);
            root.reason = "";
            return;
        }
        const failing = MonitorRecovery.failing(Hyprland.monitors.values.map(m => m.lastIpcObject));
        const step = IdleModel.wakeCheckStep(failing.length, root.attempts, root.displaysOff, root.sleeping);
        if (step === "skip") {
            root.reason = "";
        } else if (step === "done") {
            if (root.attempts > 0)
                console.info("grassfield-idle: displays: every display came back after " + root.reason + " (" + root.attempts + " re-apply attempts)");
            root.reason = "";
        } else if (step === "recover") {
            root.attempts++;
            console.warn("grassfield-idle: displays: " + MonitorRecovery.describe(failing) + " did not come back after " + root.reason + "; applying its rule again (attempt " + root.attempts + " of " + IdleModel.WAKE_RECOVERIES + ")");
            root.recover(failing.map(f => f.name));
            checkDelay.interval = MonitorRecovery.DPMS_CYCLE_MS + MonitorRecovery.LOOK_AGAIN_MS;
            checkDelay.restart();
        } else {
            console.warn("grassfield-idle: displays: " + MonitorRecovery.describe(failing) + " still not back after " + root.attempts + " attempts (" + root.reason + "); the next wake, unlock or display event tries again");
            root.unverified = true;
            root.reason = "";
        }
    }

    // One recovery: the forced re-apply or the `disable` of a DPMS cycle for each monitor now, the `enable`
    // MonitorRecovery.DPMS_CYCLE_MS later (not `guarded`: this module owns the displays' power, and a monitor it wants on may be
    // off in Hyprland's answer).
    function recover(names: var): void {
        if (!Hyprland.usingLua) {
            if (!root.noLuaSaid)
                console.warn("grassfield-idle: displays: Hyprland does not run a Lua configuration; a display that did not come back is not re-applied");
            root.noLuaSaid = true;
            return;
        }
        if (cycleEnd.running) {
            cycleEnd.stop();
            root.endCycle();
        }
        const sent = [];
        for (const name of names) {
            const request = MonitorRecovery.reapplyRequest(name, false);
            if (request === "")
                continue;
            Hyprland.dispatch(request);
            sent.push(name);
        }
        root.cycling = sent;
        if (sent.length > 0)
            cycleEnd.restart();
    }

    function endCycle(): void {
        // Meant off meanwhile: the `disable` stands (and the plugin's re-apply already lit it: the idle module's next "off",
        // sent whenever its state is recomputed, covers it).
        if (!root.displaysOff) {
            for (const name of root.cycling)
                Hyprland.dispatch(MonitorRecovery.enableRequest(name, false));
        }
        root.cycling = [];
    }

    Timer {
        id: checkDelay
        onTriggered: root.ask()
    }
    Timer {
        id: answerWait
        interval: IdleModel.CHECK_ANSWER_MS
        onTriggered: root.evaluate()
    }
    Timer {
        id: cycleEnd
        interval: MonitorRecovery.DPMS_CYCLE_MS
        onTriggered: root.endCycle()
    }
    // The resume: every monitor's rule again when the displays were on at the sleep, then the last check.
    Timer {
        id: resumeReapply
        interval: IdleModel.RESUME_REAPPLY_MS
        onTriggered: {
            if (!IdleModel.resumeReapplyDue(root.reapplyAtResume, root.displaysOff, root.sleeping))
                return;
            const names = Hyprland.monitors.values.map(m => m.lastIpcObject).filter(o => o && o.disabled !== true && MonitorRecovery.validName(o.name)).map(o => o.name);
            if (names.length === 0)
                return;
            console.info("grassfield-idle: displays: resumed with the displays on; applying every display's rule again (" + names.join(", ") + ")");
            root.recover(names);
        }
    }
    Timer {
        id: resumeCheck
        interval: IdleModel.RESUME_CHECK_MS
        onTriggered: root.verify("the resume", 1)
    }

    // A display added (hot-plug, a resume): checked like a wake. Every answer to a monitor query counts (the lock asks every
    // second while it holds; a check asks itself).
    Instantiator {
        model: Hyprland.monitors
        onObjectAdded: root.verify("a display added", IdleModel.WAKE_CHECK_MS)

        delegate: Connections {
            required property HyprlandMonitor modelData

            target: modelData

            function onLastIpcObjectChanged(): void {
                root.answers++;
            }
        }
    }
}
