import QtQuick
import Grassfield.Ui

// Software Update as Settings sees it (ADR-0033 d, i; docs/specs/updates.md U8, U10-U14, U19), one per window: the badge of the
// sidebar and of General's row, and what the pane shows.
//   - software-update.json, which the shell alone writes, read whenever it changes (bounded: Backend.readText, then at most
//     1 MiB of JSON). Without a shell, the answer of the check Settings ran itself is kept here, in memory (U10).
//   - A check (U8: the pane opening, unless one finished less than a minute ago; Check Now): the shell is asked over its IPC
//     (`update check user`) and its answer reaches the file; when no shell answers, Settings runs the checker itself.
//   - The channel as `grassfield-channel-set` prints it, read again whenever /etc/pacman.d/grassfield.conf changes (U12: never
//     stored per user); whether this build can set updates up (repository.conf); Omarchy's reboot marker and the running
//     kernel's modules (U14, read only).
//   - The actions, through SystemService (never in a dev session): the channel changes (the polkit dialog: one at a time,
//     Backend.pendingActions), Update Now (U24-U30: grassfield-update-run, which owns the update without a terminal; owner
//     decision Q-40: Update Now never opens a terminal, U44), Cancel while the run prepares (U45: a request file the helper
//     looks for, nothing more), Update in Terminal… and Finish in Terminal… (Omarchy's terminal, chosen by the person for what
//     only it can ask, U46), Log Out… and Restart… (grassfield-session-end, after the window's confirmation sheet).
//   - The run of Update Now: the runner's state (Backend.softwareUpdateRunFile) and the root helper's progress
//     (/run/grassfield-update/<op>.progress), read every 500 ms while it runs and when the window opens: closing Settings
//     stops nothing, and opening it again shows the run where it is (ADR-0033 s3.5). Never a wait without end (U41): a
//     runner that never wrote its state, one that ended without its outcome, a phase past its bound and the helper's
//     quiet-transaction marker are each said; an `update-running` answer whose lock no live process holds is not waited on.
//     The run's own text (the helper's and the runner's logs) is read only for Show Details, its end alone (runDetails).
QtObject {
    id: root

    required property var backend
    required property var system

    // A hold-state that gave no answer was asked again already (holdAgain): not a third time by itself.
    property bool holdAsked: false

    // Read-only paths, a test seam (tests/unit/tst_settingssoftwareupdate.qml points them at its fixtures).
    property string includeFile: "/etc/pacman.d/grassfield.conf"
    property string repositoryFile: "/usr/share/grassfield/pacman/repository.conf"
    // The build's version (a prerelease sets up on beta, SoftwareUpdateLogic.defaultChannel).
    property string versionFile: "/usr/share/grassfield/VERSION"
    property string rebootMarker: root.backend.homeDir + "/.local/state/omarchy/reboot-required"
    // The snapshots an update saves first: the helper takes one per configuration listed here, none without one.
    property string snapperFile: "/etc/conf.d/snapper"
    readonly property bool snapshots: /^\s*SNAPPER_CONFIGS=["']?\s*[A-Za-z0-9_-]/m.test(root.backend.readText(root.snapperFile).text)
    property string kernelReleaseFile: "/proc/sys/kernel/osrelease"
    property string modulesDir: "/usr/lib/modules"
    property string runFile: root.backend.softwareUpdateRunFile
    property string helperDir: "/run/grassfield-update"
    property string procDir: "/proc"

    // software-update.json (SoftwareUpdateLogic.normalize), or Settings' own answer combined into it.
    property var file: SoftwareUpdateLogic.normalize(null)
    // Available releases (owner decision O3: Grassfield's and Omarchy's): the red badge.
    readonly property int count: SoftwareUpdateLogic.releases(root.file)
    readonly property var view: SoftwareUpdateLogic.view(root.file, root.checking)
    // A check runs: the shell's (asked by this window) or Settings' own.
    property bool checking: false
    // When this window last asked for a check (ms), 0 before.
    property double askedAt: 0
    // The file as it was when the shell was asked: its next answer ends `checking`.
    property var askedFile: null
    // stable, beta, custom, repair, off; "" until read or when it cannot be read.
    property string channel: ""
    // ADR-0041 step 2a: the hold on system updates Grassfield hasn't tested, SoftwareUpdateLogic.holdOf: held, allowed,
    // allowed-moved, none; "" until read or when it cannot be read (the pane then shows nothing about it).
    property string hold: ""
    readonly property bool buildReady: SoftwareUpdateLogic.buildReady(root.backend.readText(root.repositoryFile).text)
    // The channel Set Up… chooses: stable on a plain version, beta on a prerelease (-betaN, -rcN) and when it cannot be read.
    readonly property string defaultChannel: SoftwareUpdateLogic.defaultChannel(root.backend.readText(root.versionFile).text)
    // The installed version allows following stable (a plain X.Y.Z); otherwise "Off" in Beta Updates is unavailable, as in
    // grassfield-channel-set, which refuses `stable` then.
    readonly property bool stableAllowed: SoftwareUpdateLogic.stableAllowed(root.backend.readText(root.versionFile).text)
    // A Grassfield update in this session waits for a log out (GF-083, written to the file by the shell), or a toolkit
    // package replaced under it (ADR-0041 step 2b, U31: the shell writes the same flag; the list says which).
    readonly property bool logoutPending: root.file.logoutPending === true
    readonly property bool toolkitLogout: root.file.toolkitLogout === true
    // ...or the last run says so (s3.7: Grassfield's packages changed, nothing that asks for a restart). Grassfield's own
    // log out words the row with its name; the toolkit's alone (U31) without it.
    readonly property bool grassfieldLogout: root.logoutPending || (root.run.result === "done" && root.run.restart === "logout")
    readonly property bool logoutNeeded: root.grassfieldLogout || root.toolkitLogout
    // Omarchy's marker or the kernel's modules (readRestart), or the last run's own answer (s3.7); never while the run says
    // its startup files may be broken.
    property bool markerRestart: false
    readonly property bool restartNeeded: !root.restartBlocked && (root.markerRestart || (root.run.result === "done" && root.run.restart === "restart"))
    readonly property bool restartBlocked: root.run.result === "bootimage"
    // Update in Terminal… started Omarchy's terminal: Update Now waits for the check that follows (launchCheckMs), which waits
    // for Omarchy's update lock while the update runs, then for the answer after it.
    property bool launched: false
    // Update Now started the runner (ms; 0 when not): "Waiting for permission…" until its state names a run started since.
    property double runLaunchedAt: 0
    // The runner Update Now started wrote no state in time (ms of that click; 0 when not): the run is "nostart" (U41) until a
    // state of a run started since appears.
    property double launchFailedAt: 0
    // The run of Update Now, SoftwareUpdateLogic.runView: state none | running | stalled | done, phase, done, total, percent,
    // result, step, changing, restart, deferred.
    property var run: SoftwareUpdateLogic.runView(null, false, null, false)
    // A run goes on and the system may change: running, or stuck in its transaction (U41: never stopped there).
    readonly property bool running: root.run.state === "running" || (root.run.state === "stalled" && root.run.changing) || root.runLaunchedAt > 0
    // Omarchy's update lock is held by a live process (Backend.updateLockHeld, read-only); true until read, and with a backend
    // that cannot say (the old rule: the checker's answer alone).
    property bool lockHeld: true
    // The checker said `update-running` but no process holds Omarchy's lock any more (its holder ended: U41): the answer is
    // stale, the pane does not wait on it and checks again.
    readonly property bool staleRunning: root.file.state === "update-running" && !root.lockHeld && !root.launched
    readonly property bool updateRunning: root.launched || root.running || root.run.state === "stalled" || (root.file.state === "update-running" && !root.staleRunning)
    // The stale answer this window already checked again for (its checkedAt): once per answer.
    property string staleCheckedFor: ""
    // Update Now runs without a terminal: the runner, its helper and pkexec are installed. Without them there is no Update Now
    // (Q-40, U44): the pane says why and offers Omarchy's terminal as the person's own choice.
    readonly property bool withoutTerminal: root.backend.updateRunner === true
    readonly property bool canUpdate: root.withoutTerminal
    readonly property bool canUseTerminal: root.backend.omarchyUpdate === true
    // Q-40 (U45): the person chose Cancel while the run prepared; "" when not, "asked" until the run ends, "late" once the
    // run went past the last point where the helper honours it (the system then changes until the end).
    property string cancelState: ""
    // Where the runner keeps its files (its state's folder); Cancel's request goes there.
    readonly property string runDir: root.runFile !== "" ? root.runFile.slice(0, root.runFile.lastIndexOf("/")) : ""
    // A run ended while this window watched it (the pane offers the restart or log out it asks for).
    signal runFinished(string result, string restart)
    // The channel change that waits for the polkit dialog (Backend.pendingActions); "" when none.
    readonly property string channelTag: "update.channel.act"
    // The swap of the hold and its twin has its own tag: one polkit dialog per tag at a time.
    readonly property string holdTag: "update.hold.act"
    readonly property bool waitingForPermission: (root.backend.pendingActions ?? {})[root.channelTag] !== undefined
        || (root.backend.pendingActions ?? {})[root.holdTag] !== undefined
    // What the last channel change was for (its failure sentence names it): "setup", "beta", "repair", "off", "allow" or "holdagain".
    property string lastAction: ""
    readonly property string channelError: root.system.errors[root.channelTag] ?? ""
    readonly property string holdError: root.system.errors[root.holdTag] ?? ""

    function read(): void {
        const before = root.file;
        const r = root.backend.readText(root.backend.softwareUpdateFile);
        root.file = SoftwareUpdateLogic.fromText(r.ok ? r.text : "");
        if (root.askedFile !== null && SoftwareUpdateLogic.answered(root.askedFile, root.file))
            root.settle();
        if (root.launched && SoftwareUpdateLogic.answered(before, root.file) && root.file.state !== "update-running")
            root.terminalEnded();
        // A new answer can settle the last run's end (runDealtWith).
        if (!root.running && root.run.state !== "none")
            root.readRun();
        root.verifyLock();
    }

    // The update in Omarchy's terminal ended and a check answered since: the apps from the AUR it updates are no longer waiting
    // for it, nor is what the run had left to it, unless the check still lists updates (then it was cancelled there).
    function terminalEnded(): void {
        root.launched = false;
        const v = SoftwareUpdateLogic.view(root.file, false);
        if (v.kind !== "failed" && v.grassfield === null && v.omarchy === null && v.others === 0)
            root.settleRun();
    }

    // U41: an `update-running` answer is only as good as the lock behind it. Omarchy's lock is a flock, so a holder that
    // ended (a crash, a killed terminal) releases it: read whether a live process holds it, and when none does, check again
    // once for that answer (the checker tests the lock itself).
    function verifyLock(): void {
        if (root.file.state !== "update-running") {
            root.lockHeld = true;
            return;
        }
        root.lockHeld = typeof root.backend.updateLockHeld === "function" ? root.backend.updateLockHeld() : true;
        const at = String(root.file.checkedAt || "");
        if (root.staleRunning && !root.checking && !root.running && root.staleCheckedFor !== at) {
            root.staleCheckedFor = at;
            root.check();
        }
    }

    function settle(): void {
        root.askedFile = null;
        root.checking = false;
        root.deadline.stop();
        root.readPending();
    }

    function readChannel(): void {
        root.system.query(["/usr/lib/grassfield/grassfield-channel-set"], "update.channel");
    }

    // The hold as grassfield-channel-set prints it (read-only: pacman's local database and the build's record).
    function readHold(): void {
        root.system.query(["/usr/lib/grassfield/grassfield-channel-set", "hold-state"], "update.hold");
    }

    // U14: Omarchy's marker, or the running kernel's modules folder gone (a kernel update): the reboot rule of Omarchy's
    // omarchy-update-restart, read only. An unreadable kernel release says nothing.
    function readRestart(): void {
        const release = root.backend.readText(root.kernelReleaseFile).text.trim();
        const modulesGone = release !== "" && release.indexOf("/") < 0 && !root.backend.readText(root.modulesDir + "/" + release).exists;
        root.markerRestart = root.backend.readText(root.rebootMarker).exists || modulesGone;
    }

    // The process `pid` is still the one that started at `startTime` (field 22 of its stat).
    function alive(pid: int, startTime: string): bool {
        return pid > 0 && startTime !== "" && SoftwareUpdateLogic.startTimeOf(root.backend.readText(root.procDir + "/" + pid + "/stat").text) === startTime;
    }

    // The runner's state and, while it runs, the helper's progress (s3.5).
    function readRun(): void {
        const r = root.runFile !== "" ? root.backend.readText(root.runFile) : { ok: false, text: "" };
        let state = SoftwareUpdateLogic.parseRun(r.ok ? r.text : "");
        // No runner's state (a log out ended the runner and its folder): the helper the last run started, while it runs, or
        // the startup files it could not prepare (U48).
        if (state === null && root.runLaunchedAt === 0) {
            const last = root.backend.readText(root.helperDir + "/last");
            const op = last.ok ? last.text.trim() : "";
            const exit = /^[0-9a-f]{32}$/.test(op) ? root.backend.readText(root.helperDir + "/" + op + ".exit") : { ok: false, text: "" };
            state = SoftwareUpdateLogic.helperRun(op, exit.ok ? exit.text : "");
        }
        // An end that was dealt with since (A1-18): nothing is left to say about it.
        if (state !== null && state.phase === "done" && root.runDealtWith(state))
            state = null;
        else if (state !== null && state.op !== "" && state.op === root.migratedOp)
            state.deferred = state.deferred.filter(d => d !== "migrations");
        // Until the runner writes a run started since Update Now, the last one is not this one. A runner that wrote nothing in
        // time never started (U41: "nostart", said until a run started since that click appears).
        if (root.runLaunchedAt > 0) {
            if (state !== null && state.startedAt >= root.runLaunchedAt - Tokens.softwareUpdateRunClockSlackMs) {
                root.runLaunchedAt = 0;
            } else if (Date.now() - root.runLaunchedAt > Tokens.softwareUpdateRunStartMs) {
                root.launchFailedAt = root.runLaunchedAt;
                root.runLaunchedAt = 0;
            } else {
                state = null;
            }
        }
        if (root.launchFailedAt > 0) {
            if (state !== null && state.startedAt >= root.launchFailedAt - Tokens.softwareUpdateRunClockSlackMs) {
                root.launchFailedAt = 0;
            } else {
                root.run = SoftwareUpdateLogic.runView({ op: "", pid: 0, startTime: "", phase: "done", phaseAt: 0, result: "nostart", step: "", restart: "",
                    snapshot: "", synced: false, deferred: [], startedAt: 0, finishedAt: 0 }, false, null, false);
                root.poll.running = false;
                return;
            }
        }
        let runnerAlive = false, progress = null, helperAlive = false, marker = "";
        if (state !== null && state.phase !== "done") {
            runnerAlive = root.alive(state.pid, state.startTime);
            const p = root.backend.readText(root.helperDir + "/" + state.op + ".progress");
            progress = SoftwareUpdateLogic.parseProgress(p.ok ? p.text : "");
            const started = root.backend.readText(root.helperDir + "/" + state.op + ".started");
            if (started.ok && !root.backend.readText(root.helperDir + "/" + state.op + ".exit").exists) {
                const f = started.text.trim().split(" ");
                helperAlive = f.length === 2 && /^[0-9]{1,9}$/.test(f[0]) && root.alive(Number(f[0]), f[1]);
            }
            const m = root.backend.readText(root.helperDir + "/" + state.op + ".stalled");
            marker = m.ok ? m.text.trim() : "";
        }
        const before = root.run.state;
        root.run = SoftwareUpdateLogic.runView(state, runnerAlive, progress, helperAlive, {
            now: Date.now(),
            marker: marker,
            authorizeMs: Tokens.softwareUpdateRunAuthorizeStallMs,
            startMs: Tokens.softwareUpdateRunHelperStartStallMs,
            configureMs: Tokens.softwareUpdateRunConfigureStallMs
        });
        // A Cancel the helper can no longer honour: the run went past its last point (U45); a run that ended forgets it.
        if (root.cancelState === "asked" && root.run.state === "running" && root.run.phase !== "checking" && root.run.phase !== "authorizing")
            root.cancelState = "late";
        else if (root.run.state !== "running" && root.run.state !== "stalled")
            root.cancelState = "";
        if ((before === "running" || before === "stalled") && root.run.state === "done") {
            root.readRestart();
            root.readHold();
            root.runFinished(root.run.result, root.run.restart);
        }
        // A stuck run is still read: it may go on, or end.
        root.poll.running = root.running || root.run.state === "stalled";
    }

    // The end of this run no longer holds: a later check found nothing left (SoftwareUpdateLogic.runSettled); the lock an
    // earlier pacman had left is gone (`stalelock`: Omarchy's terminal finished that update); or what only the terminal could
    // do was done there (settledOp, kept beside the run's state so that a window opened again knows it too).
    function runDealtWith(run: var): bool {
        if (SoftwareUpdateLogic.runSettled(run, root.file))
            return true;
        if (run.result === "stalelock" && !root.backend.readText(root.pacmanLock).exists)
            return true;
        return run.op !== "" && run.op === root.settledOp;
    }
    readonly property string pacmanLock: "/var/lib/pacman/db.lck"
    readonly property string settledFile: root.runDir !== "" ? root.runDir + "/software-update-settled" : ""
    property string settledOp: ""
    // The run whose left-over migrations Omarchy says are all done since (readPending).
    property string migratedOp: ""
    // The run's last word was about Omarchy's terminal, and the terminal did it.
    function settleRun(): void {
        if (root.run.state !== "done" || root.run.op === "" || root.settledOp === root.run.op)
            return;
        root.settledOp = root.run.op;
        if (root.settledFile !== "" && !root.system.dev)
            root.backend.writeText(root.settledFile, root.run.op);
        root.readRun();
    }
    // "Some of Omarchy's last steps need its terminal": whether any is still pending, as Omarchy says (a number), asked when a
    // check ends and when the window comes back to the front.
    function readPending(): void {
        if (root.run.state === "done" && root.run.deferred.indexOf("migrations") >= 0)
            root.system.query(["/usr/lib/grassfield/grassfield-migrate-notify", "--pending"], "update.pending");
    }

    // U8: the pane opening checks unless a check finished less than paneFreshMs ago or one runs.
    // A stored `update-running` does not hold it back: its waiter may have ended with the session (a reboot or a log out
    // during the update), and a check while Omarchy's lock is still held only joins the waiter (integrator review of a9a5974).
    function checkIfStale(now: double): void {
        const last = Math.max(SoftwareUpdateLogic.timeOf(root.file.checkedAt), root.askedAt);
        // A last check dated later than now was dated by a clock that was wrong (A12-07): it is not fresh.
        if (!root.checking && (now < last || now - last >= Tokens.softwareUpdatePaneFreshMs))
            root.check();
    }

    function check(): void {
        if (root.checking)
            return;
        root.checking = true;
        root.askedAt = Date.now();
        root.askedFile = root.file;
        root.deadline.restart();
        root.backend.askShellToCheck("update.ask");
    }

    // `verb`: stable, beta, repair or off (grassfield-channel-set); `action`: what it is for (lastAction).
    function setChannel(verb: string, action: string): bool {
        root.lastAction = action;
        return root.system.act("software update: " + action + " (grassfield-channel-set " + verb + ")", ["/usr/lib/grassfield/grassfield-channel-set", verb], root.channelTag);
    }

    // "Allow system updates Grassfield hasn't tested…" (`allow`) and "Hold again", ADR-0041 step 2a: one root transaction
    // through the channel helper's polkit action (grassfield-channel-set unhold | hold).
    function setHold(allow: bool): bool {
        root.lastAction = allow ? "allow" : "holdagain";
        const verb = allow ? "unhold" : "hold";
        return root.system.act("software update: " + (allow ? "allow untested system updates" : "hold untested system updates") + " (grassfield-channel-set " + verb + ")", ["/usr/lib/grassfield/grassfield-channel-set", verb], root.holdTag);
    }

    // Update Now (U24): the runner, which asks for the password and owns the run. Never a terminal (Q-40, U44): without the
    // runner it does nothing, and the pane offers Update in Terminal… instead. `form`: "" for Update Now, "without" for Update
    // Without Grassfield (U47: its repository left out of this run), "startup" for the startup files alone (U48).
    function updateNow(form: string): bool {
        const options = {"without": ["--without-grassfield"], "startup": ["--startup-files"]};
        if (!root.canUpdate || root.updateRunning || (root.file.state === "blocking" && form !== "without" && form !== "startup"))
            return false;
        if (!root.system.launch("update now", ["/usr/lib/grassfield/grassfield-update-run"].concat(options[form] ?? [])))
            return false;
        root.runLaunchedAt = Date.now();
        root.cancelState = "";
        root.launchFailedAt = 0;
        root.run = SoftwareUpdateLogic.runView(null, false, null, false);
        root.poll.running = true;
        return true;
    }

    // Cancel (Q-40, U45), while the helper prepares (run.cancellable): the request file the helper looks for at the fixed points
    // of its plan, in the runner's folder, named for the run's operation. Nothing else is asked of it; the run ends with
    // `cancelled` when the helper reaches its next point. Never in a dev session (no run is started there either).
    function cancel(): bool {
        if (!root.run.cancellable || root.cancelState !== "" || root.runDir === "" || !/^[0-9a-f]{32}$/.test(root.run.op))
            return false;
        if (root.system.dev) {
            console.info("dev guard: cancel the update suppressed");
            root.system.suppressedNote = true;
            return false;
        }
        const error = root.backend.writeText(root.runDir + "/software-update-cancel." + root.run.op, "");
        if (error !== "") {
            console.warn("settings: the update could not be asked to stop: " + error);
            return false;
        }
        root.cancelState = "asked";
        return true;
    }

    // Show Details (Q-40, U44): the end of the last run's own text, the root helper's log then the runner's, as they wrote it
    // (English, a program's): never the pane's sentence, read only when asked. "" when neither can be read.
    function runDetails(): string {
        const op = /^[0-9a-f]{32}$/.test(root.run.op) ? root.run.op : "";
        const helper = op !== "" ? root.backend.readText(root.helperDir + "/" + op + ".log") : { ok: false, text: "" };
        const runner = root.runDir !== "" ? root.backend.readText(root.runDir + "/software-update-run.log") : { ok: false, text: "" };
        const parts = [];
        if (helper.ok && helper.text.trim() !== "")
            parts.push(SoftwareUpdateLogic.logTail(helper.text, Tokens.softwareUpdateDetailsMaxChars));
        if (runner.ok && runner.text.trim() !== "")
            parts.push(SoftwareUpdateLogic.logTail(runner.text, Tokens.softwareUpdateDetailsMaxChars));
        return parts.join("\n\n");
    }

    // Update in Terminal… (U28, U46): Omarchy's own update, chosen by the person for an update that needs one; then the check
    // that waits for its lock.
    function updateInTerminal(): bool {
        if (!root.canUseTerminal || root.updateRunning)
            return false;
        if (!root.system.launch("update in terminal", ["omarchy-launch-floating-terminal-with-presentation", "omarchy-update"]))
            return false;
        root.launched = true;
        root.launchCheck.restart();
        return true;
    }

    // Finish in Terminal… (U28, U46): Omarchy's migrations a run could not finish, in Omarchy's terminal, chosen by the person.
    function finishInTerminal(): bool {
        if (!root.canUseTerminal || root.updateRunning)
            return false;
        return root.system.launch("finish in terminal", ["omarchy-launch-floating-terminal-with-presentation", "omarchy-migrate"]);
    }

    function endSession(action: string): bool {
        return root.system.launch(action === "restart" ? "restart" : "log out", ["/usr/lib/grassfield/grassfield-session-end", action === "restart" ? "restart" : "logout"]);
    }

    Component.onCompleted: {
        root.backend.watch(root.backend.softwareUpdateFile);
        root.backend.watch(root.includeFile);
        root.read();
        root.readChannel();
        root.readHold();
        root.readRestart();
        const settled = root.settledFile !== "" ? root.backend.readText(root.settledFile) : { ok: false, text: "" };
        root.settledOp = settled.ok ? settled.text.trim() : "";
        root.readRun();
        root.readPending();
    }

    // Omarchy's terminal closed and the person came back to this window: what it was opened for may be done.
    readonly property Connections front: Connections {
        target: Application

        function onActiveChanged(): void {
            if (Application.active)
                root.readPending();
        }
    }

    // The hold is asked again after an answer that did not come in time (A2a-50): grassfield-channel-set can be slow on a busy
    // computer, and the row must not go for it.
    readonly property Timer holdAgain: Timer {
        interval: Tokens.softwareUpdateHoldRetryMs
        onTriggered: root.readHold()
    }

    // While a run goes on: its files are replaced by rename, so they are read again rather than watched.
    readonly property Timer poll: Timer {
        interval: Tokens.softwareUpdateRunPollMs
        repeat: true
        onTriggered: root.readRun()
    }

    // While the answer is `update-running`: whether a live process still holds Omarchy's lock (U41).
    readonly property Timer lockPoll: Timer {
        interval: Tokens.softwareUpdateLockPollMs
        repeat: true
        running: root.file.state === "update-running" && !root.running
        onTriggered: root.verifyLock()
    }

    // The shell's check has no answer in time (it was busy, or it died): the pane stops waiting.
    readonly property Timer deadline: Timer {
        interval: Tokens.softwareUpdateCheckTimeoutMs
        onTriggered: root.settle()
    }

    // After Update Now: the check that finds Omarchy's update lock held, so the shell waits for the update to end (U4, U11).
    readonly property Timer launchCheck: Timer {
        interval: Tokens.softwareUpdateLaunchCheckMs
        onTriggered: {
            root.settle();
            root.check();
        }
    }

    readonly property Connections files: Connections {
        target: root.backend

        function onFileChanged(path: string): void {
            if (path === root.backend.softwareUpdateFile) {
                root.read();
                root.readRestart();
            } else if (path === root.includeFile) {
                root.readChannel();
            }
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "update.channel") {
                root.channel = ok ? SoftwareUpdateLogic.channelOf(output) : "";
            } else if (tag === "update.hold") {
                // No answer is no news: the last one stays, and it is asked once more.
                if (ok)
                    root.hold = SoftwareUpdateLogic.holdOf(output);
                else if (!root.holdAsked)
                    root.holdAgain.restart();
                root.holdAsked = !ok && !root.holdAsked;
            } else if (tag === "update.pending") {
                if (ok && output.trim() === "0") {
                    root.migratedOp = root.run.op;
                    root.readRun();
                }
            } else if (tag === root.holdTag) {
                // The swap ended: the state is read again, and the pane checks (what Update Now refused may go through now).
                root.readHold();
                if (ok) {
                    root.settle();
                    root.check();
                }
            } else if (tag === "update.ask") {
                // The shell runs (or joins) a check: its answer comes through the file. Anything else: no shell (U10).
                if (!(ok && output.trim() === "ok")) {
                    root.askedFile = null;
                    root.backend.runUpdateChecker("update.run");
                }
            } else if (tag === "update.run") {
                const answer = SoftwareUpdateLogic.parse(output.trim());
                const next = SoftwareUpdateLogic.combine(root.file, answer !== null ? answer : SoftwareUpdateLogic.noAnswer(Date.now(), ok ? "the checker gave no answer" : "the checker could not run"));
                if (next !== null)
                    root.file = next;
                if (root.launched && root.file.state !== "update-running")
                    root.terminalEnded();
                if (!root.running && root.run.state !== "none")
                    root.readRun();
                root.checking = false;
                root.deadline.stop();
                root.verifyLock();
            } else if (tag === root.channelTag) {
                // Switching installs nothing (O2); the pane then checks (U12). The value follows the file, watched.
                root.readChannel();
                if (ok) {
                    root.settle();
                    root.check();
                }
            }
        }
    }
}
