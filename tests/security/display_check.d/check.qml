pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.security.idle

// Did the displays come back? (audit 2.1 to 2.3; shell/security/idle/DisplayCheck.qml), on the real DisplayCheck against the fake
// Hyprland of tests/security/display_check.sh. DISPLAY_CHECK_SCENARIO:
//  wake    the displays meant off at first (nothing is checked or sent), then on: DP-2 is off in Hyprland's answer; one
//          recovery brings it back and the check ends;
//  resume  a resume (afterResume): its first check (2 s) finds DP-2 off and brings it back, its last one (8 s) finds every
//          display back; the display that came back is never re-applied (a re-apply is a visible blink);
//  never   DP-2 never gets a mode and DP-9 (listed, gone from the compositor) never comes back: three recoveries, then the
//          check gives up and leaves the next "on" free (unverified).
// Prints "display-check: PASS" or the failing checks.
ShellRoot {
    id: root

    readonly property string scenario: Quickshell.env("DISPLAY_CHECK_SCENARIO") || "wake"
    property int ticks: 0
    property int maxAttempts: 0
    property var failures: []

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name + " (attempts " + displayCheck.attempts + ", max " + root.maxAttempts + ", unverified " + displayCheck.unverified + ", reason '" + displayCheck.reason + "')");
    }

    DisplayCheck {
        id: displayCheck
        displaysOff: true
        sleeping: false
        onAttemptsChanged: root.maxAttempts = Math.max(root.maxAttempts, displayCheck.attempts)
    }

    function finish(): void {
        console.log(root.failures.length === 0 ? "display-check: PASS (" + root.scenario + ")" : "display-check: FAIL (" + root.scenario + ") " + root.failures.join("; "));
        Qt.quit();
    }

    Timer {
        interval: 200
        repeat: true
        running: true
        onTriggered: {
            root.ticks++;
            // Meant off: a check asked now does nothing.
            if (root.ticks === 3)
                displayCheck.verify("a test wake while the displays are off", 200);
            if (root.ticks === 7) {
                root.check("nothing is checked or sent while the displays are meant off", !displayCheck.checking && displayCheck.attempts === 0 && displayCheck.reason === "");
                displayCheck.displaysOff = false;
                if (root.scenario === "resume")
                    displayCheck.afterResume();
                else
                    displayCheck.verify("the test wake", 2000);
            }
            if (root.scenario === "wake" && root.ticks === 50) {
                root.check("one recovery, then every display is back", root.maxAttempts === 1 && displayCheck.reason === "" && !displayCheck.unverified && !displayCheck.checking);
                root.finish();
            }
            if (root.scenario === "resume") {
                if (root.ticks === 45)
                    root.check("the resume's first check brought DP-2 back", root.maxAttempts === 1 && displayCheck.reason === "");
                if (root.ticks === 60) {
                    root.check("the resume's last check found every display back (no recovery)", displayCheck.attempts === 0 && displayCheck.reason === "");
                    root.check("nothing left running", !displayCheck.checking && !displayCheck.unverified);
                    root.finish();
                }
            }
            if (root.scenario === "never" && root.ticks === 85) {
                root.check("three recoveries, then the check gives up and the next on is free", root.maxAttempts === 3 && displayCheck.unverified && displayCheck.reason === "" && !displayCheck.checking);
                root.finish();
            }
        }
    }
}
