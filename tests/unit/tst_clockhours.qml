import QtQuick
import QtTest
import Grassfield.Ui

// A2a-45: Settings > Date & Time > 24-hour time writes every time of day, not the menu bar's alone. The rule (ClockHours.js) is held to
// tests/fixtures/clock-hours-vectors.json, as its C++ side (apps/clockhours.h: tests/unit/files/tst_filelogic.cpp); Appearance writes
// the times with it; and no surface goes round Appearance (read from the sources).
TestCase {
    id: testCase
    name: "ClockHours"

    readonly property date morning: new Date(2026, 11, 24, 9, 5)
    readonly property date evening: new Date(2026, 11, 24, 21, 50)

    function read(path) {
        const request = new XMLHttpRequest();
        request.open("GET", Qt.resolvedUrl("../../" + path), false);
        request.send();
        return request.responseText;
    }

    function cleanup() {
        Appearance.clockHours = "auto";
    }

    function test_vectors() {
        const vectors = JSON.parse(read("tests/fixtures/clock-hours-vectors.json")).vectors;
        verify(vectors.length > 10);
        for (const v of vectors)
            compare(ClockHours.pattern(v.pattern, v.hours), v.want, JSON.stringify(v));
        compare(ClockHours.pattern(undefined, "24"), "");
    }

    // Spaces of every kind written as one (Qt's American formats have a narrow no-break space before AM and PM).
    function plain(text) {
        return text.replace(/\s/g, " ");
    }

    function test_appearanceWritesTheTimes() {
        const us = Qt.locale("en_US");
        const fr = Qt.locale("fr_FR");
        compare(plain(Appearance.timeText(evening, us)), "9:50 PM");
        compare(Appearance.timeText(evening, fr), "21:50");
        Appearance.clockHours = "24";
        compare(Appearance.timeText(evening, us), "21:50");
        compare(Appearance.timeText(morning, us), "09:05", "as the menu bar writes it");
        compare(plain(Appearance.dateTimeText(evening, us)), "12/24/26 21:50".replace("26 ", us.dateTimeFormat(Locale.ShortFormat).indexOf(",") >= 0 ? "26, " : "26 "));
        Appearance.clockHours = "12";
        verify(/^9:50 \S+/.test(plain(Appearance.timeText(evening, fr))), Appearance.timeText(evening, fr));
        compare(plain(Appearance.timeText(evening, us)), "9:50 PM");
        Appearance.clockHours = "auto";
        compare(Appearance.timeText(evening), Qt.locale().toString(evening, Qt.locale().timeFormat(Locale.ShortFormat)), "the session's locale without one given");
    }

    function test_theLockAndTheSaverAgree() {
        compare(LockFace.clockFormat("h:mm AP", "24"), "H:mm");
    }

    // Qt reads "h" as 0 to 23 where the pattern has no AM/PM: a 12-hour clock without it said 21:50 (audit of January 2027, VQ-029).
    function test_twelveHoursWithoutAmPm_data() {
        return [
            {tag: "evening", pattern: "h:mm", at: evening, want: "9:50"},
            {tag: "morning", pattern: "h:mm", at: morning, want: "9:05"},
            {tag: "midnight", pattern: "h:mm", at: new Date(2026, 11, 24, 0, 5), want: "12:05"},
            {tag: "noon", pattern: "h:mm:ss", at: new Date(2026, 11, 24, 12, 5), want: "12:05:00"},
            {tag: "two digits", pattern: "hh:mm", at: evening, want: "09:50"},
            {tag: "with AM/PM", pattern: "h:mm AP", at: evening, want: "9:50 PM"},
            {tag: "24 hours", pattern: "H:mm", at: evening, want: "21:50"},
            {tag: "quoted", pattern: "'ah' h:mm", at: evening, want: "ah 9:50"}
        ];
    }

    function test_twelveHoursWithoutAmPm(data) {
        compare(Qt.formatTime(data.at, ClockHours.hour12(data.pattern, data.at.getHours())), data.want);
    }

    Component {
        id: lockClock
        LockClock {}
    }

    function test_theLockSaysTwelveHours_data() {
        return [{tag: "12", want: "9:50"}, {tag: "24", want: "21:50"}];
    }

    function test_theLockSaysTwelveHours(data) {
        const face = createTemporaryObject(lockClock, testCase, {date: evening, hours: data.tag});
        compare(face.children[1].text, data.want);
    }

    // Every clock whose pattern may have no AM/PM.
    function test_theClocksWithoutAmPm() {
        for (const file of ["ui/Grassfield/Ui/LockClock.qml", "shell/menubar/MenuBar.qml", "shell/saver/SaverView.qml", "apps/settings/qml/SaverThumbnail.qml"])
            verify(/Qt\.formatTime\([^\n]*ClockHours\.hour12\(/.test(read(file)), file);
    }

    function test_theSurfacesAskAppearance() {
        for (const host of ["shell/shell.qml", "shell/security/host/SecurityHost.qml"])
            verify(/property: "clockHours"\s+value: Settings\.menubarClockHours/.test(read(host)), host);
        verify(/property: "clockHours"\s+value: root\.config\.value\("menubar\.clockHours"\)/.test(read("apps/settings/qml/SettingsAppearance.qml")));
        // A short time written past Appearance follows the region alone: none of these does any more.
        for (const file of ["shell/widgets/builtin/clock/Clock.qml", "shell/widgets/builtin/weather/Weather.qml", "shell/search/SearchPanel.qml", "shell/search/BuiltinCommands.qml",
                "shell/security/polkit/AuthDialogModel.qml", "shell/security/secret/SecretSheetModel.qml", "apps/settings/qml/SoftwareUpdatePage.qml",
                "apps/settings/qml/FocusPage.qml", "apps/settings/qml/WallpaperPage.qml", "shell/desktop/AttributionCard.qml"])
            verify(!/toLocaleTimeString|toString\([^)]*timeFormat|toString\(d, Locale\.ShortFormat\)/.test(read(file)), file);
        verify(read("shell/saver/SaverView.qml").indexOf("Appearance.clockHours") >= 0);
        verify(read("apps/settings/qml/BatteryPage.qml").indexOf("uses24Hour(Appearance.clockHours") >= 0);
    }
}
