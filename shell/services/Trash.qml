pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "AppLaunch.js" as AppLaunch

// Trash state for the Dock: empty or not, from ~/.local/share/Trash/files (in a dev session the isolated
// trash under .dev/apps-home, where the shell's own trash actions put files; ADR-0011).
// Event-driven: `gio monitor --dir` reports changes, also of a folder that does not exist yet (it reports its creation: on a
// new account the first item trashed fills the icon); a check also runs at start and on demand.
// The only modification is emptyNow(), called after the Dock menu's confirmation.
Singleton {
    id: root

    readonly property string filesPath: {
        if (Apps.devSession)
            return Apps.appsHome + "/data/Trash/files";
        const xdg = Quickshell.env("XDG_DATA_HOME");
        return (xdg ? xdg : Quickshell.env("HOME") + "/.local/share") + "/Trash/files";
    }

    property bool empty: true

    function refresh(): void {
        check.ask();
        if (!monitor.running) {
            monitor.failures = 0;
            monitor.running = true;
        }
    }

    // Open the trash in the default file manager. trash:/ (not trash:///): the address KIO announces the Trash's changes under,
    // so the Files window it opens follows them (audit 2026-11-30, 3.1; gio reads both). A dev session never opens it: it is
    // served by the owner's session and would show (and empty) the real trash. It opens the isolated trash folder as a plain
    // directory instead, and the dev open policy starts Grassfield Files on it (Apps.openDetached; never the default handler,
    // ADR-0011).
    function open(): void {
        Apps.openDetached(["gio", "open", Apps.devSession ? root.filesPath : "trash:/"]);
    }

    // Empty Trash (Dock Trash menu; only after its confirmation). The one place that deletes from the trash: a real session asks
    // KIO (`ktrash6 --empty`, every trash of the user; KIO records the Trash as empty and tells the open Trash windows), a dev
    // session removes the contents of the isolated trash only (AppLaunch.emptyTrashArgv, ADR-0011), never the owner's. The
    // "emptied" sound plays only once the command succeeded.
    function emptyNow(): void {
        const argv = AppLaunch.emptyTrashArgv(Apps.devSession, Apps.appsHome);
        if (argv === null) {
            console.warn("grassfield-shell: empty trash refused, no isolated trash directory");
            return;
        }
        if (emptier.running) {
            console.warn("grassfield-shell: empty trash already running");
            return;
        }
        emptier.command = argv;
        emptier.running = true;
    }

    // The monitor reports the deletions; this covers a change it missed while it was being started again.
    Timer {
        id: refreshTimer
        interval: 800
        onTriggered: root.refresh()
    }

    // A monitor that ended (gio failed, the folder's file system went away) starts again after a pause; after a few failures in
    // a row without a single event it waits for the next refresh() (the Dock's hover) instead of starting gio over and over.
    Timer {
        id: monitorRetry
        interval: 5000
        onTriggered: {
            if (!monitor.running)
                monitor.running = true;
        }
    }

    Process {
        id: emptier
        // A failure is said (Failures: one notice in the Feed), never silent (UI audit 2026-12-09, section 10.6).
        onExited: exitCode => {
            if (exitCode === 0)
                Sounds.play("trash-empty");
            else
                Failures.report("trash", "", (emptier.command[0] || "") + " exit status " + exitCode);
            refreshTimer.restart();
        }
    }

    Component.onCompleted: refresh()

    Process {
        id: check
        // Set when the trash changed while the check was running (starting it then does nothing): run it once more.
        property bool again: false

        function ask(): void {
            if (check.running)
                check.again = true;
            else
                check.running = true;
        }

        command: ["find", root.filesPath, "-mindepth", "1", "-maxdepth", "1", "-print", "-quit"]
        stdout: StdioCollector {
            // A missing directory prints nothing on stdout: that is an empty trash.
            onStreamFinished: root.empty = text.trim() === ""
        }
        onRunningChanged: {
            if (!running && again) {
                again = false;
                running = true;
            }
        }
    }

    Process {
        id: monitor
        // Failures in a row without an event (monitorRetry).
        property int failures: 0
        readonly property int maxFailures: 3

        // pdeathsig: the monitor dies with the shell even on SIGKILL. --dir: a folder that does not exist yet is watched for
        // its creation (without it gio exits at once, and the icon stopped following the trash on a new account).
        command: ["setpriv", "--pdeathsig", "KILL", "--", "gio", "monitor", "--dir", root.filesPath]
        stdout: SplitParser {
            onRead: {
                monitor.failures = 0;
                check.ask();
            }
        }
        onRunningChanged: {
            if (running)
                return;
            check.ask();
            if (failures < maxFailures) {
                failures += 1;
                monitorRetry.restart();
            }
        }
    }
}
