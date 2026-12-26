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
