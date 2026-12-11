import QtQuick
import QtTest
import "../../shell/notifications/CalmMode.js" as CalmMode

// Calm (cahier des charges section 13, Q-42: Calm and the former Quiet are one mode, with its schedules and its exceptions;
// docs/specs/notifications.md N8): for a while (docs/specs/command-palette.md B7), on a schedule, the allowed apps, and the file
// that lets a shell restart keep the deadline and the handled window. The durations are the notification.calm* tokens (the
// tests pass the token values).
TestCase {
    name: "CalmMode"

    readonly property real hourMs: 3600000
    readonly property int tomorrowHour: 8
    readonly property real checkMs: 60000

    function dl(kind, now) {
        return CalmMode.deadline(kind, now, hourMs, tomorrowHour);
    }

    function test_deadlines() {
        const now = new Date(2026, 10, 23, 22, 30, 0).getTime();
        compare(dl("hour", now), now + hourMs);
        compare(dl("tomorrow", now), new Date(2026, 10, 24, 8, 0, 0).getTime());
        // The next 08:00: this morning when it is still ahead (00:05 and 07:00), else tomorrow's (exactly 08:00 too).
        compare(dl("tomorrow", new Date(2026, 10, 24, 0, 5, 0).getTime()), new Date(2026, 10, 24, 8, 0, 0).getTime());
        compare(dl("tomorrow", new Date(2026, 10, 24, 7, 0, 0).getTime()), new Date(2026, 10, 24, 8, 0, 0).getTime());
        compare(dl("tomorrow", new Date(2026, 10, 24, 8, 0, 0).getTime()), new Date(2026, 10, 25, 8, 0, 0).getTime());
        compare(dl("never", now), 0);
    }

    function test_step() {
        const now = 1000000;
        const until = now + hourMs;
        compare(CalmMode.step(0, true, now), "none");
        compare(CalmMode.step(until, true, now), "wait");
        compare(CalmMode.step(until, true, until), "expire");
        compare(CalmMode.step(until, true, until + 5 * hourMs), "expire");   // a resume long after the deadline
        compare(CalmMode.step(until, false, now), "clear");                  // turned off another way: forgotten
    }

    function test_nextCheck() {
        compare(CalmMode.nextCheckMs(1000000 + 5000, 1000000, checkMs), 5000);
        compare(CalmMode.nextCheckMs(1000000 + hourMs, 1000000, checkMs), checkMs);
        compare(CalmMode.nextCheckMs(1000000 + 10, 1000000, checkMs), 1000);   // never a busy loop
        compare(CalmMode.nextCheckMs(1000000 - 10, 1000000, checkMs), 1000);
    }

    function test_fileRoundTripAndDamage() {
        compare(CalmMode.parse(CalmMode.serialize(1234567890123, 0), 1234567890123 - 1000), 1234567890123);
        compare(CalmMode.parse(CalmMode.serialize(0, 0), 5), 0);
        for (const bad of ["", "nope", "[]", "null", '{"until":"x"}', '{"until":-5}', '{"until":1e999}', '{"until":null}', '{}'])
            compare(CalmMode.parse(bad, 5), 0, bad);
    }

    // What Notifications does around a restart: the file is read back, then decided against the switch once the settings are in.
    function test_restartMidPeriodKeepsAndExpiresAtTheDeadline() {
        const start = new Date(2026, 10, 23, 22, 30, 0).getTime();
        const until = dl("hour", start);
        const back = CalmMode.parse(CalmMode.serialize(until, 0), start + 20 * 60000);
        compare(back, until);
        compare(CalmMode.step(back, true, start + 20 * 60000), "wait");   // restarted 20 minutes in: kept
        compare(CalmMode.step(back, true, until - 1), "wait");
        compare(CalmMode.step(back, true, until), "expire");              // ends at the deadline
    }

    function test_restartAfterTheDeadlineTurnsItOff() {
        const start = new Date(2026, 10, 23, 22, 30, 0).getTime();
        const back = CalmMode.parse(CalmMode.serialize(dl("hour", start), 0), start + 3 * hourMs);
        compare(CalmMode.step(back, true, start + 3 * hourMs), "expire");
    }

    function test_restartAfterItWasTurnedOffForgetsTheDeadline() {
        const start = new Date(2026, 10, 23, 22, 30, 0).getTime();
        const back = CalmMode.parse(CalmMode.serialize(dl("hour", start), 0), start + 60000);
        compare(CalmMode.step(back, false, start + 60000), "clear");
    }

    // A damaged or hand-edited file never sets a far deadline: Calm stays as the person set it.
    function test_farOrNonFiniteDeadlinesAreNoDeadline() {
        const now = 1000000000000;
        compare(CalmMode.parse('{"until":1e300}', now), 0);
        compare(CalmMode.parse('{"until":' + (now + 49 * hourMs) + '}', now), 0);
        compare(CalmMode.parse('{"until":' + (now + 47 * hourMs) + '}', now), now + 47 * hourMs);
        compare(CalmMode.parse('{"until":' + (now - hourMs) + '}', now), now - hourMs);   // past: still ends Calm at start
    }

    // ---- the schedule ----

    readonly property var night: ({from: 22 * 60, until: 7 * 60, days: "everyDay"})

    function at(y, m, d, hh, mm) {
        return new Date(y, m, d, hh, mm, 0, 0).getTime();
    }

    function test_windowAcrossMidnight() {
        // 2026-12-10 is a Thursday.
        compare(CalmMode.windowAt(at(2026, 11, 10, 21, 59), night), null);
        compare(CalmMode.windowAt(at(2026, 11, 10, 22, 0), night), {start: at(2026, 11, 10, 22, 0), end: at(2026, 11, 11, 7, 0)});
        compare(CalmMode.windowAt(at(2026, 11, 11, 6, 59), night), {start: at(2026, 11, 10, 22, 0), end: at(2026, 11, 11, 7, 0)}, "started yesterday");
        compare(CalmMode.windowAt(at(2026, 11, 11, 7, 0), night), null, "the end is not in the window");
    }

    function test_windowWithinADayAndAWholeDay() {
        const lunch = {from: 12 * 60, until: 13 * 60 + 30, days: "everyDay"};
        compare(CalmMode.windowAt(at(2026, 11, 10, 12, 30), lunch), {start: at(2026, 11, 10, 12, 0), end: at(2026, 11, 10, 13, 30)});
        compare(CalmMode.windowAt(at(2026, 11, 10, 13, 30), lunch), null);
        const whole = {from: 9 * 60, until: 9 * 60, days: "everyDay"};
        compare(CalmMode.windowAt(at(2026, 11, 10, 8, 0), whole), {start: at(2026, 11, 9, 9, 0), end: at(2026, 11, 10, 9, 0)}, "equal ends: a whole day");
    }

    // The days name the day a window starts on: Friday night is a weekday's, Sunday night a weekend's.
    function test_days() {
        const weekdays = Object.assign({}, night, {days: "weekdays"});
        const weekends = Object.assign({}, night, {days: "weekends"});
        verify(CalmMode.windowAt(at(2026, 11, 11, 23, 0), weekdays) !== null, "Friday 23:00");
        verify(CalmMode.windowAt(at(2026, 11, 12, 6, 0), weekdays) !== null, "Saturday 06:00, from Friday");
        compare(CalmMode.windowAt(at(2026, 11, 12, 23, 0), weekdays), null, "Saturday 23:00");
        compare(CalmMode.windowAt(at(2026, 11, 14, 6, 0), weekdays), null, "Monday 06:00, from Sunday");
        verify(CalmMode.windowAt(at(2026, 11, 13, 23, 0), weekends) !== null, "Sunday 23:00");
        compare(CalmMode.windowAt(at(2026, 11, 10, 23, 0), weekends), null, "Thursday 23:00");
        verify(CalmMode.windowAt(at(2026, 11, 10, 23, 0), Object.assign({}, night, {days: "nonsense"})) !== null, "unknown days: every day");
    }

    function test_nextStart() {
        compare(CalmMode.nextStart(at(2026, 11, 10, 8, 0), night), at(2026, 11, 10, 22, 0));
        compare(CalmMode.nextStart(at(2026, 11, 10, 22, 0), night), at(2026, 11, 11, 22, 0));
        // Thursday morning, weekends only: Saturday 22:00.
        compare(CalmMode.nextStart(at(2026, 11, 10, 8, 0), Object.assign({}, night, {days: "weekends"})), at(2026, 11, 12, 22, 0));
    }

    // At the start Calm turns on until the end; turned off by hand in the window it stays off (the window is handled); the
    // next window turns it on again. Already on by hand: it stays as it is, with no deadline.
    function test_scheduleStep() {
        const start = at(2026, 11, 10, 22, 0);
        const end = at(2026, 11, 11, 7, 0);
        compare(CalmMode.scheduleStep(start, false, night, 0, false), {turnOn: false, until: 0, handled: 0}, "not scheduled");
        compare(CalmMode.scheduleStep(start - 60000, true, night, 0, false), {turnOn: false, until: 0, handled: 0}, "before the window");
        compare(CalmMode.scheduleStep(start, true, night, 0, false), {turnOn: true, until: end, handled: start}, "the start");
        compare(CalmMode.scheduleStep(start + hourMs, true, night, start, false), {turnOn: false, until: 0, handled: start}, "turned off by hand: stays off");
        compare(CalmMode.scheduleStep(start, true, night, 0, true), {turnOn: false, until: 0, handled: start}, "on by hand: no deadline");
        const next = at(2026, 11, 11, 22, 0);
        compare(CalmMode.scheduleStep(next, true, night, start, false), {turnOn: true, until: at(2026, 11, 12, 7, 0), handled: next}, "the next night");
        // The deadline the schedule set ends Calm at the window's end (step).
        compare(CalmMode.step(end, true, end), "expire");
    }

    function test_scheduleCheck() {
        compare(CalmMode.scheduleCheckMs(at(2026, 11, 10, 20, 0), night, checkMs), checkMs);
        compare(CalmMode.scheduleCheckMs(at(2026, 11, 10, 21, 59) + 30000, night, checkMs), 30000, "to the start");
        compare(CalmMode.scheduleCheckMs(at(2026, 11, 11, 6, 59) + 50000, night, checkMs), 10000, "to the end");
        compare(CalmMode.scheduleCheckMs(at(2026, 11, 10, 21, 59) + 59900, night, checkMs), 1000, "never a busy loop");
    }

    // The handled window survives a restart; one ahead of now (a damaged file) is none.
    function test_handledInTheFile() {
        const now = at(2026, 11, 10, 23, 0);
        const start = at(2026, 11, 10, 22, 0);
        const text = CalmMode.serialize(at(2026, 11, 11, 7, 0), start);
        compare(CalmMode.parse(text, now), at(2026, 11, 11, 7, 0));
        compare(CalmMode.parseHandled(text, now), start);
        compare(CalmMode.parseHandled(CalmMode.serialize(0, now + hourMs), now), 0);
        compare(CalmMode.parseHandled('{"until":5}', now), 0, "a file written before the schedule");
        compare(CalmMode.parseHandled("nope", now), 0);
    }

    // ---- the exceptions ----

    function test_holdsBanner() {
        const allowed = ["Calendar"];
        verify(!CalmMode.holdsBanner(false, false, 1, "Mail", allowed), "Calm off");
        verify(CalmMode.holdsBanner(true, false, 1, "Mail", allowed), "Calm holds a normal banner");
        verify(CalmMode.holdsBanner(true, false, 0, "Mail", allowed), "and a low one");
        verify(!CalmMode.holdsBanner(true, false, 2, "Mail", allowed), "never a critical one");
        verify(!CalmMode.holdsBanner(true, false, 1, " calendar ", allowed), "an allowed app comes through (any case)");
        verify(CalmMode.holdsBanner(false, true, 1, "Calendar", allowed), "a recording asking for Calm: no allowed app breaks it");
        verify(!CalmMode.holdsBanner(false, true, 2, "Mail", allowed), "a critical one still shows");
        verify(CalmMode.holdsBanner(true, false, 1, "Calendar", "Calendar"), "a list of the wrong type allows nothing");
    }

    // The file before Q-42 (dnd-until.json) held only "until": read once while calm-until.json is missing, its deadline is the
    // same field under the same bound, and it names no handled window (tests/shell/calm_legacy_wiring.sh checks the glue).
    function test_legacyFile() {
        const now = 1765000000000;
        const old = JSON.stringify({until: now + 1800000});
        compare(CalmMode.parse(old, now), now + 1800000);
        compare(CalmMode.parseHandled(old, now), 0);
        compare(CalmMode.parse(JSON.stringify({until: now + 72 * 3600000}), now), 0, "a far deadline is no deadline");
    }
}
