pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.security.idle
import "lib/MonitorRecovery.js" as MonitorRecovery

// Did the displays come back? (audit 2.1 to 2.3; shell/security/idle/DisplayCheck.qml), on the real DisplayCheck against the fake
// Hyprland of tests/security/display_check.sh. DISPLAY_CHECK_SCENARIO:
//  wake    the displays meant off at first (nothing is checked or sent), then on: DP-2 is off in Hyprland's answer; one
//          recovery brings it back and the check ends;
//  resume  a resume (afterResume): its first check (2 s) finds DP-2 off and brings it back, its last one (8 s) finds every
//          display back; the display that came back is never re-applied (a re-apply is a visible blink);
//  never   DP-2 never gets a mode and DP-9 (listed, gone from the compositor) never comes back: three recoveries, then the
//          check gives up and leaves the next "on" free (unverified);
//  black   DP-2 is listed on at its size, but the plugin's answer says its output presented no frame: one recovery brings it
//          back; first, MonitorRecovery.presentedOf and failing on fixed answers;
//  blind   the same, with a plugin that has no such answer: nothing is recovered (the list alone says every display is back).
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

    // MonitorRecovery's reading of the plugin's answer and its use (pure; the run below covers the requests).
    function checkParsing(): void {
        const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
        for (const reply of ["unknown request", "", "[]", "ok", "{", "null", "{\"v\":\"gfc/1\",\"type\":\"error\"}",
                 "{\"v\":\"gfc/2\",\"type\":\"presented\",\"monitors\":{}}", "{\"v\":\"gfc/1\",\"type\":\"frames\",\"monitors\":{}}",
                 "{\"v\":\"gfc/1\",\"type\":\"presented\",\"monitors\":[]}", "{\"v\":\"gfc/1\",\"type\":\"presented\"}"])
            root.check("presentedOf(" + reply + ") is no answer", MonitorRecovery.presentedOf(reply) === null);
        root.check("presentedOf keeps booleans of valid names only",
            same(MonitorRecovery.presentedOf("{\"v\":\"gfc/1\",\"type\":\"presented\",\"monitors\":{\"DP-2\":false,\"GF-REF\":true,\"DP 3\":false,\"DP-4\":0,\"DP-5\":\"false\",\"DP\\\"6\":false}}"),
                {"DP-2": false, "GF-REF": true}));
        root.check("presentedOf of an empty answer names nothing", same(MonitorRecovery.presentedOf("{\"v\":\"gfc/1\",\"type\":\"presented\",\"monitors\":{}}"), {}));
        const on = {name: "DP-2", dpmsStatus: true, width: 2560, height: 1440, disabled: false};
        root.check("on at its size without a presented frame: not back (no frame)", same(MonitorRecovery.failing([on], {"DP-2": false}), [{name: "DP-2", why: "no frame"}]));
        root.check("on with a presented frame: back", same(MonitorRecovery.failing([on], {"DP-2": true}), []));
        root.check("no answer: the list alone", same(MonitorRecovery.failing([on], null), []) && same(MonitorRecovery.failing([on]), []));
        root.check("a monitor the answer does not name: the list alone", same(MonitorRecovery.failing([on], {"GF-REF": false}), []));
        root.check("off stays off whatever the answer", same(MonitorRecovery.failing([Object.assign({}, on, {dpmsStatus: false})], {"DP-2": true}), [{name: "DP-2", why: "off"}]));
        root.check("no mode stays no mode", same(MonitorRecovery.failing([Object.assign({}, on, {width: 0, height: 0})], {"DP-2": false}), [{name: "DP-2", why: "no mode"}]));
        root.check("a disabled monitor is not wanted on", same(MonitorRecovery.failing([Object.assign({}, on, {disabled: true})], {"DP-2": false}), []));
        root.check("an inherited name is no answer", same(MonitorRecovery.failing([Object.assign({}, on, {name: "constructor"})], {}), []));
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
            if (root.scenario === "black" && root.ticks === 1)
                root.checkParsing();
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
            if ((root.scenario === "wake" || root.scenario === "black") && root.ticks === 50) {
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
            if (root.scenario === "blind" && root.ticks === 40) {
                root.check("without the plugin's answer no recovery, and the check ends", root.maxAttempts === 0 && displayCheck.reason === "" && !displayCheck.unverified && !displayCheck.checking);
                root.finish();
            }
            if (root.scenario === "never" && root.ticks === 85) {
                root.check("three recoveries, then the check gives up and the next on is free", root.maxAttempts === 3 && displayCheck.unverified && displayCheck.reason === "" && !displayCheck.checking);
                root.finish();
            }
        }
    }
}
