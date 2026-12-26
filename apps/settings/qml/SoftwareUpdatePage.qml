pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// General > Updates (docs/specs/updates.md U8, U11-U14, U21, U22, U44-U46; ADR-0033; owner decision Q-40; UI audit 2026-12-09,
// sections 10.5 and 10.6). Composed in Grassfield's own form, top to bottom:
//   - what finishes the last update (Restart… or Log Out…, asked first in Main.qml: endSessionRequested), when one is needed;
//   - the status group: UpdateStatus says where things stand in one sentence (up to date, N updates, checking, a failure, a
//     run with its phase, the step it is at in plain words, its percentage, the shared ring and line), with the one primary
//     action that helps (Update Now, Check Now after a check that failed, Set Up…, Repair…, Update Without Grassfield, Turn Off
//     Grassfield Updates…, Try Again for startup files that could not be prepared), Cancel while a run prepares, and after a
//     failure Show Details for the programs' own text; then, when only Omarchy's terminal can do something, a note that says
//     so with the button that opens it (UpdateNote, the exception the person chooses); then when the last check ran, and
//     Check Now;
//   - what will change: Grassfield's release with its notes, Omarchy's, the other packages;
//   - the options as plain switch rows, each with its line: checking automatically, beta versions of Grassfield; and turning
//     Grassfield's own updates off;
//   - the hold on system updates Grassfield hasn't tested (ADR-0041 step 2a);
//   - the firmware of the computer's parts (FirmwareGroup) and the system's snapshots (SnapshotGroup), through Omarchy's own commands.
// Update Now runs without a terminal (U24-U30, owner decision SU-M1) and never opens one (Q-40, U44). The pane checks when it
// opens unless a check finished less than a minute ago (U8). Fraunces only in the page's heading (SettingsPage).
SettingsPage {
    id: root

    // SoftwareUpdateState (one per window: the badge reads it too).
    required property var updates
    required property var store
    required property var system

    // "notes" (Grassfield's release notes) or "others" (the other updates): Main.qml opens the sheet that lists them.
    signal infoRequested(string topic)
    // "logout" or "restart".
    signal endSessionRequested(string action)
    // Another pane, by its id.
    signal paneRequested(string id)
    // A setup of Omarchy's terminal, behind its sheet (Setups.js): the firmware, a snapshot.
    signal setupRequested(string id)

    title: qsTr("Updates")

    readonly property var view: root.updates.view
    // What the checker said when a check failed: written to the journal once, and behind Show Details, never the sentence (UI
    // audit 2026-12-09, section 10.6).
    readonly property string checkerMessage: root.view.kind === "failed" ? (root.view.message ?? "") : ""
    onCheckerMessageChanged: if (root.checkerMessage !== "")
        console.warn("settings: the update check failed: " + root.checkerMessage)
    readonly property bool waiting: root.updates.waitingForPermission
    // Update Now's run (SoftwareUpdateState.run) and whether it goes on.
    readonly property var run: root.updates.run
    readonly property bool running: root.updates.running
    // U41: the run goes on but is stuck past a bound; the status says so instead of a bar (failure below).
    readonly property bool stalled: root.run.state === "stalled"
    // The updates found by the last success (the other packages alone included), kept through a failure, an update and `blocking`
    // (ADR-0033 d.6); while `blocking`, the system's own as just read without Grassfield's repository (U47).
    readonly property bool hasReleases: root.view.grassfield !== null || root.view.omarchy !== null || root.view.others > 0
    // Only other packages: no release of Grassfield or Omarchy, so no badge and no notice (owner decision O3), but fixes to install.
    readonly property bool onlyOthers: root.view.grassfield === null && root.view.omarchy === null && root.view.others > 0
    // Grassfield's updates are set up (a channel to switch between).
    readonly property bool setUp: root.updates.channel === "stable" || root.updates.channel === "beta"
    // A beta version is installed (or the version cannot be read): "off" would follow the empty stable channel (ADR-0033 O15b).
    readonly property bool betaLocked: root.setUp && root.updates.channel === "beta" && !root.updates.stableAllowed

    // The day "Today" is said for: looked at again each minute while the pane is shown (a pane left open past midnight said "Today" for
    // the day before: A12-06).
    property string today: new Date().toDateString()
    Timer {
        interval: 60000
        repeat: true
        running: root.visible
        onTriggered: root.today = new Date().toDateString()
    }

    // A time as the pane says it: "Today, 10:42", or the date and time.
    function when(ms: double): string {
        if (ms <= 0)
            return "";
        const d = new Date(ms);
        const time = Appearance.timeText(d);
        if (d.toDateString() === root.today)
            return qsTr("Today, %1").arg(time);
        return d.toLocaleDateString(Qt.locale(), Locale.ShortFormat) + " " + time;
    }

    // Q-40: a size as people read it ("12 MB", "1.4 GB"), "" when unknown (the checker's sizes, SoftwareUpdateLogic.sizeParts).
    function sizeText(bytes: double): string {
        const p = SoftwareUpdateLogic.sizeParts(bytes);
        if (p === null)
            return "";
        const n = p.value.toLocaleString(Qt.locale(), "f", p.decimals);
        return p.unit === "GB" ? qsTr("%1 GB").arg(n) : p.unit === "MB" ? qsTr("%1 MB").arg(n) : qsTr("%1 kB").arg(n);
    }
    // The other packages' share of the download: the whole less the two releases', only when every part is known.
    readonly property double othersSize: root.view.downloadSize < 0 || (root.view.grassfield !== null && root.view.grassfieldSize < 0)
        || (root.view.omarchy !== null && root.view.omarchySize < 0) ? -1
        : root.view.downloadSize - Math.max(0, root.view.grassfieldSize) - Math.max(0, root.view.omarchySize)

    // --- A run (U25, U44) ---------------------------------------------------------------------------------------------------

    // The phase of a run as the pane says it.
    readonly property string runHeadline: {
        switch (root.run.phase) {
        case "checking":
            return qsTr("Preparing the update…");
        case "snapshot":
            return qsTr("Saving a snapshot of this computer…");
        case "keyring":
            return qsTr("Updating the signing keys…");
        case "downloading":
            return qsTr("Downloading updates…");
        case "installing":
            return qsTr("Installing updates…");
        case "finishing":
        case "migrating":
        case "configuring":
            return qsTr("Finishing the update…");
        }
        return qsTr("Waiting for permission…");
    }
    // The count and the percentage when they are known; otherwise what the person may do meanwhile.
    readonly property string runDetail: root.run.total > 0 ? qsTr("Package %1 of %2, %3%").arg(root.run.done).arg(root.run.total).arg(Math.max(0, root.run.percent))
        : root.run.phase === "authorizing" || root.run.phase === "" ? qsTr("Enter an administrator’s password to start the update.")
        : qsTr("You can keep working; the update goes on if you close Settings.")
    // The step the run is at, in plain words (U44).
    readonly property string runStep: {
        if (root.updates.cancelState === "asked")
            return qsTr("Stopping before anything changes…");
        if (root.updates.cancelState === "late")
            return qsTr("It was too late to cancel: the update had started changing this computer, so it goes on to the end.");
        switch (root.run.phase) {
        case "checking":
            return qsTr("Checking what will change, and that it works with this version of Grassfield.");
        case "snapshot":
            return qsTr("If something goes wrong, this computer can start from the snapshot.");
        case "keyring":
            return qsTr("The keys that check where packages come from are brought up to date first.");
        case "finishing":
            return qsTr("Running the last steps, such as preparing the start-up files.");
        case "migrating":
            return qsTr("Running Omarchy’s steps for this update.");
        case "configuring":
            return root.run.userStep === "hook" ? qsTr("Running the steps you added to Omarchy’s updates.")
                : root.run.userStep === "tools" ? qsTr("Updating your development tools.")
                : qsTr("Running Omarchy’s steps for your account.");
        }
        return "";
    }

    // ADR-0041 step 2a (R7-INS-03): 7 days after the first refused update of a toolkit move (the shell's record), "Allow…" comes forward.
    readonly property bool holdWaitOver: root.updates.hold === "held" && SoftwareUpdateLogic.holdWaitOver(root.updates.file, Date.now())

    // Q-40 (U44): the kind of a failure the helper named, as a sentence of the pane's own. Never the programs' words.
    function reasonText(reason: string): string {
        switch (reason) {
        case "servers":
            return qsTr("The package servers could not be reached. Check that this computer is online, then try again.");
        case "grassfield":
            return qsTr("Only Grassfield’s own server could not be reached. The rest can be installed without it.");
        case "dependencies":
            return qsTr("Some updates need packages the servers don’t offer yet. This usually sorts itself out within a day; try again later.");
        case "plan":
            return qsTr("The package manager could not work out this update. Try again later, or update in Omarchy’s terminal.");
        case "download":
            return qsTr("A package could not be downloaded. Check that this computer is online, then try again.");
        case "signature":
            return qsTr("A package could not be verified, so nothing was installed from it. Try again later.");
        case "keyring":
            return qsTr("The keys that verify packages could not be updated. Try again later.");
        case "space":
            return qsTr("There isn’t enough free space for the packages. Free some space, then try again.");
        case "config":
            return qsTr("The system’s package settings could not be read. Omarchy’s update in its terminal says what is wrong with them.");
        case "stopped":
            return qsTr("The update was stopped before it changed anything. You can try again.");
        case "pacman":
            return qsTr("The package manager refused it. Try again later, or update in Omarchy’s terminal, which shows why.");
        }
        return qsTr("Check that this computer is online, then try Update Now again.");
    }

    // Q-40 (U46): why Omarchy's terminal is needed, in plain words.
    function needText(need: string): string {
        switch (need) {
        case "keyring":
            return qsTr("Omarchy’s signing key has to be added first, and you confirm it there.");
        case "conflict":
            return qsTr("A package conflicts with one already installed, and you choose what to do there.");
        case "migration":
            return qsTr("One of Omarchy’s steps in this update asks you questions.");
        case "password":
            return qsTr("One of Omarchy’s steps in this update needs your password there.");
        case "unreviewed":
            return qsTr("This version of Omarchy is newer than the ones Grassfield has checked, so its steps run where you can follow them.");
        }
        return qsTr("Omarchy asks questions during this update, so it runs in its terminal and installs everything listed here.");
    }

    // What the last run says when it failed (U26-U30): {title, detail, action ("allow" or ""), details}; null for an end that is
    // no failure (installed, up to date, cancelled) or one the terminal note says (terminalNote).
    readonly property var failure: {
        // U41: a run that still goes on but is stuck past a bound says where, and what to do (never to restart mid-way).
        if (root.run.state === "stalled") {
            switch (root.run.step) {
            case "transaction":
                return { title: qsTr("The update is taking much longer than expected."),
                    detail: qsTr("It is still installing. Keep this computer on and connected to power, and don’t restart it until the update ends."), action: "", details: false };
            case "configure":
                return { title: qsTr("Omarchy’s last steps are not responding."),
                    detail: qsTr("The updates are installed. Log out and back in to finish."), action: "", details: false };
            case "authorization":
                return { title: qsTr("The password request is not responding."),
                    detail: qsTr("Nothing was changed. Log out and back in, then try Update Now again."), action: "", details: false };
            }
            // "start": polkit said yes but no helper started in time; its root unit may still start, so the pane does not
            // claim that nothing changed (R12 review of 26944e65).
            return { title: qsTr("The update is not responding."),
                detail: qsTr("It may still start in the background. Log out and back in, then check for updates before you try again."), action: "", details: false };
        }
        if (root.run.state !== "done")
            return null;
        const r = root.run.result;
        switch (r) {
        // U41: the password request and the runs that stopped making progress, each said as such; Omarchy's terminal is the
        // person's own choice where it can help (Q-40), never opened by itself.
        case "noauth":
            return { title: qsTr("No one answered the password request."),
                detail: qsTr("Nothing was changed. Try Update Now again, or update in Omarchy’s terminal."), action: "terminal", details: false };
        case "noagent":
            return { title: qsTr("The password request could not be shown."),
                detail: qsTr("Nothing was changed. Log out and back in, then try Update Now again, or update in Omarchy’s terminal."), action: "terminal", details: true };
        case "nostart":
            return { title: qsTr("The update could not start."),
                detail: qsTr("Nothing was changed. Try Update Now again, or update in Omarchy’s terminal."), action: "terminal", details: false };
        case "stalled":
            if (root.run.step === "prepare")
                return { title: qsTr("The update stopped responding while it was getting ready."),
                    detail: qsTr("Nothing was changed. Try Update Now again."), action: "", details: true };
            return { title: qsTr("The download stopped making progress."),
                detail: root.run.synced ? qsTr("The updates were not installed. Check that this computer is online, then try Update Now again.")
                    : qsTr("Nothing was changed. Check that this computer is online, then try Update Now again."), action: "", details: true };
        case "lost":
            return { title: qsTr("The update ended without saying how it went."),
                detail: qsTr("Check for updates to see what is left to install."), action: "", details: true };
        case "incompatible":
            return { title: qsTr("This update needs a newer version of Grassfield, which isn’t available yet."),
                detail: root.updates.hold !== "held" ? qsTr("Grassfield checks again later and tells you when it’s ready.")
                    : root.holdWaitOver ? qsTr("It’s taking longer than expected. You can allow system updates Grassfield hasn’t tested.")
                    : qsTr("A compatible Grassfield update is expected soon. You’ll be told when it’s ready."), action: root.holdWaitOver ? "allow" : "", details: true };
        // U29, U48: the gravest end of all. The status says it, not a row above a tick.
        case "bootimage":
            return { title: qsTr("Don’t restart this computer yet"),
                detail: qsTr("The updates are installed, but the start-up files could not be prepared: this computer may not start again. Try Again prepares them; it asks for an administrator’s password."),
                action: "", details: true };
        case "failed":
            return { title: root.run.synced ? qsTr("The update could not be installed.") : qsTr("The update could not be installed. Nothing was changed."),
                detail: root.reasonText(root.run.reason),
                // What the person can do instead: the rest without Grassfield's server (U47), or Omarchy's terminal, which shows
                // pacman's own words, when the package manager itself is what refused.
                action: root.run.reason === "grassfield" ? "without" : ["plan", "config", "pacman"].indexOf(root.run.reason) >= 0 ? "terminal" : "", details: true };
        case "failed-partial":
            return { title: qsTr("The update stopped before it finished."),
                detail: root.run.snapshot === "made" ? qsTr("Try Update Now again. The snapshot saved before the update can be chosen when the computer starts.")
                    : qsTr("Try Update Now again."), action: "", details: true };
        case "space":
            return { title: qsTr("This computer needs 10 GB of free space to update."), detail: qsTr("Nothing was changed."), action: "", details: false };
        case "power":
            return { title: qsTr("Connect this computer to power to update."), detail: qsTr("Nothing was changed."), action: "", details: false };
        case "busy":
            return { title: qsTr("Another update is running."), detail: qsTr("Try again when it has finished."), action: "", details: true };
        case "denied":
            return { title: qsTr("Updating this computer was not allowed."), detail: qsTr("Nothing was changed."), action: "", details: false };
        }
        return null;
    }

    // What only Omarchy's terminal can do (U28, U46): {text, detail, action ("terminal" or "finish"), details}, or null. Without
    // Omarchy's launcher the note still says it, with no button.
    readonly property var terminalNote: {
        if (root.running)
            return null;
        if (root.run.state === "done") {
            switch (root.run.result) {
            case "terminal":
                return { text: qsTr("This update runs in Omarchy’s terminal."),
                    detail: root.needText(root.run.need) + " " + (root.run.synced ? qsTr("The updates were not installed.") : qsTr("Nothing was changed.")),
                    action: "terminal", details: true };
            case "stalelock":
                return { text: qsTr("An earlier update stopped before it finished."),
                    detail: qsTr("Nothing was changed. Omarchy’s update in its terminal shows how to finish it."), action: "terminal", details: true };
            case "done":
                if (root.run.deferred.indexOf("migrations") >= 0)
                    return { text: qsTr("Some of Omarchy’s last steps need its terminal."),
                        detail: qsTr("The updates are installed. Omarchy finishes them in its terminal."), action: "finish", details: true };
                if (root.run.deferred.indexOf("aur") >= 0)
                    return { text: qsTr("Apps from the AUR are updated in Omarchy’s terminal."), detail: qsTr("Everything else is up to date."),
                        action: "terminal", details: false };
            }
        }
        // No update helper (a build without it, or no pkexec): Update Now cannot run here (Q-40: it never opens a terminal).
        if (!root.updates.withoutTerminal && root.updates.canUseTerminal && root.hasReleases && root.view.kind !== "blocking" && root.view.kind !== "checking")
            return { text: qsTr("Updating here needs Grassfield’s update helper, which isn’t installed."),
                detail: qsTr("Omarchy’s update can install everything listed here in its terminal. It asks before it starts."), action: "terminal", details: false };
        return null;
    }

    // --- The status, from the last check (U2, U13, U22) -----------------------------------------------------------------------

    // The installed release was withdrawn and no newer one is offered yet (ADR-0050, U37).
    readonly property bool withdrawnNow: root.view.rollout.withdrawn !== "" && root.view.grassfield === null && !root.running
    // "Up to date" is not said under a release that was withdrawn: the headline says that instead.
    readonly property string upToDateText: root.withdrawnNow ? qsTr("Grassfield %1 has been withdrawn").arg(SoftwareUpdateLogic.displayVersion(root.view.rollout.withdrawn))
                                                             : qsTr("This computer is up to date")
    // The status's sentence and the line under it.
    readonly property string headline: {
        if (root.stalled && root.failure !== null)
            return root.failure.title;
        if (root.running)
            return root.runHeadline;
        if (root.failure !== null)
            return root.failure.title;
        switch (root.view.kind) {
        case "checking":
            return qsTr("Checking for updates…");
        case "update-running":
            // U41: no live process holds Omarchy's lock any more; the pane checks again.
            if (root.updates.staleRunning)
                return qsTr("The update has ended");
            return qsTr("An update is running in Omarchy’s terminal");
        case "up-to-date":
            return root.onlyOthers ? qsTr("System updates are available") : root.upToDateText;
        case "available":
            return root.hasReleases ? qsTr("Updates are available") : root.upToDateText;
        case "failed":
            return qsTr("Grassfield could not check for updates");
        case "blocking":
            return qsTr("Grassfield’s package repository cannot be used");
        case "repair":
            return qsTr("Grassfield updates need to be repaired");
        case "not-set-up":
            // A build without a host or key cannot set Grassfield's updates up; the system's are still offered.
            if (root.updates.buildReady)
                return qsTr("Grassfield updates are not set up");
            return root.hasReleases ? qsTr("Updates are available") : root.upToDateText;
        }
        return root.updates.channel === "custom" ? qsTr("Grassfield updates need to be repaired") : qsTr("Grassfield has not checked for updates yet");
    }

    readonly property string detail: {
        const installed = root.view.installed;
        if (root.stalled && root.failure !== null)
            return root.failure.detail;
        if (root.running)
            return root.runDetail;
        if (root.waiting && root.updates.lastAction !== "beta" && root.updates.lastAction !== "allow" && root.updates.lastAction !== "holdagain")
            return qsTr("Waiting for permission…");
        if (root.failure !== null)
            return root.failure.detail;
        switch (root.view.kind) {
        case "update-running":
            if (root.updates.staleRunning)
                return qsTr("Check for updates to see what is left to install.");
            return qsTr("Grassfield checks again when it has finished.");
        case "up-to-date":
        case "available":
            if (root.hasReleases)
                return root.updates.canUpdate ? (root.updates.snapshots ? qsTr("Update Now installs everything listed below. It asks for an administrator’s password and saves a snapshot first.")
                    : qsTr("Update Now installs everything listed below. It asks for an administrator’s password."))
                    : !root.updates.canUseTerminal ? qsTr("Update Now needs Grassfield’s update helper, which this system does not have.") : "";
            return installed.grassfield !== "" && installed.omarchy !== ""
                ? qsTr("Grassfield %1, Omarchy %2").arg(SoftwareUpdateLogic.displayVersion(installed.grassfield)).arg(SoftwareUpdateLogic.displayVersion(installed.omarchy))
                : "";
        case "failed":
            if (root.view.error === "offline")
                return qsTr("This computer is offline.");
            if (root.view.error === "clock")
                return qsTr("The date of this computer is wrong. No secure connection works without the right date.");
            // The checker's own message is a program's (English): the journal and Show Details only.
            return qsTr("The package servers did not answer.");
        case "blocking":
            if (root.canInstallWithout)
                return qsTr("The system’s own updates, listed below, can be installed here without it. In a terminal they stop until it works again, or until you turn Grassfield updates off.");
            return qsTr("Until it works again, every system update stops, security fixes included. Turn Grassfield updates off to update the system now; you can set them up again later.");
        case "repair":
            return qsTr("Omarchy rewrote the system’s package configuration, or it was changed by hand. Repair puts Grassfield’s repository back; it asks for an administrator’s password.");
        case "not-set-up":
            return root.updates.buildReady ? qsTr("Set Up adds Grassfield’s package repository to the system; it asks for an administrator’s password.")
                : qsTr("Grassfield’s own updates are not available in this build: it has no package repository or signing key yet.");
        }
        return root.view.repair ? qsTr("The system’s package configuration points Grassfield updates elsewhere. Repair puts Grassfield’s repository back; it asks for an administrator’s password.") : "";
    }

    // The status's symbol (none while a check or a run shows its own indicator).
    readonly property string glyph: {
        if (root.failure !== null)
            return "exclamationmark-triangle";
        switch (root.view.kind) {
        case "up-to-date":
            return root.withdrawnNow ? "info" : root.onlyOthers ? "arrow-down-circle" : "checkmark";
        case "available":
            return root.hasReleases ? "arrow-down-circle" : "checkmark";
        case "failed":
        case "blocking":
            return "exclamationmark-triangle";
        case "repair":
            return "wrench";
        case "not-set-up":
            return root.hasReleases ? "arrow-down-circle" : "info";
        }
        return "info";
    }

    // The fix of the status (U13, U22): "setup", "repair", "off" or "".
    readonly property string fix: {
        if (root.running)
            return "";
        // Off: the checker's not-set-up, or a failed check while grassfield-channel-set says off.
        if (root.view.kind === "not-set-up" || (root.view.kind === "failed" && root.updates.channel === "off"))
            return root.updates.buildReady ? "setup" : "";
        if (root.view.kind === "blocking")
            return "off";
        if (root.view.kind === "repair" || (root.view.repair && root.view.kind !== "checking" && root.view.kind !== "update-running"))
            return "repair";
        return "";
    }
    // Update Now can install what the list holds: the runner is installed, nothing runs, the repository can be used, the list
    // is not being checked again, and the last check worked (offline, or with servers that do not answer, it could only ask for
    // a password and fail: Check Now comes first then).
    readonly property bool canInstall: root.hasReleases && root.updates.canUpdate && !root.running
        && ["blocking", "checking", "failed"].indexOf(root.view.kind) < 0
    // U47: only Grassfield's repository fails, and the system's updates were read without it.
    readonly property bool canInstallWithout: root.view.withoutGrassfield && root.hasReleases && root.updates.canUpdate && !root.running
    readonly property bool startupBroken: root.updates.restartBlocked && root.updates.canUpdate
    // The one primary action: the startup files first; while blocking the update without Grassfield's repository, else Turn Off…;
    // Check Now after a check that failed; else Update Now when there is something to install, else the fix.
    readonly property string primary: {
        if (root.running)
            return "";
        if (root.startupBroken)
            return "startup";
        if (root.fix === "off")
            return root.canInstallWithout ? "without" : "off";
        if (root.canInstall)
            return "update";
        return root.fix === "" && root.view.kind === "failed" && !root.stalled ? (root.view.error === "clock" ? "date" : "check") : root.fix;
    }
    // The other action: Cancel while a run prepares (U45), the fix beside Update Now, or the hold's Allow… after a refusal.
    readonly property string secondary: {
        if (root.running)
            return root.run.cancellable || root.updates.cancelState === "asked" ? "cancel" : "";
        if (root.failure !== null && root.failure.action === "allow")
            return "allow";
        if (root.failure !== null && root.failure.action === "terminal" && root.updates.canUseTerminal)
            return "terminal";
        if (root.failure !== null && root.failure.action === "without" && root.primary !== "without")
            return "without";
        return root.primary === "update" || root.primary === "without" ? root.fix : "";
    }

    function label(action: string): string {
        switch (action) {
        case "update":
            return qsTr("Update Now");
        case "without":
            return qsTr("Update Without Grassfield");
        case "startup":
            return qsTr("Try Again");
        case "check":
            return qsTr("Check Now");
        case "date":
            return qsTr("Set the Date…");
        case "setup":
            return qsTr("Set Up…");
        case "repair":
            return qsTr("Repair…");
        case "off":
            return qsTr("Turn Off Grassfield Updates…");
        case "allow":
            return qsTr("Allow…");
        case "terminal":
            return qsTr("Update in Terminal…");
        case "cancel":
            return root.updates.cancelState === "asked" ? qsTr("Cancelling…") : qsTr("Cancel");
        }
        return "";
    }

    function act(action: string): void {
        switch (action) {
        case "update":
            root.updates.updateNow("");
            break;
        case "without":
        case "startup":
            root.updates.updateNow(action);
            break;
        case "check":
            root.updates.check();
            break;
        case "date":
            root.paneRequested("datetime");
            break;
        case "setup":
            root.updates.setChannel(root.updates.defaultChannel, "setup");
            break;
        case "repair":
            root.updates.setChannel("repair", "repair");
            break;
        case "off":
            root.updates.setChannel("off", "off");
            break;
        case "allow":
            root.updates.setHold(true);
            break;
        case "terminal":
            root.updates.updateInTerminal();
            break;
        case "cancel":
            root.updates.cancel();
            break;
        }
    }

    // An action of the status may wait: the polkit dialog of a channel change is up, or (Update Now) an update runs elsewhere.
    function enabledFor(action: string): bool {
        if (["update", "without", "startup", "terminal"].indexOf(action) >= 0)
            return !root.updates.updateRunning;
        if (action === "check")
            return !root.updates.checking;
        if (action === "cancel")
            return root.updates.cancelState === "";
        return !root.waiting;
    }

    // --- A channel or hold change that failed (U12): one written sentence, the Backend's translated reason, Show Details ----

    function changeFailure(action: string): string {
        const raw = action === "allow" || action === "holdagain" ? root.updates.holdError : root.updates.channelError;
        if (raw === "" || root.updates.lastAction !== action)
            return "";
        // The Backend's reason is already a written clause in the interface language (never the tool's words).
        const busy = raw === root.system.busyMark;
        const reason = raw === "-" || busy ? "" : raw;
        switch (action) {
        case "beta":
            return reason === "" ? qsTr("Beta updates were not changed.") : qsTr("Beta updates were not changed: %1").arg(reason);
        case "setup":
            return reason === "" ? qsTr("Grassfield updates were not set up.") : qsTr("Grassfield updates were not set up: %1").arg(reason);
        case "repair":
            return reason === "" ? qsTr("Grassfield updates were not repaired.") : qsTr("Grassfield updates were not repaired: %1").arg(reason);
        case "allow":
            return reason === "" ? qsTr("System updates were not allowed.") : qsTr("System updates were not allowed: %1").arg(reason);
        case "holdagain":
            return reason === "" ? qsTr("System updates were not held back.") : qsTr("System updates were not held back: %1").arg(reason);
        }
        return reason === "" ? qsTr("Grassfield updates were not turned off.") : qsTr("Grassfield updates were not turned off: %1").arg(reason);
    }
    // The failed change of the status group (Set Up…, Repair…, Turn Off…, Beta), of the hold row (Allow…, Hold Again).
    readonly property string channelFailure: root.changeFailure("setup") || root.changeFailure("repair") || root.changeFailure("off") || root.changeFailure("beta")
    readonly property string holdFailure: root.changeFailure("allow") || root.changeFailure("holdagain")

    Component.onCompleted: {
        root.updates.readRestart();
        root.updates.checkIfStale(Date.now());
    }

    // U14, U29: after an update, what finishes it. A restart covers a log out. When the update could not prepare the startup
    // files, the status says not to restart instead (failure above), and no restart is offered.
    SettingsGroup {
        visible: !root.updates.restartBlocked && (root.updates.restartNeeded || root.updates.logoutNeeded)

        SettingsRow {
            title: root.updates.restartNeeded ? qsTr("Restart to finish updating")
                : root.updates.grassfieldLogout ? qsTr("Log out to finish updating Grassfield") : qsTr("Log out to finish updating")
            subtitle: root.updates.restartNeeded ? qsTr("Part of the update is used only after the computer restarts.")
                : root.updates.grassfieldLogout ? qsTr("The new version of Grassfield starts when you log in again.")
                : qsTr("Some of the update is used only after you log in again.")

            Button {
                // Not while Update Now's run goes on: the system changes until it ends (its helper also blocks a shutdown).
                enabled: !root.running
                push: true
                text: root.updates.restartNeeded ? qsTr("Restart…") : qsTr("Log Out…")
                onClicked: root.endSessionRequested(root.updates.restartNeeded ? "restart" : "logout")
            }
        }
    }

    // The status (U44), the terminal's exception (U46), when the last check ran and Check Now (U8).
    SettingsGroup {
        UpdateStatus {
            id: status
            objectName: "updateStatus"
            text: root.headline
            detail: root.detail
            step: root.running && !root.stalled ? root.runStep : ""
            glyph: root.glyph
            // Never on a stuck run, nor on an update-running answer whose lock no live process holds (U41).
            busy: !root.running && !root.stalled && root.failure === null
                && (root.view.kind === "checking" || (root.view.kind === "update-running" && !root.updates.staleRunning))
            progress: root.running && !root.stalled
            percent: root.run.percent
            actionText: root.label(root.primary)
            actionDestructive: root.primary === "off"
            actionEnabled: root.enabledFor(root.primary)
            secondaryText: root.label(root.secondary)
            secondaryEnabled: root.enabledFor(root.secondary)
            alert: root.failure !== null || root.view.kind === "failed" || root.view.kind === "blocking"
            // Show Details: the run's logs after a failed run; the checker's message after a failed check.
            hasDetails: !root.running && ((root.failure !== null && root.failure.details) || (root.failure === null && root.checkerMessage !== ""))
            detailsText: !status.detailsShown ? "" : root.failure !== null ? root.updates.runDetails() : root.checkerMessage
            onActionTriggered: root.act(root.primary)
            onSecondaryTriggered: root.act(root.secondary)
        }

        UpdateNote {
            visible: root.terminalNote !== null
            glyph: "exclamationmark-triangle"
            text: root.terminalNote ? root.terminalNote.text : ""
            detail: root.terminalNote ? root.terminalNote.detail : ""
            // Not while an update runs (one started in the terminal included), nor without Omarchy's launcher.
            actionText: !root.terminalNote || !root.updates.canUseTerminal || root.updates.updateRunning ? ""
                : root.terminalNote.action === "finish" ? qsTr("Finish in Terminal…") : qsTr("Update in Terminal…")
            details: root.terminalNote && root.terminalNote.details ? root.updates.runDetails() : ""
            onActionTriggered: {
                if (root.terminalNote.action === "finish")
                    root.updates.finishInTerminal();
                else
                    root.updates.updateInTerminal();
            }
        }

        SettingsRow {
            title: root.view.kind === "checking" ? qsTr("Checking for updates…")
                : root.view.checkedAt > 0 ? qsTr("Last checked: %1").arg(root.when(root.view.checkedAt)) : qsTr("Not checked yet")
            subtitle: root.view.kind === "failed" && root.view.lastSuccessAt > 0 ? qsTr("Last successful check: %1").arg(root.when(root.view.lastSuccessAt)) : ""

            Button {
                // The status's own button already says it after a check that failed.
                visible: root.primary !== "check"
                push: true
                text: qsTr("Check Now")
                // Never held back by the stored state alone: a stale update-running is cleared by a check.
                enabled: !root.updates.checking
                onClicked: root.updates.check()
            }
        }
    }

    StateMessage {
        visible: root.channelFailure !== ""
        x: Tokens.spacingMd
        width: parent ? parent.width - 2 * Tokens.spacingMd : implicitWidth
        leading: true
        alert: true
        text: root.channelFailure
        details: (root.system.details ?? {})[root.updates.channelTag] ?? ""
    }

    // What will change (U21): Grassfield's release with its notes, Omarchy's, the other packages; the staged rollout and a
    // withdrawn release (ADR-0050, U35-U37).
    SettingsGroup {
        visible: root.hasReleases || root.view.rollout.staged !== null || root.withdrawnNow
        caption: qsTr("What will change")
        // Q-40: the size of what will change, when the checker could plan it.
        footnote: root.view.downloadSize > 0 ? qsTr("Up to %1 to download.").arg(root.sizeText(root.view.downloadSize)) : ""

        SettingsRow {
            visible: root.view.grassfield !== null
            symbol: "grassfield-logo"
            symbolColor: Appearance.dark ? Tokens.colorDark.accent : Tokens.colorLight.accent
            // The mark's tile in the brand green, as General > About's (ADR-0040 ID-11; review of 5391761).
            title: root.view.grassfield ? qsTr("Grassfield %1").arg(SoftwareUpdateLogic.releaseName(root.view.grassfield.available, root.view.grassfield.installed)) : ""
            // ADR-0050 (U36): a release its descriptor marks as a security release says so.
            subtitle: !root.view.grassfield ? ""
                : root.view.rollout.security ? qsTr("Important security update. Installed: %1").arg(SoftwareUpdateLogic.displayVersion(root.view.grassfield.installed))
                : qsTr("Installed: %1").arg(SoftwareUpdateLogic.displayVersion(root.view.grassfield.installed))
            valueText: root.sizeText(root.view.grassfieldSize)

            Button {
                push: true
                text: qsTr("Release Notes…")
                onClicked: root.infoRequested("notes")
            }
        }
        // The staged rollout (ADR-0050, U35): a newer release still being released gradually, which the database this
        // computer syncs does not offer yet. No button: it is installed once offered.
        SettingsRow {
            visible: root.view.rollout.staged !== null && !root.running
            symbol: "grassfield-logo"
            symbolColor: Appearance.dark ? Tokens.colorDark.accent : Tokens.colorLight.accent
            title: !root.view.rollout.staged ? ""
                : root.view.rollout.staged.security ? qsTr("Grassfield %1 is an important security update.").arg(SoftwareUpdateLogic.releaseName(root.view.rollout.staged.version, root.view.installed.grassfield))
                : qsTr("Grassfield %1 is being released gradually.").arg(SoftwareUpdateLogic.releaseName(root.view.rollout.staged.version, root.view.installed.grassfield))
            subtitle: qsTr("It will be offered to this computer soon.")
        }
        // The installed release was withdrawn (ADR-0050, U37), while no newer one is offered yet.
        SettingsRow {
            visible: root.withdrawnNow
            symbol: "grassfield-logo"
            symbolColor: Appearance.dark ? Tokens.colorDark.accent : Tokens.colorLight.accent
            title: qsTr("A corrected version is on its way.")
            subtitle: qsTr("It will be offered to this computer as soon as it’s ready.")
        }
        SettingsRow {
            visible: root.view.omarchy !== null
            symbol: "laptop"
            title: root.view.omarchy ? qsTr("Omarchy %1").arg(SoftwareUpdateLogic.displayVersion(root.view.omarchy.available)) : ""
            subtitle: qsTr("Omarchy’s release notes are on its project page.")
            valueText: root.sizeText(root.view.omarchySize)
        }
        SettingsRow {
            visible: root.view.others > 0
            symbol: "grid"
            title: root.view.others === 1 ? qsTr("1 other update") : qsTr("%n other updates", "", root.view.others)
            subtitle: root.onlyOthers ? qsTr("Fixes and improvements for the rest of the system.") : qsTr("System packages, installed with the rest.")
            valueText: root.sizeText(root.othersSize)

            Button {
                push: true
                text: qsTr("Show All…")
                Accessible.description: qsTr("The other updates, by name")
                onClicked: root.infoRequested("others")
            }
        }
    }

    // The options (U7, U12, U13): plain switch rows, each with the line that says what it does.
    SettingsGroup {
        caption: qsTr("Options")

        SettingsRow {
            title: qsTr("Check for updates automatically")
            subtitle: qsTr("Grassfield tells you when it finds updates. It never downloads or installs anything by itself.")

            Toggle {
                accessibleName: qsTr("Check for updates automatically")
                checked: root.store.value("updates.automaticCheck") === true
                onToggled: c => root.store.set("updates.automaticCheck", c)
            }
        }
        SettingsRow {
            visible: root.updates.buildReady || root.setUp
            title: qsTr("Beta versions of Grassfield")
            subtitle: root.waiting && root.updates.lastAction === "beta" ? qsTr("Waiting for permission…")
                : !root.setUp ? qsTr("Set up Grassfield updates first.")
                : root.betaLocked ? qsTr("Beta updates stay on while a beta version of Grassfield is installed. You can turn them off once the release is installed.")
                : qsTr("Get the next version of Grassfield before its release. Turning this off keeps the version you have until a newer one is released.")

            Toggle {
                accessibleName: qsTr("Beta versions of Grassfield")
                // The value follows /etc/pacman.d/grassfield.conf (watched): it changes when the change is made (U12).
                checked: root.updates.channel === "beta"
                enabled: root.setUp && !root.waiting && !root.betaLocked
                onToggled: c => root.updates.setChannel(c ? "beta" : "stable", "beta")
            }
        }
        SettingsRow {
            visible: root.setUp && root.fix !== "off"
            title: qsTr("Grassfield’s own updates")
            subtitle: qsTr("Turning them off removes Grassfield’s package repository from the system; nothing installed is removed.")

            Button {
                push: true
                destructive: true
                enabled: !root.waiting
                text: qsTr("Turn Off Grassfield Updates…")
                onClicked: root.updates.setChannel("off", "off")
            }
        }
    }

    // ADR-0041 step 2a: Qt and Quickshell are held at the versions this Grassfield was built for (grassfield-hold), so a system
    // update that would break the desktop waits for the Grassfield built for it. One row: "Allow…" swaps the hold for its
    // twin in one root transaction, "Hold Again" swaps back. Once the system moved past the versions, holding again waits for
    // the next Grassfield update (its hold then matches). Hidden on a build with no hold (an older install).
    SettingsGroup {
        visible: root.updates.hold === "held" || root.updates.hold === "allowed" || root.updates.hold === "allowed-moved"

        SettingsRow {
            title: qsTr("System updates Grassfield hasn’t tested")
            subtitle: root.waiting && (root.updates.lastAction === "allow" || root.updates.lastAction === "holdagain") ? qsTr("Waiting for permission…")
                : root.updates.hold === "held" ? qsTr("They wait until Grassfield is ready for them, so an update can’t stop the desktop from working. Security fixes for Qt and Quickshell wait too.")
                : root.updates.hold === "allowed" ? qsTr("They are installed with the system’s updates. Grassfield may stop working until its next version arrives.")
                : qsTr("Your system already moved past the versions this Grassfield was built for. Holding comes back with the next Grassfield update.")

            Button {
                enabled: !root.waiting && !root.running && root.updates.hold !== "allowed-moved"
                push: true
                text: root.updates.hold === "held" ? qsTr("Allow…") : qsTr("Hold Again")
                onClicked: root.updates.setHold(root.updates.hold === "held")
            }
        }
    }

    StateMessage {
        visible: root.holdFailure !== ""
        x: Tokens.spacingMd
        width: parent ? parent.width - 2 * Tokens.spacingMd : implicitWidth
        leading: true
        alert: true
        text: root.holdFailure
        details: (root.system.details ?? {})[root.updates.holdTag] ?? ""
    }

    SnapshotGroup {
        backend: root.system?.backend ?? null
        configured: root.updates.snapshots
        onSetupRequested: id => root.setupRequested(id)
    }

    FirmwareGroup {
        backend: root.system?.backend ?? null
        system: root.system
        onSetupRequested: id => root.setupRequested(id)
    }

    ErrorNote {
        system: root.system
        tag: "firmware.act"
        what: qsTr("The firmware updates could not be looked for")
    }

    DevNote {
        system: root.system
    }
}
