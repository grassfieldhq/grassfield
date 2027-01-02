import QtQuick
import QtTest
import Grassfield.Ui
import "../../ui/Grassfield/Ui/BatteryLogic.js" as Logic

// The battery as every surface tells it (Grassfield.Ui's BatteryLogic; UI audit 2026-12-09 § 10.6, R-8.4): percentage, the
// one duration and the one wording of the states (the menu bar's menu, Quick Settings, the widget and Settings), power
// source, the low and critical levels and the menu bar's glyph, Low Power Mode.
TestCase {
    name: "BatteryLogic"

    readonly property int low: Tokens.batteryLowPercent
    readonly property int critical: Tokens.batteryCriticalPercent

    function test_percent() {
        compare(Logic.percent(0.874), 87);
        compare(Logic.percent(1.4), 100);
        compare(Logic.percent(-1), 0);
        compare(Logic.percent(NaN), 0);
        compare(Logic.percent(undefined), 0);
    }

    function test_duration() {
        compare(Logic.duration(4320), "1:12");
        compare(Logic.duration(3900), "1:05", "Settings' former duration, now this one");
        compare(Logic.duration(540), "0:09");
        compare(Logic.duration(0), "");
        compare(Logic.duration(-5), "");
        compare(Logic.duration(undefined), "");
    }

    function test_source() {
        compare(Logic.source(1, false), "adapter");
        compare(Logic.source(4, true), "adapter");
        compare(Logic.source(2, true), "battery");
        compare(Logic.source(2, false), "battery");
        compare(Logic.source(0, false), "adapter");
        compare(Logic.source(0, true), "battery");
    }

    function test_status() {
        compare(Logic.status(4, 1, 1).kind, "full");
        compare(Logic.status(1, 0, 3600).time, "1:00");
        compare(Logic.status(1, 0, 0).kind, "charging");
        compare(Logic.status(2, 7200, 0).time, "2:00");
        compare(Logic.status(2, 0, 0).time, "");
        compare(Logic.status(0, 1, 1).kind, "idle");
        compare(Logic.status(5, 1, 1).kind, "notCharging", "plugged in and waiting (a charge limit) is not charging");
        compare(Logic.status(6, 600, 0).kind, "discharging");
        compare(Logic.status(3, 0, 0).kind, "discharging");
    }

    // One wording of the states: the menu's second row, Quick Settings' line, Settings' subtitle (with the time when UPower has
    // an estimate), the widget's title line (stateWord) and its time line (timeText).
    function test_oneWording() {
        compare(Logic.stateText(4, 0, 0, false), "Fully charged");
        compare(Logic.stateText(1, 0, 4320, false), "1:12 until full");
        compare(Logic.stateText(1, 0, 0, false), "Charging");
        compare(Logic.stateText(2, 9000, 0, true), "2:30 remaining");
        compare(Logic.stateText(2, 0, 0, true), "On battery");
        compare(Logic.stateText(5, 0, 0, false), "Not charging");
        compare(Logic.stateText(0, 0, 0, false), "Not charging");
        compare(Logic.stateText(0, 0, 0, true), "On battery");
        // Quick Settings' line leads with where the power comes from, unless the state is that and nothing else.
        verify(Logic.saysSource(Logic.stateText(2, 0, 0, true)), "On battery, said once");
        verify(Logic.saysSource(Logic.stateText(0, 0, 0, true)));
        verify(!Logic.saysSource(Logic.stateText(2, 9000, 0, true)), "2:30 remaining, on the battery");
        verify(!Logic.saysSource(Logic.stateText(1, 0, 0, false)));
        verify(!Logic.saysSource(""));
        compare(Logic.stateWord("charging"), "Charging");
        compare(Logic.timeText("charging", "0:40"), "0:40 until full");
        compare(Logic.timeText("discharging", "0:40"), "0:40 remaining");
        compare(Logic.timeText("full", "0:40"), "");
        compare(Logic.timeText("discharging", ""), "");
        compare(Logic.percentText(87.4), "87%");
        compare(Logic.percentText(140), "100%");
        compare(Logic.percentText(NaN), "0%");
    }

    // The power that goes into the battery (Q-173): whole watts, only while it charges and only when UPower says it.
    function test_chargePower() {
        compare(Logic.chargePower(1, 45.2), "45 W");
        compare(Logic.chargePower(1, 7.5), "8 W");
        compare(Logic.chargePower(1, -45.2), "45 W", "the state tells the way, not the sign");
        compare(Logic.chargePower(1, 0), "", "UPower does not know");
        compare(Logic.chargePower(1, 0.3), "", "never 0 W");
        compare(Logic.chargePower(1, NaN), "");
        compare(Logic.chargePower(1, undefined), "");
        for (const state of [0, 2, 3, 4, 5, 6])
            compare(Logic.chargePower(state, 45), "", "not charging: " + state);
        // The menu's lines: the time and the power; the power alone without an estimate; the state alone when there is no power to say.
        compare(Logic.stateLines("0:40 until full", "0:40", "45 W"), ["0:40 until full", "Charging: 45 W"]);
        compare(Logic.stateLines("Charging", "", "45 W"), ["Charging: 45 W"]);
        compare(Logic.stateLines("Charging", "", ""), ["Charging"]);
        compare(Logic.stateLines("2:30 remaining", "2:30", ""), ["2:30 remaining"]);
    }

    // Low and critical: the shared thresholds (tokens battery.lowPercent and battery.criticalPercent), never while charging.
    function test_levels() {
        compare(Logic.level(low + 1, 2, low, critical), "normal");
        compare(Logic.level(low, 2, low, critical), "low");
        compare(Logic.level(critical + 1, 2, low, critical), "low");
        compare(Logic.level(critical, 2, low, critical), "critical");
        compare(Logic.level(0, 3, low, critical), "critical");
        compare(Logic.level(critical, 1, low, critical), "normal", "a charging battery is not low");
        compare(Logic.levelWord("low"), "Low battery");
        compare(Logic.levelWord("critical"), "Very low battery");
        compare(Logic.levelWord("normal"), "");
    }

    // The menu bar's glyph: filled to the level in four steps, the low and critical shapes (an exclamation beside the body:
    // R-8.4, not a colour), the charging shape. Every name is a symbol of both sets (regular and its bold twin).
    function test_glyph() {
        compare(Logic.glyphName(100, 4, low, critical), "battery-100");
        compare(Logic.glyphName(88, 2, low, critical), "battery-100");
        compare(Logic.glyphName(87, 2, low, critical), "battery-75");
        compare(Logic.glyphName(62, 2, low, critical), "battery-50");
        compare(Logic.glyphName(37, 2, low, critical), "battery-25");
        compare(Logic.glyphName(low + 1, 2, low, critical), "battery-25");
        compare(Logic.glyphName(low, 2, low, critical), "battery-low");
        compare(Logic.glyphName(critical, 2, low, critical), "battery-critical");
        compare(Logic.glyphName(critical, 1, low, critical), "battery-charging");
        compare(Logic.glyphName(100, 1, low, critical), "battery-charging");
        const names = ["battery-100", "battery-75", "battery-50", "battery-25", "battery-low", "battery-critical", "battery-charging"];
        for (const name of names) {
            for (const dir of ["../../branding/icons/symbolic/", "../../ui/Grassfield/Ui/icons-bar/"]) {
                const xhr = new XMLHttpRequest();
                xhr.open("GET", Qt.resolvedUrl(dir + name + ".svg"), false);
                xhr.send();
                verify(xhr.responseText.indexOf("<svg") === 0, dir + name + ".svg exists");
            }
        }
    }

    // One sentence for a screen reader: the level in words when low or critical, the charge, the state.
    function test_spoken() {
        compare(Logic.spoken(80, 2, 9000, 0, true, low, critical), "Battery 80%, 2:30 remaining");
        compare(Logic.spoken(80, 1, 0, 4320, false, low, critical), "Battery 80%, 1:12 until full");
        compare(Logic.spoken(18, 2, 2400, 0, true, low, critical), "Low battery, 18%, 0:40 remaining");
        compare(Logic.spoken(4, 2, 0, 0, true, low, critical), "Very low battery, 4%, On battery");
    }

    function test_lowPower() {
        verify(Logic.lowPower(0));
        verify(!Logic.lowPower(1));
        verify(!Logic.lowPower(2));
        compare(Logic.profileFor(true), 0);
        compare(Logic.profileFor(false), 1);
    }
}
