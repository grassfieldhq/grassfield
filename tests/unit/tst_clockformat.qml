import QtQuick
import QtTest
import "../../shell/menubar/ClockFormat.js" as Clock

// Menu bar clock options (Clock options: date, day of the week, 24-hour time, seconds).
TestCase {
    name: "ClockFormat"

    function test_autoKeepsTheLocalePattern() {
        compare(Clock.timePattern("HH:mm", "auto", false), "HH:mm");
        compare(Clock.timePattern("h:mm AP", "auto", false), "h:mm AP");
        compare(Clock.timePattern("", "auto", false), "HH:mm");
    }

    function test_hourFormatOverridesTheLocale() {
        compare(Clock.timePattern("h:mm AP", "24", false), "HH:mm");
        compare(Clock.timePattern("HH:mm", "12", false), "h:mm AP");
        compare(Clock.timePattern("HH:mm", "bogus", false), "HH:mm");
    }

    function test_secondsFollowTheMinutes() {
        compare(Clock.timePattern("HH:mm", "auto", true), "HH:mm:ss");
        compare(Clock.timePattern("h:mm AP", "auto", true), "h:mm:ss AP");
        compare(Clock.timePattern("x", "12", true), "h:mm:ss AP");
        compare(Clock.timePattern("h:mm AP", "24", true), "HH:mm:ss");
    }

    function test_quotedTextIsNotTheMinutes() {
        compare(Clock.timePattern("HH 'min' mm", "auto", true), "HH 'min' mm:ss");
        compare(Clock.timePattern("HH 'h'", "auto", true), "HH 'h':ss");
    }

    function test_amPmCanGo() {
        compare(Clock.timePattern("h:mm AP", "auto", false, false), "h:mm");
        compare(Clock.timePattern("x", "12", true, false), "h:mm:ss");
        compare(Clock.timePattern("x", "12", false, true), "h:mm AP");
        compare(Clock.timePattern("HH:mm", "auto", false, false), "HH:mm");
        compare(Clock.timePattern("'at' h:mm AP", "auto", false, false), "'at' h:mm");
    }

    function test_flashSeparators() {
        compare(Clock.flash("13:46:05", false), "13:46:05");
        compare(Clock.flash("13:46:05", true), "13 46 05");
    }

    function test_dateWhenSpaceAllows() {
        compare(Clock.dateFits("always", "both", {a: true}, 900, 100), true);
        compare(Clock.dateFits("never", "none", {}, 1, 100), false);
        compare(Clock.dateFits("auto", "both", {}, 90, 100), true);
        compare(Clock.dateFits("auto", "both", {tray0: true}, 90, 100), false, "the day of the week gives way before an icon");
        compare(Clock.dateFits("auto", "date", {tray0: true}, 90, 100), true, "an icon gives way before the date (A4-04)");
        compare(Clock.dateFits("auto", "date", {tray0: true}, 101, 100), false, "no room left");
        compare(Clock.dateFits("auto", "both", {}, 120, 100), false);
    }

    // A4-04: with less and less room the day of the week goes first, then the date; the settings' own choices have one form.
    function test_forms() {
        compare(Clock.forms("auto", true), ["both", "date", "none"]);
        compare(Clock.forms("auto", false), ["date", "none"]);
        compare(Clock.forms("always", true), ["both"]);
        compare(Clock.forms("never", true), ["day"]);
        compare(Clock.forms("never", false), ["none"]);
    }

    function test_dateKinds() {
        compare(Clock.dateKind(true, true), "both");
        compare(Clock.dateKind(false, true), "day");
        compare(Clock.dateKind(true, false), "date");
        compare(Clock.dateKind(false, false), "none");
    }

    function test_dateOrderFollowsTheRegion() {
        verify(Clock.monthFirst("dddd, MMMM d, yyyy"), "US");
        verify(!Clock.monthFirst("dddd d MMMM yyyy"), "UK, France");
        // The regions as Qt knows them (A12-10): Canada in French and Sweden write the year first in short, the day first in words.
        for (const day of ["fr_CA", "fr_FR", "en_GB", "sv_SE", "de_DE", "es_ES"])
            verify(!Clock.monthFirst(Qt.locale(day).dateFormat(Locale.LongFormat)), day);
        for (const month of ["en_US", "hu_HU", "ja_JP"])
            verify(Clock.monthFirst(Qt.locale(month).dateFormat(Locale.LongFormat)), month);
        verify(!Clock.monthFirst("d 'de' MMMM"), "quoted text is not the month");
        verify(!Clock.monthFirst(""), "unknown");
        compare(Clock.orderDate("ddd d MMM", true), "ddd MMM d");
        compare(Clock.orderDate("d MMM", true), "MMM d");
        compare(Clock.orderDate("ddd d MMM", false), "ddd d MMM");
        // The source pattern is month first (en-US): a day-first region turns it round.
        compare(Clock.orderDate("ddd MMM d", false), "ddd d MMM");
        compare(Clock.orderDate("MMM d", false), "d MMM");
        compare(Clock.orderDate("ddd MMM d", true), "ddd MMM d");
        compare(Clock.orderDate("MMM dd", false), "dd MMM");
        compare(Clock.orderDate("ddd", true), "ddd");
    }

    function test_join() {
        compare(Clock.join("Sun Oct 25", "13:46", "\u2002 "), "Sun Oct 25\u2002 13:46");
        compare(Clock.join("Sun Oct 25", "13:46"), "Sun Oct 25 13:46");
        compare(Clock.join("", "13:46", "\u2002 "), "13:46");
    }
}
