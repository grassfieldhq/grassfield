.pragma library

// The built-in commands of Search beyond the five it always had (ADR-0067 D-2; docs/specs/command-palette.md B1, B3, B7;
// slices S1, S3, S6): system, window and toggle commands. Pure: no QML, no service. BuiltinCommands.qml owns the qsTr calls and
// the services and hands over `t` (translated words), `st` (the state read now) and `act` (the function each command calls:
// the one Control Center, the menu bar, the Window menu or the keys already call, so no new privilege). Every entry's `run` is
// wrapped by `guarded`, which does nothing while the session is locked. Entries follow Commands.js (id, title, keywords...).

const KIND_SYSTEM = "system";
const KIND_WINDOW = "window";
const KIND_SETTING = "setting";

// A command that does nothing while `refuses()` is true (SessionState.refuses: the lock). `refuses` is called at each run.
function guarded(refuses, run) {
    return (args, origin) => {
        if (refuses())
            return;
        run(args, origin);
    };
}

function _entry(spec, refuses) {
    return {
        id: spec.id,
        title: spec.title,
        subtitle: spec.subtitle,
        keywords: spec.words || [],
        keywordsEn: spec.wordsEn || [],
        glyph: spec.glyph,
        kind: spec.kind,
        provider: "builtin",
        available: spec.available !== false,
        stays: spec.stays === true,
        run: guarded(refuses, spec.run)
    };
}

// ---- S1: system commands --------------------------------------------------------------------------------------------

// Appearance, Empty and Open Trash, Show Desktop, volume and media. `st`: {dark, appearance ("light", "dark", "auto"), trashEmpty,
// audioReady, muted, mediaAvailable, playing, undo (what the last list did and can be put back, as titles), last (what the last list was, as titles)}; `act`: {set(action,
// value) (a step of the closed list, Steps.js), undo, keep (names the last list, Kept.qml), emptyTrash, openTrash, showDesktop, volumeKey(direction)}. A row that names a state sets that state; only Toggle Appearance, which says so,
// goes to the other one. The states themselves are offered when they are not there already.
// Empty Trash is the Dock menu's confirmation (act.emptyTrash asks, then Power.run("emptytrash")): never a silent delete.
// Sleep Displays is not offered: it needs the security side (idle module), a slice of its own (spec B1).
function systemCommands(t, st, act, refuses) {
    const sys = (id, title, words, wordsEn, glyph, run, available, subtitle, stays) =>
        _entry({id: id, title: title, subtitle: subtitle !== undefined ? subtitle : t.subtitleSystem, words: words, wordsEn: wordsEn,
            glyph: glyph, kind: KIND_SYSTEM, run: run, available: available, stays: stays}, refuses);
    return [
        sys("sys.appearance", t.appearance, t.appearanceWords, ["appearance", "theme"], "paintbrush",
            () => act.set("appearance", st.dark ? "light" : "dark"), true, st.dark ? t.appearanceDark : t.appearanceLight),
        sys("sys.appearance.dark", t.darkAppearance, t.darkWords, ["dark appearance", "dark mode", "dark theme"], "paintbrush",
            () => act.set("appearance", "dark"), st.appearance !== "dark"),
        sys("sys.appearance.light", t.lightAppearance, t.lightWords, ["light appearance", "light mode", "light theme"], "paintbrush",
            () => act.set("appearance", "light"), st.appearance !== "light"),
        sys("sys.appearance.auto", t.autoAppearance, t.autoWords, ["automatic appearance", "auto appearance", "automatic theme"], "paintbrush",
            () => act.set("appearance", "auto"), st.appearance !== "auto"),
        sys("sys.saver", t.saver, t.saverWords, ["screen saver", "screensaver"], "display",
            () => act.startSaver(), true),
        sys("sys.undo", st.undo.length > 1 ? t.undoAll : t.undo, t.undoWords, ["undo", "put back"], "rotate-left",
            () => act.undo(), st.undo.length > 0, st.undo.join(", ")),
        // The last list again, under a name of the person's own: Search stays open to ask for it.
        sys("sys.keep", t.keep, t.keepWords, ["keep", "save command"], "pin",
            () => act.keep(), st.last.length > 0, st.last.join(", "), true),
        sys("sys.trash.empty", t.trashEmpty, t.trashEmptyWords, ["empty trash", "bin"], "trash-full",
            () => act.emptyTrash(), !st.trashEmpty),
        sys("sys.trash.open", t.trashOpen, t.trashOpenWords, ["open trash", "bin"], "trash",
            () => act.openTrash(), true),
        sys("sys.desktop", t.showDesktop, t.showDesktopWords, ["show desktop"], "display",
            () => act.showDesktop(), true),
        sys("sys.volume.up", t.volumeUp, t.volumeUpWords, ["volume up", "louder"], "volume-3",
            () => act.volumeKey("up"), st.audioReady),
        sys("sys.volume.down", t.volumeDown, t.volumeDownWords, ["volume down", "quieter"], "volume-1",
            () => act.volumeKey("down"), st.audioReady),
        sys("sys.volume.mute", st.muted ? t.unmute : t.mute, t.muteWords, ["mute", "unmute", "sound"], st.muted ? "volume-3" : "volume-mute",
            () => act.set("mute", st.muted ? "off" : "on"), st.audioReady, st.muted ? t.stateMuted : t.stateNotMuted),
        sys("sys.media.toggle", st.playing ? t.pause : t.play, t.playWords, ["play", "pause", "music"], st.playing ? "media-pause" : "media-play",
            () => act.set("media", st.playing ? "pause" : "play"), st.mediaAvailable, st.playing ? t.statePlaying : t.statePaused),
        sys("sys.media.next", t.nextTrack, t.nextTrackWords, ["next track", "skip"], "media-next",
            () => act.set("media", "next"), st.mediaAvailable),
        sys("sys.media.previous", t.previousTrack, t.previousTrackWords, ["previous track", "back"], "media-prev",
            () => act.set("media", "previous"), st.mediaAvailable)
    ];
}

// What a step of the closed list does, in the words of its row. `name`: the app of its window or the app it opens, the Settings page's
// title, "" for a window that is named otherwise.
function stepTitle(t, step, name) {
    switch (step.action) {
    case "appearance":
        return {light: t.lightAppearance, dark: t.darkAppearance, auto: t.autoAppearance}[step.value];
    case "volume":
        return t.volumeSetFmt.arg(step.value);
    case "mute":
        return step.value === "on" ? t.mute : t.unmute;
    case "media":
        return {play: t.play, pause: t.pause, next: t.nextTrack, previous: t.previousTrack}[step.value];
    case "calm":
        return {on: t.calmTurnOn, off: t.calmTurnOff, hour: t.calmHour, tomorrow: t.calmTomorrow}[step.value];
    case "nightlight":
        return step.value === "on" ? t.nightLightTurnOn : t.nightLightTurnOff;
    case "place":
        return name !== "" ? t.tileNamedFmt.arg(name).arg(t.places[step.value]) : step.value === "previous" ? t.places.previous : t.tileFmt.arg(t.places[step.value]);
    case "open":
        return t.openFmt.arg(name);
    case "settings":
        return t.settingsFmt.arg(name);
    case "arrange":
        return t.arrangeFmt.arg(t.layouts[step.value]);
    case "minimize":
        return name !== "" ? t.minimizeNamedFmt.arg(name) : t.minimize;
    }
    return "";
}

// The row of a query that names a volume ("volume 40"): `level` 0 to 100. Not in the catalogue, as it depends on the query.
function volumeCommand(t, level, act, refuses) {
    return _entry({id: "sys.volume.set", title: stepTitle(t, {action: "volume", value: level}, ""), subtitle: t.subtitleSystem, glyph: level === 0 ? "volume-mute" : "volume-3",
        kind: KIND_SYSTEM, run: () => act.set("volume", level)}, refuses);
}

// The row of a query that names a window by its app ("files left"): `ask` is {action, value, app} (Steps.js `windowAsked`), `window`
// the address of that window, which comes forward once Search closed ("" for one that goes away).
function namedWindowCommand(t, ask, window, act, refuses) {
    const place = ask.action === "place";
    return Object.assign(_entry({id: "win.named", title: stepTitle(t, ask, ask.app.name),
        subtitle: t.subtitleWindow, glyph: place ? "zoom-glyph" : "minimize-glyph", kind: KIND_WINDOW, run: () => act.set(ask.action, ask.value)}, refuses),
        {window: place ? window : ""});
}

// ---- S3: window commands --------------------------------------------------------------------------------------------

// The places and arrangements of the Window menu (Minimized.tilePlaces, arrangeLayouts), in the menu's order.
const PLACES = ["left", "right", "top", "bottom", "top-left", "top-right", "bottom-left", "bottom-right", "fill", "center", "previous"];
const LAYOUTS = ["left-right", "right-left", "top-bottom", "bottom-top", "quarters", "left-quarters", "right-quarters", "top-quarters", "bottom-quarters"];

// For the window that was active when Search opened. `ctx`: {hasTarget (it still exists), canTile, canArrange, canMoveOutput
// (the plugin's tile-hover and another output), canMinimize, fullscreen}; `act`: {tile(place), arrange(layout), nextOutput(
// direction), minimize(), fullscreen()}, each acting on that remembered window only (BuiltinCommands.qml resolves it by its
// address and drops it when it closed). `t`: {subtitle, tileFmt, arrangeFmt, places{}, layouts{}, ...}. Unavailable (hidden by Commands.match)
// without the plugin feature, never faked.
function windowCommands(t, ctx, act, refuses) {
    const win = (id, title, words, wordsEn, glyph, run, available) =>
        _entry({id: id, title: title, subtitle: t.subtitleWindow, words: words, wordsEn: wordsEn, glyph: glyph, kind: KIND_WINDOW,
            run: run, available: ctx.hasTarget && available}, refuses);
    const out = [];
    for (const place of PLACES) {
        const name = t.places[place];
        out.push(win("win.tile." + place, place === "previous" ? name : t.tileFmt.arg(name), [t.tileWord, name], ["window", "tile", "move", "resize"],
            "zoom-glyph", () => act.tile(place), ctx.canTile));
    }
    for (const layout of LAYOUTS) {
        const name = t.layouts[layout];
        out.push(win("win.arrange." + layout, t.arrangeFmt.arg(name), [t.tileWord, name], ["window", "arrange", "tile", "layout"],
            "zoom-glyph", () => act.arrange(layout), ctx.canArrange));
    }
    out.push(win("win.display.next", t.nextDisplay, t.displayWords, ["move window to next display", "monitor", "screen"], "display",
        () => act.nextOutput("right"), ctx.canMoveOutput));
    out.push(win("win.display.previous", t.previousDisplay, t.displayWords, ["move window to previous display", "monitor", "screen"], "display",
        () => act.nextOutput("left"), ctx.canMoveOutput));
    out.push(win("win.minimize", t.minimize, t.minimizeWords, ["minimize", "hide window"], "minimize-glyph",
        () => act.minimize(), ctx.canMinimize));
    out.push(win("win.fullscreen", ctx.fullscreen ? t.exitFullscreen : t.enterFullscreen, t.fullscreenWords, ["full screen", "fullscreen"], "zoom-glyph",
        () => act.fullscreen(), true));
    return out;
}

// ---- S6: toggles ----------------------------------------------------------------------------------------------------

// Wi-Fi, Bluetooth, Airplane Mode, Calm (and for 1 hour, until tomorrow), Night Light. One row each, reading its
// state in the title ("Turn Wi-Fi Off") and the subtitle ("On"). `st`: {wifi: {available, on}, bluetooth: {...}, airplane:
// {...}, calm: {on, until (ms, 0 none), untilText}, nightLight: {...}}; `act`: {wifi(on), bluetooth(on), airplane(on)}: the
// functions Control Center calls, and set(action, value) for Calm and Night Light, steps of the closed list (Steps.js). An entry whose service is missing is unavailable
// (no Bluetooth toggle without an adapter).
function toggleCommands(t, st, act, refuses) {
    const tog = (id, on, titleOn, titleOff, words, wordsEn, glyph, run, available, subtitle) =>
        _entry({id: id, title: on ? titleOn : titleOff, subtitle: subtitle !== undefined ? subtitle : (on ? t.stateOn : t.stateOff), words: words,
            wordsEn: wordsEn, glyph: glyph, kind: KIND_SETTING, run: run, available: available}, refuses);
    // The localized name is a keyword of every variant: whatever a language puts first in a title ("Turn ... On", "Silence
    // jusqu'à demain"), the toggle ranks before the timed ones, as in English.
    const calmWords = (t.calmName ? [t.calmName] : []).concat(t.calmWords || []);
    const calmSub = st.calm.on ? (st.calm.until > 0 ? t.stateOnUntil.arg(st.calm.untilText) : t.stateOn) : t.stateOff;
    return [
        tog("set.wifi", st.wifi.on, t.wifiTurnOff, t.wifiTurnOn, t.wifiWords, ["wifi", "wi-fi", "wireless", "network"],
            st.wifi.on ? "wifi-3" : "wifi-off", () => act.wifi(!st.wifi.on), st.wifi.available),
        tog("set.bluetooth", st.bluetooth.on, t.bluetoothTurnOff, t.bluetoothTurnOn, t.bluetoothWords, ["bluetooth"],
            "bluetooth", () => act.bluetooth(!st.bluetooth.on), st.bluetooth.available),
        tog("set.airplane", st.airplane.on, t.airplaneTurnOff, t.airplaneTurnOn, t.airplaneWords, ["airplane mode", "flight mode", "radios"],
            "airplane", () => act.airplane(!st.airplane.on), st.airplane.available),
        tog("set.calm", st.calm.on, t.calmTurnOff, t.calmTurnOn, calmWords, ["calm", "quiet", "do not disturb", "dnd", "focus", "silence", "notifications"],
            "moon", () => act.set("calm", st.calm.on ? "off" : "on"), st.calm.available, calmSub),
        tog("set.calm.hour", false, "", t.calmHour, calmWords, ["calm for 1 hour", "quiet for 1 hour", "do not disturb for 1 hour", "dnd", "focus"],
            "moon", () => act.set("calm", "hour"), st.calm.available && !st.calm.on, t.stateOff),
        tog("set.calm.tomorrow", false, "", t.calmTomorrow, calmWords, ["calm until tomorrow", "quiet until tomorrow", "do not disturb until tomorrow", "dnd", "focus"],
            "moon", () => act.set("calm", "tomorrow"), st.calm.available && !st.calm.on, t.stateOff),
        tog("set.nightlight", st.nightLight.on, t.nightLightTurnOff, t.nightLightTurnOn, t.nightLightWords, ["night light", "warm", "blue light"],
            "sun", () => act.set("nightlight", st.nightLight.on ? "off" : "on"), st.nightLight.available)
    ];
}
