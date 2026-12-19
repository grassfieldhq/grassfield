import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/services/WorldClockLogic.js" as Logic
import "../../shell/widgets/Weather.js" as Weather

// The World Clock (shell/services/WorldClockLogic.js; docs/specs/menubar.md item 6, "World Clock"): the stored list, a row's
// distance and day, its daylight on the strip, and the weather request and answer. Pure, headless; no clock is read.
TestCase {
    name: "WorldClockLogic"

    function test_zoneList() {
        compare(Logic.zoneList(["Asia/Tokyo", "Asia/Tokyo", "bad zone", "", 7, "America/Argentina/Buenos_Aires", "UTC"], 12),
                ["Asia/Tokyo", "America/Argentina/Buenos_Aires", "UTC"]);
        compare(Logic.zoneList(["A/B", "C/D", "E/F"], 2), ["A/B", "C/D"], "at most the cap");
        compare(Logic.zoneList("Asia/Tokyo", 12), [], "not a list");
        compare(Logic.zoneList(["../etc/passwd", "Asia/Tokyo;rm"], 12), [], "only zone names");
    }

    function test_addAndRemove() {
        compare(Logic.added(["Asia/Tokyo"], "Europe/Paris", "America/New_York", 12), ["Asia/Tokyo", "Europe/Paris"]);
        compare(Logic.added(["Asia/Tokyo"], "Asia/Tokyo", "America/New_York", 12), ["Asia/Tokyo"], "already there");
        compare(Logic.added([], "America/New_York", "America/New_York", 12), [], "your own city is always first, never added");
        compare(Logic.added(["A/B"], "C/D", "", 1), ["A/B"], "the list is full");
        compare(Logic.added([], "not a zone", "", 12), []);
        compare(Logic.removed(["Asia/Tokyo", "Europe/Paris"], "Asia/Tokyo", 12), ["Europe/Paris"]);
    }

    function test_distance() {
        const tokyo = Logic.distance(9 * 3600, -5 * 3600);
        compare(tokyo.minutes, 14 * 60);
        compare(tokyo.sign, "+");
        compare(tokyo.hours, 14);
        compare(tokyo.rest, 0);
        const india = Logic.distance(5.5 * 3600, 3600);
        compare([india.sign, india.hours, india.rest], ["+", 4, 30]);
        const back = Logic.distance(-8 * 3600, 5.75 * 3600);
        compare([back.sign, back.hours, back.rest], ["-", 13, 45]);
        compare(Logic.distance(3600, 3600).sign, "", "the same time has no sign");
    }

    function test_dayDelta() {
        compare(Logic.dayDelta({year: 2026, month: 12, day: 19}, {year: 2026, month: 12, day: 18}), 1);
        compare(Logic.dayDelta({year: 2026, month: 12, day: 31}, {year: 2027, month: 1, day: 1}), -1, "across a year");
        compare(Logic.dayDelta({year: 2026, month: 3, day: 1}, {year: 2026, month: 2, day: 28}), 1, "across a month");
        compare(Logic.dayDelta(null, {year: 2026, month: 1, day: 1}), 0);
    }

    // Paris on 2026-06-21, at its zone1970.tab point: the day is lit from about 05:46 to 21:58 local (UTC+2).
    function test_daylightOfAnOrdinaryDay() {
        const midnight = Date.UTC(2026, 5, 21) - 2 * 3600000;
        const sun = TimeOfDay.sun(2026, 6, 21, 48.8667, 2.3333);
        const d = Logic.daylight(sun, midnight, 48.8667, 2026, 6, 21);
        compare(d.kind, "normal");
        compare(d.spans.length, 1);
        verify(d.spans[0].from > 5.5 / 24 && d.spans[0].from < 6 / 24, "sunrise near 05:46: " + d.spans[0].from * 24);
        verify(d.spans[0].to > 21.75 / 24 && d.spans[0].to < 22.25 / 24, "sunset near 21:58: " + d.spans[0].to * 24);
        verify(Logic.lit(d.spans, 12 / 24));
        verify(!Logic.lit(d.spans, 2 / 24));
    }

    // A zone whose sunset falls after its local midnight (a western point on a far-east offset) lights both ends of the strip.
    function test_daylightAcrossMidnight() {
        const midnight = 0;
        const d = Logic.daylight({rise: 0.25 * 86400000, set: 1.05 * 86400000}, midnight, 10, 2026, 1, 1);
        compare(d.spans.length, 2);
        compare(d.spans[0].from, 0);
        fuzzyCompare(d.spans[0].to, 0.05, 1e-9);
        fuzzyCompare(d.spans[1].from, 0.25, 1e-9);
        compare(d.spans[1].to, 1);
    }

    function test_polarDaysAndNights() {
        // Tromsø-like latitude: no sunset in June, no sunrise in December.
        const june = Logic.daylight(null, 0, 69.6, 2026, 6, 21);
        compare(june.kind, "polarDay");
        compare(june.spans, [{from: 0, to: 1}]);
        const december = Logic.daylight(null, 0, 69.6, 2026, 12, 21);
        compare(december.kind, "polarNight");
        compare(december.spans, []);
        compare(Logic.daylight(null, 0, -77.8, 2026, 12, 21).kind, "polarDay", "the south in its summer");
        compare(Logic.daylight(null, 0, NaN, 2026, 6, 21).kind, "unknown", "no point for the zone");
    }

    function test_hoursAndMinutes() {
        verify(Logic.withinHours(9 * 60, "08:00", "18:00"));
        verify(!Logic.withinHours(18 * 60, "08:00", "18:00"));
        verify(!Logic.withinHours(9 * 60, "bad", "18:00"));
        compare(Logic.untilNextMinute(120000), 60050);
        compare(Logic.untilNextMinute(120000 + 59000), 1050);
        compare(Logic.dayFraction(43200000, 0), 0.5);
        compare(Logic.dayFraction(-5, 0), 0);
    }

    function test_reportUrl() {
        compare(Logic.reportUrl(Weather.BASE_URL, {lat: 35.6833, lon: 139.75}), "https://wttr.in/35.68,139.75?format=j2");
        compare(Logic.reportUrl("http://127.0.0.1:8080", {lat: -33.8667, lon: 151.2167}), "http://127.0.0.1:8080/-33.87,151.22?format=j2");
        compare(Logic.reportUrl("https://example.com", {lat: 1, lon: 2}), "", "only wttr.in or a loopback test server");
        compare(Logic.reportUrl(Weather.BASE_URL, null), "");
        compare(Logic.reportUrl(Weather.BASE_URL, {lat: NaN, lon: 2}), "");
        const args = Weather.fetchArgs(Logic.reportUrl(Weather.BASE_URL, {lat: 1, lon: 2}), 10, 65536);
        compare(args[0], "curl");
        compare(args[1], "-q", "no ~/.curlrc");
        verify(args.indexOf("=https") > 0);
    }

    function test_parseCurrent() {
        const j2 = JSON.stringify({current_condition: [{temp_C: "8", temp_F: "47", weatherCode: "119"}], weather: []});
        compare(Logic.parseCurrent(j2, 65536), {tempC: 8, tempF: 47, code: 119});
        compare(Logic.parseCurrent(JSON.stringify({current_condition: [{temp_C: "-3", weatherCode: "113"}]}), 65536).tempF, 26.6, "°F from °C when missing");
        compare(Logic.parseCurrent(JSON.stringify({current_condition: [{temp_C: "x", weatherCode: "113"}]}), 65536), null);
        compare(Logic.parseCurrent("not json", 65536), null);
        compare(Logic.parseCurrent(j2, 10), null, "over the size cap");
        compare(Logic.parseCurrent(JSON.stringify({}), 65536), null);
    }

    function test_due() {
        const r = {"Asia/Tokyo": {at: 1000}, "Europe/Paris": {at: 0}};
        compare(Logic.due(["Asia/Tokyo", "Europe/Paris", "UTC"], r, 1500, 1000), ["Europe/Paris", "UTC"]);
        compare(Logic.due(["Asia/Tokyo"], r, 2000, 1000), ["Asia/Tokyo"], "a reading as old as the refresh is due");
    }

    // The weather names are the Weather widget's (one list, context "Weather").
    function test_conditionNames() {
        compare(Weather.conditionName("clear", false), "Sunny");
        compare(Weather.conditionName("clear", true), "Clear");
        compare(Weather.conditionName("thunderstorms", false), "Thunderstorms");
        compare(Weather.conditionName("nope", false), "");
    }
}
