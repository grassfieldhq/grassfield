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
        run: guarded(refuses, spec.run)
    };
}

// ---- S1: system commands --------------------------------------------------------------------------------------------

// Toggle Appearance, Empty and Open Trash, Show Desktop, volume and media. `st`: {dark, trashEmpty, audioReady, muted,
// mediaAvailable, playing}; `act`: {appearance(dark), emptyTrash, openTrash, showDesktop, shortcuts, volume(direction), media(verb)}.
// Empty Trash is the Dock menu's confirmation (act.emptyTrash asks, then Power.run("emptytrash")): never a silent delete.
// Sleep Displays is not offered: it needs the security side (idle module), a slice of its own (spec B1).
function systemCommands(t, st, act, refuses) {
    const sys = (id, title, words, wordsEn, glyph, run, available, subtitle) =>
        _entry({id: id, title: title, subtitle: subtitle !== undefined ? subtitle : t.subtitleSystem, words: words, wordsEn: wordsEn,
            glyph: glyph, kind: KIND_SYSTEM, run: run, available: available}, refuses);
    return [
        sys("sys.appearance", t.appearance, t.appearanceWords, ["appearance", "dark mode", "light mode", "theme"], "paintbrush",
            () => act.appearance(!st.dark), true, st.dark ? t.appearanceDark : t.appearanceLight),
        sys("sys.saver", t.saver, t.saverWords, ["screen saver", "screensaver"], "display",
            () => act.startSaver(), true),
        sys("sys.trash.empty", t.trashEmpty, t.trashEmptyWords, ["empty trash", "bin"], "trash-full",
            () => act.emptyTrash(), !st.trashEmpty),
        sys("sys.trash.open", t.trashOpen, t.trashOpenWords, ["open trash", "bin"], "trash",
            () => act.openTrash(), true),
        sys("sys.desktop", t.showDesktop, t.showDesktopWords, ["show desktop"], "display",
            () => act.showDesktop(), true),
        // The Shortcut Sheet, as its key opens it (docs/specs/menubar.md).
        sys("sys.shortcuts", t.shortcuts, t.shortcutsWords, ["shortcut sheet", "keyboard shortcuts", "keys", "hotkeys"], "keyboard",
            () => act.shortcuts(), true),
        sys("sys.volume.up", t.volumeUp, t.volumeUpWords, ["volume up", "louder"], "volume-3",
            () => act.volume("up"), st.audioReady),
        sys("sys.volume.down", t.volumeDown, t.volumeDownWords, ["volume down", "quieter"], "volume-1",
            () => act.volume("down"), st.audioReady),
        sys("sys.volume.mute", st.muted ? t.unmute : t.mute, t.muteWords, ["mute", "unmute", "sound"], st.muted ? "volume-3" : "volume-mute",
            () => act.volume("mute"), st.audioReady, st.muted ? t.stateMuted : t.stateNotMuted),
        sys("sys.media.toggle", st.playing ? t.pause : t.play, t.playWords, ["play", "pause", "music"], st.playing ? "media-pause" : "media-play",
            () => act.media("toggle"), st.mediaAvailable, st.playing ? t.statePlaying : t.statePaused),
        sys("sys.media.next", t.nextTrack, t.nextTrackWords, ["next track", "skip"], "media-next",
            () => act.media("next"), st.mediaAvailable),
        sys("sys.media.previous", t.previousTrack, t.previousTrackWords, ["previous track", "back"], "media-prev",
            () => act.media("previous"), st.mediaAvailable)
    ];
}

// ---- ADR-0079: the capture tools ------------------------------------------------------------------------------------

// Pick Color and Ruler (docs/specs/capture-suite.md § 3.1), Draw on Screen (§ 3.5, over a recording too), Find Pointer and Show Clicks
// (§ 3.4), a toggle whose title reads its state.
// `st`: {idle (the capture helper is: a recording or a countdown owns it otherwise), canShowClicks, showClicks}; `act`: {tool(name), the
// toolbar's own button, findPointer(), the key's own request, showClicks(on)}.
function captureCommands(t, st, act, refuses) {
    const tool = (id, title, words, wordsEn, glyph, name, available) =>
        _entry({id: id, title: title, subtitle: t.subtitleCapture, words: words, wordsEn: wordsEn, glyph: glyph, kind: KIND_SYSTEM,
            run: () => act.tool(name), available: available}, refuses);
    return [
        tool("capture.color", t.pickColor, t.pickColorWords, ["pick color", "color picker", "eyedropper", "hex"], "eyedropper", "color", st.idle),
        tool("capture.ruler", t.ruler, t.rulerWords, ["ruler", "measure", "distance", "pixels"], "ruler", "ruler", st.idle),
        tool("capture.draw", t.draw, t.drawWords, ["draw on screen", "annotate", "pen", "presentation"], "draw-screen", "draw", true),
        _entry({id: "pointer.find", title: t.findPointer, subtitle: t.subtitleSystem, words: t.findPointerWords,
            wordsEn: ["find pointer", "cursor", "mouse", "locate pointer"], glyph: "mouse", kind: KIND_SYSTEM, run: () => act.findPointer()}, refuses),
        _entry({id: "set.clicks", title: st.showClicks ? t.clicksTurnOff : t.clicksTurnOn, subtitle: st.showClicks ? t.stateOn : t.stateOff,
            words: t.clicksWords, wordsEn: ["show clicks", "click ring", "presentation"], glyph: "mouse", kind: KIND_SETTING,
            run: () => act.showClicks(!st.showClicks), available: st.canShowClicks === true}, refuses)
    ];
}

// ---- S3: window commands --------------------------------------------------------------------------------------------

// The places and arrangements of the Window menu (Minimized.tilePlaces, arrangeLayouts), in the menu's order.
const PLACES = ["left", "right", "top", "bottom", "top-left", "top-right", "bottom-left", "bottom-right", "fill", "center", "previous"];
const LAYOUTS = ["left-right", "right-left", "top-bottom", "bottom-top", "quarters", "left-quarters", "right-quarters", "top-quarters", "bottom-quarters"];

// For the window that was active when Search opened. `ctx`: {hasTarget (it still exists), canTile, canArrange, canMoveOutput
// (the plugin's tile-hover and another output), canMinimize, fullscreen}; `act`: {tile(place), arrange(layout), nextOutput(
// direction), minimize(), keep(on), miniature(), fullscreen()}, each acting on that remembered window only (BuiltinCommands.qml resolves it by its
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
    // The person's own layouts, then the active one's commands (docs/specs/tiling.md TL36, TL38).
    for (const layout of ctx.ownLayouts || [])
        out.push(win("win.arrange." + layout.id, t.arrangeFmt.arg(layout.name), [t.tileWord, layout.name], ["window", "arrange", "tile", "layout"],
            "zoom-glyph", () => act.arrange(layout.id), ctx.canArrange));
    out.push(win("win.arrange.active", t.arrangeFmt.arg(t.activeLayout), [t.tileWord, t.activeLayout], ["window", "arrange", "active layout"],
        "zoom-glyph", () => act.arrangeActive(), ctx.canArrange));
    out.push(win("win.display.next", t.nextDisplay, t.displayWords, ["move window to next display", "monitor", "screen"], "display",
        () => act.nextOutput("right"), ctx.canMoveOutput));
    out.push(win("win.display.previous", t.previousDisplay, t.displayWords, ["move window to previous display", "monitor", "screen"], "display",
        () => act.nextOutput("left"), ctx.canMoveOutput));
    out.push(win("win.minimize", t.minimize, t.minimizeWords, ["minimize", "hide window"], "minimize-glyph",
        () => act.minimize(), ctx.canMinimize));
    out.push(win("win.keep", ctx.kept ? t.keepOff : t.keepOn, t.keepWords, ["keep on top", "always on top", "above"], "zoom-glyph",
        () => act.keep(!ctx.kept), ctx.canKeep === true));
    out.push(win("win.miniature", t.miniature, t.miniatureWords, ["live miniature", "picture in picture", "thumbnail"], "capture-window",
        () => act.miniature(), ctx.hasMiniature !== true));
    out.push(win("win.fullscreen", ctx.fullscreen ? t.exitFullscreen : t.enterFullscreen, t.fullscreenWords, ["full screen", "fullscreen"], "zoom-glyph",
        () => act.fullscreen(), true));
    return out;
}

// Whatever the window: the next active layout of the desktop, the Layout Editor, the live miniatures. `ctx`: {canArrange,
// canEditLayouts, miniatures (how many are open), sets ([{id, name}], Mise en place), canSaveSet}; `act`: {nextLayout(),
// editLayouts(), closeMiniatures(), openSet(id), saveSet(), manageSets()}.
function layoutCommands(t, ctx, act, refuses) {
    const lay = (id, title, words, wordsEn, run, available) =>
        _entry({id: id, title: title, subtitle: t.subtitleWindow, words: words, wordsEn: wordsEn, glyph: "zoom-glyph", kind: KIND_WINDOW, run: run, available: available}, refuses);
    return [
        lay("layout.next", t.nextLayout, t.layoutWords, ["next layout", "active layout", "zones"], () => act.nextLayout(), ctx.canArrange),
        lay("layout.edit", t.editLayouts, t.layoutWords, ["edit layouts", "layout editor", "zones", "snap"], () => act.editLayouts(), ctx.canEditLayouts),
        _entry({id: "miniatures.close", title: t.closeMiniatures, subtitle: t.subtitleWindow, words: t.miniatureWords, wordsEn: ["close live miniatures", "picture in picture"],
            glyph: "capture-window", kind: KIND_WINDOW, run: () => act.closeMiniatures(), available: ctx.miniatures > 0}, refuses)
    ].concat(setCommands(t, ctx.sets || [], ctx.canSaveSet === true, act, refuses));
}

// Mise en place (docs/specs/window-tools.md § 3): one command for each set, one to save the windows, one for the sheet.
function setCommands(t, sets, canSave, act, refuses) {
    const entry = (id, title, wordsEn, run, available) =>
        _entry({id: id, title: title, subtitle: t.subtitleWindow, words: t.setWords, wordsEn: wordsEn, glyph: "arrange", kind: KIND_WINDOW, run: run, available: available}, refuses);
    return sets.map(s => entry("windowset." + s.id, t.setFmt.arg(s.name), ["mise en place", "workspace", "open apps"], () => act.openSet(s.id), true))
        .concat([
            entry("windowset.save", t.saveSet, ["save mise en place", "workspace", "save windows"], () => act.saveSet(), canSave),
            entry("windowset.manage", t.manageSets, ["mise en place", "workspaces"], () => act.manageSets(), sets.length > 0)
        ]);
}

// ---- S6: toggles ----------------------------------------------------------------------------------------------------

// Wi-Fi, Bluetooth, Airplane Mode, Calm (and for 1 hour, until tomorrow), Night Light, Stay Awake (and for 30 minutes, 1 hour,
// 2 hours). One row each, reading its
// state in the title ("Turn Wi-Fi Off") and the subtitle ("On"). `st`: {wifi: {available, on}, bluetooth: {...}, airplane:
// {...}, calm: {on, until (ms, 0 none), untilText}, nightLight: {...}, awake: {on, until, untilText}}; `act`: {wifi(on),
// bluetooth(on), airplane(on), calm(on), calmFor(kind), nightLight(on), awake(on), awakeFor(choice)}: the functions Quick
// Settings calls. An entry whose service is missing is unavailable
// (no Bluetooth toggle without an adapter).
function toggleCommands(t, st, act, refuses) {
    const tog = (id, on, titleOn, titleOff, words, wordsEn, glyph, run, available, subtitle) =>
        _entry({id: id, title: on ? titleOn : titleOff, subtitle: subtitle !== undefined ? subtitle : (on ? t.stateOn : t.stateOff), words: words,
            wordsEn: wordsEn, glyph: glyph, kind: KIND_SETTING, run: run, available: available}, refuses);
    // The localized name is a keyword of every variant: whatever a language puts first in a title ("Turn ... On", "Silence
    // jusqu'à demain"), the toggle ranks before the timed ones, as in English.
    const calmWords = (t.calmName ? [t.calmName] : []).concat(t.calmWords || []);
    const untilSub = s => s.on ? (s.until > 0 ? t.stateOnUntil.arg(s.untilText) : t.stateOn) : t.stateOff;
    const calmSub = untilSub(st.calm);
    const awakeWords = [t.awakeName].concat(t.awakeWords);
    const awakeFor = (id, title, choice, wordsEn) =>
        tog(id, false, "", title, awakeWords, wordsEn.concat(["stay awake", "keep awake", "prevent sleep"]), "cup", () => act.awakeFor(choice), !st.awake.on, t.stateOff);
    return [
        tog("set.wifi", st.wifi.on, t.wifiTurnOff, t.wifiTurnOn, t.wifiWords, ["wifi", "wi-fi", "wireless", "network"],
            st.wifi.on ? "wifi-3" : "wifi-off", () => act.wifi(!st.wifi.on), st.wifi.available),
        tog("set.bluetooth", st.bluetooth.on, t.bluetoothTurnOff, t.bluetoothTurnOn, t.bluetoothWords, ["bluetooth"],
            "bluetooth", () => act.bluetooth(!st.bluetooth.on), st.bluetooth.available),
        tog("set.airplane", st.airplane.on, t.airplaneTurnOff, t.airplaneTurnOn, t.airplaneWords, ["airplane mode", "flight mode", "radios"],
            "airplane", () => act.airplane(!st.airplane.on), st.airplane.available),
        tog("set.calm", st.calm.on, t.calmTurnOff, t.calmTurnOn, calmWords, ["calm", "quiet", "do not disturb", "dnd", "focus", "silence", "notifications"],
            "moon", () => act.calm(!st.calm.on), st.calm.available, calmSub),
        tog("set.calm.hour", false, "", t.calmHour, calmWords, ["calm for 1 hour", "quiet for 1 hour", "do not disturb for 1 hour", "dnd", "focus"],
            "moon", () => act.calmFor("hour"), st.calm.available && !st.calm.on, t.stateOff),
        tog("set.calm.tomorrow", false, "", t.calmTomorrow, calmWords, ["calm until tomorrow", "quiet until tomorrow", "do not disturb until tomorrow", "dnd", "focus"],
            "moon", () => act.calmFor("tomorrow"), st.calm.available && !st.calm.on, t.stateOff),
        tog("set.nightlight", st.nightLight.on, t.nightLightTurnOff, t.nightLightTurnOn, t.nightLightWords, ["night light", "warm", "blue light"],
            "sun", () => act.nightLight(!st.nightLight.on), st.nightLight.available),
        tog("set.awake", st.awake.on, t.awakeTurnOff, t.awakeTurnOn, awakeWords, ["stay awake", "keep awake", "prevent sleep"],
            "cup", () => act.awake(!st.awake.on), true, untilSub(st.awake)),
        awakeFor("set.awake.halfhour", t.awakeHalfHour, "halfHour", ["stay awake for 30 minutes"]),
        awakeFor("set.awake.hour", t.awakeHour, "hour", ["stay awake for 1 hour"]),
        awakeFor("set.awake.twohours", t.awakeTwoHours, "twoHours", ["stay awake for 2 hours"])
    ];
}
