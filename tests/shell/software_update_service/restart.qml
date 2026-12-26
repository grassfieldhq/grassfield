import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// ADR-0041 step 2b (U31), the crash-restart scenario (the integrator's review of 9043ac4, major 2): the shell crashed and
// Restart=always brought it back after a toolkit package was replaced under the session. Run by
// tests/shell/software_update_service.sh with HYPRLAND_INSTANCE_SIGNATURE naming the session's start (10:00) and a stored
// file whose toolkit lists qt6-base installed at 11:00, the log out due and its announcement marked: at load the log out is
// due again (the session's start, not this shell's; GF-083's own flag is this shell's to re-derive), and a check with the
// same answer announces nothing more. Then U48: the root helper's last run left startup files it could not prepare: this shell knows
// it at load, the confirmations of Restart and Shut Down say so and do not count down, Log Out's still does; prepared since, the
// next run's end takes the warning away. Prints
// "software-update-restart: PASS" or FAIL <why>.
ShellRoot {
    id: root

    readonly property string fake: Quickshell.env("FAKE")
    property int announced: 0
    property int phase: 0

    Connections {
        target: SoftwareUpdate

        function onAnnounce(kind: string, version: string, installed: string): void {
            root.announced++;
        }
    }

    FileView {
        id: stateFile
        path: SoftwareUpdate.statePath
        printErrors: false
        blockLoading: true
    }

    FileView {
        id: lastRun
        path: SoftwareUpdate.helperFolder + "/last"
        printErrors: false
        blockLoading: true
    }

    function saved(): var {
        stateFile.reload();
        try {
            return JSON.parse(stateFile.text() || "{}");
        } catch (e) {
            return {};
        }
    }

    function fail(why: string): void {
        console.log("software-update-restart: FAIL " + why);
        Qt.quit();
    }

    Timer {
        interval: 200
        repeat: true
        running: true
        property int waited: 0
        onTriggered: {
            waited += interval;
            if (root.phase === 0) {
                if (!SoftwareUpdate.loaded) {
                    if (waited > 15000)
                        root.fail("never loaded");
                    return;
                }
                const start = Date.parse("2026-10-28T10:00:00Z");
                if (SoftwareUpdate.sessionStartedAt !== start)
                    return root.fail("the session's start is " + SoftwareUpdate.sessionStartedAt + ", not the signature's " + start);
                if (!SoftwareUpdate.toolkitLogout)
                    return root.fail("the log out is not due again at load");
                if (root.saved().toolkitLogout !== true)
                    return root.fail("the file lost the toolkit's log out: " + JSON.stringify(root.saved()));
                if (!SoftwareUpdate.startupFilesFailed)
                    return root.fail("the startup files the last update could not prepare are not known at load (folder " + SoftwareUpdate.helperFolder + ")");
                for (const action of ["restart", "shutdown", "logout"]) {
                    Popups.confirm("Sure?", "", "Yes", action, {}, true, "");
                    const warned = Popups.data.warned === true && String(Popups.data.message).indexOf("could not prepare the startup files") > 0;
                    if (warned !== (action !== "logout"))
                        return root.fail(action + ": warned " + warned);
                }
                Popups.close();
                lastRun.setText("11111111111111111111111111111111\n");
                root.phase = 1;
                waited = 0;
                SoftwareUpdate.request("omarchy");
                return;
            }
            if (root.phase === 1 && !SoftwareUpdate.checking) {
                SoftwareUpdate.readStartupFiles();
                root.phase = 2;
                return;
            }
            if (SoftwareUpdate.checking || waited < 1000) {
                if (waited > 15000)
                    root.fail("the check never ended");
                return;
            }
            stop();
            if (SoftwareUpdate.startupFilesFailed)
                return root.fail("still warned after a run that prepared them");
            const ok = root.announced === 0 && SoftwareUpdate.toolkitLogout && root.saved().toolkitLogout === true;
            console.log(ok ? "software-update-restart: PASS" : "software-update-restart: FAIL announced " + root.announced + ", due " + SoftwareUpdate.toolkitLogout + ", file " + JSON.stringify(root.saved()));
            Qt.quit();
        }
    }
}
