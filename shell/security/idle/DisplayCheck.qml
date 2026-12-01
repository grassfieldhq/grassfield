pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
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
// A monitor whose commit failed is still listed on, at its size, and black. With the compositor plugin's feature
// monitor-presented, the same check also asks the plugin (MonitorRecovery.PRESENTED_REQUEST on Hyprland's request socket, one
// boolean per monitor, answered while the session is locked: docs/specs/compositor.md "Monitor presented") whether each output
// presented a frame since its last DPMS change, mode change or re-apply; one listed on that presented nothing since is not back
// ("no frame") and is re-applied like the others. Without that answer (no plugin, an older one: Hyprland answers "unknown
// request"; no answer in time) or for a monitor it does not name, Hyprland's list alone is judged, as before. A re-apply is a
// full modeset, a visible blink (docs/specs/compositor.md FR60), so it is never sent to a display that came back, not even at
// a resume.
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
    // The plugin's answer of the check under way (MonitorRecovery.presentedOf: {name: presented} or null), and the number of
    // the latest question (an answer to an older one is dropped).
    property var presented: null
    property int presentedAsks: 0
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

    // logind's PrepareForSleep(false): two checks (IdleModel.RESUME_FIRST_CHECK_MS, RESUME_LAST_CHECK_MS).
    function afterResume(): void {
        resumeFirstCheck.restart();
        resumeLastCheck.restart();
    }

    function stopAll(): void {
        checkDelay.stop();
        answerWait.stop();
        resumeFirstCheck.stop();
        resumeLastCheck.stop();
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
        root.askPresented();
        answerWait.restart();
    }

    // The plugin's per-monitor "presented since" (feature monitor-presented), read from Hyprland's request socket of this
    // session. No socket path, no answer within the check's wait, or any answer that is not the plugin's: null (the list
    // alone).
    function askPresented(): void {
        root.presented = null;
        root.presentedAsks++;
        const path = Hyprland.requestSocketPath || "";
        if (path !== "")
            presentedQuery.createObject(root, {path: path, asked: root.presentedAsks});
    }

    // The answer to question `asked` ("" for none).
    function takePresented(asked: int, reply: string): void {
        if (asked === root.presentedAsks)
            root.presented = MonitorRecovery.presentedOf(reply);
    }

    function evaluate(): void {
        // No answer: the next check (a recovery's, or the next "on") looks again; nothing is sent on an old answer.
        if (root.answers === root.askedAt) {
            console.warn("grassfield-idle: displays: no answer from Hyprland to the check after " + root.reason);
            root.reason = "";
            return;
        }
        const failing = MonitorRecovery.failing(Hyprland.monitors.values.map(m => m.lastIpcObject), root.presented);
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
    // The resume's two checks: what did not come back is re-applied, nothing else.
    Timer {
        id: resumeFirstCheck
        interval: IdleModel.RESUME_FIRST_CHECK_MS
        onTriggered: root.verify("the resume", 1)
    }
    Timer {
        id: resumeLastCheck
        interval: IdleModel.RESUME_LAST_CHECK_MS
        onTriggered: root.verify("the resume", 1)
    }

    // One MonitorRecovery.PRESENTED_REQUEST and its whole answer, in-process (what shell/platform/HyprQuery.qml does for the shell;
    // a security module imports no platform module, ADR-0021): it sends the request, adds the answer up until Hyprland closes the
    // connection, hands it to takePresented once and destroys itself. An error, or no end within IdleModel.CHECK_ANSWER_MS,
    // answers "" (the check judges Hyprland's list alone). The error is judged after Quickshell's own handler has returned
    // (closing the socket from inside that signal crashed Quickshell 0.3.2, HyprQuery.qml).
    Component {
        id: presentedQuery

        Socket {
            id: query

            // The question this answers (root.presentedAsks when it was asked).
            property int asked: 0
            property string reply: ""
            property bool judged: false

            function finish(ok: bool): void {
                if (query.judged)
                    return;
                query.judged = true;
                query.deadline.stop();
                root.takePresented(query.asked, ok ? query.reply : "");
                query.connected = false;
                Qt.callLater(() => query.destroy());
            }

            parser: SplitParser {
                splitMarker: ""
                onRead: data => query.reply += data
            }

            onConnectedChanged: {
                if (connected) {
                    write(MonitorRecovery.PRESENTED_REQUEST);
                    flush();
                } else {
                    query.finish(query.reply !== "");
                }
            }

            readonly property Timer deadline: Timer {
                interval: IdleModel.CHECK_ANSWER_MS
                running: true
                onTriggered: query.finish(false)
            }

            Component.onCompleted: {
                query.error.connect(() => Qt.callLater(() => query.finish(false)));
                query.connected = true;
            }
        }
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
