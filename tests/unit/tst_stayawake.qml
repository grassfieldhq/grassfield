import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/services/StayAwakeLogic.js" as Logic

// Stay Awake's decisions (R-6.14.8, ADR-0079 section 3.4; docs/specs/controlcenter.md "Stay Awake"): how long each choice lasts,
// when its time is over, and how low the battery is. The service with the real lease is tests/shell/stay_awake.sh.
TestCase {
    name: "StayAwake"

    readonly property var durations: ({halfHour: Tokens.stayAwakeHalfHourMs, hour: Tokens.stayAwakeHourMs, twoHours: Tokens.stayAwakeTwoHoursMs})
    readonly property double t0: 1.8e12
    readonly property int minute: 60000

    function test_theChoicesLastWhatTheySay() {
        compare(Logic.CHOICES, ["halfHour", "hour", "twoHours", "always"]);
        compare(Logic.CHOICES.map(c => Logic.durationMs(c, durations) / minute), [30, 60, 120, 0]);
    }

    function test_itsTimeEndsOnTheFirstClockToSaySo() {
        const ms = 30 * minute;
        verify(!Logic.timeOver(ms, 0, t0 + ms, t0));
        verify(!Logic.timeOver(ms, ms - 1, t0 + ms, t0 + ms - 1));
        verify(Logic.timeOver(ms, ms, t0 + ms, t0 + ms));
        // The clock set back an hour prolongs nothing; time asleep (or the clock set forward) counts.
        verify(Logic.timeOver(ms, ms, t0 + ms, t0 - 60 * minute));
        verify(Logic.timeOver(ms, 5 * minute, t0 + ms, t0 + ms));
        // Until it is turned off: no time ends it.
        verify(!Logic.timeOver(0, 1e9, 0, t0));
    }

    function test_theEndIsLookedAt() {
        compare(Logic.nextCheckMs(120 * minute, 0, minute), minute, "at most the check period");
        compare(Logic.nextCheckMs(30 * minute, 30 * minute - 5000, minute), 5000, "then what is left");
        compare(Logic.nextCheckMs(30 * minute, 30 * minute, minute), 1000, "never a spinning timer");
    }

    function test_howLowTheBatteryIs() {
        compare(Logic.batteryStep(true, "battery", "normal"), 0);
        compare(Logic.batteryStep(true, "battery", "low"), 1);
        compare(Logic.batteryStep(true, "battery", "critical"), 2);
        compare(Logic.batteryStep(true, "adapter", "low"), 0, "plugged in: no warning");
        compare(Logic.batteryStep(false, "battery", "critical"), 0, "no battery");
    }
}
