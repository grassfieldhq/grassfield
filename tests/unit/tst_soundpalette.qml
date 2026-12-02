import QtQuick
import QtTest
import Grassfield.Ui

// Grassfield's sound palette (cahier des charges R-4.7.1, R-7.4; docs/design-system.md section 9; ADR-0047 part B; lot 6 of
// ADR-0068): the alerts are meadow (the default), dewdrop, reed, lantern, ember and thistle; the events are the screenshot,
// emptying the Trash, a removal from the Dock, power connected and the volume; the gestures (the sprout, the fold, the
// Overview) are silent; every sound is discreet and can be turned off; no Apple sound (every file is synthesised by
// branding/sounds/generate.py). What plays and when: tests/unit/tst_soundslogic.qml. Test names state the user-visible rule.
// Run with QML_XHR_ALLOW_FILE_READ=1 (the sources and the sound files are read from the tree).
TestCase {
    id: testCase
    name: "SoundPalette"

    readonly property var alerts: ["meadow", "dewdrop", "reed", "lantern", "ember", "thistle"]
    readonly property var events: ["screen-capture", "trash-empty", "dock-remove", "power-plug", "volume-change"]

    function read(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    // The bytes of a file (an ArrayBuffer).
    function bytes(path) {
        const xhr = new XMLHttpRequest();
        let done = false;
        xhr.onreadystatechange = () => {
            if (xhr.readyState === XMLHttpRequest.DONE)
                done = true;
        };
        xhr.open("GET", Qt.resolvedUrl("../../" + path));
        xhr.responseType = "arraybuffer";
        xhr.send();
        tryVerify(() => done, 5000, path);
        verify(xhr.response && xhr.response.byteLength > 44, path);
        return xhr.response;
    }

    // {channels, bits, rate, samples: Int16 values} of a PCM WAV file.
    function wav(buffer) {
        const v = new DataView(buffer);
        const tag = at => String.fromCharCode(v.getUint8(at), v.getUint8(at + 1), v.getUint8(at + 2), v.getUint8(at + 3));
        compare(tag(0), "RIFF");
        compare(tag(8), "WAVE");
        const out = {channels: 0, bits: 0, rate: 0, samples: []};
        for (let at = 12; at + 8 <= v.byteLength;) {
            const size = v.getUint32(at + 4, true);
            if (tag(at) === "fmt ") {
                compare(v.getUint16(at + 8, true), 1, "PCM");
                out.channels = v.getUint16(at + 10, true);
                out.rate = v.getUint32(at + 12, true);
                out.bits = v.getUint16(at + 22, true);
            } else if (tag(at) === "data") {
                for (let i = 0; i + 1 < size && at + 8 + i + 1 < v.byteLength; i += 2)
                    out.samples.push(v.getInt16(at + 8 + i, true));
            }
            at += 8 + size + (size % 2);
        }
        return out;
    }

    function test_theAlertsAreGrassfieldsSixWithMeadowFirst() {
        compare(SoundEffects.ALERTS, testCase.alerts);
        compare(SoundEffects.DEFAULT_ALERT, "meadow");
        const schema = JSON.parse(read("config/schema/grassfield.schema.json")).properties.sound.properties.alert;
        compare(schema.enum, testCase.alerts, "the setting's allowed values");
        compare(schema.default, "meadow");
        compare(JSON.parse(read("config/defaults/grassfield.json")).sound.alert, "meadow");
        // Settings > Sound: one choice per alert, in that order, with its own name.
        const page = read("apps/settings/qml/SoundPage.qml");
        const model = /accessibleName: qsTr\("Alert sound"\)\s*model: \[([^\]]*)\]/.exec(page);
        verify(model !== null, "the Alert sound pop-up");
        const choices = [];
        const re = /\{id: "(\w+)", text: qsTr\("([^"]+)"\)\}/g;
        for (let m = re.exec(model[1]); m !== null; m = re.exec(model[1]))
            choices.push([m[1], m[2]]);
        compare(choices, [["meadow", "Meadow"], ["dewdrop", "Dewdrop"], ["reed", "Reed"], ["lantern", "Lantern"], ["ember", "Ember"], ["thistle", "Thistle"]]);
        // Its preview plays only these files (the Settings backend's guard).
        verify(read("apps/settings/src/systemguard.cpp").indexOf("grassfield-alert-(" + testCase.alerts.join("|") + ")\\\\.wav") >= 0);
    }

    function test_theEventsAreTheFiveOfTheCahier() {
        const keys = Object.keys(SoundEffects.EVENTS).filter(k => k !== "alert");
        compare(keys.sort(), testCase.events.slice().sort());
        compare(SoundEffects.EVENTS.alert.kind, "alert");
        for (const e of ["screen-capture", "trash-empty", "dock-remove", "power-plug"])
            compare(SoundEffects.EVENTS[e].kind, "ui", e + " is an interface sound");
        compare(SoundEffects.EVENTS["volume-change"].kind, "feedback");
    }

    function test_theThemeHoldsThePaletteAndNothingElse() {
        const wanted = testCase.alerts.map(a => SoundEffects.alertFile(a)).concat(testCase.events.map(e => SoundEffects.fileFor(e, "")));
        const generator = read("branding/sounds/generate.py");
        const block = /SOUNDS = \{([^}]*)\}/.exec(generator);
        verify(block !== null, "the generator's list");
        const made = [];
        const re = /"([a-z0-9-]+\.wav)": \w+,/g;
        for (let m = re.exec(block[1]); m !== null; m = re.exec(block[1]))
            made.push(m[1]);
        compare(made.slice().sort(), wanted.slice().sort(), "every sound is synthesised by generate.py, and only these");
        verify(/Nothing is sampled, traced or imitated/.test(generator), "the generator's provenance");
        const theme = read("branding/sounds/grassfield/index.theme");
        verify(/^Name=Grassfield$/m.test(theme));
    }

    // R-7.4: discreet. Short, at most -3 dBFS at the peak and quiet on average (generate.py PEAK and LOUDNESS), mono 16-bit.
    function test_everySoundIsShortAndQuiet_data() {
        return testCase.alerts.map(a => ({tag: a, file: SoundEffects.alertFile(a)})).concat(testCase.events.map(e => ({tag: e, file: SoundEffects.fileFor(e, "")})));
    }

    function test_everySoundIsShortAndQuiet(data) {
        const w = wav(bytes("branding/sounds/grassfield/stereo/" + data.file));
        compare([w.channels, w.bits, w.rate], [1, 16, 44100]);
        verify(w.samples.length > 0 && w.samples.length <= w.rate, data.file + " lasts at most 1 s: " + (w.samples.length / w.rate).toFixed(2));
        let peak = 0;
        let sum = 0;
        for (const s of w.samples) {
            peak = Math.max(peak, Math.abs(s));
            sum += s * s;
        }
        verify(peak <= Math.round(0.70 * 32767) + 2, data.file + " peaks at most at -3 dBFS: " + peak);
        verify(Math.sqrt(sum / w.samples.length) <= 0.18 * 32767 + 2, data.file + " is quiet on average");
    }

    // R-7.4: optional. The interface sounds have their switch, the alert its volume (0 silences it), the volume feedback is off
    // by default.
    function test_everySoundCanBeTurnedOff() {
        const on = {alert: "meadow", alertVolume: 0.75, effectsOutput: "", uiEffects: true, volumeFeedback: true};
        for (const e of ["screen-capture", "trash-empty", "dock-remove", "power-plug"])
            compare(SoundEffects.argvFor(e, Object.assign({}, on, {uiEffects: false}), []), null, e);
        compare(SoundEffects.argvFor("alert", Object.assign({}, on, {alertVolume: 0}), []), null);
        compare(SoundEffects.argvFor("volume-change", Object.assign({}, on, {volumeFeedback: false}), []), null);
        const defaults = JSON.parse(read("config/defaults/grassfield.json")).sound;
        compare(defaults.volumeFeedback, false);
        verify(defaults.alertVolume < 1, "the alert plays below the output's volume by default");
    }

    // R-4.7.1: the sprout, the fold and the Overview make no sound. The places that run them start no sound; the places that do
    // start one, start only their own event.
    function test_theGesturesAreSilent_data() {
        return [
            {tag: "sprout (Hyprland's window opening)", path: "config/hypr/grassfield/looknfeel.lua"},
            {tag: "sprout (the Reduce Motion form)", path: "shell/platform/Minimized.js"},
            {tag: "sprout (What's New)", path: "shell/whatsnew/WhatsNewPanel.qml"},
            {tag: "launching from the Dock", path: "shell/dock/Launch.js"},
            {tag: "fold (the shell's side)", path: "shell/platform/Compositor.qml"},
            {tag: "fold (the plugin)", path: "compositor/src/Minimize.cpp"},
            {tag: "Overview (the shell)", path: "shell/overview/Overview.qml"},
            {tag: "Overview (its window)", path: "shell/overview/OverviewWindow.qml"},
            {tag: "Overview (its motion)", path: "shell/overview/Motion.js"},
            {tag: "Overview (the plugin)", path: "compositor/src/Overview.cpp"},
            {tag: "trackpad gestures", path: "shell/platform/shortcuts/GestureFollower.qml"}
        ];
    }

    function test_theGesturesAreSilent(data) {
        const text = read(data.path);
        verify(!/Sounds\s*\.\s*play|pw-play|paplay|canberra/.test(text), data.tag + ": no sound");
    }

    function test_eachSoundStartsWhereItsEventHappens() {
        const calls = path => {
            const out = [];
            const re = /Sounds\.play\("([a-z-]+)"\)/g;
            const text = read(path);
            for (let m = re.exec(text); m !== null; m = re.exec(text))
                out.push(m[1]);
            return out;
        };
        compare(calls("shell/dock/Dock.qml"), ["dock-remove"], "the Dock: only a removal");
        compare(calls("shell/services/Trash.qml"), ["trash-empty"]);
        const own = /root\.play\("([a-z-]+)"\)/g;
        const sounds = read("shell/services/Sounds.qml");
        const played = [];
        for (let m = own.exec(sounds); m !== null; m = own.exec(sounds))
            played.push(m[1]);
        compare(played.sort(), ["alert", "power-plug", "volume-change"], "the bell, the adapter, the volume keys");
        verify(read("packaging/bin/grassfield-capture").indexOf("/usr/share/sounds/grassfield/stereo/screen-capture.wav") >= 0, "the screenshot");
    }
}
