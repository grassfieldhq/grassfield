.pragma library

// Grassfield's sound effects (ADR-0047 part B and its amendment A-1): which file an event plays, how loud, through which output,
// and the argument vector of `pw-play` that plays it. Shared by the shell (shell/services/Sounds.qml) and Settings > Sound (its
// previews, held to the same form by apps/settings/src/systemguard.cpp). Pure functions; nothing here starts a process.
//
// Events and what gates them:
//   alert            the alert sound (an application's error bell): sound.alert at sound.alertVolume (0 silences it), through
//                    sound.effectsOutput; held while Calm is on (cahier des charges section 13, Q-28, Q-42)
//   notification     a banner posted (Q-38): only with sound.notificationSound, at sound.alertVolume, through
//                    sound.effectsOutput; held while Calm is on
//   screen-capture, trash-empty, dock-remove, power-plug
//                    interface sounds, the answer to the person's own action: only with sound.uiEffects, at sound.alertVolume,
//                    through sound.effectsOutput; Calm keeps them (Q-28)
//   timer            a timer or a reminder at its hour: the chosen alert sound, the answer the person asked for, so Calm keeps it and it
//                    is heard even with alerts at 0 (TIMER_VOLUME at least); the output's own volume and mute still rule
//   volume-change    volume feedback: only with sound.volumeFeedback, at sound.alertVolume (the alerts' level, the file at their
//                    loudness) through the default output (the output whose volume changed); Calm keeps it
// Volumes are cubic, as wpctl and the volume keys: the stream volume is the level cubed. Every file is set to its class's
// loudness by branding/sounds/generate.py (docs/design-system.md section 9).

var ALERTS = ["meadow", "dewdrop", "reed", "lantern", "ember", "thistle"];
var DEFAULT_ALERT = "meadow";
// The installed theme's files (packaging/arch/PKGBUILD installs branding/sounds/grassfield there).
var THEME_DIR = "/usr/share/sounds/grassfield/stereo";
// Volume feedback plays once the volume keys have rested this long (one sound for a whole change, never a tick per step:
// Grassfield's keys repeat after 250 ms, config/hypr/grassfield/omarchy.lua, so a held key plays once at its end).
var FEEDBACK_QUIET_MS = 350;
// The least time before the same event starts again; a sound is never started again while it is still playing (gapFor).
var REPEAT_GAP_MS = 120;

var EVENTS = {
    "alert": {kind: "alert", file: ""},
    "notification": {kind: "notice", file: "grassfield-notification.wav"},
    "screen-capture": {kind: "ui", file: "screen-capture.wav"},
    "trash-empty": {kind: "ui", file: "trash-empty.wav"},
    "dock-remove": {kind: "ui", file: "grassfield-dock-remove.wav"},
    "power-plug": {kind: "ui", file: "power-plug.wav"},
    "timer": {kind: "timer", file: ""},
    "volume-change": {kind: "feedback", file: "audio-volume-change.wav"}
};

// The least level a timer rings at.
var TIMER_VOLUME = 0.5;

// How long each file plays, in ms (rounded up; tests/unit/tst_soundpalette.qml holds it to the files).
var DURATION_MS = {
    "grassfield-alert-meadow.wav": 526,
    "grassfield-alert-dewdrop.wav": 270,
    "grassfield-alert-reed.wav": 380,
    "grassfield-alert-lantern.wav": 900,
    "grassfield-alert-ember.wav": 490,
    "grassfield-alert-thistle.wav": 440,
    "grassfield-notification.wav": 400,
    "screen-capture.wav": 320,
    "trash-empty.wav": 540,
    "grassfield-dock-remove.wav": 360,
    "power-plug.wav": 660,
    "audio-volume-change.wav": 240
};

// The schema's rule of sound.effectsOutput (config/schema/grassfield.schema.json, rule nodeName).
var NODE_NAME = /^[A-Za-z0-9_][A-Za-z0-9_.:@+-]{0,254}$/;

function alertId(id) {
    return ALERTS.indexOf(id) >= 0 ? id : DEFAULT_ALERT;
}

function alertFile(id) {
    return "grassfield-alert-" + alertId(id) + ".wav";
}

// The file name of an event ("" for an unknown event).
function fileFor(event, alert) {
    const e = EVENTS[event];
    if (!e)
        return "";
    return e.kind === "alert" || e.kind === "timer" ? alertFile(alert) : e.file;
}

// The least time between two starts of a file: as long as it plays, and never under REPEAT_GAP_MS. A burst of bells from a
// terminal plays one alert at a time, never copies stacked over each other.
function gapFor(file) {
    const d = DURATION_MS[file];
    return typeof d === "number" ? Math.max(REPEAT_GAP_MS, d) : REPEAT_GAP_MS;
}

function clamp01(v) {
    return typeof v === "number" && isFinite(v) ? Math.max(0, Math.min(1, v)) : 0;
}

// pw-play's --volume (linear stream volume) for a level on the cubic scale, three decimals.
function streamVolume(level) {
    const l = clamp01(level);
    return (l * l * l).toFixed(3);
}

// The output to name with --target: the chosen output while it is connected (`sinks`: the node names of the outputs now),
// "" for the selected (default) device.
function target(output, sinks) {
    return typeof output === "string" && NODE_NAME.test(output) && Array.isArray(sinks) && sinks.indexOf(output) >= 0 ? output : "";
}

// The argument vector that plays `file` (a name of the theme directory) at `level` through `node` ("" = the default output).
function playArgv(themeDir, file, level, node) {
    if (typeof file !== "string" || !/^[a-z0-9-]{1,64}\.wav$/.test(file))
        return null;
    const argv = ["pw-play", "--media-role", "Notification", "--volume", streamVolume(level)];
    if (typeof node === "string" && node !== "" && NODE_NAME.test(node))
        argv.push("--target", node);
    argv.push("--", themeDir + "/" + file);
    return argv;
}

// Calm (the one mode of Q-42) holds the calls from outside (an application's alert, a banner's sound), never the answer to the
// person's own action (Q-28). Only an exact true holds them.
function held(kind, settings) {
    return (kind === "alert" || kind === "notice") && settings.calm === true;
}

// What the shell plays for `event`, or null when nothing plays (unknown event, switched off, an alert volume of 0, held by
// Calm). settings: {alert, alertVolume, effectsOutput, uiEffects, volumeFeedback, notificationSound, calm}; sinks: the
// node names of the outputs now.
function argvFor(event, settings, sinks, themeDir) {
    const e = EVENTS[event];
    const dir = themeDir || THEME_DIR;
    if (e && settings && e.kind === "timer")
        return playArgv(dir, alertFile(settings.alert), Math.max(TIMER_VOLUME, clamp01(settings.alertVolume)), target(settings.effectsOutput, sinks));
    if (!e || !settings || clamp01(settings.alertVolume) <= 0 || held(e.kind, settings))
        return null;
    switch (e.kind) {
    case "alert":
        return playArgv(dir, alertFile(settings.alert), settings.alertVolume, target(settings.effectsOutput, sinks));
    case "notice":
        if (settings.notificationSound !== true)
            return null;
        return playArgv(dir, e.file, settings.alertVolume, target(settings.effectsOutput, sinks));
    case "ui":
        if (settings.uiEffects !== true)
            return null;
        return playArgv(dir, e.file, settings.alertVolume, target(settings.effectsOutput, sinks));
    case "feedback":
        return settings.volumeFeedback === true ? playArgv(dir, e.file, settings.alertVolume, "") : null;
    }
    return null;
}

// Settings > Sound's preview of an alert sound at a level through an output ("" = the default): always plays, even at 0
// (a preview at 0 is silent anyway, and the person asked for it).
function previewArgv(alert, level, output) {
    return playArgv(THEME_DIR, alertFile(alert), level, typeof output === "string" ? output : "");
}

// ---- Applications that play theme sounds themselves (libcanberra, GSound) ----------------------------------------------------

// org.gnome.desktop.sound event-sounds: such applications play theme sounds (their error bell included) only while it is on,
// so it is on only while Grassfield plays its own: interface sounds on, an alert volume above 0, and Calm off
// (their bell is an alert, Q-28). GNOME has one switch for every sound of those applications; the stricter reading wins.
// input-feedback-sounds (clicks on buttons and keys) stays off: Grassfield's palette has no such sound (cahier des charges
// R-4.7.1).
function gnomeEventSounds(settings) {
    return !!settings && settings.uiEffects === true && clamp01(settings.alertVolume) > 0 && settings.calm !== true;
}

// What the shell runs to keep them in step (Sounds.qml; never in a dev session).
function gnomeArgvs(settings) {
    return [
        ["gsettings", "set", "org.gnome.desktop.sound", "event-sounds", gnomeEventSounds(settings) ? "true" : "false"],
        ["gsettings", "set", "org.gnome.desktop.sound", "input-feedback-sounds", "false"]
    ];
}

// Their error bell (the Sound Naming Specification's `bell`) is the alert the person chose: the theme's own bell.wav is the
// default alert (packaging/arch/PKGBUILD), and the person's data directory holds a link named bell.wav to the chosen one,
// which a libcanberra lookup finds first (it reads the theme's directories in $XDG_DATA_HOME before $XDG_DATA_DIRS). The data
// directory: $XDG_DATA_HOME when it is an absolute path, else ~/.local/share; "" when neither is known.
function dataHome(xdgDataHome, home) {
    if (typeof xdgDataHome === "string" && xdgDataHome.charAt(0) === "/")
        return xdgDataHome.replace(/\/+$/, "");
    if (typeof home === "string" && home.charAt(0) === "/")
        return home.replace(/\/+$/, "") + "/.local/share";
    return "";
}

// {dir, link, target} of the bell link for the chosen alert, or null without a data directory.
function bellLink(alert, home) {
    if (typeof home !== "string" || home === "")
        return null;
    const dir = home + "/sounds/grassfield/stereo";
    return {dir: dir, link: dir + "/bell.wav", target: THEME_DIR + "/" + alertFile(alert)};
}

// The argument vectors that make the link (an argument vector each, never a shell): the directory, then the link, replaced
// in place.
function bellLinkArgvs(alert, home) {
    const b = bellLink(alert, home);
    if (b === null)
        return [];
    return [["mkdir", "-p", "--", b.dir], ["ln", "-sfnT", "--", b.target, b.link]];
}

// ---- Rate and debounce (state objects owned by the caller) ------------------------------------------------------------------

// Whether `event` may start now: not while its last start is still playing (gapFor(file); REPEAT_GAP_MS for no file). Records
// the start when it may.
function allowed(last, event, now, file) {
    const t = last[event];
    if (t !== undefined && now - t < gapFor(file) && now >= t)
        return false;
    last[event] = now;
    return true;
}

// Volume feedback: a step of the volume keys. Up and down (re)arm the feedback; mute cancels it. Returns the time it is due,
// or null.
function feedbackStep(st, direction, now) {
    if (direction === "up" || direction === "down")
        st.due = now + FEEDBACK_QUIET_MS;
    else
        st.due = null;
    return st.due;
}

// Whether the feedback is due at `now` (it is then consumed).
function feedbackDue(st, now) {
    if (st.due === null || st.due === undefined || now < st.due)
        return false;
    st.due = null;
    return true;
}
