import QtQuick
import QtTest
import Grassfield.Ui

// Grassfield's sound palette (cahier des charges R-4.7.1, R-7.4; docs/design-system.md section 9; ADR-0047 part B; lot 6 of
// ADR-0068): the alerts are meadow (the default), dewdrop, reed, lantern, ember and thistle; the events are the screenshot,
// emptying the Trash, a removal from the Dock, power connected and the volume; the gestures (the sprout, the fold, the
// Overview) are silent; every sound is discreet and can be turned off; no Apple sound (every file is synthesised by
// branding/sounds/generate.py). ADR-0047 A-1 (audit 2026-12-09 § 10.3): one tonal family (no noise burst, no shutter, no
// "poof"), one loudness per class, the notification sound of Q-38. What plays and when: tests/unit/tst_soundslogic.qml. Test
// names state the user-visible rule.
// Run with QML_XHR_ALLOW_FILE_READ=1 (the sources and the sound files are read from the tree).
TestCase {
    id: testCase
    name: "SoundPalette"

    readonly property var alerts: ["meadow", "dewdrop", "reed", "lantern", "ember", "thistle"]
    readonly property var events: ["screen-capture", "trash-empty", "dock-remove", "power-plug", "volume-change", "notification"]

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

    function test_theEventsAreTheFiveOfTheCahierAndTheNotification() {
        const keys = Object.keys(SoundEffects.EVENTS).filter(k => k !== "alert" && k !== "timer");
        // A timer at its hour has no file of its own: it rings with the chosen alert (A11-41).
        compare(SoundEffects.EVENTS.timer, {kind: "timer", file: ""});
        compare(keys.sort(), testCase.events.slice().sort());
        compare(SoundEffects.EVENTS.alert.kind, "alert");
        for (const e of ["screen-capture", "trash-empty", "dock-remove", "power-plug"])
            compare(SoundEffects.EVENTS[e].kind, "ui", e + " is an interface sound");
        compare(SoundEffects.EVENTS["volume-change"].kind, "feedback");
        compare(SoundEffects.EVENTS.notification.kind, "notice", "the notification sound (Q-38)");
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
        const on = {alert: "meadow", alertVolume: 0.75, effectsOutput: "", uiEffects: true, volumeFeedback: true, notificationSound: true};
        for (const e of ["screen-capture", "trash-empty", "dock-remove", "power-plug"])
            compare(SoundEffects.argvFor(e, Object.assign({}, on, {uiEffects: false}), []), null, e);
        compare(SoundEffects.argvFor("alert", Object.assign({}, on, {alertVolume: 0}), []), null);
        compare(SoundEffects.argvFor("volume-change", Object.assign({}, on, {volumeFeedback: false}), []), null);
        compare(SoundEffects.argvFor("notification", Object.assign({}, on, {notificationSound: false}), []), null);
        const defaults = JSON.parse(read("config/defaults/grassfield.json")).sound;
        compare(defaults.volumeFeedback, false);
        compare(defaults.notifications, true, "the notification sound is on by default (Q-38), with its switch");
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
            // A banner's sound goes through playNotice (Q-42: an allowed app's banner brings its sound through Calm).
            const re = /Sounds\.play(?:Notice)?\("([a-z-]+)"/g;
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
        compare(played.sort(), ["alert", "power-plug", "trash-empty", "volume-change"], "the bell, the adapter, Files' Empty Trash, the volume keys");
        compare(calls("shell/notifications/Notifications.qml"), ["notification"], "a banner posted (Q-38)");
        compare(calls("shell/notifications/Countdowns.qml"), ["timer"], "a timer or a reminder at its hour (A11-41)");
        verify(read("packaging/bin/grassfield-capture").indexOf("/usr/share/sounds/grassfield/stereo/screen-capture.wav") >= 0, "the screenshot");
        // Empty Trash from Files (its menu, its context menu, Ctrl+Shift+Backspace): the same event once KIO's job succeeded, through
        // the shell's one IPC for it (audit 2026-12-09 § 10.3).
        const files = read("apps/files/src/filesapp.cpp");
        const empty = files.substring(files.indexOf("void FilesApp::emptyTrash()"));
        verify(/trashEmptiedCall\([^;]*job->error\(\) == 0\)/.test(empty.substring(0, empty.indexOf("\n}\n"))), "Files asks for the sound on success");
        verify(/target: "sounds"[\s\S]*function trashEmptied\(\): string \{\s*return root\.play\("trash-empty"\)/.test(sounds), "the shell's IPC plays only that event");
    }

    // ADR-0047 A-1 (audit 2026-12-09 § 10.3, CLAUDE.md § 3): one tonal family. No sound is a noise burst (the capture is not a
    // shutter of clicks, the Dock's removal is not the retired "poof"); nothing is called a shutter any more.
    function test_theSoundsAreOneTonalFamily() {
        const generator = read("branding/sounds/generate.py");
        verify(generator.indexOf("filtered_noise") < 0, "no filtered-noise voice");
        for (const fn of ["screen_capture", "trash_empty", "dock_remove", "notification", "volume_change"]) {
            const at = generator.indexOf("def " + fn + "():");
            verify(at >= 0, fn);
            const body = generator.substring(at, generator.indexOf("\n\n\n", at));
            verify(/mallet\(|glide_tone\(|glide\(/.test(body), fn + " is a tonal voice");
            verify(!/Noise\(|breath\(|pluck\(/.test(body), fn + " has no noise source");
        }
        for (const path of ["branding/sounds/generate.py", "packaging/bin/grassfield-capture", "ui/Grassfield/Ui/SoundEffects.js", "shell/services/Sounds.qml"])
            verify(!/shutter/i.test(read(path)), path + " calls no sound a shutter");
        // No foreign theme joins the family.
        verify(!/^Inherits=/m.test(read("branding/sounds/grassfield/index.theme")), "the theme inherits no other theme");
    }

    // The repeat gap (SoundEffects.gapFor) is the length of each file: DURATION_MS is what the files hold.
    function test_theLengthsAreTheFiles_data() {
        return Object.keys(SoundEffects.DURATION_MS).map(f => ({tag: f, file: f}));
    }

    function test_theLengthsAreTheFiles(data) {
        const w = wav(bytes("branding/sounds/grassfield/stereo/" + data.file));
        compare(SoundEffects.DURATION_MS[data.file], Math.ceil(w.samples.length * 1000 / w.rate), data.file);
    }

    // One loudness per class (docs/design-system.md section 9): the loudest 400 ms of the K-weighted signal (ITU-R BS.1770
    // momentary loudness), measured here on the committed files. The alerts sit within 1.5 dB of each other and the volume
    // feedback with them; the events within 1.5 dB of each other, under the alerts; the notification is the quietest.
    function biquad(x, b, a) {
        const y = new Array(x.length);
        let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
        for (let i = 0; i < x.length; i++) {
            const v = b[0] * x[i] + b[1] * x1 + b[2] * x2 - a[1] * y1 - a[2] * y2;
            x2 = x1;
            x1 = x[i];
            y2 = y1;
            y1 = v;
            y[i] = v;
        }
        return y;
    }

    function loudness(w) {
        const rate = w.rate;
        let k = Math.tan(Math.PI * 1681.974450955533 / rate);
        let q = 0.7071752369554196;
        const vh = Math.pow(10, 3.999843853973347 / 20);
        const vb = Math.pow(vh, 0.4996667741545416);
        let a0 = 1 + k / q + k * k;
        const shelf = biquad(w.samples.map(s => s / 32767), [(vh + vb * k / q + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0],
                             [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]);
        k = Math.tan(Math.PI * 38.13547087602444 / rate);
        q = 0.5003270373238773;
        a0 = 1 + k / q + k * k;
        const kw = biquad(shelf, [1, -2, 1], [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]);
        const win = Math.round(0.4 * rate);
        const sq = kw.map(v => v * v);
        while (sq.length < win)
            sq.push(0);
        let run = 0;
        for (let i = 0; i < win; i++)
            run += sq[i];
        let best = run;
        for (let i = win; i < sq.length; i++) {
            run += sq[i] - sq[i - win];
            best = Math.max(best, run);
        }
        return -0.691 + 10 * Math.log10(best / win);
    }

    function test_oneLoudnessPerClass() {
        const measure = file => loudness(wav(bytes("branding/sounds/grassfield/stereo/" + file)));
        const spread = list => Math.max.apply(null, list) - Math.min.apply(null, list);
        const alerts = testCase.alerts.map(a => measure(SoundEffects.alertFile(a)));
        verify(spread(alerts) <= 1.5, "the alerts sit within 1.5 dB of each other: " + alerts.map(v => v.toFixed(2)).join(", "));
        const feedback = measure("audio-volume-change.wav");
        const alertMean = alerts.reduce((s, v) => s + v, 0) / alerts.length;
        verify(Math.abs(feedback - alertMean) <= 1.5, "the volume feedback at the alerts' level: " + feedback.toFixed(2));
        const events = ["screen-capture.wav", "trash-empty.wav", "grassfield-dock-remove.wav", "power-plug.wav"].map(measure);
        verify(spread(events) <= 1.5, "the events sit within 1.5 dB of each other: " + events.map(v => v.toFixed(2)).join(", "));
        verify(Math.max.apply(null, events) < Math.min.apply(null, alerts), "the events sit under the alerts");
        const notice = measure("grassfield-notification.wav");
        verify(notice < Math.min.apply(null, events), "the notification is the most discreet: " + notice.toFixed(2));
        // The generator's targets are these classes (docs/design-system.md section 9).
        const targets = /TARGETS = \{([^}]*)\}/.exec(read("branding/sounds/generate.py"));
        verify(targets !== null);
        for (const [cls, value] of [["alert", alertMean], ["feedback", feedback], ["notice", notice]]) {
            const m = new RegExp('"' + cls + '": (-?[0-9.]+)').exec(targets[1]);
            verify(m !== null, cls);
            verify(Math.abs(parseFloat(m[1]) - value) <= 0.2, cls + " at its target " + m[1] + ": " + value.toFixed(2));
        }
    }

    // The provenance check runs in every quick check (audit 2026-12-09 § 10.3): `just check-quick` runs check-sounds, which runs
    // generate.py --check.
    function test_theProvenanceIsCheckedByCheckQuick() {
        const justfile = read("justfile");
        verify(/^check-quick:[^\n]*\bcheck-sounds\b/m.test(justfile), "check-quick runs check-sounds");
        verify(/^check:[^\n]*\bcheck-sounds\b/m.test(justfile), "check runs check-sounds");
        verify(/^check-sounds:\n\s+python3 -I branding\/sounds\/generate\.py --check$/m.test(justfile), "check-sounds is generate.py --check");
    }
}
