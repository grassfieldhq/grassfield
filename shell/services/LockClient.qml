pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.lib
import "LockClient.js" as Client
import "../lib/LockState.js" as LockState

// The UI's side of the session lock (ADR-0041 step 1, S2; ADR-0010 "Separate security process", risk 2). The lock, idle and
// the sleep inhibitor run in the security process (shell/security.qml); this singleton is how the UI knows and asks:
//   - it reads the state that process publishes (shell/security/lock/LockPublisher.qml: a file it rewrites on every
//     change and every LockState.HEARTBEAT_MS), through a file watch: one read per write. A read is forced only when the watch
//     has been silent for longer than a beat (`pollMs`: a missed notification never leaves the UI on an old state for longer
//     than that), so a working watch costs one read per beat, not two;
//   - `locked` (what SessionState.locked follows, and with it every refusal of the UI) is fail closed
//     (LockState.uiLocked): no state yet, a state that cannot be read, no new beat for LockState.STALE_MS (the security
//     process is down, restarting, stopped at its start limit or hung), a state other than "unlocked", or the compositor's
//     own lock signal (`compositorLocked`: hyprland-lock-notify-v1 as the clipboard helper reads it, set by shell.qml) each
//     read locked. A push the UI missed is corrected by the next beat; until then the compositor's signal holds once the
//     lock is drawn;
//   - `request(reason)` asks the security process to lock (`lock lock` over IPC), retried while it does not answer (it
//     restarts within about a second), and in a real session handed to Grassfield's stand-in once (which starts a stopped
//     security unit, as for Omarchy's sleep lock);
//   - the applications' org.freedesktop.ScreenSaver inhibitors, which the menu bridge serves to the UI, are leased to the
//     security process's idle module (`idle inhibit`), renewed while they last, so that a crash here cannot keep the idle
//     lock off.
// Nothing here locks, unlocks or authenticates; the UI never writes the state file.
Singleton {
    id: root

    readonly property string path: LockState.filePath(Quickshell.env("XDG_RUNTIME_DIR"), Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE"), Quickshell.env("WAYLAND_DISPLAY"))
    readonly property string securityRoot: Client.securityRoot(Quickshell.shellDir)
    // The file is read again when nothing was read for this long (ms): one beat and a margin (a missed change notification never
    // leaves the UI on an old state for longer than that; the stale check reads it again before it decides). Every read restarts it.
    readonly property int pollMs: LockState.HEARTBEAT_MS + 500
    // The reads made (tests: one per beat with a working watch).
    property int reads: 0
    // The wake-ups of the stale check (tests: about one a beat while nothing is wrong).
    property int wakes: 0

    // The last state read that parsed (LockState.parse), or null.
    property var last: null
    // A state was read and parsed, and the file still parses.
    property bool known: false
    // No new beat for LockState.STALE_MS (monotonic: an ElapsedTimer since the last new beat, checked every second of real
    // time), or none yet.
    property bool stale: true
    // The compositor reports a session lock (any locker's): set by shell.qml from the clipboard helper's reading of
    // hyprland-lock-notify-v1; false while that helper does not run (the history is off), which leaves the other inputs.
    property bool compositorLocked: false

    readonly property string state: root.known && root.last ? root.last.state : ""
    // What every refusal reads (SessionState.locked follows it, shell.qml).
    readonly property bool locked: LockState.uiLocked(root.known, root.stale, root.state, root.compositorLocked)
    // The lock is being acquired (the screen saver stays up meanwhile).
    readonly property bool lockStarting: LockState.uiLockStarting(root.known, root.stale, root.state)
    // The lock is known to be held or being acquired (LockState.uiLockConfirmed): false while the UI reads locked only because
    // the state is missing or stale after an "unlocked" (the security process is down): the lock requests then still go out
    // (SessionState.refusesConfirmed; the opus review of 77a0ceb3, MAJOR-1).
    readonly property bool lockConfirmed: LockState.uiLockConfirmed(root.known, root.state, root.compositorLocked)
    // The displays are off (idle, in the security process); without a fresh state, true: the screen saver's slideshow then
    // stops preparing pictures (the polkit agent, which also reads it, reads idle in its own process since ADR-0041 S3).
    readonly property bool displaysOff: !root.known || root.stale || (root.last !== null && root.last.displaysOff === true)
    // Where the lock's clouds came to rest on each output (the desktop draws them there, WallpaperState.setMotion). The object
    // changes only when a position does: a beat that repeats them keeps it (its readers are not woken every beat).
    readonly property var motion: root.known && root.last ? root.last.motion : root.noMotion
    readonly property var noMotion: ({})
    // The polkit sheet or a secret sheet is open, shown or held (ADR-0041 S3: they run in the security process), and one of
    // them or its key sink may hold the keyboard: SessionState.authorizing and securityKeyboard follow them (shell.qml).
    // Without a fresh state, true (LockState.uiSheet): the clipboard history records nothing and the capture toolbar takes no
    // keyboard, the side on which they wait (the session reads locked then too).
    readonly property bool authorizing: LockState.uiSheet(root.known, root.stale, root.last, "authorizing")
    readonly property bool securityKeyboard: LockState.uiSheet(root.known, root.stale, root.last, "securityKeyboard")
    // A sheet is published open in a fresh state (shell.qml closes the menus when it becomes true, as the polkit agent did in
    // process before S3); a missing or stale state never counts.
    readonly property bool sheetShown: LockState.sheetPublished(root.known, root.stale, root.last)

    onLockedChanged: console.info("grassfield: the session reads " + (root.locked ? "locked" : "unlocked") + " (state " + (root.state || "none") + (root.stale ? ", stale" : "") + (root.compositorLocked ? ", compositor locked" : "") + ")")

    // ---- reading the state ----
    function take(text: string): void {
        const read = LockState.parse(String(text).trim());
        if (!read.ok) {
            if (root.known)
                console.warn("grassfield: the security process's lock state cannot be read (" + (root.path || "no XDG_RUNTIME_DIR") + "): the session reads locked");
            root.known = false;
            return;
        }
        const fresh = LockState.isNewBeat(root.last, read);
        if (fresh && root.last !== null && read.writer !== root.last.writer)
            console.info("grassfield: the security process restarted (writer " + read.writer + ")");
        if (LockState.newlyRefused(root.last, read))
            Failures.report("lock", "", "the security process refused the request: no password could open the lock");
        const restarted = root.last === null || read.writer !== root.last.writer;
        // The positions the last state had, when they are the same (the beat repeats them).
        if (root.last !== null && JSON.stringify(root.last.motion) === JSON.stringify(read.motion))
            read.motion = root.last.motion;
        root.last = read;
        root.known = true;
        if (fresh) {
            if (root.stale)
                console.info("grassfield: the security process's lock state is fresh again (" + read.state + ")");
            sinceBeat.restart();
            root.stale = false;
            if (root.path !== "")
                root.arm();
        }
        // A new security process has no lease yet: renew at once what is held.
        for (const lease of [inhibitLease, playingLease]) {
            if (restarted && lease.held)
                lease.send();
        }
    }

    // Read now (a tmpfs file of one line), blocking: the FileView's handlers below take what it read.
    function readNow(): void {
        if (root.path === "") {
            root.known = false;
            return;
        }
        file.reload();
        file.waitForJob();
    }

    FileView {
        id: file
        path: root.path
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            root.reads++;
            sinceRead.restart();
            root.take(String(text()));
        }
        // A missing or unreadable file: no state (locked).
        onLoadFailed: {
            root.reads++;
            sinceRead.restart();
            root.take("");
        }
        onFileChanged: reload()
    }

    // Both clocks below are real time (owner's report of 2026-11-21: "no beat from the security process for 5 s" while it was
    // healthy). A QML Timer follows the scene graph's animation clock, which falls behind wall time while this process draws
    // with frames that come late (shell/security/lock/RealTimer.qml): it can only stretch the bound, never shorten it, but the publisher's
    // beat had the same clock, and the stale bound must be the same 5 s here whatever this process draws (fail closed: a hung
    // security process reads locked within LockState.STALE_MS and a second, tests/security/lock_beat_realtime.sh). The
    // monotonic time since the last read and since the last new beat (QElapsedTimer) is looked at by the QML Timer below (never
    // Quickshell's SystemClock): every 250 ms while its wake-ups come late or a beat is due, and otherwise once a second at most,
    // counted again from each beat, so that a computer at rest is not woken for nothing (security's RealTimer has the same rule):
    //   - the watch's backstop: no read for `pollMs` (a notification lost, an inotify watch that could not be set): read now.
    //     With a working watch every beat's read comes first;
    //   - the stale check: no new beat for LockState.STALE_MS: read once more before deciding (this process may have been busy,
    //     the notification still queued behind this tick), then stale. A read that finds a new beat is never stale, whatever
    //     this process was doing meanwhile.
    ElapsedTimer {
        id: sinceRead
    }
    ElapsedTimer {
        id: sinceBeat
    }

    function tick(): void {
        if (root.path === "")
            return;
        if (sinceRead.elapsedMs() >= root.pollMs)
            root.readNow();
        if (root.stale || !LockState.isStale(sinceBeat.elapsedMs()))
            return;
        root.readNow();
        if (root.stale || !LockState.isStale(sinceBeat.elapsedMs()))
            return;
        console.warn("grassfield: no beat from the security process for " + LockState.STALE_MS / 1000 + " s (stopped, restarting or hung): the session reads locked");
        root.stale = true;
    }

    // When to look next: at the first of the two deadlines, or a step towards it (`late`: the last wake-up came late, this process
    // draws late frames now).
    readonly property int wakeMs: 250
    readonly property int longWakeMs: 1000
    property bool late: false
    function arm(): void {
        const left = Math.min(root.pollMs - sinceRead.elapsedMs(), root.stale ? root.pollMs : LockState.STALE_MS - sinceBeat.elapsedMs());
        clock.interval = Math.max(1, Math.min(Math.max(left, root.wakeMs), root.late ? root.wakeMs : root.longWakeMs));
        slept.restart();
        clock.restart();
    }
    Component.onCompleted: {
        if (root.path !== "")
            root.arm();
    }
    ElapsedTimer {
        id: slept
    }

    // A short wake-up (not Quickshell's SystemClock, which spins during a daylight saving fall-back: wall_clock_only.sh); the
    // stale check itself is on monotonic time, so a Timer stretched by late frames delays it by at most one stretched period.
    Timer {
        id: clock
        onTriggered: {
            root.wakes++;
            root.late = slept.elapsedMs() > clock.interval + root.wakeMs / 2;
            root.tick();
            root.arm();
        }
    }

    // ---- a security process that publishes nothing ----
    // A real session whose security process has published no state NO_STATE_RESTART_MS after this UI started (an upgrade
    // from a build before S2 left the earlier security process running, which hosts no lock; or it is hung) gets one
    // restart of its unit from here, once per start of this UI: the restarted process takes the lock back from the
    // crash-recovery marker if there was one (fail closed: the compositor keeps any lock meanwhile). A unit stopped at its
    // start limit stays stopped (`restart` does not reset it). Never in a dev session (no unit there).
    readonly property int noStateRestartMs: 15000
    property bool everKnown: false
    onKnownChanged: {
        if (root.known)
            root.everKnown = true;
    }

    Timer {
        interval: root.noStateRestartMs
        running: Mode.session && !root.everKnown
        onTriggered: {
            if (root.everKnown)
                return;
            console.warn("grassfield: the security process published no lock state within " + root.noStateRestartMs / 1000 + " s of this shell's start: restarting grassfield-security.service once (the session reads locked meanwhile)");
            Quickshell.execDetached(["systemctl", "--user", "--no-block", "restart", "grassfield-security.service"]);
        }
    }

    // ---- asking for a lock ----
    property bool requesting: false
    property string requestReason: ""
    property real requestStartedAt: 0
    // The stand-in was handed the request once already (a real session).
    property bool handedOver: false

    function request(reason: string): void {
        console.info("grassfield: lock requested (" + reason + "): asking the security process");
        if (root.securityRoot === "") {
            console.warn("grassfield: no security process path: the lock request cannot be sent");
            return;
        }
        if (root.requesting)
            return;
        root.requesting = true;
        root.requestReason = reason;
        root.handedOver = false;
        requestBudget.restart();
        root.sendRequest();
    }

    function sendRequest(): void {
        requestProc.command = Client.command("lock", root.securityRoot, []);
        requestProc.running = true;
    }

    function requestDone(answer: string): void {
        root.requesting = false;
        requestBudget.stop();
        requestRetry.stop();
        console.info("grassfield: lock request (" + root.requestReason + ") answered: " + answer);
    }

    Process {
        id: requestProc
        stdout: StdioCollector {
            id: requestOut
        }
        // qmllint disable signal-handler-parameters
        onExited: code => {
            // qmllint enable signal-handler-parameters
            const answer = String(requestOut.text).trim();
            if (code === 0 && Client.lockAnswered(answer)) {
                root.requestDone(answer);
                return;
            }
            if (!root.requesting)
                return;
            // A real session: Grassfield's stand-in starts a stopped security unit and asks it to lock (its own 10 s of
            // tries), once; meanwhile the direct tries go on.
            if (Mode.session && !root.handedOver) {
                root.handedOver = true;
                console.warn("grassfield: the security process does not answer; asking Grassfield's stand-in to start it and lock");
                Quickshell.execDetached(["/usr/lib/grassfield/omarchy-shims/omarchy-shell", "lock", "lock"]);
            }
            requestRetry.restart();
        }
    }

    Timer {
        id: requestRetry
        interval: Client.REQUEST_RETRY_MS
        onTriggered: {
            if (root.requesting)
                root.sendRequest();
        }
    }

    Timer {
        id: requestBudget
        interval: Client.REQUEST_BUDGET_MS
        onTriggered: {
            if (!root.requesting)
                return;
            root.requesting = false;
            requestRetry.stop();
            console.warn("grassfield: the security process did not answer the lock request (" + root.requestReason + ") within " + Client.REQUEST_BUDGET_MS / 1000 + " s");
        }
    }

    // ---- the leases ----
    // An application holds an org.freedesktop.ScreenSaver inhibitor (set by shell.qml from the menu bridge): no idle dim, no idle
    // lock, no automatic sleep.
    property bool busInhibited: false
    // A player plays (set by shell.qml from Media): no automatic sleep; the lock and the displays go on as without it.
    property bool mediaPlaying: false

    component Lease: QtObject {
        id: lease

        // A key of LockClient.js IPC, and whether the lease is wanted.
        required property string call
        required property bool held
        // It changed while a call ran: said again when that one ends.
        property bool again: false

        function send(): void {
            if (root.securityRoot === "")
                return;
            if (proc.running) {
                lease.again = true;
                return;
            }
            proc.command = Client.command(lease.call, root.securityRoot, [Client.inhibitSeconds(lease.held)]);
            proc.running = true;
        }

        onHeldChanged: lease.send()

        readonly property Process proc: Process {
            onRunningChanged: {
                if (!running && lease.again) {
                    lease.again = false;
                    Qt.callLater(lease.send);
                }
            }
        }

        readonly property Timer renew: Timer {
            interval: Client.INHIBIT_RENEW_MS
            repeat: true
            running: lease.held
            onTriggered: lease.send()
        }
    }

    Lease {
        id: inhibitLease
        call: "inhibit"
        held: root.busInhibited
    }

    Lease {
        id: playingLease
        call: "playing"
        held: root.mediaPlaying
    }
}
