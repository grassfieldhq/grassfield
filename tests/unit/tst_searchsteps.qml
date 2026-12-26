import QtQuick
import QtTest
import "../../shell/search/Steps.js" as Steps

// Steps.js (ADR-0094 D-10, docs/specs/command-palette.md section 3.9): the closed list of what Search may set.
TestCase {
    name: "SearchSteps"

    function test_valid_data() {
        const ok = (action, value) => ({tag: action + " " + value, step: {action: action, value: value}, valid: true});
        const no = (tag, step) => ({tag: tag, step: step, valid: false});
        return [
            ok("appearance", "dark"), ok("appearance", "light"), ok("appearance", "auto"),
            ok("volume", 0), ok("volume", 40), ok("volume", 100),
            ok("mute", "on"), ok("mute", "off"),
            ok("media", "play"), ok("media", "pause"), ok("media", "next"), ok("media", "previous"),
            ok("calm", "on"), ok("calm", "off"), ok("calm", "hour"), ok("calm", "tomorrow"),
            ok("nightlight", "on"), ok("nightlight", "off"),
            no("another action", {action: "shutdown", value: "on"}),
            no("an inherited name", {action: "constructor", value: "on"}),
            no("another value", {action: "appearance", value: "blue"}),
            no("a toggle", {action: "mute", value: "toggle"}),
            no("too loud", {action: "volume", value: 101}),
            no("below 0", {action: "volume", value: -1}),
            no("half a per cent", {action: "volume", value: 40.5}),
            no("a number as text", {action: "volume", value: "40"}),
            no("not a number", {action: "volume", value: NaN}),
            no("no value", {action: "mute"}),
            no("a field too many", {action: "mute", value: "on", then: "rm"}),
            no("a list", ["mute", "on"]),
            no("nothing", null),
            no("a text", "mute on"),
            no("no action", {value: "on"})
        ];
    }

    function test_valid(data) {
        compare(Steps.valid(data.step), data.valid);
    }

    function test_holds() {
        const holds = (action, value, state) => Steps.holds({action: action, value: value}, state);
        verify(holds("appearance", "auto", "auto") && !holds("appearance", "dark", "auto"), "automatic is not dark, even at night");
        verify(holds("volume", 40, 40) && !holds("volume", 40, 41));
        verify(holds("mute", "on", true) && holds("mute", "off", false) && !holds("mute", "on", false));
        verify(holds("nightlight", "off", false) && !holds("nightlight", "off", true));
        verify(holds("media", "play", true) && holds("media", "pause", false) && !holds("media", "play", false));
        verify(!holds("media", "next", true) && !holds("media", "previous", false), "another track is always another one");
        verify(holds("calm", "on", {on: true, until: 0}) && holds("calm", "off", {on: false, until: 0}));
        verify(!holds("calm", "on", {on: true, until: 5}), "on until five o'clock is not on");
        verify(!holds("calm", "hour", {on: true, until: 5}));
    }

    function test_volumeAsked_data() {
        const en = [["volume", "sound"], ["set", "the", "to", "at"]];
        const fr = [["volume", "son"], ["mettre", "mets", "régler", "règle", "le", "à"]];
        const q = (query, level, words) => ({tag: query, query: query, level: level, words: words ?? en});
        return [
            q("volume 40", 40), q("Volume 40%", 40), q("40% volume", 40), q("set the volume to 40 %", 40), q("sound at 0", 0), q("volume 100", 100),
            q("volume 101", -1), q("volume 1000", -1), q("volume", -1), q("40", -1), q("set to 40", -1), q("", -1),
            q("volume 2 notes", -1), q("volume 4 5", -1), q("volume 4.5", -1), q("volume 4,5", -1), q("volume +10", -1), q("volume -10", -1), q("volume - 10", -1),
            q("volumes 40", -1),
            q("volume à 40 %", 40, fr), q("mets le son à 25", 25, fr), q("règle le volume à 40\u00a0%", 40, fr), q("Regler le volume a 40", 40, fr), q("tome 2 volume 3", -1, fr)
        ];
    }

    function test_volumeAsked(data) {
        compare(Steps.volumeAsked(data.query, data.words[0], data.words[1]), data.level);
    }
}
